import Foundation

enum Constants {
    static let appPath = URL(fileURLWithPath: "/Applications/Grok Bot.app")
    static let bundleID = "com.anysphere.sand"
    static let teamID = "DCNK4UB866"
    static let feedTemplate =
        "https://api2.cursor.sh/updates/api/update/darwin-arm64/sand/%@/stable"
    static let desktopStatusPath = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Grok Bot/desktop-status.json")
    static let defaultStateDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/grok-bot-keeper")
    static let defaultLogDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/grok-bot-keeper")
    static let userAgent =
        "grok-bot-keeper/1.4 (+https://github.com/BluePandaLi/grok-bot-keeper)"
    static let lockName = "keeper.lock"
    static let pauseName = "paused"
    static let keepalivePauseName = "keepalive-paused"
    static let statusName = "status.json"
    /// How often LaunchAgent runs `--ensure-running`.
    static let keepaliveIntervalSec = 60
    /// Kept so older `--unresponsive-sec` invocations still parse. Not used to relaunch.
    static let defaultUnresponsiveSec: TimeInterval = 600
    /// Minimum gap between automatic relaunches (crash-loop guard).
    static let relaunchCooldownSec: TimeInterval = 90
}

enum UpdaterError: Error, CustomStringConvertible {
    case message(String)

    var description: String {
        switch self {
        case .message(let s): return s
        }
    }
}

func nowISO() -> String {
    let df = DateFormatter()
    df.locale = Locale(identifier: "en_US_POSIX")
    df.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
    df.timeZone = TimeZone.current
    return df.string(from: Date())
}
