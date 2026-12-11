import AppKit
import SwiftUI
import Observation
import HubCore

enum SidebarItem: String, CaseIterable, Identifiable {
    case library, installed, updates, licenses
    var id: String { rawValue }
    var title: String {
        switch self {
        case .library: return "探索作品"
        case .installed: return "已安裝"
        case .updates: return "可更新"
        case .licenses: return "兌換碼"
        }
    }
    var symbol: String {
        switch self {
        case .library: return "square.grid.2x2"
        case .installed: return "checkmark.seal"
        case .updates: return "arrow.down.circle"
        case .licenses: return "key"
        }
    }
}

struct HubAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    var confirmTitle: String? = nil
    var destructive = false
    var onConfirm: (() -> Void)? = nil
}

@Observable
@MainActor
final class HubModel {
    /// 正式的作品清單位置（公開倉庫 leohub-releases 的 main 分支）。
    static let defaultCatalogURL = URL(string: "https://raw.githubusercontent.com/cki971122-design/leohub-releases/main/apps.json")!

    let catalogURL: URL
    var catalog: Catalog?
    var isLoading = false
    var loadError: String?
    /// 目前顯示的是離線時保存的清單。
    var usingCachedCatalog = false
    var lastChecked: Date?

    var installed: [String: InstalledApp] = [:]
    var phases: [String: InstallPhase] = [:]
    var selection: SidebarItem = .library
    var category: String? = nil
    var searchText = ""
    var detailAppID: String?
    var alert: HubAlert?
    let licenses = LicenseCenter()
    /// 是否需要先同意使用條款（截圖模式略過，除非指定 --show-terms）。
    var needsTermsAcceptance: Bool

    func acceptTerms() {
        UserDefaults.standard.set(LegalDoc.termsVersion, forKey: "acceptedTermsVersion")
        needsTermsAcceptance = false
    }

