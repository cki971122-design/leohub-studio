import SwiftUI
import HubCore

@main
struct LeoHubApp: App {
    @State private var model = HubModel()

    var body: some Scene {
        WindowGroup("LeoHub Studio") {
            MainWindow()
                .environment(model)
                .frame(minWidth: 980, minHeight: 640)
                .preferredColorScheme(.light)
                .fontDesign(.rounded)
                .task { await model.refresh() }
                .onAppear { SnapshotHelper.runIfRequested() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .commands { HubMenus(model: model) }

        Window("關於 LeoHub Studio", id: "about") {
            AboutView().fontDesign(.rounded).preferredColorScheme(.light)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)

        Window("使用條款與授權", id: "legal") {
            LegalWindow().fontDesign(.rounded).preferredColorScheme(.light)
        }
    }
}

struct HubMenus: Commands {
    let model: HubModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("關於 LeoHub Studio") { openWindow(id: "about") }
        }
        CommandGroup(replacing: .newItem) {
            Button("重新整理作品清單") { Task { await model.refresh() } }
                .keyboardShortcut("r", modifiers: .command)
        }
        CommandMenu("前往") {
            ForEach(Array(SidebarItem.allCases.enumerated()), id: \.element) { i, item in
                Button(item.title) { model.selection = item; model.detailAppID = nil }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
            }
        }
        CommandGroup(replacing: .help) {
            Button("使用條款與授權") { openWindow(id: "legal") }
            Divider()
            Button("第一次開啟作品被擋住怎麼辦？") {
                model.alert = HubAlert(title: "第一次開啟被擋住",
                                       message: "這些作品沒有 Apple 簽章，第一次開啟時 macOS 可能會阻擋。\n\n請打開「系統設定 → 隱私權與安全性」，往下找到被阻擋的 App，按「強制打開」，之後就能正常開啟。")
            }
        }
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image("BrandIcon").resizable().frame(width: 96, height: 96)
            Text("LeoHub Studio").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
            Text("版本 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")")
                .font(.callout).foregroundStyle(Theme.inkSoft)
            Text("在這裡下載、安裝、更新與開啟所有 Le 系列作品。")
                .font(.callout).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40).padding(.vertical, 32)
        .frame(width: 360)
        .background(Theme.window)
    }
}
