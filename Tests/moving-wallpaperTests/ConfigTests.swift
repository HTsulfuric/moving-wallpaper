import XCTest
@testable import moving_wallpaper

final class ConfigTests: XCTestCase {
    private func decode(_ json: String) throws -> Config {
        try JSONDecoder().decode(Config.self, from: Data(json.utf8))
    }

    func testDisplaysOnly() throws {
        let config = try decode(#"{"displays": [{"path": "/a.mp4", "display": 0}]}"#)
        XCTAssertEqual(config.displays.count, 1)
        XCTAssertTrue(config.notes.isEmpty)
    }

    func testNotesOnly() throws {
        let config = try decode(#"{"notes": [{"file": "~/n.md", "display": 1, "x": 40, "y": 80.5, "width": 360}]}"#)
        XCTAssertTrue(config.displays.isEmpty)
        XCTAssertEqual(config.notes.count, 1)
        XCTAssertEqual(config.notes[0].file, "~/n.md")
        XCTAssertEqual(config.notes[0].display, 1)
        XCTAssertEqual(config.notes[0].y, 80.5)
        XCTAssertEqual(config.notes[0].width, 360)
    }

    func testNoteColorIsOptional() throws {
        let config = try decode(#"{"notes": [{"file": "a", "display": 0, "x": 0, "y": 0, "width": 200}, {"file": "b", "display": 0, "x": 0, "y": 0, "width": 200, "color": "blue"}]}"#)
        XCTAssertNil(config.notes[0].color)
        XCTAssertEqual(config.notes[1].color, .blue)
    }

    func testUnknownNoteColorIsMalformed() {
        XCTAssertThrowsError(try decode(#"{"notes": [{"file": "a", "display": 0, "x": 0, "y": 0, "width": 200, "color": "pink"}]}"#))
    }

    func testNoteMissingFieldIsMalformed() {
        XCTAssertThrowsError(try decode(#"{"notes": [{"file": "~/n.md", "display": 0}]}"#))
    }
}
