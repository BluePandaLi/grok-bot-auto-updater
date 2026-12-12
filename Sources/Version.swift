import Foundation

func readAppVersion(appPath: URL = Constants.appPath) throws -> String {
    let plist = appPath.appendingPathComponent("Contents/Info.plist")
    guard FileManager.default.fileExists(atPath: plist.path) else {
        throw UpdaterError.message("App not found: \(appPath.path)")
    }
    let out = try runCommand([
        "/usr/libexec/PlistBuddy",
        "-c",
        "Print :CFBundleShortVersionString",
        plist.path,
    ]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !out.isEmpty else {
        throw UpdaterError.message("Could not read CFBundleShortVersionString")
    }
    return out
}

func parseVersion(_ v: String) -> [Int] {
    var parts: [Int] = []
    for p in v.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".") {
        var num = ""
        for ch in p {
            if ch.isNumber { num.append(ch) } else { break }
        }
        parts.append(Int(num) ?? 0)
    }
    return parts.isEmpty ? [0] : parts
}

func versionNewer(_ candidate: String, _ current: String) -> Bool {
    let a = parseVersion(candidate)
    let b = parseVersion(current)
    let n = max(a.count, b.count)
    for i in 0..<n {
        let x = i < a.count ? a[i] : 0
        let y = i < b.count ? b[i] : 0
        if x != y { return x > y }
    }
    return false
}
