# DEV LOG

## 2026-12-11 — Session 01：第 1 階段（作品清單、下載安裝、開啟、更新、移除）

### 改動摘要
建立 LeoHub Studio 啟動器：Swift 原生 Mac App（SwiftUI）＋可在 Linux 測試的 HubCore 套件。
從公開倉庫 leohub-releases 的 `apps.json` 讀作品清單，顯示作品卡片，可下載 .dmg、檢查 SHA-256、自動掛載並安裝到「應用程式」、開啟、更新、移到垃圾桶。
離線時顯示上次保存的清單。配色取自使用者提供的 LeoHub Studio 標誌（奶油、深咖啡、閃電金）。

### 修改檔案
- `Sources/HubCore/Catalog.swift` — 作品清單格式與檢查。
- `Sources/HubCore/AppStatus.swift` — 版本比較、作品狀態、進度文字、檔案大小、雜湊比對。
- `Tests/HubCoreTests/HubCoreTests.swift` — 核心邏輯測試。
- `App/` — 介面（側邊欄、作品卡片、詳細頁）、下載器、安裝器、截圖輔助、圖示。
- `scripts/make_icons.py`、`scripts/build_dmg.sh` — 圖示產生與打包。
- `.github/workflows/build.yml` — Linux 測試＋Mac 編譯、打包、截圖（公開倉庫免費）。
- `docs/demo-apps.json` — 截圖用示範清單。

### 驗證結果
- GitHub Actions run 48784980503：Linux 核心測試 12 項全過；Mac 編譯、打包 .dmg、4 張截圖成功（含從網路讀正式清單與圖示）。
- 截圖發現視窗頂端標題列區域背景沒填滿，v0.1.0.002 修正。

### 尚未完成／未驗證
- 尚未在真實 Mac 上實際下載安裝（目前 leohub-releases 還沒有任何 .dmg）。
- 兩個作品還沒發佈到 leohub-releases，卡片顯示「即將推出」。

### 下一步
- [ ] 發佈 LeDeo、LeSten 的 .dmg 到 leohub-releases（需使用者同意）。
- [ ] 第 2 階段：兌換碼中心。
