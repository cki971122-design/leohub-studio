# DEV LOG

## 2026-12-11 — Session 03：沒有授權碼不能使用（0.3.0）

### 改動摘要
使用者要求先禁止未授權的人使用（並已把 leohub-releases 改成私人）。LCRAFT 新增 `t: "use"`（普通版使用授權）。
LeoHub：同意條款後，如果沒有任何有效的授權碼（use 或 max），整個視窗被 AuthGate 擋住，只能輸入或結束。卡片的 Max 標籤只在 Max 碼時出現；兌換碼頁顯示「Max／普通版／尚未授權」。截圖模式不擋（除非 --show-auth）。
LeDeo 0.9.1、LeSten 0.1.1 也改成沒有授權碼就擋住（各自的 claude/project-thread-k72kmw 分支）。產生器新增「種類」。

### 修改檔案
- `Sources/HubCore/LicenseCode.swift`、`Tests/HubCoreTests/LicenseTests.swift`
- `App/LicenseCenter.swift`、`App/LicenseView.swift`、`App/MainWindow.swift`、`project.yml`、`.github/workflows/build.yml`

### 驗證結果
- 見 GitHub Actions。

### 尚未完成／未驗證
- leohub-releases 目前是私人倉庫，啟動器拿不到清單；改回公開後才能下載。

## 2026-12-11 — Session 02：第 2 階段兌換碼中心＋使用條款

### 改動摘要
- 兌換碼中心：側邊欄「兌換碼」，輸入 LCRAFT 兌換碼一次，存到 `~/Library/Application Support/LCRAFT/licenses.json`（`codes` 陣列）。顯示每組碼適用的作品、到期日、狀態（有效／到期／無效），可移除；作品卡片顯示 Max 標籤。
- LeDeo（ash-video-editor v0.9.0.015）與 LeSten（shengfang-audio v0.0.0.014）改成：自己沒有有效兌換碼時讀這個檔案。兩邊都在 `claude/project-thread-k72kmw` 分支。
- 法律文件：使用條款、隱私權說明、第三方授權聲明（leohub-releases/legal 與 App/Legal）。第一次開啟（或條款版本改變）要先同意；「說明 → 使用條款與授權」可隨時查看。
- HubCore 加入 LCRAFT 兌換碼解析（與 LeDeo 相同格式）與 LicenseInspector。

### 修改檔案
- `Sources/HubCore/LicenseCode.swift`、`Tests/HubCoreTests/LicenseTests.swift`
- `App/LicenseCenter.swift`、`App/LicenseView.swift`、`App/LegalViews.swift`、`App/Legal/*.md`
- `App/HubModel.swift`、`App/MainWindow.swift`、`App/LeoHubApp.swift`、`.github/workflows/build.yml`

### 驗證結果
- GitHub Actions run 48788304656：Linux 核心測試 17 項全過；Mac 編譯成功，6 張截圖（含兌換碼頁、使用條款）。
- 發現 .dmg 沒有上傳成功（截圖分支步驟清空了工作目錄），v0.2.0.003 把上傳移到前面。

### 尚未完成／未驗證
- 沒有真正的兌換碼（私鑰只在使用者手上），雲端只能用假簽章測試格式；真實兌換要在 Mac 上測。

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
