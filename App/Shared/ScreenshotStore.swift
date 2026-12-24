import CoreGraphics
import Foundation
import ImageIO
import SharedModels

actor ScreenshotStore {
    private let storageDirectory: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.storageDirectory = appSupport.appendingPathComponent("ScrollCap/Screenshots", isDirectory: true)

        try? FileManager.default.createDirectory(at: self.storageDirectory, withIntermediateDirectories: true)
    }

    struct ScreenshotRecord: Codable, Identifiable {
        let id: UUID
        let filename: String
        let createdAt: Date
        let width: Int
        let height: Int
        let frameCount: Int
        let captureMethod: String
        let durationSeconds: TimeInterval
        var libraryInfo: ScreenshotLibraryInfo

        init(
            id: UUID,
            filename: String,
            createdAt: Date,
            width: Int,
            height: Int,
            frameCount: Int,
            captureMethod: String,
            durationSeconds: TimeInterval,
            libraryInfo: ScreenshotLibraryInfo = .empty
        ) {
            self.id = id
            self.filename = filename
            self.createdAt = createdAt
            self.width = width
            self.height = height
            self.frameCount = frameCount
            self.captureMethod = captureMethod
            self.durationSeconds = durationSeconds
            self.libraryInfo = libraryInfo
        }

        private enum CodingKeys: String, CodingKey {
            case id
            case filename
            case createdAt
            case width
            case height
            case frameCount
            case captureMethod
            case durationSeconds
            case libraryInfo
        }

        /// Backward compatible: manifests written before library info existed decode with empty values.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decode(UUID.self, forKey: .id)
            self.filename = try container.decode(String.self, forKey: .filename)
            self.createdAt = try container.decode(Date.self, forKey: .createdAt)
            self.width = try container.decode(Int.self, forKey: .width)
            self.height = try container.decode(Int.self, forKey: .height)
            self.frameCount = try container.decode(Int.self, forKey: .frameCount)
            self.captureMethod = try container.decode(String.self, forKey: .captureMethod)
            self.durationSeconds = try container.decode(TimeInterval.self, forKey: .durationSeconds)
            self.libraryInfo = try container.decodeIfPresent(ScreenshotLibraryInfo.self, forKey: .libraryInfo) ?? .empty
        }
    }

    private var manifestURL: URL {
        self.storageDirectory.appendingPathComponent("manifest.json")
    }

    func save(screenshot: Screenshot, libraryInfo: ScreenshotLibraryInfo = .empty) throws {
        let filename = "\(screenshot.id.uuidString).png"
        let fileURL = self.storageDirectory.appendingPathComponent(filename)

        guard let destination = CGImageDestinationCreateWithURL(
            fileURL as CFURL, "public.png" as CFString, 1, nil
        ) else { return }

        CGImageDestinationAddImage(destination, screenshot.image, nil)
        CGImageDestinationFinalize(destination)

        let record = ScreenshotRecord(
            id: screenshot.id,
            filename: filename,
            createdAt: screenshot.createdAt,
            width: screenshot.image.width,
            height: screenshot.image.height,
            frameCount: screenshot.metadata.frameCount,
            captureMethod: screenshot.metadata.captureMethod.rawValue,
            durationSeconds: screenshot.metadata.durationSeconds,
            libraryInfo: libraryInfo
        )

        var records = (try? self.loadManifest()) ?? []
        records.removeAll { $0.id == screenshot.id }
        records.insert(record, at: 0)

        try self.writeManifest(records)
    }

    /// Updates title / OCR text / notes / tags for an existing record. No-op if the record is unknown.
    func updateLibraryInfo(_ info: ScreenshotLibraryInfo, for id: UUID) throws {
        var records = (try? self.loadManifest()) ?? []
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        records[index].libraryInfo = info
        try self.writeManifest(records)
    }

    func loadAll() throws -> [(record: ScreenshotRecord, image: CGImage)] {
        let records = try loadManifest()
        var results: [(ScreenshotRecord, CGImage)] = []

        for record in records {
            let fileURL = self.storageDirectory.appendingPathComponent(record.filename)
            guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                continue
            }
            results.append((record, image))
        }

        return results
    }

    func delete(id: UUID) throws {
        var records = (try? self.loadManifest()) ?? []
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }

        let record = records[index]
        let fileURL = self.storageDirectory.appendingPathComponent(record.filename)
        try? FileManager.default.removeItem(at: fileURL)

        records.remove(at: index)

        try self.writeManifest(records)
    }

    func deleteAll() throws {
        let records = (try? self.loadManifest()) ?? []
        for record in records {
            let fileURL = self.storageDirectory.appendingPathComponent(record.filename)
            try? FileManager.default.removeItem(at: fileURL)
        }
        try? FileManager.default.removeItem(at: self.manifestURL)
    }

    private func writeManifest(_ records: [ScreenshotRecord]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(records)
        try data.write(to: self.manifestURL, options: .atomic)
    }

    private func loadManifest() throws -> [ScreenshotRecord] {
        guard FileManager.default.fileExists(atPath: self.manifestURL.path) else {
            return []
        }

        let data = try Data(contentsOf: manifestURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ScreenshotRecord].self, from: data)
    }
}
