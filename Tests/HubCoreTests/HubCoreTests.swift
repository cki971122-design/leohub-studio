import Foundation
import Testing
@testable import HubCore

@Suite("版本比較")
struct VersionTests {
    @Test func basicOrder() {
        #expect(AppVersion("1.0") < AppVersion("1.0.1"))
        #expect(AppVersion("0.9.0.012") < AppVersion("0.10.0"))
        #expect(AppVersion("1.2") == AppVersion("1.2.0"))
        #expect(AppVersion("v2.0") == AppVersion("2.0"))
        #expect(!(AppVersion("2.0") < AppVersion("1.9.9")))
        #expect(AppVersion("1.0.9") < AppVersion("1.0.10"))
    }
}

@Suite("作品狀態")
struct StatusTests {
    let release = AppRelease(version: "1.2.0", url: "https://example.com/a.dmg", minimumSystem: "26.0")

    @Test func notReleased() {
        #expect(AppStatus.evaluate(latest: nil, installedVersion: nil, systemVersion: "26.1") == .comingSoon)
        #expect(AppStatus.evaluate(latest: nil, installedVersion: "0.1", systemVersion: "26.1") == .installed(version: "0.1"))
    }

    @Test func installAndUpdate() {
        #expect(AppStatus.evaluate(latest: release, installedVersion: nil, systemVersion: "26.1") == .available(version: "1.2.0"))
        #expect(AppStatus.evaluate(latest: release, installedVersion: "1.1.9", systemVersion: "26.1") == .updateAvailable(installed: "1.1.9", latest: "1.2.0"))
        #expect(AppStatus.evaluate(latest: release, installedVersion: "1.2", systemVersion: "26.1") == .installed(version: "1.2"))
        // 自己裝了比清單更新的版本（例如測試版）：視為已是最新
        #expect(AppStatus.evaluate(latest: release, installedVersion: "1.3", systemVersion: "26.1") == .installed(version: "1.3"))
    }

    @Test func systemTooOld() {
        #expect(AppStatus.evaluate(latest: release, installedVersion: nil, systemVersion: "15.6") == .systemTooOld(required: "26.0"))
        // 已安裝但系統太舊：不提示更新，只顯示開啟
        #expect(AppStatus.evaluate(latest: release, installedVersion: "1.0", systemVersion: "15.6") == .installed(version: "1.0"))
    }

    @Test func buttonTitles() {
        #expect(AppStatus.comingSoon.primaryActionTitle == "即將推出")
        #expect(AppStatus.available(version: "1").primaryActionTitle == "安裝")
        #expect(AppStatus.updateAvailable(installed: "1", latest: "2").primaryActionTitle == "更新")
        #expect(AppStatus.updateAvailable(installed: "1", latest: "2").isInstalled)
        #expect(!AppStatus.available(version: "1").isInstalled)
    }
}

@Suite("作品清單")
struct CatalogTests {
    let sample = """
    {"schema":1,"updated":"2026-12-11","apps":[
      {"id":"ledeo","name":"LeDeo Studio","tagline":"影片剪輯","description":"說明","category":"影片",
       "bundleID":"local.ledeostudio.app","appFileName":"LeDeoStudio.app","icon":"icons/ledeo.png","accent":"#C9A25A",
       "latest":{"version":"0.9.0","url":"https://github.com/o/r/releases/download/v1/a.dmg","size":123456789,"sha256":"AB cd"}},
      {"id":"lesten","name":"LeSten Studio","tagline":"錄音後製","description":"說明","category":"音訊",
       "bundleID":"app.lesten.studio","appFileName":"LeSten Studio.app","icon":"https://cdn.example.com/x.png","latest":null}
    ]}
    """

