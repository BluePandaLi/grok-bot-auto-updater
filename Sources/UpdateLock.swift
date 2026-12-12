import Darwin
import Foundation

/// Exclusive lock so LaunchAgent and the tray never install at once.
final class UpdateLock {
    private let path: URL
    private var fd: Int32 = -1

    init(stateDir: URL) {
        path = stateDir.appendingPathComponent(Constants.lockName)
    }

    func acquire(blocking: Bool = false) throws -> Bool {
        try FileManager.default.createDirectory(
            at: path.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        fd = open(path.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else {
            throw UpdaterError.message("Could not open lock file: \(path.path)")
        }
        var lockInfo = Darwin.flock()
        lockInfo.l_type = Int16(F_WRLCK)
        lockInfo.l_whence = Int16(SEEK_SET)
        lockInfo.l_start = 0
        lockInfo.l_len = 0
        let cmd = blocking ? F_SETLKW : F_SETLK
        if fcntl(fd, cmd, &lockInfo) == -1 {
            let err = errno
            close(fd)
            fd = -1
            if !blocking && (err == EAGAIN || err == EACCES) {
                return false
            }
            throw UpdaterError.message("fcntl lock failed: \(String(cString: strerror(err)))")
        }
        ftruncate(fd, 0)
        let payload = "\(getpid()) \(nowISO())\n"
        _ = payload.withCString { ptr in
            write(fd, ptr, strlen(ptr))
        }
        return true
    }

    func release() {
        guard fd >= 0 else { return }
        var lockInfo = Darwin.flock()
        lockInfo.l_type = Int16(F_UNLCK)
        lockInfo.l_whence = Int16(SEEK_SET)
        lockInfo.l_start = 0
        lockInfo.l_len = 0
        _ = fcntl(fd, F_SETLK, &lockInfo)
        close(fd)
        fd = -1
    }

    deinit {
        release()
    }
}
