import SwiftUI
import HubCore

/// 作品詳細頁（浮在主畫面上，按背景或 Esc 關閉）。
struct DetailOverlay: View {
    @Environment(HubModel.self) private var model
    let app: CatalogApp

    var body: some View {
        let status = model.status(for: app)
        let accent = Theme.accent(for: app)
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { model.detailAppID = nil }

            VStack(alignment: .leading, spacing: 0) {
                // 標題區
                HStack(alignment: .center, spacing: 18) {
                    AppIconView(app: app, url: model.iconURL(for: app), size: 96)
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(app.name).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                        Text(app.tagline).font(.system(size: 14, design: .rounded)).foregroundStyle(Theme.inkSoft)
                        Text(app.category)
                            .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(accent)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Capsule().fill(accent.opacity(0.12)))
                    }
                    Spacer()
                    Button { model.detailAppID = nil } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.inkSoft)
                            .frame(width: 28, height: 28).background(Circle().fill(Theme.line))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                }
                .padding(24)
                .background(LinearGradient(colors: [accent.opacity(0.22), accent.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))

                VStack(alignment: .leading, spacing: 14) {
                    ActionRow(app: app, status: status)
                    if status.isInstalled, model.phases[app.id] == nil {
                        HStack(spacing: 8) {
                            Button("在 Finder 中顯示") { model.reveal(app) }.buttonStyle(SecondaryButtonStyle())
                            Button("移除") { model.confirmUninstall(app) }.buttonStyle(SecondaryButtonStyle(tint: Theme.danger))
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.vertical, 16)

                Rectangle().fill(Theme.line).frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        section("介紹") {
                            Text(app.description).font(.system(size: 13.5, design: .rounded)).foregroundStyle(Theme.ink)
                                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                        }
                        if let hl = app.highlights, !hl.isEmpty {
                            section("功能重點") { bullets(hl) }
                        }
                        if let notes = app.latest?.notes, !notes.isEmpty {
                            section("這一版更新（v\(app.latest?.version ?? "")）") { bullets(notes) }
                        }
                        section("資訊") { infoGrid(status: status) }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(width: 640, height: 600)
            .background(Theme.window)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 10)
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Theme.brown)
            content()
        }
    }

    private func bullets(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { h in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(Theme.gold)
                    Text(h).font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func infoGrid(status: AppStatus) -> some View {
        var rows: [(String, String)] = []
        if let r = app.latest {
            rows.append(("最新版本", "v\(r.version)"))
            if let d = r.date { rows.append(("發佈日期", d)) }
            if let s = r.size { rows.append(("檔案大小", ByteText.format(s))) }
            if let m = r.minimumSystem { rows.append(("需要", "macOS \(m) 以上（蘋果晶片）")) }
        } else {
            rows.append(("最新版本", "尚未發佈"))
        }
        if let i = model.installed[app.id] {
            rows.append(("已安裝版本", "v\(i.version)"))
            rows.append(("安裝位置", i.url.deletingLastPathComponent().path))
        }
        return Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            ForEach(rows, id: \.0) { row in
                GridRow {
                    Text(row.0).font(.system(size: 12.5, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    Text(row.1).font(.system(size: 12.5, design: .rounded)).foregroundStyle(Theme.ink).textSelection(.enabled)
                }
            }
        }
    }
}
