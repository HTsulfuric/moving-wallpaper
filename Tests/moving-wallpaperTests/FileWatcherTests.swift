import XCTest
@testable import moving_wallpaper

final class FileWatcherTests: XCTestCase {
    func testInPlaceWriteFiresOnChange() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("target.txt")
        try Data("one".utf8).write(to: file)

        let changed = expectation(description: "file change")
        let watcher = FileWatcher(url: file) { changed.fulfill() }
        watcher.start()
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("-updated".utf8))
        try handle.close()

        wait(for: [changed], timeout: 3)
        watcher.stop()
    }

    func testAtomicReplacementSurvivesInodeReplacement() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("target.txt")
        try Data("one".utf8).write(to: file)

        let firstChange = expectation(description: "first replacement")
        let secondChange = expectation(description: "second replacement")
        var changeCount = 0
        let watcher = FileWatcher(url: file) {
            changeCount += 1
            if changeCount == 1 { firstChange.fulfill() }
            if changeCount == 2 { secondChange.fulfill() }
        }
        watcher.start()

        try replace(file, with: Data("two".utf8), in: directory)
        wait(for: [firstChange], timeout: 3)
        try replace(file, with: Data("three".utf8), in: directory)
        wait(for: [secondChange], timeout: 3)

        watcher.stop()
    }

    func testInPlaceWriteAfterAtomicReplacementFiresOnChange() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("target.txt")
        try Data("one".utf8).write(to: file)

        let replaced = expectation(description: "replacement")
        let appended = expectation(description: "in-place write on new inode")
        var changeCount = 0
        let watcher = FileWatcher(url: file) {
            changeCount += 1
            if changeCount == 1 { replaced.fulfill() }
            if changeCount == 2 { appended.fulfill() }
        }
        watcher.start()

        try replace(file, with: Data("two".utf8), in: directory)
        wait(for: [replaced], timeout: 3)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("-more".utf8))
        try handle.close()
        wait(for: [appended], timeout: 3)

        watcher.stop()
    }

    func testFileCreatedAfterStartFiresOnChange() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("target.txt")

        let created = expectation(description: "file created")
        let watcher = FileWatcher(url: file) { created.fulfill() }
        watcher.start()
        try Data("new".utf8).write(to: file)

        wait(for: [created], timeout: 3)
        watcher.stop()
    }

    func testUnrelatedSiblingDoesNotFireOnChange() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("target.txt")
        try Data("one".utf8).write(to: file)

        let changed = expectation(description: "unrelated file change")
        changed.isInverted = true
        let watcher = FileWatcher(url: file) { changed.fulfill() }
        watcher.start()
        try Data("unrelated".utf8).write(to: directory.appendingPathComponent("other.txt"))

        wait(for: [changed], timeout: 0.5)
        watcher.stop()
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func replace(_ file: URL, with data: Data, in directory: URL) throws {
        let temporary = directory.appendingPathComponent(UUID().uuidString)
        try data.write(to: temporary)
        _ = try FileManager.default.replaceItemAt(file, withItemAt: temporary)
    }
}
