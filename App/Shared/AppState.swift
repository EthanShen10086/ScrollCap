import DesignSystem
import ImageEditor
import OSLog
import SharedModels
import SwiftUI
import WidgetKit

@Observable
@MainActor
final class AppState {
    var captureState: CaptureState = .idle
    var currentPreview: CGImage?
    var screenshots: [Screenshot] = []
    /// Title / OCR text / notes / tags per capture, used by history search and tag filtering.
    private(set) var libraryInfo: [UUID: ScreenshotLibraryInfo] = [:]
    private let screenshotStore = ScreenshotStore()
    private var persistenceTask: Task<Void, Never>?
    private var historyLoadTask: Task<Void, Never>?
    /// Upper bound on captures indexed by automatic OCR per launch (keeps CPU/battery in check).
    private static let maxAutoIndexedCaptures = 50
    var selectedScreenshot: Screenshot?
    var selectedDestination: AppDestination? = .capture

    var exportFormat: ExportFormat = .png
    var exportQuality: Double = 0.9
    var autoScrollEnabled: Bool = false
    var iCloudSyncEnabled: Bool = false

    // MARK: - User Mode

    var userMode: UserMode = .standard
    var minorUsageLimitMinutes: Int = 40
    private(set) var sessionStartTime = Date()
    private(set) var showUsageWarning = false
    private var usageWarningDismissed = false

    var sessionMinutesUsed: Int {
        Int(Date().timeIntervalSince(self.sessionStartTime) / 60)
    }

    var isMinorMode: Bool {
        self.userMode == .minor
    }

    var isElderMode: Bool {
        self.userMode == .elder
    }

    var shouldHidePayment: Bool {
        self.userMode == .minor
    }

    func checkUsageTime() {
        guard self.userMode == .minor, !self.usageWarningDismissed else { return }
        if self.sessionMinutesUsed >= self.minorUsageLimitMinutes {
            self.showUsageWarning = true
        }
    }

    func dismissUsageWarning() {
        self.showUsageWarning = false
        self.usageWarningDismissed = true
    }

    func resetSession() {
        self.sessionStartTime = Date()
        self.usageWarningDismissed = false
        self.showUsageWarning = false
    }

    // MARK: - Core

    var isCapturing: Bool {
        self.captureState.isActive
    }

    private static let appGroupID = AppConstants.appGroupID

    func addScreenshot(_ screenshot: Screenshot) {
        guard !self.screenshots.contains(where: { $0.id == screenshot.id }) else { return }
        self.screenshots.insert(screenshot, at: 0)
        self.enqueuePersistence { store in
            try? await store.save(screenshot: screenshot)
        }
        self.indexOCRText(for: screenshot)
        self.selectedScreenshot = screenshot
        self.updateWidgetData()
        self.syncToCloudIfEnabled(screenshot)
    }

