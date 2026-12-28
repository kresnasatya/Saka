import Foundation

// MARK: - FolderLock

final class FolderLock: Sendable {
    private let descriptor: Int32

    init?(at file: URL) {
        let descriptor: Int32 = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return nil }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }
}
