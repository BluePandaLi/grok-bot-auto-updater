import Foundation

/// Short status / error phrases for menu bar and status.json.
enum Messages {
    static func friendlyError(_ error: Error) -> String {
        if let ue = error as? UpdaterError {
            return shortPhrase(ue.description)
        }
        let ns = error as NSError
        let combined = "\(ns.localizedDescription) \(ns.userInfo)"
        if combined.localizedCaseInsensitiveContains("File exists")
            || ns.code == 17
            || (ns.domain == NSPOSIXErrorDomain && ns.code == EEXIST)
            || (ns.domain == NSCocoaErrorDomain && ns.code == 516) {
            return "写入冲突，稍后再试"
        }
        if combined.localizedCaseInsensitiveContains("unzip")
            || (ns.domain == NSCocoaErrorDomain && ns.code == 4 && combined.contains("unzip")) {
            return "缺少 unzip"
        }
        if ns.domain == NSURLErrorDomain {
            return "网络异常"
        }
        return "失败"
    }

    /// Map stored lastMessage / dumps into a short phrase (no "失败:" prefix).
    static func shortPhrase(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "—" }

        if s.contains("Error Domain=") || s.contains("NSCocoaErrorDomain") || s.contains("NSPOSIXErrorDomain") {
            if s.localizedCaseInsensitiveContains("File exists") || s.contains("Code=516") {
                return "写入冲突，稍后再试"
            }
            if s.localizedCaseInsensitiveContains("unzip") {
                return "缺少 unzip"
            }
            return "失败"
        }

        var t = s
        for prefix in ["失败: ", "失败：", "失败:", "检查结果：", "检查结果:", "结果：", "结果:"] {
            if t.hasPrefix(prefix) {
                t = String(t.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        }

        if t.contains("写入冲突") || t.contains("状态写入") { return "写入冲突，稍后再试" }
        if t.contains("已是最新") { return "已是最新" }
        if t.hasPrefix("发现新版本") {
            let ver = t.replacingOccurrences(of: "发现新版本 ", with: "")
            return ver.isEmpty ? "有更新" : "有更新 \(ver)"
        }
        if t.hasPrefix("已更新到 ") { return t }
        if t.hasPrefix("正在") { return truncate(t, maxLen: 16) }
        if t == "自动更新已暂停" || t == "已暂停" { return "已暂停" }
        if t.contains("网络") { return "网络异常" }
        if t.contains("unzip") { return "缺少 unzip" }

        return truncate(t, maxLen: 18)
    }

    static func checkResultLabel(result: String, message: String) -> String {
        let phrase: String
        switch result {
        case "up_to_date": phrase = "已是最新"
        case "update_available":
            let p = shortPhrase(message)
            phrase = p.hasPrefix("有更新") ? p : "有更新"
        case "updated":
            let p = shortPhrase(message)
            phrase = p.hasPrefix("已更新") ? p : "已更新"
        case "error": phrase = shortPhrase(message)
        case "paused": phrase = "已暂停"
        case "busy": phrase = "忙碌中"
        case "checking": phrase = "检查中"
        case "installing": phrase = "安装中"
        default:
            phrase = message.isEmpty ? (result.isEmpty ? "—" : result) : shortPhrase(message)
        }
        return "检查结果：\(phrase)"
    }

    static func truncate(_ s: String, maxLen: Int) -> String {
        guard s.count > maxLen else { return s }
        let idx = s.index(s.startIndex, offsetBy: max(0, maxLen - 1))
        return String(s[..<idx]) + "…"
    }
}
