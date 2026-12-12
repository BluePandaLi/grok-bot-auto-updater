import Foundation

struct UpdateInfo {
    let name: String
    let url: String

    var asDictionary: [String: String] {
        ["name": name, "url": url]
    }
}

enum FeedClient {
    static func feedURL(for currentVersion: String) -> URL? {
        URL(string: String(format: Constants.feedTemplate, currentVersion))
    }

    static func parseFeedPayload(_ data: Data, httpStatus: Int) throws -> UpdateInfo? {
        if httpStatus == 204 || data.isEmpty {
            return nil
        }
        if httpStatus == 404 {
            return nil
        }
        guard (200..<300).contains(httpStatus) else {
            throw UpdaterError.message("Feed HTTP \(httpStatus)")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UpdaterError.message("Feed response was not a JSON object")
        }
        guard let name = obj["name"] as? String,
              let downloadURL = obj["url"] as? String,
              !name.isEmpty,
              !downloadURL.isEmpty else {
            return nil
        }
        return UpdateInfo(name: name, url: downloadURL)
    }

    static func fetchUpdateInfo(currentVersion: String) throws -> UpdateInfo? {
        guard let url = feedURL(for: currentVersion) else {
            throw UpdaterError.message("Invalid feed URL")
        }
        UpdaterLog.info("Checking update feed for \(currentVersion)")

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(Constants.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try syncData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        let info = try parseFeedPayload(data, httpStatus: status)
        if let info {
            UpdaterLog.info("Feed offers \(info.name)")
        } else if status == 204 || status == 404 || data.isEmpty {
            UpdaterLog.info("No update available (empty feed)")
        } else {
            UpdaterLog.warning("Unexpected feed payload")
        }
        return info
    }

    static func downloadFile(urlString: String, dest: URL) throws {
        UpdaterLog.info("Downloading update zip")
        try FileManager.default.createDirectory(
            at: dest.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let url = URL(string: urlString) else {
            throw UpdaterError.message("Invalid download URL")
        }
        var request = URLRequest(url: url, timeoutInterval: 600)
        request.setValue(Constants.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try syncData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else {
            throw UpdaterError.message("Download HTTP \(status)")
        }
        try data.write(to: dest, options: .atomic)
        UpdaterLog.info("Downloaded \(data.count) bytes to \(dest.path)")
    }

    private static func syncData(for request: URLRequest) throws -> (Data, URLResponse) {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<(Data, URLResponse), Error>!
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                result = .failure(error)
            } else if let data, let response {
                result = .success((data, response))
            } else {
                result = .failure(UpdaterError.message("Empty network response"))
            }
            semaphore.signal()
        }
        task.resume()
        semaphore.wait()
        return try result.get()
    }
}
