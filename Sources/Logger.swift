import Foundation

enum LogLevel: Int {
    case debug = 0
    case info = 1
    case warning = 2
    case error = 3
}

enum UpdaterLog {
    private static var level: LogLevel = .info
    private static var fileHandle: FileHandle?
    private static let queue = DispatchQueue(label: "grok-bot-auto-updater.log")

    static func setup(logDir: URL, verbose: Bool) throws {
        try FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        level = verbose ? .debug : .info
        let logFile = logDir.appendingPathComponent("updater.log")
        if !FileManager.default.fileExists(atPath: logFile.path) {
            FileManager.default.createFile(atPath: logFile.path, contents: nil)
        }
        fileHandle = try FileHandle(forWritingTo: logFile)
        try fileHandle?.seekToEnd()
    }

    static func debug(_ message: String) { write(.debug, message) }
    static func info(_ message: String) { write(.info, message) }
    static func warning(_ message: String) { write(.warning, message) }
    static func error(_ message: String) { write(.error, message) }

    private static func write(_ lvl: LogLevel, _ message: String) {
        guard lvl.rawValue >= level.rawValue else { return }
        let name: String
        switch lvl {
        case .debug: name = "DEBUG"
        case .info: name = "INFO"
        case .warning: name = "WARNING"
        case .error: name = "ERROR"
        }
        let line = "\(timestamp()) \(name) \(message)\n"
        queue.sync {
            if let data = line.data(using: .utf8) {
                fileHandle?.write(data)
                try? fileHandle?.synchronize()
            }
            fputs(line, stdout)
            fflush(stdout)
        }
    }

    private static func timestamp() -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm:ss,SSS"
        df.timeZone = TimeZone.current
        return df.string(from: Date())
    }
}
