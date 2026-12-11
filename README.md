# LeoHub Studio

Le 系列作品的 Mac 啟動器：在一個地方下載、安裝、更新與開啟 LeDeo Studio、LeSten Studio 和之後的作品。

- 只支援蘋果晶片、macOS 26 以上，全繁體中文。
- 作品清單與下載檔放在公開倉庫 [leohub-releases](https://github.com/cki971122-design/leohub-releases)（`apps.json` 與 GitHub Releases）。
- 沒有 Apple 簽章：第一次開啟請到「系統設定 → 隱私權與安全性」按「強制打開」。

## 結構

| 位置 | 內容 |
|---|---|
| `Sources/HubCore` | 純邏輯：作品清單格式、版本比較、狀態判斷（Linux 也能 `swift test`） |
| `App/` | SwiftUI 介面、下載與安裝 |
| `scripts/build_dmg.sh` | 在 Mac 上編譯並打包 .dmg（需要 Xcode 26 與 XcodeGen） |
| `scripts/make_icons.py` | 用標誌原圖產生 App 圖示 |
| `docs/demo-apps.json` | 截圖用的示範清單（`--catalog=路徑`） |

## 啟動參數（測試用）

- `--catalog=路徑或 https 網址`：改用別的作品清單。
- `--tab=installed|updates`、`--detail=作品代號`：開啟指定畫面。
- `--snapshot=路徑.png`：截圖後自動關閉。
