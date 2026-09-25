import Foundation
import Darwin

// @unchecked Sendable: all mutable state is only touched on `queue`.
final class FileWatcher: @unchecked Sendable {
    private struct FileSignature: Equatable {
        let inode: UInt64
        let size: UInt64
        let modificationSeconds: Int64
        let modificationNanoseconds: Int64
        let changeSeconds: Int64
        let changeNanoseconds: Int64

        static let missing = FileSignature(inode: 0, size: 0, modificationSeconds: 0,
                                           modificationNanoseconds: 0, changeSeconds: 0,
                                           changeNanoseconds: 0)
    }

    private let url: URL
    private let onChange: () -> Void
    private let queue = DispatchQueue(label: "moving-wallpaper.file-watcher")
    // Two sources: editors that save atomically rename a new file over the old one,
    // which only the directory sees; in-place writes only touch the file itself.
    private var directorySource: DispatchSourceFileSystemObject?
    private var fileSource: DispatchSourceFileSystemObject?
    private var watchedInode: UInt64?
    private var debounceWork: DispatchWorkItem?
    private var lastSignature: FileSignature?

    /// onChange is always invoked on the main queue, debounced (~150 ms) so one save fires once.
    init(url: URL, onChange: @escaping () -> Void) {
        self.url = url
        self.onChange = onChange
    }

    func start() {
        queue.sync { [weak self] in
            self?.startOnQueue()
        }
    }

    func stop() {
        queue.sync { [weak self] in
            self?.stopOnQueue()
        }
    }

    deinit {
        debounceWork?.cancel()
        directorySource?.cancel()
        fileSource?.cancel()
    }

    private func startOnQueue() {
        guard directorySource == nil else { return }

        let directoryURL = url.deletingLastPathComponent()
        guard let source = makeSource(path: directoryURL.path, events: .write) else {
            fputs("moving-wallpaper: could not watch directory \(directoryURL.path): \(String(cString: strerror(errno)))\n", stderr)
            return
        }
        directorySource = source

        lastSignature = signature()
        rearmFileSource(for: lastSignature!)
    }

    private func stopOnQueue() {
        debounceWork?.cancel()
        debounceWork = nil
        directorySource?.cancel()
        directorySource = nil
        fileSource?.cancel()
        fileSource = nil
        watchedInode = nil
        lastSignature = nil
    }

    private func makeSource(path: String, events: DispatchSource.FileSystemEvent) -> DispatchSourceFileSystemObject? {
        let descriptor = open(path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: events,
            queue: queue
        )
        source.setEventHandler { [weak self] in
            self?.scheduleCheck()
        }
        source.setCancelHandler {
            close(descriptor)
        }
        source.resume()
        return source
    }

    // The file descriptor follows the old inode after an atomic save, so re-open
    // it whenever the path points at a different file (or at nothing).
    private func rearmFileSource(for current: FileSignature) {
        let inode: UInt64? = current == .missing ? nil : current.inode
        guard inode != watchedInode || (inode != nil && fileSource == nil) else { return }

        fileSource?.cancel()
        fileSource = nil
        watchedInode = inode
        guard inode != nil else { return }
        fileSource = makeSource(path: url.path, events: [.write, .extend, .delete, .rename, .attrib])
    }

    private func scheduleCheck() {
        guard debounceWork == nil else { return }
        var work: DispatchWorkItem!
        work = DispatchWorkItem { [weak self] in
            guard let self, !work.isCancelled else { return }
            self.debounceWork = nil
            let currentSignature = self.signature()
            self.rearmFileSource(for: currentSignature)
            guard currentSignature != self.lastSignature else { return }
            self.lastSignature = currentSignature
            DispatchQueue.main.async(execute: self.onChange)
        }
        debounceWork = work
        queue.asyncAfter(deadline: .now() + .milliseconds(150), execute: work)
    }

    // Follows symlinks (unlike lstat): a note that is a symlink, e.g. into a
    // notes vault, should track the file it points to.
    private func signature() -> FileSignature {
        var information = Darwin.stat()
        guard url.path.withCString({ fstatat(AT_FDCWD, $0, &information, 0) }) == 0 else {
            return .missing
        }
        return FileSignature(
            inode: information.st_ino,
            size: UInt64(information.st_size),
            modificationSeconds: Int64(information.st_mtimespec.tv_sec),
            modificationNanoseconds: Int64(information.st_mtimespec.tv_nsec),
            changeSeconds: Int64(information.st_ctimespec.tv_sec),
            changeNanoseconds: Int64(information.st_ctimespec.tv_nsec)
        )
    }
}
