import Foundation
import CryptoKit
import Observation
import HubCore

/// 兌換碼中心：在啟動器輸入一次，所有適用的作品都會解鎖 Max。
/// 兌換碼存在 ~/Library/Application Support/LCRAFT/licenses.json，各作品開啟時自己讀取並驗證。
@Observable
@MainActor
final class LicenseCenter {
    /// 所有作品共用的 Ed25519 公鑰（SPKI DER base64）。私鑰只在發碼者手上，絕不放進程式。
    static let publicKeyBase64 = "MCowBQYDK2VwAyEAh/Qk3DEy6DfsqXjPbUYeV25xOdEV1OFGXoopoHBSpdA="

    struct Entry: Identifiable {
        let code: String
        let state: LicenseInspector.State
        var id: String { LicenseInspector.normalize(code) }
    }

    private(set) var codes: [String] = []
    var message: String?
    var messageIsError = false

    static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LCRAFT", isDirectory: true)
            .appendingPathComponent("licenses.json")
    }

    private static let publicKey: Curve25519.Signing.PublicKey? = {
        guard let der = Data(base64Encoded: publicKeyBase64), der.count >= 32 else { return nil }
        return try? Curve25519.Signing.PublicKey(rawRepresentation: der.suffix(32))
    }()

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: Self.file),
              let f = try? JSONDecoder().decode(SharedLicenseFile.self, from: data) else { codes = []; return }
        codes = f.codes
    }

    private func save() throws {
        let dir = Self.file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = SharedLicenseFile(codes: codes, updated: ISO8601DateFormatter().string(from: Date()))
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(f).write(to: Self.file, options: .atomic)
    }

    static func inspect(_ code: String) -> LicenseInspector.State {
        guard let key = publicKey else { return .invalid("這一版沒有驗證用的公鑰。") }
        return LicenseInspector.inspect(code) { sig, msg in key.isValidSignature(sig, for: msg) }
    }

    var entries: [Entry] { codes.map { Entry(code: $0, state: Self.inspect($0)) } }

    var activeCount: Int { entries.filter { if case .active = $0.state { return true }; return false }.count }

    /// 適用於某個作品、目前有效的授權（Max 優先，其次普通版使用授權）。
    func activePayload(for productID: String) -> LicensePayload? {
        var use: LicensePayload?
        for e in entries {
            guard case .active(let p) = e.state, LicenseProducts.covers(p, productID: productID) else { continue }
            if p.t == "max" { return p }
            if use == nil { use = p }
        }
        return use
    }

    /// 適用於某個作品的 Max（沒有就是 nil）。
    func maxPayload(for productID: String) -> LicensePayload? {
        activePayload(for: productID).flatMap { $0.t == "max" ? $0 : nil }
    }

    /// 有任何一組有效的授權碼才能使用 LeoHub Studio。
    var isAuthorized: Bool { activeCount > 0 }
    /// 是否要求授權碼。截圖模式（會自動結束）不要求，除非指定 --show-auth。
    static let authRequired = LaunchArgs.value("--snapshot") == nil || CommandLine.arguments.contains("--show-auth")

    @discardableResult
    func redeem(_ input: String) -> Bool {
        let code = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return false }
        let key = LicenseInspector.normalize(code)
        if codes.contains(where: { LicenseInspector.normalize($0) == key }) {
            return fail("這組兌換碼已經加入了。")
        }
        switch Self.inspect(code) {
        case .invalid(let why):
            return fail(why)
        case .expired(let p):
            return fail("這組兌換碼已在 \(p.exp ?? "") 到期。")
        case .active(let p):
            codes.append(code)
            do { try save() } catch {
                codes.removeLast()
                return fail("無法儲存兌換碼：\(error.localizedDescription)")
            }
            let until = p.exp.map { "，有效到 \($0)" } ?? "（永久）"
            let what = p.t == "max" ? "已解鎖「\(LicenseProducts.displayName(p.p))」的 Max" : "已取得「\(LicenseProducts.displayName(p.p))」的使用授權"
            message = "\(what)\(until)。已經開著的作品，請關掉再重新開啟。"
            messageIsError = false
            return true
        }
    }

    func remove(_ entry: Entry) {
        let before = codes
        codes.removeAll { LicenseInspector.normalize($0) == entry.id }
        do { try save(); message = "已移除兌換碼。"; messageIsError = false }
        catch { codes = before; _ = fail("無法移除：\(error.localizedDescription)") }
    }

    private func fail(_ text: String) -> Bool {
        message = text
        messageIsError = true
        return false
    }
}
