import CoreGraphics
import Foundation
import ImageIO

public struct Screenshot: Identifiable, Sendable {
    public let id: UUID
    public let image: CGImage
    public let createdAt: Date
    public let sourceRegion: CaptureRegion?
    public let metadata: ScreenshotMetadata

    private let _thumbnail: CGImage

    public var thumbnail: CGImage {
        self._thumbnail
    }

    public init(
        id: UUID = UUID(),
        image: CGImage,
        createdAt: Date = Date(),
        sourceRegion: CaptureRegion? = nil,
        metadata: ScreenshotMetadata = ScreenshotMetadata()
    ) {
        self.id = id
        self.image = image
        self.createdAt = createdAt
        self.sourceRegion = sourceRegion
        self.metadata = metadata
        self._thumbnail = Screenshot.generateThumbnail(from: image, maxDimension: 400)
    }

    private static func generateThumbnail(from image: CGImage, maxDimension: CGFloat) -> CGImage {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let scale = min(maxDimension / width, maxDimension / height, 1.0)

        guard scale < 1.0 else { return image }

        let newWidth = Int(width * scale)
        let newHeight = Int(height * scale)

        guard let context = CGContext(
            data: nil,
            width: newWidth,
            height: newHeight,
            bitsPerComponent: image.bitsPerComponent,
            bytesPerRow: 0,
            space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: image.bitmapInfo.rawValue
        ) else { return image }

        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        return context.makeImage() ?? image
    }

    public var pngData: Data? {
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData as CFMutableData, "public.png" as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(dest, self.image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }
}

public struct ScreenshotMetadata: Sendable {
    public let frameCount: Int
    public let totalHeight: CGFloat
    public let captureMethod: CaptureMethod
    public let durationSeconds: TimeInterval

    public init(
        frameCount: Int = 0,
        totalHeight: CGFloat = 0,
        captureMethod: CaptureMethod = .unknown,
        durationSeconds: TimeInterval = 0
    ) {
        self.frameCount = frameCount
        self.totalHeight = totalHeight
        self.captureMethod = captureMethod
        self.durationSeconds = durationSeconds
    }
}

public enum CaptureMethod: String, Sendable, Codable {
    case screenCaptureKit
    case replayKit
    case unknown

    public var localizedName: String {
        switch self {
        case .screenCaptureKit: String(localized: "method.screenCaptureKit")
        case .replayKit: String(localized: "method.replayKit")
        case .unknown: String(localized: "method.unknown")
        }
    }
}

// MARK: - Library Info (title / OCR text / notes / tags)

/// User- and system-provided metadata used by history search and tag filtering.
///
/// Persisted alongside each capture record. Decoding is backward compatible:
/// records written by older app versions (without these keys) decode with
/// empty values instead of failing.
public struct ScreenshotLibraryInfo: Codable, Hashable, Sendable {
    public var title: String
    public var ocrText: String
    public var notes: String
    public var tags: [String]

    public static let empty = ScreenshotLibraryInfo()

    public init(
        title: String = "",
        ocrText: String = "",
        notes: String = "",
        tags: [String] = []
    ) {
        self.title = title
        self.ocrText = ocrText
        self.notes = notes
        self.tags = ScreenshotLibraryInfo.normalizedTags(tags)
    }

    private enum CodingKeys: String, CodingKey {
        case title
        case ocrText
        case notes
        case tags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.ocrText = try container.decodeIfPresent(String.self, forKey: .ocrText) ?? ""
        self.notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        let decodedTags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.tags = ScreenshotLibraryInfo.normalizedTags(decodedTags)
    }

    public var isEmpty: Bool {
        self.title.isEmpty && self.ocrText.isEmpty && self.notes.isEmpty && self.tags.isEmpty
    }

    /// Trims whitespace, drops empty entries and removes duplicates case-insensitively,
    /// preserving the original order.
    public static func normalizedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in tags {
            let tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty else { continue }
            let key = tag.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            if seen.insert(key).inserted {
                result.append(tag)
            }
        }
        return result
    }

    /// Parses a comma / Chinese comma / newline separated tag list.
    public static func parseTags(_ text: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",，、\n")
        return self.normalizedTags(text.components(separatedBy: separators))
    }

    /// Case- and diacritic-insensitive comparison key for a tag.
    public static func tagKey(_ tag: String) -> String {
        tag.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}

/// Pure, testable matching logic for the capture history search & tag filter.
public enum HistorySearch {
    /// Splits a query into whitespace-separated terms (all terms must match).
    public static func terms(from query: String) -> [String] {
        query.split(whereSeparator: { $0.isWhitespace }).map { self.normalize(String($0)) }.filter { !$0.isEmpty }
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Returns `true` when every query term appears in at least one searchable field
    /// and the item carries every selected tag. An empty query / empty tag selection matches everything.
    public static func matches(
        query: String,
        selectedTags: [String],
        fields: [String],
        tags: [String]
    ) -> Bool {
        let itemTagKeys = Set(tags.map { ScreenshotLibraryInfo.tagKey($0) })
        for tag in selectedTags where !itemTagKeys.contains(ScreenshotLibraryInfo.tagKey(tag)) {
            return false
        }

        let terms = self.terms(from: query)
        guard !terms.isEmpty else { return true }

        let haystack = (fields + tags).map { self.normalize($0) }
        return terms.allSatisfy { term in
            haystack.contains { $0.contains(term) }
        }
    }
}
