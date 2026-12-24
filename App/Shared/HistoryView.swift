import DesignSystem
import SharedModels
import SwiftUI

struct HistoryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedScreenshotID: UUID?
    @State private var searchText = ""
    @State private var selectedTags: Set<String> = []
    @State private var editingScreenshotID: UUID?

    private let columns = [
        GridItem(.adaptive(minimum: 180, maximum: 280), spacing: SCTheme.Spacing.md),
    ]

    private var filteredScreenshots: [Screenshot] {
        self.appState.filteredScreenshots(query: self.searchText, selectedTags: Array(self.selectedTags))
    }

    private var isFiltering: Bool {
        !self.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !self.selectedTags.isEmpty
    }

    var body: some View {
        ZStack {
            BrandBackground()

            Group {
                if self.appState.screenshots.isEmpty {
                    EmptyStateView(
                        systemImage: "photo.on.rectangle.angled",
                        title: String(localized: "history.empty"),
                        description: String(localized: "history.empty.desc")
                    )
                } else {
                    self.historyContent
                }
            }
        }
        .navigationTitle("nav.history")
        .searchable(text: self.$searchText, prompt: Text("history.search.prompt"))
        .navigationDestination(item: self.$selectedScreenshotID) { id in
            if let screenshot = appState.screenshots.first(where: { $0.id == id }) {
                ScreenshotDetailView(screenshot: screenshot)
            }
        }
        .sheet(isPresented: .init(
            get: { self.editingScreenshotID != nil },
            set: { if !$0 { self.editingScreenshotID = nil } }
        )) {
            if let id = editingScreenshotID {
                CaptureInfoEditorView(screenshotID: id)
            }
        }
        .task {
            self.appState.loadHistoryIfNeeded()
            await self.appState.indexMissingOCRText()
        }
    }

    private var historyContent: some View {
        VStack(spacing: 0) {
            if !self.appState.allTags.isEmpty {
                self.tagFilterBar
            }

            if self.filteredScreenshots.isEmpty {
                EmptyStateView(
                    systemImage: "magnifyingglass",
                    title: String(localized: "history.noResults"),
                    description: String(localized: "history.noResults.desc")
                )
                .frame(maxHeight: .infinity)
            } else {
                self.screenshotGrid
            }
        }
    }

    private var tagFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SCTheme.Spacing.sm) {
                ForEach(self.appState.allTags, id: \.self) { tag in
                    let isSelected = self.selectedTags.contains(tag)
                    Button {
                        withAnimation(SCTheme.Animation.snappy) {
                            if isSelected {
                                self.selectedTags.remove(tag)
                            } else {
                                self.selectedTags.insert(tag)
                            }
                        }
                    } label: {
                        TagChip(title: tag, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                }

                if self.isFiltering {
                    Button("history.filter.clear") {
                        withAnimation(SCTheme.Animation.snappy) {
                            self.selectedTags.removeAll()
                            self.searchText = ""
                        }
                    }
                    .font(SCTheme.Typography.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(SCTheme.Colors.brandBlue)
                }
            }
            .padding(.horizontal, SCTheme.Spacing.md)
            .padding(.vertical, SCTheme.Spacing.sm)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("history.filter.tags"))
    }

    private var screenshotGrid: some View {
        ScrollView {
            if self.isFiltering {
                Text("history.results \(self.filteredScreenshots.count)")
                    .font(SCTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SCTheme.Spacing.md)
                    .padding(.top, SCTheme.Spacing.sm)
            }

            LazyVGrid(columns: self.columns, spacing: SCTheme.Spacing.md) {
                ForEach(self.filteredScreenshots) { screenshot in
                    HistoryScreenshotCard(
                        screenshot: screenshot,
                        info: self.appState.info(for: screenshot.id)
                    ) {
                        self.appState.selectedScreenshot = screenshot
                        self.selectedScreenshotID = screenshot.id
                    }
                    .contextMenu {
                        Button {
                            self.editingScreenshotID = screenshot.id
                        } label: {
                            Label("history.editInfo", systemImage: "tag")
                        }

                        Button("detail.delete", role: .destructive) {
                            withAnimation(SCTheme.Animation.spring) {
                                self.appState.removeScreenshot(screenshot)
                            }
                        }
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(SCTheme.Spacing.md)
        }
    }
}

// MARK: - Tag Chip

struct TagChip: View {
    let title: String
    var isSelected = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "tag.fill")
                .font(.system(size: 9))
                .accessibilityHidden(true)
            Text(self.title)
                .font(SCTheme.Typography.caption)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(self.isSelected ? Color.white : Color.primary)
        .background {
            Capsule()
                .fill(self.isSelected
                    ? AnyShapeStyle(SCTheme.Gradients.brand)
                    : AnyShapeStyle(self.colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
        }
    }
}

// MARK: - History Screenshot Card

struct HistoryScreenshotCard: View {
    let screenshot: Screenshot
    var info: ScreenshotLibraryInfo = .empty
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.userMode) private var userMode

    private var shouldReduceMotion: Bool {
        self.reduceMotion || self.userMode == .elder
    }

    var body: some View {
        Button(action: self.action) {
            VStack(alignment: .leading, spacing: SCTheme.Spacing.sm) {
                Image(decorative: self.screenshot.thumbnail, scale: 1.0)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 160)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: SCTheme.CornerRadius.md))

                VStack(alignment: .leading, spacing: 2) {
                    if self.info.title.isEmpty {
                        Text(self.screenshot.createdAt, style: .date)
                            .font(SCTheme.Typography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    } else {
                        Text(self.info.title)
                            .font(SCTheme.Typography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }

                    HStack(spacing: SCTheme.Spacing.sm) {
                        Text("\(self.screenshot.image.width)×\(self.screenshot.image.height)")
                            .font(SCTheme.Typography.monoCaption)
                        Text("·")
                        Text("capture.frames \(self.screenshot.metadata.frameCount)")
                            .font(SCTheme.Typography.monoCaption)
                    }
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                    if !self.info.tags.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(self.info.tags.prefix(3), id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(SCTheme.Colors.brandBlue.opacity(0.12), in: Capsule())
                            }
                            if self.info.tags.count > 3 {
                                Text("+\(self.info.tags.count - 3)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(SCTheme.Spacing.sm)
            .background {
                RoundedRectangle(cornerRadius: SCTheme.CornerRadius.lg)
                    .fill(self.colorScheme == .dark ? Color.white.opacity(0.05) : Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: SCTheme.CornerRadius.lg)
                            .stroke(Color.white.opacity(self.colorScheme == .dark ? 0.08 : 0.3), lineWidth: 0.5)
                    )
                    .shadow(
                        color: self.colorScheme == .dark ? .black.opacity(0.3) : .black.opacity(0.06),
                        radius: self.isHovered ? 16 : 8,
                        y: self.isHovered ? 8 : 4
                    )
            }
            .scaleEffect(self.shouldReduceMotion ? 1.0 : (self.isHovered ? 1.03 : 1.0))
            .animation(self.shouldReduceMotion ? nil : SCTheme.Animation.gentle, value: self.isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            self.isHovered = hovering
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            Text("a11y.screenshot.label \(self.screenshot.createdAt.formatted(date: .abbreviated, time: .shortened))")
        )
        .accessibilityHint(
            Text(
                "a11y.screenshot.hint \(self.screenshot.metadata.frameCount) \(self.screenshot.image.width) \(self.screenshot.image.height)"
            )
        )
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Capture Info Editor (title / notes / tags)

struct CaptureInfoEditorView: View {
    let screenshotID: UUID
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var notes = ""
    @State private var tags: [String] = []
    @State private var newTag = ""
    @State private var didLoad = false

    private var suggestedTags: [String] {
        self.appState.allTags.filter { candidate in
            !self.tags.contains { ScreenshotLibraryInfo.tagKey($0) == ScreenshotLibraryInfo.tagKey(candidate) }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("history.info.title") {
                    TextField("history.info.title.placeholder", text: self.$title)
                }

                Section("history.info.notes") {
                    TextField("history.info.notes.placeholder", text: self.$notes, axis: .vertical)
                        .lineLimit(3 ... 8)
                }

                Section("history.info.tags") {
                    if !self.tags.isEmpty {
                        self.tagFlow(self.tags, removable: true)
                    }

                    HStack {
                        TextField("history.info.tags.placeholder", text: self.$newTag)
                            .onSubmit { self.commitNewTag() }
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                        Button("history.info.tags.add") { self.commitNewTag() }
                            .disabled(ScreenshotLibraryInfo.parseTags(self.newTag).isEmpty)
                    }

                    if !self.suggestedTags.isEmpty {
                        Text("history.info.tags.existing")
                            .font(SCTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                        self.tagFlow(self.suggestedTags, removable: false)
                    }
                }

                let ocrText = self.appState.info(for: self.screenshotID).ocrText
                if !ocrText.isEmpty {
                    Section("history.info.ocr") {
                        Text(ocrText)
                            .font(SCTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(6)
                            .textSelection(.enabled)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("history.editInfo")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("history.info.cancel") { self.dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("history.info.save") {
                            self.commitNewTag()
                            self.appState.updateLibraryInfo(
                                for: self.screenshotID,
                                title: self.title,
                                notes: self.notes,
                                tags: self.tags
                            )
                            self.dismiss()
                        }
                    }
                }
        }
        .onAppear {
            guard !self.didLoad else { return }
            self.didLoad = true
            let info = self.appState.info(for: self.screenshotID)
            self.title = info.title
            self.notes = info.notes
            self.tags = info.tags
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 460)
        #endif
    }

    private func tagFlow(_ items: [String], removable: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SCTheme.Spacing.sm) {
                ForEach(items, id: \.self) { tag in
                    if removable {
                        Button {
                            self.tags.removeAll { $0 == tag }
                        } label: {
                            HStack(spacing: 4) {
                                TagChip(title: tag, isSelected: true)
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("history.info.tags.remove \(tag)"))
                    } else {
                        Button {
                            self.tags = ScreenshotLibraryInfo.normalizedTags(self.tags + [tag])
                        } label: {
                            TagChip(title: tag)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func commitNewTag() {
        let parsed = ScreenshotLibraryInfo.parseTags(self.newTag)
        guard !parsed.isEmpty else { return }
        self.tags = ScreenshotLibraryInfo.normalizedTags(self.tags + parsed)
        self.newTag = ""
    }
}