    @Test func decodes() throws {
        let c = try Catalog.decode(Data(sample.utf8))
        #expect(c.apps.count == 2)
        #expect(c.apps[0].latest?.size == 123456789)
        #expect(c.apps[1].latest == nil)
        let base = URL(string: "https://raw.githubusercontent.com/o/leohub-releases/main/apps.json")!
        #expect(c.apps[0].iconURL(relativeTo: base)?.absoluteString == "https://raw.githubusercontent.com/o/leohub-releases/main/icons/ledeo.png")
        #expect(c.apps[1].iconURL(relativeTo: base)?.absoluteString == "https://cdn.example.com/x.png")
        let rgb = try #require(c.apps[0].accentRGB)
        #expect(abs(rgb.r - 201.0 / 255) < 0.0001)
        #expect(c.apps[1].accentRGB == nil)
    }

    @Test func rejectsBadInput() {
        #expect(throws: Catalog.LoadError.tooNew(2)) { try Catalog.decode(Data(#"{"schema":2,"apps":[]}"#.utf8)) }
        #expect(throws: Catalog.LoadError.self) { try Catalog.decode(Data("not json".utf8)) }
        let dup = sample.replacingOccurrences(of: "\"id\":\"lesten\"", with: "\"id\":\"ledeo\"")
        #expect(throws: Catalog.LoadError.duplicateID("ledeo")) { try Catalog.decode(Data(dup.utf8)) }
        do {
            _ = try Catalog.decode(Data(#"{"schema":1,"apps":[{"id":"x"}]}"#.utf8))
            Issue.record("應該失敗")
        } catch {
            #expect(error.localizedDescription.contains("缺少欄位"))
        }
    }

    @Test func onlyHTTPSDownloads() {
        #expect(AppRelease(version: "1", url: "https://a.com/x.dmg").downloadURL != nil)
        #expect(AppRelease(version: "1", url: "http://a.com/x.dmg").downloadURL == nil)
        #expect(AppRelease(version: "1", url: "file:///tmp/x.dmg").downloadURL == nil)
        let split = AppRelease(version: "1", url: "https://a.com/x.dmg", parts: ["https://a.com/x.dmg.part00", "https://a.com/x.dmg.part01"])
        #expect(split.downloadURLs?.map(\.lastPathComponent) == ["x.dmg.part00", "x.dmg.part01"])
        #expect(AppRelease(version: "1", url: "https://a.com/x.dmg", parts: ["https://a.com/1", "http://a.com/2"]).downloadURLs == nil)
        #expect(AppRelease(version: "1", url: "https://a.com/x.dmg", parts: []).downloadURLs?.count == 1)
    }

    @Test func roundTrip() throws {
        let c = try Catalog.decode(Data(sample.utf8))
        let again = try Catalog.decode(JSONEncoder().encode(c))
        #expect(again == c)
    }
}

@Suite("檔案與進度")
struct MiscTests {
    @Test func checksum() {
        #expect(Checksum.matches(expected: "AB cd", actualHex: "abcd"))
        #expect(!Checksum.matches(expected: "abce", actualHex: "abcd"))
        #expect(Checksum.matches(expected: nil, actualHex: "abcd"))
        #expect(Checksum.matches(expected: "  ", actualHex: "abcd"))
        #expect(Checksum.hex([0x00, 0xff, 0x10]) == "00ff10")
    }

    @Test func bytes() {
        #expect(ByteText.format(999) == "999 B")
        #expect(ByteText.format(1500) == "2 KB")
        #expect(ByteText.format(123_456_789) == "123.5 MB")
        #expect(ByteText.format(2_500_000_000) == "2.50 GB")
    }

    @Test func progress() {
        #expect(InstallPhase.downloading(received: 50, total: 200).fraction == 0.25)
        #expect(InstallPhase.downloading(received: 50, total: nil).fraction == nil)
        #expect(InstallPhase.downloading(received: 1_500_000, total: 3_000_000).label == "下載中 1.5 MB / 3.0 MB")
        #expect(InstallPhase.installing.isBusy)
        #expect(!InstallPhase.failed("x").isBusy)
    }
}
