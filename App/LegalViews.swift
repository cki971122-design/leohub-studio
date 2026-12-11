import SwiftUI
import AppKit

/// 法律文件（使用條款、隱私權說明、第三方授權聲明），從 App 內附的 Markdown 讀取。
enum LegalDoc: String, CaseIterable, Identifiable {
    case terms = "使用條款"
    case privacy = "隱私權說明"
    case thirdParty = "第三方授權聲明"
    var id: String { rawValue }

    /// 條款版本：改了使用條款就要改這個，使用者會被要求重新同意。
    static let termsVersion = "2026-12-11-2"

    var text: String {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "md"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return "找不到文件。" }
        return s
    }
}

/// 簡單的 Markdown 顯示：標題、清單、表格列與一般段落。
struct MarkdownText: View {
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(source.components(separatedBy: "\n").enumerated()), id: \.offset) { _, raw in
                line(raw)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder private func line(_ raw: String) -> some View {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.isEmpty {
            Color.clear.frame(height: 2)
        } else if s.hasPrefix("# ") {
            Text(inline(String(s.dropFirst(2)))).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
        } else if s.hasPrefix("## ") {
            Text(inline(String(s.dropFirst(3)))).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Theme.brown).padding(.top, 6)
        } else if s.hasPrefix("### ") {
            Text(inline(String(s.dropFirst(4)))).font(.system(size: 13.5, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).padding(.top, 4)
        } else if s.hasPrefix("|") {
            if !s.contains("---") {
                let cells = s.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                Text(inline(cells.joined(separator: "　·　"))).font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.ink)
            }
        } else if s.hasPrefix("- ") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").foregroundStyle(Theme.gold)
                Text(inline(String(s.dropFirst(2)))).font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.ink)
            }
        } else {
            Text(inline(s)).font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.ink).lineSpacing(3)
        }
    }

    private func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// 第一次開啟（或條款更新後）要先同意使用條款。
struct TermsGate: View {
    let onAccept: () -> Void
    @State private var doc: LegalDoc = .terms

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    Image("BrandIcon").resizable().frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("歡迎使用 LeoHub Studio").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                        Text("開始前，請先閱讀並同意使用條款。").font(.system(size: 13, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(22)
                Picker("", selection: $doc) {
                    ForEach([LegalDoc.terms, .privacy]) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 260).padding(.horizontal, 22).padding(.bottom, 10)
                ScrollView {
                    MarkdownText(source: doc.text).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color.white)
                .overlay(Rectangle().stroke(Theme.line))
                HStack {
                    Button("不同意並結束") { NSApp.terminate(nil) }.buttonStyle(SecondaryButtonStyle())
                    Spacer()
                    Button("我已閱讀並同意", action: onAccept).buttonStyle(PrimaryButtonStyle())
                }
                .padding(18)
            }
            .frame(width: 640, height: 560)
            .background(Theme.window)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 10)
        }
    }
}

/// 「說明 → 使用條款與授權」視窗。
struct LegalWindow: View {
    @State private var doc: LegalDoc = .terms
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $doc) {
                ForEach(LegalDoc.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().padding(14)
            ScrollView {
                MarkdownText(source: doc.text).padding(22).frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.white)
        }
        .frame(minWidth: 620, minHeight: 560)
        .background(Theme.window)
    }
}
