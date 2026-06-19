import XCTest
@testable import moving_wallpaper

final class MediaTypeTests: XCTestCase {
    func testVideoExtensions() {
        XCTAssertEqual(MediaType(path: "/a/b.mp4"), .video)
        XCTAssertEqual(MediaType(path: "/a/b.mov"), .video)
        XCTAssertEqual(MediaType(path: "/a/b.m4v"), .video)
        XCTAssertEqual(MediaType(path: "/a/b.MP4"), .video) // case-insensitive
    }

    func testImageExtensions() {
        XCTAssertEqual(MediaType(path: "/a/b.jpg"), .image)
        XCTAssertEqual(MediaType(path: "/a/b.jpeg"), .image)
        XCTAssertEqual(MediaType(path: "/a/b.png"), .image)
        XCTAssertEqual(MediaType(path: "/a/b.PNG"), .image) // case-insensitive
    }

    func testUnrecognizedExtensionReturnsNil() {
        XCTAssertNil(MediaType(path: "/a/b.gif"))
        XCTAssertNil(MediaType(path: "/a/b.txt"))
        XCTAssertNil(MediaType(path: "/a/b"))
    }
}
