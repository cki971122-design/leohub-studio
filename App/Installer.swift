import AppKit
import CryptoKit
import HubCore

/// 這台 Mac 上已安裝的作品。
struct InstalledApp: Equatable {
    let url: URL
    let version: String
}

enum HubError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}

/// 尋找已安裝的作品。
enum AppLocator {
    static func find(_ app: CatalogApp) -> InstalledApp? {
        let fm = FileManager.default
        var candidates = [
            URL(fileURLWithPath: "/Applications").appendingPathComponent(app.appFileName),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").appendingPathComponent(app.appFileName),
        ]
        if let ls = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
            candidates.append(ls)
        }
        for url in candidates {
            let path = url.path
            // 不算 .dmg 掛載中的、垃圾桶裡的
            if path.hasPrefix("/Volumes/") || path.contains("/.Trash/") || path.contains("/LeoHub-掛載-") { continue }
            guard fm.fileExists(atPath: path), let bundle = Bundle(url: url),
                  bundle.bundleIdentifier == app.bundleID else { continue }
            let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            return InstalledApp(url: url, version: version)
        }
        return nil
    }

    /// 新安裝的位置：可以寫入「應用程式」就放那裡，否則放在使用者自己的「應用程式」資料夾。
    static func defaultInstallFolder() -> URL {
        let system = URL(fileURLWithPath: "/Applications")
        if FileManager.default.isWritableFile(atPath: system.path) { return system }
        let user = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        try? FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        return user
    }
}

/// 下載 .dmg（URLSession 下載工作，回報進度，可取消）。
final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64, Int64?) -> Void
    private var session: URLSession!
    private var task: URLSessionDownloadTask?
    private var continuation: CheckedContinuation<URL, Error>?
    private var savedFile: URL?
    private var failure: Error?
    private let lock = NSLock()

    init(onProgress: @escaping @Sendable (Int64, Int64?) -> Void) {
        self.onProgress = onProgress
        super.init()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    func download(_ url: URL) async throws -> URL {
        defer { session.finishTasksAndInvalidate() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                lock.lock()
                continuation = c
                let t = session.downloadTask(with: url)
                task = t
                lock.unlock()
                t.resume()
            }
        } onCancel: {
            lock.lock(); let t = task; lock.unlock()
            t?.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // 暫存檔在這個函式結束後就會被刪掉，必須馬上搬走
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            failure = HubError.message(http.statusCode == 404 ? "找不到下載檔（404），作品清單可能還沒更新。" : "下載失敗（伺服器回應 \(http.statusCode)）。")
            return
        }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("LeoHub-\(UUID().uuidString).dmg")
        do { try FileManager.default.moveItem(at: location, to: dest); savedFile = dest }
        catch { failure = error }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let c = continuation; continuation = nil; lock.unlock()
        if let error {
            if (error as? URLError)?.code == .cancelled { c?.resume(throwing: CancellationError()) }
            else { c?.resume(throwing: HubError.message("下載失敗：\(error.localizedDescription)")) }
        } else if let failure {
            c?.resume(throwing: failure)
        } else if let savedFile {
            c?.resume(returning: savedFile)
        } else {
            c?.resume(throwing: HubError.message("下載失敗：沒有收到檔案。"))
        }
    }
}

/// 把 .dmg 裡的 App 安裝到指定位置。
enum Installer {
    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return Checksum.hex(hasher.finalize())
    }

    /// 把分割檔接到主檔案後面。
    static func append(_ part: URL, to file: URL) throws {
        let out = try FileHandle(forWritingTo: file)
        defer { try? out.close() }
        try out.seekToEnd()
        let input = try FileHandle(forReadingFrom: part)
        defer { try? input.close() }
        while true {
            let chunk = try input.read(upToCount: 8 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            try out.write(contentsOf: chunk)
        }
    }

    @discardableResult
    static func run(_ tool: String, _ args: [String]) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        guard p.terminationStatus == 0 else {
            throw HubError.message("\((tool as NSString).lastPathComponent) 執行失敗：\(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        return text
    }

    /// 掛載 .dmg → 複製 App（取代舊版）→ 移除隔離標記 → 卸載。回傳安裝後的位置。
    static func install(dmg: URL, app: CatalogApp, replacing existing: URL?) throws -> URL {
        let fm = FileManager.default
        let mount = fm.temporaryDirectory.appendingPathComponent("LeoHub-掛載-\(UUID().uuidString)")
        try fm.createDirectory(at: mount, withIntermediateDirectories: true)
        try run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, "-quiet"])
        defer {
            _ = try? run("/usr/bin/hdiutil", ["detach", mount.path, "-force", "-quiet"])
            try? fm.removeItem(at: mount)
        }

        // 找到 .dmg 裡的 App：優先檔名相同，其次 Bundle ID 相同
        let items = (try? fm.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)) ?? []
        let apps = items.filter { $0.pathExtension == "app" }
        guard let source = apps.first(where: { $0.lastPathComponent == app.appFileName })
                ?? apps.first(where: { Bundle(url: $0)?.bundleIdentifier == app.bundleID }) else {
            throw HubError.message("下載的檔案裡找不到 \(app.name)。")
        }
        guard Bundle(url: source)?.bundleIdentifier == app.bundleID else {
            throw HubError.message("下載的 App 和作品清單不符，為了安全已停止安裝。")
        }

        let folder = existing?.deletingLastPathComponent() ?? AppLocator.defaultInstallFolder()
        let dest = existing ?? folder.appendingPathComponent(app.appFileName)
        let staging = folder.appendingPathComponent(".LeoHub-安裝中-\(UUID().uuidString).app")
        do {
            try run("/usr/bin/ditto", [source.path, staging.path])
        } catch {
            throw HubError.message("沒有權限寫入「\(folder.path)」。")
        }
        _ = try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", staging.path])
        if fm.fileExists(atPath: dest.path) {
            _ = try fm.replaceItemAt(dest, withItemAt: staging)
        } else {
            try fm.moveItem(at: staging, to: dest)
        }
        // 讓 Launch Services 立刻認得新版本
        _ = try? run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", ["-f", dest.path])
        return dest
    }
}
