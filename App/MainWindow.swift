import SwiftUI
import HubCore

struct MainWindow: View {
    @Environment(HubModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            Sidebar()
                .frame(width: 228)
            Rectangle().fill(Theme.line).frame(width: 1)
            ContentArea()
        }
        .background(Theme.window.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .top)
        .overlay {
            if let app = model.app(id: model.detailAppID) {
                DetailOverlay(app: app)
                    .transition(.opacity)
            }
        }
        .overlay {
            if model.needsTermsAcceptance {
                TermsGate { model.acceptTerms() }
            } else if LicenseCenter.authRequired && !model.licenses.isAuthorized {
                AuthGate()
            }
        }
        .animation(.easeOut(duration: 0.18), value: model.detailAppID)
        .alert(item: $model.alert) { a in
            if let confirm = a.confirmTitle, let action = a.onConfirm {
                return Alert(title: Text(a.title), message: Text(a.message),
                             primaryButton: a.destructive ? .destructive(Text(confirm), action: action) : .default(Text(confirm), action: action),
                             secondaryButton: .cancel(Text("取消")))
            }
            return Alert(title: Text(a.title), message: Text(a.message), dismissButton: .default(Text("好")))
        }
    }
}

// MARK: - 側邊欄

private struct Sidebar: View {
    @Environment(HubModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image("BrandWordmark")
                .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(height: 44)
                .padding(.top, 38).padding(.bottom, 22).padding(.horizontal, 18)

            ForEach(SidebarItem.allCases) { item in
                SidebarRow(item: item, selected: model.selection == item, count: model.count(for: item)) {
                    model.selection = item
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                if model.usingCachedCatalog {
                    Label("目前離線，顯示上次的清單", systemImage: "wifi.slash")
                        .font(.caption).foregroundStyle(Theme.danger)
                }
                HStack(spacing: 8) {
                    if model.isLoading {
                        ProgressView().controlSize(.small)
                        Text("檢查中…").font(.caption).foregroundStyle(Theme.inkSoft)
                    } else {
                        Text(lastCheckedText).font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    Button { Task { await model.refresh() } } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.brown)
                    .help("重新整理作品清單（⌘R）")
                    .disabled(model.isLoading)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
            .padding(12)
        }
        .background(Theme.sidebar.ignoresSafeArea())
    }

    private var lastCheckedText: String {
        guard let d = model.lastChecked else { return "尚未取得作品清單" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "HH:mm"
        return "清單更新於 \(f.string(from: d))"
    }
}

private struct SidebarRow: View {
    let item: SidebarItem
    let selected: Bool
    let count: Int
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 22)
                Text(item.title).font(.system(size: 14, weight: selected ? .semibold : .medium, design: .rounded))
                Spacer()
                if count > 0 && item != .library && item != .licenses {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(item == .updates ? Theme.ink : Theme.inkSoft)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(item == .updates ? Theme.gold.opacity(0.85) : Theme.line))
                }
            }
            .foregroundStyle(selected ? Theme.ink : Theme.ink.opacity(0.72))
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.white : (hover ? Color.white.opacity(0.45) : .clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .onHover { hover = $0 }
    }
}

// MARK: - 主畫面

private struct ContentArea: View {
    @Environment(HubModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            header
            if let error = model.loadError {
                ErrorBanner(text: error, offline: model.usingCachedCatalog) { Task { await model.refresh() } }
                    .padding(.horizontal, 32).padding(.bottom, 12)
            }
            if model.selection == .licenses {
                LicenseView()
            } else if model.catalog == nil {
                Spacer()
                HStack {
                    Spacer()
                    if model.isLoading {
                        VStack(spacing: 12) { ProgressView(); Text("正在取得作品清單…").foregroundStyle(Theme.inkSoft) }
                    } else {
                        EmptyState(symbol: "wifi.exclamationmark", title: "拿不到作品清單", message: "請確認網路連線後按重新整理。")
                    }
                    Spacer()
                }
                Spacer()
            } else if model.visibleApps.isEmpty {
                Spacer()
                HStack { Spacer(); emptyForSelection; Spacer() }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 330, maximum: 520), spacing: 20)], spacing: 20) {
                        ForEach(model.visibleApps) { app in
                            AppCard(app: app)
                        }
                    }
                    .padding(.horizontal, 32).padding(.bottom, 32).padding(.top, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                    Text(subtitle).font(.system(size: 14, design: .rounded)).foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                if model.selection != .licenses {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSoft)
                        TextField("搜尋作品", text: $model.searchText).textFieldStyle(.plain).frame(width: 170)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(Color.white))
                    .overlay(Capsule().stroke(Theme.line))
                }
            }
            if model.categories.count > 1 && model.selection != .licenses {
                HStack(spacing: 8) {
                    CategoryChip(title: "全部", selected: model.category == nil) { model.category = nil }
                    ForEach(model.categories, id: \.self) { c in
                        CategoryChip(title: c, selected: model.category == c) { model.category = c }
                    }
                }
            }
        }
        .padding(.horizontal, 32).padding(.top, 36).padding(.bottom, 18)
    }

    private var title: String {
        switch model.selection {
        case .library: return "探索作品"
        case .installed: return "已安裝"
        case .updates: return "可更新"
        case .licenses: return "兌換碼"
        }
    }

    private var subtitle: String {
        switch model.selection {
        case .library: return "一鍵下載、安裝與開啟所有 Le 系列創作工具。"
        case .installed: return "這台 Mac 上已經安裝的作品。"
        case .updates: return model.updateCount > 0 ? "有 \(model.updateCount) 個作品有新版本。" : "所有作品都是最新版。"
        case .licenses: return "管理 Max 版兌換碼，一次解鎖所有作品。"
        }
    }

    @ViewBuilder private var emptyForSelection: some View {
        switch model.selection {
        case .library: EmptyState(symbol: "magnifyingglass", title: "找不到作品", message: "換個關鍵字試試看。")
        case .installed: EmptyState(symbol: "shippingbox", title: "還沒有安裝任何作品", message: "到「探索作品」挑一個開始吧。")
        case .updates, .licenses: EmptyState(symbol: "checkmark.circle", title: "都是最新版", message: "有新版本時會顯示在這裡。")
        }
    }
}

