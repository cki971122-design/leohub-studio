import Foundation

// 與 LeDeo Studio（Sources/EditorCore/License.swift）相同的 LCRAFT v1 兌換碼格式。
// 規格：專案共用資料夾 shared/兌換碼規格.md。

// MARK: - 兌換碼

/// 兌換碼內容（簽章前的資料）。所有作品共用同一種格式：
/// 兌換碼 = "LCRAFT-" + Base32（payload JSON ‖ Ed25519 簽章 64 bytes），每 5 字一組用 "-" 分開。
public struct LicensePayload: Codable, Equatable, Sendable {
    public var v: Int = 1
    /// 產品：ledeo、lesten 或 all。
    public var p: String
    /// 等級：目前只有 max。
    public var t: String = "max"
    /// 到期日 YYYY-MM-DD（當天結束時到期）；nil 為永久。
    public var exp: String?
    /// 兌換碼編號（8 個 16 進位字元）。
    public var id: String
    /// 備註（例如給誰）。
    public var n: String?

    public init(product: String, expires: String?, id: String, note: String? = nil) {
        self.p = product; self.exp = expires; self.id = id; self.n = note
    }

    /// 到期當天 23:59:59（指定時區）之後的第一秒。
    public func expiryDate(timeZone: TimeZone = .current) -> Date? {
        guard let exp else { return nil }
        let parts = exp.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        guard let day = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return cal.date(byAdding: .day, value: 1, to: day)
    }
}

public enum LicenseError: Error, Equatable, LocalizedError {
    case malformed, badSignature, wrongProduct(String), expired(String), unsupportedVersion

    public var errorDescription: String? {
        switch self {
        case .malformed: return "兌換碼格式不正確，請確認有沒有少打或打錯字。"
        case .badSignature: return "兌換碼無效。"
        case .wrongProduct(let p): return "這組兌換碼是給「\(LicenseProducts.displayName(p))」用的。"
        case .expired(let d): return "這組兌換碼已在 \(d) 到期。"
        case .unsupportedVersion: return "兌換碼版本太新，請更新軟體。"
        }
    }
}

public enum LicenseCode {
    public static let prefix = "LCRAFT-"
    public static let signatureLength = 64

    /// 把兌換碼拆成 payload 與簽章（還沒驗證）。
    public static func split(_ code: String) throws -> (payload: Data, signature: Data) {
        // 規格 LCRAFT v1：去掉空白與 "-"、轉大寫，前綴必須是 LCRAFT
        var s = code.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard s.hasPrefix("LCRAFT") else { throw LicenseError.malformed }
        s.removeFirst(6)
        guard let raw = Base32.decode(s), raw.count > signatureLength else { throw LicenseError.malformed }
        return (raw.prefix(raw.count - signatureLength), raw.suffix(signatureLength))
    }

    /// 組合兌換碼（產生工具用）。
    public static func make(payload: Data, signature: Data) -> String {
        let b = Base32.encode(payload + signature)
        var groups: [String] = []
        var i = b.startIndex
        while i < b.endIndex {
            let j = b.index(i, offsetBy: 5, limitedBy: b.endIndex) ?? b.endIndex
            groups.append(String(b[i..<j])); i = j
        }
        return prefix + groups.joined(separator: "-")
    }

    /// 驗證兌換碼。verify：用內嵌公鑰檢查 Ed25519 簽章（App 端用 CryptoKit 實作）。
    public static func validate(_ code: String, product: String, now: Date = Date(), timeZone: TimeZone = .current,
                                verify: (_ signature: Data, _ message: Data) -> Bool) throws -> LicensePayload {
        let (payload, sig) = try split(code)
        guard verify(sig, payload) else { throw LicenseError.badSignature }
        guard let p = try? JSONDecoder().decode(LicensePayload.self, from: payload) else { throw LicenseError.malformed }
        guard p.v == 1, p.t == "max" || p.t == "use" else { throw LicenseError.unsupportedVersion }
        guard p.p == product || p.p == "all" else { throw LicenseError.wrongProduct(p.p) }
        if let end = p.expiryDate(timeZone: timeZone), now >= end { throw LicenseError.expired(p.exp ?? "") }
        return p
    }
}

/// RFC 4648 Base32（大寫、不補 =）。容易手打：不分大小寫，0／1 會當成 O／I。
public enum Base32 {
    static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    public static func encode(_ data: Data) -> String {
        var out = ""
        var buffer = 0, bits = 0
        for byte in data {
            buffer = (buffer << 8) | Int(byte); bits += 8
            while bits >= 5 { out.append(alphabet[(buffer >> (bits - 5)) & 31]); bits -= 5 }
        }
        if bits > 0 { out.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return out
    }

    public static func decode(_ s: String) -> Data? {
        var out = Data()
        var buffer = 0, bits = 0
        for ch in s.uppercased() {
            let c: Character = ch == "0" ? "O" : (ch == "1" ? "I" : ch)
            guard let v = alphabet.firstIndex(of: c) else { return nil }
            buffer = (buffer << 5) | v; bits += 5
            if bits >= 8 { out.append(UInt8((buffer >> (bits - 8)) & 255)); bits -= 8 }
            buffer &= 0xFFFF
        }
        return out
    }
}

// MARK: - 啟動器的兌換碼中心

/// 產品代號與顯示名稱。
public enum LicenseProducts {
    public static func displayName(_ id: String) -> String {
        switch id {
        case "ledeo": return "LeDeo Studio"
        case "lesten": return "LeSten Studio"
        case "all": return "所有作品"
        default: return id
        }
    }

    /// 等級名稱。
    public static func tierName(_ t: String) -> String { t == "max" ? "Max" : "使用授權" }

    /// 這組兌換碼能不能用在某個作品。
    public static func covers(_ payload: LicensePayload, productID: String) -> Bool {
        payload.p == "all" || payload.p == productID
    }
}

/// 啟動器與各作品共用的兌換碼檔案：~/Library/Application Support/LCRAFT/licenses.json。
/// 各作品只讀取 codes，自己驗證簽章與產品代號。
public struct SharedLicenseFile: Codable, Equatable, Sendable {
    public var codes: [String]
    public var updated: String?

    public init(codes: [String], updated: String? = nil) { self.codes = codes; self.updated = updated }
}

/// 檢查一組兌換碼（不限定產品）。
public enum LicenseInspector {
    public enum State: Equatable, Sendable {
        case active(LicensePayload)
        case expired(LicensePayload)
        case invalid(String)

        public var payload: LicensePayload? {
            switch self {
            case .active(let p), .expired(let p): return p
            case .invalid: return nil
            }
        }
    }

    /// 比對用的格式：大寫、去掉空白與 "-"。
    public static func normalize(_ code: String) -> String {
        code.uppercased().filter { !$0.isWhitespace && $0 != "-" }
    }

    public static func inspect(_ code: String, now: Date = Date(), timeZone: TimeZone = .current,
                               verify: (_ signature: Data, _ message: Data) -> Bool) -> State {
        let payload: LicensePayload
        do {
            let (data, sig) = try LicenseCode.split(code)
            guard verify(sig, data) else { throw LicenseError.badSignature }
            guard let p = try? JSONDecoder().decode(LicensePayload.self, from: data) else { throw LicenseError.malformed }
            guard p.v == 1, p.t == "max" || p.t == "use" else { throw LicenseError.unsupportedVersion }
            payload = p
        } catch {
            return .invalid((error as? LocalizedError)?.errorDescription ?? "兌換碼無效。")
        }
        if let end = payload.expiryDate(timeZone: timeZone), now >= end { return .expired(payload) }
        return .active(payload)
    }
}
