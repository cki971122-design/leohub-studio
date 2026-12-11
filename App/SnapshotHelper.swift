import AppKit

/// 截圖輔助（只在啟動參數有 --snapshot=路徑 時啟用）：把視窗調成 1280×800 後存成 PNG，
/// 讓雲端 Mac 也能截到完整畫面。
enum SnapshotHelper {
    @MainActor
    static func runIfRequested() {
        guard let path = LaunchArgs.value("--snapshot") else { return }
        func log(_ text: String) {
            let line = "\(Date()) \(text)\n"
            let url = URL(fileURLWithPath: path + ".log")
            if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
            else { try? Data(line.utf8).write(to: url) }
        }
        log("snapshot requested")
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            guard let window = NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.windows.first else { log("no window"); return }
            window.setFrame(NSRect(x: 0, y: 0, width: 1280, height: 800), display: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                guard let view = window.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { log("no rep"); return }
                view.cacheDisplay(in: view.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) {
                    do { try data.write(to: URL(fileURLWithPath: path)); log("written \(data.count) bytes") }
                    catch { log("write failed \(error)") }
                }
                NSApp.terminate(nil)
            }
        }
    }
}