    private var tasks: [String: Task<Void, Never>] = [:]
    private let systemVersion: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }()

    init() {
        if let path = LaunchArgs.value("--catalog") {
            catalogURL = path.hasPrefix("https://") ? URL(string: path)! : URL(fileURLWithPath: path)
        } else {
            catalogURL = Self.defaultCatalogURL
        }
        if let tab = LaunchArgs.value("--tab"), let item = SidebarItem(rawValue: tab) { selection = item }
        detailAppID = LaunchArgs.value("--detail")
        let accepted = UserDefaults.standard.string(forKey: "acceptedTermsVersion") == LegalDoc.termsVersion
        let snapshot = LaunchArgs.value("--snapshot") != nil
        needsTermsAcceptance = CommandLine.arguments.contains("--show-terms") || (!accepted && !snapshot)
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rescanInstalled(); self?.licenses.load() }
        }
    }

    // MARK: - 清單

    var apps: [CatalogApp] { catalog?.apps ?? [] }
    var categories: [String] {
        var seen: [String] = []
        for a in apps where !seen.contains(a.category) { seen.append(a.category) }
        return seen
    }

    var visibleApps: [CatalogApp] {
        apps.filter { app in
            switch selection {
            case .library, .licenses: break
            case .installed: if !status(for: app).isInstalled { return false }
            case .updates: if case .updateAvailable = status(for: app) {} else { return false }
            }
            if let category, app.category != category { return false }
            let q = searchText.trimmingCharacters(in: .whitespaces)
            if !q.isEmpty {
                let hay = [app.name, app.tagline, app.category, app.description].joined(separator: " ")
                if !hay.localizedCaseInsensitiveContains(q) { return false }
            }
            return true
        }
    }

    var updateCount: Int {
        apps.filter { if case .updateAvailable = status(for: $0) { return true }; return false }.count
    }

    func count(for item: SidebarItem) -> Int {
        switch item {
        case .library: return apps.count
        case .installed: return apps.filter { status(for: $0).isInstalled }.count
        case .updates: return updateCount
        case .licenses: return licenses.activeCount
        }
    }

    private var cacheFile: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LeoHub Studio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("apps.json")
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let data: Data
            if catalogURL.isFileURL {
                data = try Data(contentsOf: catalogURL)
            } else {
                var req = URLRequest(url: catalogURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                req.setValue("LeoHub-Studio", forHTTPHeaderField: "User-Agent")
                let (d, resp) = try await URLSession.shared.data(for: req)
                if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                    throw HubError.message("伺服器回應 \(http.statusCode)")
                }
                data = d
            }
            catalog = try Catalog.decode(data)
            if !catalogURL.isFileURL { try? data.write(to: cacheFile, options: .atomic) }
            usingCachedCatalog = false
            loadError = nil
            lastChecked = Date()
        } catch {
            if catalog == nil, let cached = try? Data(contentsOf: cacheFile), let c = try? Catalog.decode(cached) {
                catalog = c
                usingCachedCatalog = true
            }
            loadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        rescanInstalled()
    }

    func rescanInstalled() {
        var found: [String: InstalledApp] = [:]
        for app in apps { if let i = AppLocator.find(app) { found[app.id] = i } }
        if found != installed { installed = found }
    }

    func status(for app: CatalogApp) -> AppStatus {
        AppStatus.evaluate(latest: app.latest, installedVersion: installed[app.id]?.version, systemVersion: systemVersion)
    }

    func iconURL(for app: CatalogApp) -> URL? { app.iconURL(relativeTo: catalogURL) }

    func app(id: String?) -> CatalogApp? { apps.first { $0.id == id } }

    // MARK: - 動作

    func primaryAction(_ app: CatalogApp) {
        switch status(for: app) {
        case .available, .updateAvailable: install(app)
        case .installed: open(app)
        case .comingSoon, .systemTooOld: detailAppID = app.id
        }
    }

    func open(_ app: CatalogApp) {
        guard let url = installed[app.id]?.url else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            guard let error else { return }
            Task { @MainActor in
                self.alert = HubAlert(title: "無法開啟 \(app.name)",
                                      message: "\(error.localizedDescription)\n\n如果是第一次開啟，請到「系統設定 → 隱私權與安全性」按「強制打開」。")
            }
        }
    }

    func reveal(_ app: CatalogApp) {
        guard let url = installed[app.id]?.url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func confirmUninstall(_ app: CatalogApp) {
        alert = HubAlert(title: "要移除 \(app.name) 嗎？",
                         message: "App 會被移到垃圾桶，你的作品檔案和設定不會被刪除。",
                         confirmTitle: "移到垃圾桶", destructive: true) { [weak self] in self?.uninstall(app) }
    }

    private func uninstall(_ app: CatalogApp) {
        guard let url = installed[app.id]?.url else { return }
        if isRunning(app) {
            alert = HubAlert(title: "\(app.name) 正在執行", message: "請先關閉 \(app.name) 再移除。")
            return
        }
        NSWorkspace.shared.recycle([url]) { _, error in
            Task { @MainActor in
                if let error { self.alert = HubAlert(title: "移除失敗", message: error.localizedDescription) }
                self.rescanInstalled()
            }
        }
    }

    private func isRunning(_ app: CatalogApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
    }

    func install(_ app: CatalogApp) {
        guard tasks[app.id] == nil else { return }
        guard let release = app.latest, let urls = release.downloadURLs else {
            alert = HubAlert(title: "\(app.name) 還不能下載", message: "作品清單沒有正確的下載網址。")
            return
        }
        if isRunning(app) {
            alert = HubAlert(title: "要先關閉 \(app.name) 嗎？",
                             message: "更新需要先關閉 \(app.name)。請先在 \(app.name) 裡存檔。",
                             confirmTitle: "關閉並更新") { [weak self] in
                NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
                Task { @MainActor in
                    for _ in 0..<20 where self?.isRunning(app) == true { try? await Task.sleep(for: .milliseconds(500)) }
                    if self?.isRunning(app) == true {
                        self?.alert = HubAlert(title: "\(app.name) 還沒關閉", message: "請手動關閉 \(app.name) 後再按一次更新。")
                    } else {
                        self?.install(app)
                    }
                }
            }
            return
        }

        let existing = installed[app.id]?.url
        phases[app.id] = .downloading(received: 0, total: release.size)
        tasks[app.id] = Task { [weak self] in
            let throttle = ProgressThrottle()
            var dmg: URL?
            do {
                // 依序下載（分割檔會接成一個 .dmg）
                var done: Int64 = 0
                var file: URL?
                for (i, url) in urls.enumerated() {
                    let base = done
                    let downloader = Downloader { received, total in
                        // 每 0.1 秒更新一次畫面就好
                        guard throttle.shouldFire(final: received == total) else { return }
                        Task { @MainActor in
                            if case .downloading = self?.phases[app.id] {
                                self?.phases[app.id] = .downloading(received: base + received, total: urls.count > 1 ? release.size : (total ?? release.size))
                            }
                        }
                    }
                    let part = try await downloader.download(url)
                    done += (try? FileManager.default.attributesOfItem(atPath: part.path)[.size] as? Int64) ?? 0
                    if i == 0 { file = part; dmg = part }
                    else if let file {
                        try await Task.detached { try Installer.append(part, to: file) }.value
                        try? FileManager.default.removeItem(at: part)
                    }
                    try Task.checkCancellation()
                }
                guard let file else { throw HubError.message("下載失敗：沒有收到檔案。") }
                try Task.checkCancellation()
                self?.phases[app.id] = .verifying
                let expected = release.sha256
                let actual = try await Task.detached { try Installer.sha256(of: file) }.value
                guard Checksum.matches(expected: expected, actualHex: actual) else {
                    throw HubError.message("下載的檔案不完整或被修改過，已停止安裝。請再試一次。")
                }
                try Task.checkCancellation()
                self?.phases[app.id] = .installing
                _ = try await Task.detached { try Installer.install(dmg: file, app: app, replacing: existing) }.value
                self?.phases[app.id] = nil
                self?.rescanInstalled()
            } catch is CancellationError {
                self?.phases[app.id] = nil
            } catch {
                self?.phases[app.id] = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
            if let dmg { try? FileManager.default.removeItem(at: dmg) }
            self?.tasks[app.id] = nil
        }
    }

    func cancel(_ app: CatalogApp) {
        tasks[app.id]?.cancel()
    }

    func dismissFailure(_ app: CatalogApp) {
        if case .failed = phases[app.id] { phases[app.id] = nil }
    }
}

/// 進度回報節流（下載回呼在背景執行緒）。
final class ProgressThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private var last = Date.distantPast
    func shouldFire(final: Bool) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let now = Date()
        guard final || now.timeIntervalSince(last) > 0.1 else { return false }
        last = now
        return true
    }
}

/// 讀取啟動參數。一律用「--名稱=值」的寫法：值單獨成為一個參數時，macOS 會把它當成要開啟的檔案。
enum LaunchArgs {
    static func value(_ name: String) -> String? {
        let prefix = name + "="
        return CommandLine.arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }
}
