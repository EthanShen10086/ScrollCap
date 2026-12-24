import CoreGraphics
import XCTest
@testable import SharedModels

final class SharedModelsTests: XCTestCase {
    func testCaptureRegionPixelDimensions() {
        let region = CaptureRegion(origin: .zero, size: CGSize(width: 100, height: 200), scale: 2.0)
        XCTAssertEqual(region.pixelWidth, 200)
        XCTAssertEqual(region.pixelHeight, 400)
    }

    func testCaptureStateIsActive() {
        XCTAssertFalse(CaptureState.idle.isActive)
        XCTAssertTrue(CaptureState.capturing(progress: CaptureProgress()).isActive)
        XCTAssertTrue(CaptureState.stitching.isActive)
        XCTAssertFalse(CaptureState.completed(frameCount: 10).isActive)
    }

    func testExportFormatProperties() {
        XCTAssertEqual(ExportFormat.png.fileExtension, "png")
        XCTAssertTrue(ExportFormat.jpeg.supportedCompressionQuality)
        XCTAssertFalse(ExportFormat.png.supportedCompressionQuality)
    }
}

// MARK: - Library Info & History Search

extension SharedModelsTests {
    func testLibraryInfoDecodesLegacyRecordWithEmptyDefaults() throws {
        let legacy = Data(#"{"id":"x"}"#.utf8)
        let info = try JSONDecoder().decode(ScreenshotLibraryInfo.self, from: legacy)
        XCTAssertEqual(info, .empty)
        XCTAssertTrue(info.tags.isEmpty)
    }

    func testLibraryInfoRoundTrip() throws {
        let info = ScreenshotLibraryInfo(title: "Invoice", ocrText: "Total 42", notes: "paid", tags: ["Work", "work", " ", "旅行"])
        let data = try JSONEncoder().encode(info)
        let decoded = try JSONDecoder().decode(ScreenshotLibraryInfo.self, from: data)
        XCTAssertEqual(decoded.tags, ["Work", "旅行"])
        XCTAssertEqual(decoded.title, "Invoice")
    }

    func testParseTagsSupportsMultipleSeparators() {
        XCTAssertEqual(ScreenshotLibraryInfo.parseTags("a, b，c、d\n e"), ["a", "b", "c", "d", "e"])
    }

    func testHistorySearchMatchesAllTermsAcrossFields() {
        XCTAssertTrue(HistorySearch.matches(
            query: "TOTAL work", selectedTags: [], fields: ["", "Total: 42", ""], tags: ["Work"]
        ))
        XCTAssertFalse(HistorySearch.matches(
            query: "total missing", selectedTags: [], fields: ["", "Total: 42", ""], tags: ["Work"]
        ))
    }

    func testHistorySearchTagFilterRequiresEverySelectedTag() {
        XCTAssertTrue(HistorySearch.matches(query: "", selectedTags: ["work"], fields: [], tags: ["Work", "A"]))
        XCTAssertFalse(HistorySearch.matches(query: "", selectedTags: ["Work", "B"], fields: [], tags: ["Work"]))
        XCTAssertTrue(HistorySearch.matches(query: "  ", selectedTags: [], fields: [], tags: []))
    }
}
