import Foundation

enum StatusStore {
    static func pausePath(_ stateDir: URL) -> URL {
        stateDir.appendingPathComponent(Constants.pauseName)
    }

    static func keepalivePausePath(_ stateDir: URL) -> URL {
        stateDir.appendingPathComponent(Constants.keepalivePauseName)
    }

    static func statusPath(_ stateDir: URL) -> URL {
        stateDir.appendingPathComponent(Constants.statusName)
    }

    static func isPaused(_ stateDir: URL) -> Bool {
        FileManager.default.fileExists(atPath: pausePath(stateDir).path)
    }

    static func isKeepalivePaused(_ stateDir: URL) -> Bool {
        FileManager.default.fileExists(atPath: keepalivePausePath(stateDir).path)
    }

    static func setPaused(_ stateDir: URL, paused: Bool) throws {
        try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let p = pausePath(stateDir)
        if paused {
            try (nowISO() + "\n").write(to: p, atomically: true, encoding: .utf8)
        } else if FileManager.default.fileExists(atPath: p.path) {
            try FileManager.default.removeItem(at: p)
        }
        _ = try writeStatus(stateDir, patch: [
            "paused": paused,
            "lastMessage": paused ? "自动更新已暂停" : "自动更新已恢复",
        ])
    }

    static func setKeepalivePaused(_ stateDir: URL, paused: Bool) throws {
        try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let p = keepalivePausePath(stateDir)
        if paused {
            try (nowISO() + "\n").write(to: p, atomically: true, encoding: .utf8)
        } else if FileManager.default.fileExists(atPath: p.path) {
            try FileManager.default.removeItem(at: p)
        }
        _ = try writeStatus(stateDir, patch: [
            "keepalivePaused": paused,
            "lastMessage": paused ? "保活已暂停" : "保活已恢复",
        ])
    }

    static func loadStatus(_ stateDir: URL) -> [String: Any] {
        let path = statusPath(stateDir)
        var data: [String: Any] = [:]
        if let raw = try? Data(contentsOf: path),
           let obj = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] {
            data = obj
        }
        data["paused"] = isPaused(stateDir)
        data["keepalivePaused"] = isKeepalivePaused(stateDir)
        return data
    }

    @discardableResult
    static func writeStatus(_ stateDir: URL, patch: [String: Any]) throws -> [String: Any] {
        try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        var data = loadStatus(stateDir)
        for (k, v) in patch {
            data[k] = v
        }
        data["paused"] = isPaused(stateDir)
        data["keepalivePaused"] = isKeepalivePaused(stateDir)
        data["updatedAt"] = nowISO()
        if FileManager.default.fileExists(atPath: Constants.appPath.path),
           data["installedVersion"] == nil {
            if let ver = try? readAppVersion() {
                data["installedVersion"] = ver
            }
        }
        let json = try JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys])
        var text = String(data: json, encoding: .utf8) ?? "{}"
        if !text.hasSuffix("\n") { text += "\n" }
        let dest = statusPath(stateDir)
        // Unique tmp name avoids races between updater / keepalive / tray.
        let tmp = stateDir.appendingPathComponent("status.\(UUID().uuidString).tmp")
        try text.write(to: tmp, atomically: true, encoding: .utf8)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        do {
            try FileManager.default.moveItem(at: tmp, to: dest)
        } catch {
            // Last-writer-wins if another process replaced dest mid-move.
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tmp, to: dest)
        }
        return data
    }

    static func printJSON(_ obj: Any) {
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let s = String(data: data, encoding: .utf8) else {
            print("{}")
            return
        }
        print(s)
    }

    static func printJSONLine(_ obj: Any) {
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj, options: []),
              let s = String(data: data, encoding: .utf8) else {
            print("{}")
            return
        }
        print(s)
    }
}
