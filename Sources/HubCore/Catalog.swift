import Foundation

/// 作品清單（apps.json）。放在公開倉庫 leohub-releases 的 main 分支，啟動器開啟時下載。
public struct Catalog: Codable, Equatable, Sendable {
    /// 格式版本。啟動器只認得 supportedSchema 以下的版本。
    public var schema: Int
    /// 清單更新日期（YYYY-MM-DD），只用來顯示。
    public var updated: String?
    public var apps: [CatalogApp]

    public static let supportedSchema = 1

    public init(schema: Int = Catalog.supportedSchema, updated: String? = nil, apps: [CatalogApp]) {
        self.schema = schema; self.updated = updated; self.apps = apps
    }

    public enum LoadError: Error, Equatable, LocalizedError {
        case unreadable(String)
        case tooNew(Int)
        case duplicateID(String)

        public var errorDescription: String? {
            switch self {
            case .unreadable(let why): return "作品清單讀取失敗：\(why)"
            case .tooNew: return "作品清單的格式比這版啟動器新，請更新 LeoHub Studio。"
            case .duplicateID(let id): return "作品清單有重複的作品代號「\(id)」。"
            }
        }
    }

    /// 解析並檢查作品清單。
    public static func decode(_ data: Data) throws -> Catalog {
        let catalog: Catalog
        do { catalog = try JSONDecoder().decode(Catalog.self, from: data) }
        catch let e as DecodingError { throw LoadError.unreadable(Self.describe(e)) }
        guard catalog.schema <= supportedSchema else { throw LoadError.tooNew(catalog.schema) }
        var seen = Set<String>()
        for app in catalog.apps {
            guard seen.insert(app.id).inserted else { throw LoadError.duplicateID(app.id) }
        }
        return catalog
    }

    private static func describe(_ e: DecodingError) -> String {
        switch e {
        case .keyNotFound(let key, let ctx): return "缺少欄位 \(path(ctx.codingPath + [key]))"
        case .typeMismatch(_, let ctx), .valueNotFound(_, let ctx): return "欄位 \(path(ctx.codingPath)) 格式不對"
        case .dataCorrupted(let ctx): return ctx.codingPath.isEmpty ? "不是正確的 JSON" : "欄位 \(path(ctx.codingPath)) 內容不對"
        @unknown default: return "格式不對"
        }
    }

    private static func path(_ keys: [CodingKey]) -> String {
        keys.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
    }
}

/// 清單裡的一個作品。
public struct CatalogApp: Codable, Equatable, Identifiable, Sendable {
    /// 作品代號（和兌換碼的產品代號相同，例如 ledeo、lesten）。
    public var id: String
    public var name: String
    /// 一句話介紹。
    public var tagline: String
    /// 詳細介紹（可以有多段，用 \n 分段）。
    public var description: String
    /// 分類，例如「影片」「音訊」。
    public var category: String
    /// macOS 的 Bundle ID，用來找已安裝的版本。
    public var bundleID: String
    /// 安裝後的 .app 檔名，例如 "LeDeoStudio.app"。
    public var appFileName: String
    /// 圖示網址；相對路徑會接在作品清單所在的資料夾後面。
    public var icon: String?
    /// 卡片的強調色（#RRGGBB）。
    public var accent: String?
    /// 功能重點（卡片與詳細頁顯示）。
    public var highlights: [String]?
    /// 最新版本；nil 代表還沒發佈（顯示「即將推出」）。
    public var latest: AppRelease?

    public init(id: String, name: String, tagline: String, description: String, category: String,
                bundleID: String, appFileName: String, icon: String? = nil, accent: String? = nil,
                highlights: [String]? = nil, latest: AppRelease? = nil) {
        self.id = id; self.name = name; self.tagline = tagline; self.description = description
        self.category = category; self.bundleID = bundleID; self.appFileName = appFileName
        self.icon = icon; self.accent = accent; self.highlights = highlights; self.latest = latest
    }

    /// 圖示的完整網址。
    public func iconURL(relativeTo catalogURL: URL) -> URL? {
        guard let icon, !icon.isEmpty else { return nil }
        if let abs = URL(string: icon), abs.scheme != nil { return abs }
        return URL(string: icon, relativeTo: catalogURL.deletingLastPathComponent())?.absoluteURL
    }
}

/// 一個可下載的版本（GitHub Releases 上的 .dmg）。
public struct AppRelease: Codable, Equatable, Sendable {
    /// 顯示版本，必須等於 App 的 CFBundleShortVersionString，啟動器才能判斷是否需要更新。
    public var version: String
    /// 發佈日期 YYYY-MM-DD。
    public var date: String?
    /// .dmg 下載網址。檔案太大時可以改用 parts（依序下載後接起來）。
    public var url: String
    /// 分割檔的下載網址（依順序）。有填時會忽略 url，下載全部再合併成一個 .dmg。
    public var parts: [String]?
    /// 檔案大小（bytes）。
    public var size: Int64?
    /// SHA-256（小寫 16 進位）；有填就會在安裝前檢查，避免下載不完整或被竄改。
    public var sha256: String?
    /// 最低 macOS 版本，例如 "26.0"。
    public var minimumSystem: String?
    /// 這一版的更新重點。
    public var notes: [String]?

    public init(version: String, date: String? = nil, url: String, parts: [String]? = nil, size: Int64? = nil, sha256: String? = nil,
                minimumSystem: String? = nil, notes: [String]? = nil) {
        self.version = version; self.date = date; self.url = url; self.parts = parts; self.size = size
        self.sha256 = sha256; self.minimumSystem = minimumSystem; self.notes = notes
    }

    public var downloadURL: URL? { downloadURLs?.first }

    /// 要依序下載的網址（只接受 https）；任何一個不合格就回傳 nil。
    public var downloadURLs: [URL]? {
        let list = (parts?.isEmpty == false) ? parts! : [url]
        var out: [URL] = []
        for s in list {
            guard let u = URL(string: s), u.scheme == "https" else { return nil }
            out.append(u)
        }
        return out
    }
}

public extension CatalogApp {
    /// 從 #RRGGBB 取出 0–1 的 RGB；格式不對時回傳 nil。
    var accentRGB: (r: Double, g: Double, b: Double)? {
        guard var hex = accent?.trimmingCharacters(in: .whitespaces) else { return nil }
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }
}
