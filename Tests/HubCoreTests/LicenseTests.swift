import Foundation
import Testing
@testable import HubCore

@Suite("兌換碼中心")
struct LicenseTests {
    /// 用假簽章（64 個 0x01）做兌換碼，配合可控制結果的 verify 測試。
    func code(product: String, exp: String?, id: String = "0a1b2c3d", tier: String = "max") -> String {
        let json = #"{"v":1,"p":"\#(product)","t":"\#(tier)","exp":\#(exp.map { "\"\($0)\"" } ?? "null"),"id":"\#(id)"}"#
        return LicenseCode.make(payload: Data(json.utf8), signature: Data(repeating: 1, count: 64))
    }
    let tz = TimeZone(identifier: "Asia/Taipei")!
    func date(_ s: String) -> Date {
        let f = ISO8601DateFormatter(); f.timeZone = tz
        return f.date(from: s)!
    }

    @Test func activeAndExpired() {
        let c = code(product: "ledeo", exp: "2026-12-31")
        #expect(c.hasPrefix("LCRAFT-"))
        let ok = LicenseInspector.inspect(c, now: date("2026-12-31T23:59:00+08:00"), timeZone: tz) { _, _ in true }
        #expect(ok.payload?.p == "ledeo")
        if case .active = ok {} else { Issue.record("應該有效") }
        let late = LicenseInspector.inspect(c, now: date("2027-01-01T00:00:00+08:00"), timeZone: tz) { _, _ in true }
        if case .expired = late {} else { Issue.record("應該到期") }
        let forever = LicenseInspector.inspect(code(product: "all", exp: nil), now: date("2099-01-01T00:00:00+08:00"), timeZone: tz) { _, _ in true }
        if case .active = forever {} else { Issue.record("永久碼應該有效") }
    }

    @Test func invalid() {
        let c = code(product: "lesten", exp: nil)
        if case .invalid(let why) = LicenseInspector.inspect(c) { _, _ in false } { #expect(why == "兌換碼無效。") } else { Issue.record("簽章錯應無效") }
        if case .invalid = LicenseInspector.inspect("HELLO-1234") { _, _ in true } {} else { Issue.record("格式錯應無效") }
        // 手打容錯：小寫、空白
        let messy = c.lowercased().replacingOccurrences(of: "-", with: " ")
        #expect(LicenseInspector.inspect(messy) { _, _ in true }.payload?.p == "lesten")
        #expect(LicenseInspector.normalize(messy) == LicenseInspector.normalize(c))
    }

    @Test func tiers() {
        #expect(LicenseInspector.inspect(code(product: "all", exp: nil, tier: "use")) { _, _ in true }.payload?.t == "use")
        if case .invalid = LicenseInspector.inspect(code(product: "all", exp: nil, tier: "pro")) { _, _ in true } {} else { Issue.record("未知等級應無效") }
        #expect(LicenseProducts.tierName("use") == "使用授權")
    }

    @Test func coverage() throws {
        let all = try #require(LicenseInspector.inspect(code(product: "all", exp: nil)) { _, _ in true }.payload)
        let ledeo = try #require(LicenseInspector.inspect(code(product: "ledeo", exp: nil)) { _, _ in true }.payload)
        #expect(LicenseProducts.covers(all, productID: "lesten"))
        #expect(LicenseProducts.covers(ledeo, productID: "ledeo"))
        #expect(!LicenseProducts.covers(ledeo, productID: "lesten"))
        #expect(LicenseProducts.displayName("all") == "所有作品")
    }

    @Test func sharedFile() throws {
        let f = SharedLicenseFile(codes: ["A", "B"], updated: "2026-12-11")
        let back = try JSONDecoder().decode(SharedLicenseFile.self, from: JSONEncoder().encode(f))
        #expect(back == f)
        // 各作品只讀 codes 陣列
        let raw = try JSONSerialization.jsonObject(with: JSONEncoder().encode(f)) as? [String: Any]
        #expect(raw?["codes"] as? [String] == ["A", "B"])
    }

    @Test func base32Vector() {
        #expect(Base32.encode(Data("foobar".utf8)) == "MZXW6YTBOI")
        #expect(Base32.decode("MZXW6YTBOI") == Data("foobar".utf8))
    }
}