    private func updateWidgetData() {
        let defaults = UserDefaults(suiteName: Self.appGroupID)
        defaults?.set(self.screenshots.count, forKey: AppConstants.UserDefaultsKeys.captureCount)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func syncToCloudIfEnabled(_ screenshot: Screenshot) {
        guard self.iCloudSyncEnabled, ICloudSyncManager.shared.isAvailable else { return }
        Task.detached(priority: .utility) {
            guard let data = screenshot.pngData else { return }
            let record = ScreenshotSyncRecord(
                id: screenshot.id,
                filename: "\(screenshot.id.uuidString).png",
                createdAt: screenshot.createdAt,
                width: screenshot.image.width,
                height: screenshot.image.height,
                frameCount: screenshot.metadata.frameCount,
                captureMethod: screenshot.metadata.captureMethod.rawValue,
                durationSeconds: screenshot.metadata.durationSeconds
            )
            await ICloudSyncManager.shared.syncScreenshot(imageData: data, record: record)
        }
    }

    func removeScreenshot(_ screenshot: Screenshot) {
        self.screenshots.removeAll { $0.id == screenshot.id }
        self.libraryInfo[screenshot.id] = nil
        let id = screenshot.id
        self.enqueuePersistence { store in
            try? await store.delete(id: id)
        }
        if self.selectedScreenshot?.id == screenshot.id {
            self.selectedScreenshot = self.screenshots.first
        }
        AnalyticsManager.shared.track(.screenshotDeleted)
    }

    // MARK: - History Persistence & Library Info

    /// Loads previously saved captures from disk once per launch, merging them with
    /// captures made during this session.
    func loadHistoryIfNeeded() {
        guard self.historyLoadTask == nil else { return }
        self.historyLoadTask = Task { await self.loadHistory() }
    }

    private func loadHistory() async {
        let store = self.screenshotStore
        let loaded: [(record: ScreenshotStore.ScreenshotRecord, image: CGImage)]
        do {
            loaded = try await Task.detached(priority: .utility) {
                try await store.loadAll()
            }.value
        } catch {
            SCLogger.app.error("Failed to load screenshot history: \(error.localizedDescription)")
            return
        }

        let existingIDs = Set(self.screenshots.map(\.id))
        var restored: [Screenshot] = []
        for item in loaded where !existingIDs.contains(item.record.id) {
            let record = item.record
            let metadata = ScreenshotMetadata(
                frameCount: record.frameCount,
                totalHeight: CGFloat(record.height),
                captureMethod: CaptureMethod(rawValue: record.captureMethod) ?? .unknown,
                durationSeconds: record.durationSeconds
            )
            restored.append(Screenshot(
                id: record.id,
                image: item.image,
                createdAt: record.createdAt,
                metadata: metadata
            ))
            if !record.libraryInfo.isEmpty {
                self.libraryInfo[record.id] = record.libraryInfo
            }
        }

        guard !restored.isEmpty else { return }
        self.screenshots.append(contentsOf: restored)
        self.screenshots.sort { $0.createdAt > $1.createdAt }
    }

    func info(for id: UUID) -> ScreenshotLibraryInfo {
        self.libraryInfo[id] ?? .empty
    }

    /// Saves edited title / notes / tags (OCR text is preserved unless explicitly provided).
    func updateLibraryInfo(for id: UUID, title: String, notes: String, tags: [String]) {
        var info = self.info(for: id)
        info.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        info.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        info.tags = ScreenshotLibraryInfo.normalizedTags(tags)
        self.setLibraryInfo(info, for: id)
    }

    func setOCRText(_ text: String, for id: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var info = self.info(for: id)
        guard info.ocrText != trimmed else { return }
        info.ocrText = trimmed
        self.setLibraryInfo(info, for: id)
    }

    private func setLibraryInfo(_ info: ScreenshotLibraryInfo, for id: UUID) {
        self.libraryInfo[id] = info.isEmpty ? nil : info
        self.enqueuePersistence { store in
            try? await store.updateLibraryInfo(info, for: id)
        }
    }

    /// Runs disk writes one after another in submission order, so a metadata update can never
    /// race ahead of the save that creates its record.
    private func enqueuePersistence(
        _ operation: @escaping @Sendable (ScreenshotStore) async -> Void
    ) {
        let previous = self.persistenceTask
        let store = self.screenshotStore
        self.persistenceTask = Task.detached(priority: .utility) {
            await previous?.value
            await operation(store)
        }
    }

    /// All tags currently in use, sorted for display.
    var allTags: [String] {
        let tags = self.screenshots.flatMap { self.info(for: $0.id).tags }
        return ScreenshotLibraryInfo.normalizedTags(tags)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Local search across title, OCR text, notes, tags, capture method and date.
    func filteredScreenshots(query: String, selectedTags: [String]) -> [Screenshot] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty || !selectedTags.isEmpty else { return self.screenshots }

        return self.screenshots.filter { screenshot in
            let info = self.info(for: screenshot.id)
            let fields = [
                info.title,
                info.ocrText,
                info.notes,
                screenshot.metadata.captureMethod.localizedName,
                screenshot.createdAt.formatted(date: .abbreviated, time: .shortened),
                screenshot.createdAt.formatted(date: .numeric, time: .omitted),
            ]
            return HistorySearch.matches(
                query: trimmedQuery,
                selectedTags: selectedTags,
                fields: fields,
                tags: info.tags
            )
        }
    }

    /// Runs on-device OCR in the background so captures become searchable by their text.
    private func indexOCRText(for screenshot: Screenshot) {
        guard self.info(for: screenshot.id).ocrText.isEmpty else { return }
        let id = screenshot.id
        let image = screenshot.image
        Task.detached(priority: .background) {
            guard let text = try? await OCRService().recognizeFullText(in: image) else { return }
            await MainActor.run {
                guard self.screenshots.contains(where: { $0.id == id }) else { return }
                self.setOCRText(text, for: id)
            }
        }
    }

    /// Backfills OCR text for restored captures that were never indexed.
    func indexMissingOCRText() async {
        await self.historyLoadTask?.value
        let pending = self.screenshots
            .filter { self.info(for: $0.id).ocrText.isEmpty }
            .prefix(Self.maxAutoIndexedCaptures)
        for screenshot in pending {
            if Task.isCancelled { return }
            guard let text = try? await OCRService().recognizeFullText(in: screenshot.image) else { continue }
            guard self.screenshots.contains(where: { $0.id == screenshot.id }) else { continue }
            self.setOCRText(text, for: screenshot.id)
        }
    }

    func handleMemoryWarning() {
        self.currentPreview = nil
        SCLogger.app.warning("Memory warning: cleared preview cache")
    }
}

enum AppDestination: Hashable, Identifiable {
    case capture
    case history
    case settings

    var id: Self {
        self
    }

    var title: LocalizedStringKey {
        switch self {
        case .capture: "nav.capture"
        case .history: "nav.history"
        case .settings: "nav.settings"
        }
    }

    var systemImage: String {
        switch self {
        case .capture: "camera.viewfinder"
        case .history: "clock.arrow.circlepath"
        case .settings: "gear"
        }
    }
}