private struct CategoryChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(selected ? Color.white : Theme.ink.opacity(0.75))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(selected ? Theme.brown : Color.white))
                .overlay(Capsule().stroke(selected ? .clear : Theme.line))
        }
        .buttonStyle(.plain)
    }
}

private struct ErrorBanner: View {
    let text: String
    let offline: Bool
    let retry: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.gold)
            Text(offline ? "沒辦法連線取得最新清單，先顯示上次的內容。（\(text)）" : text)
                .font(.callout).foregroundStyle(Theme.ink).lineLimit(2)
            Spacer()
            Button("再試一次", action: retry).buttonStyle(SecondaryButtonStyle())
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.gold.opacity(0.14)))
    }
}

private struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.brown.opacity(0.6))
            Text(title).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
            Text(message).font(.callout).foregroundStyle(Theme.inkSoft)
        }
        .padding(40)
    }
}

// MARK: - 作品卡片

struct AppCard: View {
    @Environment(HubModel.self) private var model
    let app: CatalogApp
    @State private var hover = false

    var body: some View {
        let status = model.status(for: app)
        let accent = Theme.accent(for: app)
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [accent.opacity(0.30), accent.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 92)
                StatusBadge(status: status).padding(12)
            }
            .overlay(alignment: .bottomLeading) {
                AppIconView(app: app, url: model.iconURL(for: app), size: 76)
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
                    .offset(x: 18, y: 34)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(app.name).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                    if model.licenses.maxPayload(for: app.id) != nil { MaxTag() }
                    Text(app.category)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(accent.opacity(0.12)))
                }
                Text(app.tagline).font(.system(size: 13.5, design: .rounded)).foregroundStyle(Theme.inkSoft).lineLimit(2)
                if let hl = app.highlights, !hl.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(hl.prefix(3), id: \.self) { h in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(Theme.gold)
                                Text(h).font(.system(size: 12.5, design: .rounded)).foregroundStyle(Theme.ink.opacity(0.8)).lineLimit(1)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 6)
                ActionRow(app: app, status: status, compact: true)
            }
            .padding(.horizontal, 18).padding(.top, 44).padding(.bottom, 16)
        }
        .frame(height: 300)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line))
        .shadow(color: Theme.brown.opacity(hover ? 0.16 : 0.07), radius: hover ? 14 : 8, y: hover ? 6 : 3)
        .scaleEffect(hover ? 1.01 : 1)
        .animation(.easeOut(duration: 0.15), value: hover)
        .onHover { hover = $0 }
        .contentShape(Rectangle())
        .onTapGesture { model.detailAppID = app.id }
    }
}

private struct StatusBadge: View {
    let status: AppStatus
    var body: some View {
        let (text, color): (String, Color) = {
            switch status {
            case .comingSoon: return ("即將推出", Theme.inkSoft)
            case .available(let v): return ("v\(v)", Theme.brown)
            case .installed(let v): return ("已安裝 v\(v)", Theme.success)
            case .updateAvailable(_, let l): return ("新版 v\(l)", Theme.gold)
            case .systemTooOld: return ("系統版本不足", Theme.danger)
            }
        }()
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(color == Theme.gold ? Theme.ink : color)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule().fill(color == Theme.gold ? Theme.gold.opacity(0.9) : Color.white.opacity(0.85)))
    }
}

/// 主要按鈕列：依狀態顯示安裝／開啟／更新，下載中顯示進度條。
struct ActionRow: View {
    @Environment(HubModel.self) private var model
    let app: CatalogApp
    let status: AppStatus
    var compact = false

    var body: some View {
        if let phase = model.phases[app.id] {
            if phase.isBusy {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(phase.label).font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.inkSoft).monospacedDigit()
                        Spacer()
                        if case .downloading = phase {
                            Button("取消") { model.cancel(app) }.buttonStyle(.plain)
                                .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Theme.brown)
                        }
                    }
                    if let f = phase.fraction {
                        ProgressView(value: f).tint(Theme.gold)
                    } else {
                        ProgressView().progressViewStyle(.linear).tint(Theme.gold)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "xmark.octagon.fill").foregroundStyle(Theme.danger)
                    Text(phase.label).font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.danger).lineLimit(2)
                    Spacer()
                    Button("重試") { model.dismissFailure(app); model.install(app) }.buttonStyle(SecondaryButtonStyle())
                }
            }
        } else {
            HStack(spacing: 8) {
                if let size = app.latest?.size, !status.isInstalled {
                    Text(ByteText.format(size)).font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.inkSoft)
                } else if case .updateAvailable(let i, _) = status {
                    Text("目前 v\(i)").font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                if case .updateAvailable = status {
                    Button("開啟") { model.open(app) }.buttonStyle(SecondaryButtonStyle())
                }
                switch status {
                case .comingSoon, .systemTooOld:
                    Text(status.primaryActionTitle)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.inkSoft)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(Capsule().fill(Theme.line))
                default:
                    Button(status.primaryActionTitle) { model.primaryAction(app) }
                        .buttonStyle(PrimaryButtonStyle(tint: { if case .updateAvailable = status { return Theme.gold }; return Theme.brown }()))
                }
            }
        }
    }
}
