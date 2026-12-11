import Foundation

/// 版本號比較：把版本拆成數字逐段比較，缺的段當 0（"1.2" == "1.2.0"）。
/// 例如 "0.9.0.012" < "0.10.0"、"1.0" < "1.0.1"。非數字的字元當作分隔符號。
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let raw: String
    public let parts: [Int]

    public init(_ raw: String) {
        self.raw = raw
        var trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.lowercased().hasPrefix("v") { trimmed.removeFirst() }
        parts = trimmed.split(whereSeparator: { !$0.isNumber }).map { Int($0) ?? 0 }
    }

    public var description: String { raw }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        for i in 0..<n {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// 一個作品在這台 Mac 上的狀態。
public enum AppStatus: Equatable, Sendable {
    /// 還沒發佈，也沒有安裝。
    case comingSoon
    /// 可以安裝。
    case available(version: String)
    /// 已安裝最新版（或清單沒有版本資訊）。
    case installed(version: String)
    /// 有新版。
    case updateAvailable(installed: String, latest: String)
    /// 這台 Mac 的系統太舊，不能安裝。
    case systemTooOld(required: String)

    /// 判斷狀態。installedVersion：已安裝的版本（沒裝是 nil）；systemVersion：目前 macOS 版本。
    public static func evaluate(latest: AppRelease?, installedVersion: String?, systemVersion: String) -> AppStatus {
        if let installed = installedVersion {
            guard let latest, AppVersion(installed) < AppVersion(latest.version) else { return .installed(version: installed) }
            if let min = latest.minimumSystem, AppVersion(systemVersion) < AppVersion(min) { return .installed(version: installed) }
            return .updateAvailable(installed: installed, latest: latest.version)
        }
        guard let latest else { return .comingSoon }
        if let min = latest.minimumSystem, AppVersion(systemVersion) < AppVersion(min) { return .systemTooOld(required: min) }
        return .available(version: latest.version)
    }

    public var isInstalled: Bool {
        switch self {
        case .installed, .updateAvailable: return true
        default: return false
        }
    }

    /// 主要按鈕的文字。
    public var primaryActionTitle: String {
        switch self {
        case .comingSoon: return "即將推出"
        case .available: return "安裝"
        case .installed: return "開啟"
        case .updateAvailable: return "更新"
        case .systemTooOld: return "需要更新 macOS"
        }
    }
}

/// 下載、安裝過程的階段。
public enum InstallPhase: Equatable, Sendable {
    case downloading(received: Int64, total: Int64?)
    case verifying
    case installing
    case failed(String)

    /// 0–1 的進度；不知道總大小時是 nil（顯示轉圈）。
    public var fraction: Double? {
        if case .downloading(let r, let t?) = self, t > 0 { return min(1, max(0, Double(r) / Double(t))) }
        return nil
    }

    public var label: String {
        switch self {
        case .downloading(let r, let t):
            if let t, t > 0 { return "下載中 \(ByteText.format(r)) / \(ByteText.format(t))" }
            return "下載中 \(ByteText.format(r))"
        case .verifying: return "檢查檔案中…"
        case .installing: return "安裝中…"
        case .failed(let why): return why
        }
    }

    public var isBusy: Bool {
        if case .failed = self { return false }
        return true
    }
}

/// 檔案大小文字（1000 進位，和 Finder 相同）。
public enum ByteText {
    public static func format(_ bytes: Int64) -> String {
        let b = Double(bytes)
        if b < 1000 { return "\(bytes) B" }
        if b < 1_000_000 { return String(format: "%.0f KB", b / 1000) }
        if b < 1_000_000_000 { return String(format: "%.1f MB", b / 1_000_000) }
        return String(format: "%.2f GB", b / 1_000_000_000)
    }
}

/// SHA-256 比對（大小寫、空白不影響）。
public enum Checksum {
    public static func matches(expected: String?, actualHex: String) -> Bool {
        guard let expected else { return true }
        let e = expected.lowercased().filter { !$0.isWhitespace }
        if e.isEmpty { return true }
        return e == actualHex.lowercased()
    }

    public static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
