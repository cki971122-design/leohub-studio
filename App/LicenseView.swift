import SwiftUI
import AppKit
import HubCore

/// 「兌換碼」頁面。
struct LicenseView: View {
    @Environment(HubModel.self) private var model
    @State private var input = ""

    var body: some View {
        let center = model.licenses
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // 輸入區
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "key.fill").foregroundStyle(Theme.gold)
                        Text("輸入兌換碼").font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                    }
                    Text("輸入一次，所有適用的作品都能使用；Max 兌換碼還會解鎖 Max 版。兌換碼只存在這台 Mac，不會上傳。")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    HStack(spacing: 10) {
                        TextField("LCRAFT-XXXXX-XXXXX-…", text: $input)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14, design: .monospaced))
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.window))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.line))
                            .onSubmit(submit)
                        Button("兌換", action: submit)
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if let msg = center.message {
                        Label(msg, systemImage: center.messageIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 12.5, design: .rounded))
                            .foregroundStyle(center.messageIsError ? Theme.danger : Theme.success)
                    }
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))

                // 已加入的兌換碼
                VStack(alignment: .leading, spacing: 10) {
                    Text("已加入的兌換碼").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Theme.brown)
                    let entries = center.entries
                    if entries.isEmpty {
                        Text("還沒有兌換碼。目前只開放給取得授權的使用者。")
                            .font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.inkSoft)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(entries) { e in LicenseRow(entry: e) }
                    }
                }

                // 各作品狀態
                if !model.apps.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("各作品目前的版本").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Theme.brown)
                        ForEach(model.apps) { app in
                            HStack(spacing: 12) {
                                AppIconView(app: app, url: model.iconURL(for: app), size: 34)
                                Text(app.name).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                                Spacer()
                                if let p = center.activePayload(for: app.id) {
                                    if p.t == "max" { MaxTag() } else {
                                        Text("普通版").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                                    }
                                    Text(p.exp.map { "到 \($0)" } ?? "永久").font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.inkSoft)
                                } else {
                                    Text("尚未授權").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Theme.danger)
                                }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.7)))
                        }
                    }
                }
            }
            .padding(.horizontal, 32).padding(.bottom, 32)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }

    private func submit() {
        if model.licenses.redeem(input) { input = "" }
    }
}

private struct LicenseRow: View {
    @Environment(HubModel.self) private var model
    let entry: LicenseCenter.Entry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                Text(detail).font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.inkSoft)
                Text(masked).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.inkSoft.opacity(0.8))
            }
            Spacer()
            Button("移除") { model.licenses.remove(entry) }.buttonStyle(SecondaryButtonStyle(tint: Theme.danger))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line))
    }

    private var icon: String {
        switch entry.state {
        case .active: return "checkmark.seal.fill"
        case .expired: return "clock.badge.xmark"
        case .invalid: return "xmark.octagon.fill"
        }
    }
    private var color: Color {
        switch entry.state {
        case .active: return Theme.success
        case .expired: return Theme.gold
        case .invalid: return Theme.danger
        }
    }
    private var title: String {
        guard let p = entry.state.payload else { return "無效的兌換碼" }
        return "\(LicenseProducts.displayName(p.p)) \(LicenseProducts.tierName(p.t))"
    }
    private var detail: String {
        switch entry.state {
        case .active(let p):
            var s = p.exp.map { "有效到 \($0)" } ?? "永久有效"
            if let n = p.n, !n.isEmpty { s += " · \(n)" }
            return s
        case .expired(let p): return "已在 \(p.exp ?? "") 到期"
        case .invalid(let why): return why
        }
    }
    /// 只顯示頭尾，避免旁人看到完整兌換碼。
    private var masked: String {
        let c = entry.code
        guard c.count > 18 else { return c }
        return "\(c.prefix(12))…\(c.suffix(5))"
    }
}

/// 金色 Max 小標籤。
struct MaxTag: View {
    var body: some View {
        Text("Max")
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(LinearGradient(colors: [Theme.gold, Color(red: 0.96, green: 0.78, blue: 0.35)], startPoint: .leading, endPoint: .trailing)))
    }
}

/// 沒有任何有效授權碼時擋住整個視窗（目前只開放給取得授權的使用者）。
struct AuthGate: View {
    @Environment(HubModel.self) private var model
    @State private var input = ""

    var body: some View {
        let center = model.licenses
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image("BrandIcon").resizable().frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("請輸入授權碼").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                        Text("LeoHub Studio 目前只開放給取得授權的使用者。").font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    }
                }
                Text("請輸入你拿到的授權碼（LCRAFT- 開頭）。輸入一次後，LeoHub Studio 和適用的作品都可以使用。")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                TextField("LCRAFT-XXXXX-XXXXX-…", text: $input)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .monospaced))
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.line))
                    .onSubmit(submit)
                if let msg = center.message, center.messageIsError {
                    Label(msg, systemImage: "exclamationmark.circle.fill")
                        .font(.system(size: 12.5, design: .rounded)).foregroundStyle(Theme.danger)
                }
                HStack {
                    Button("結束") { NSApp.terminate(nil) }.buttonStyle(SecondaryButtonStyle())
                    Spacer()
                    Button("開始使用", action: submit)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(26)
            .frame(width: 520)
            .background(Theme.window)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 10)
        }
    }

    private func submit() {
        if model.licenses.redeem(input) { input = "" }
    }
}
