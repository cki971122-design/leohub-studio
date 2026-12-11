import SwiftUI
import HubCore

/// LeoHub Studio 的配色：取自標誌的奶油色、深咖啡與閃電金。淺色、溫暖的原創風格。
enum Theme {
    static let window = Color(red: 0.984, green: 0.957, blue: 0.918)      // #FBF4EA
    static let sidebar = Color(red: 0.953, green: 0.902, blue: 0.827)     // #F3E6D3
    static let card = Color.white
    static let ink = Color(red: 0.165, green: 0.090, blue: 0.071)         // #2A1712
    static let inkSoft = Color(red: 0.165, green: 0.090, blue: 0.071).opacity(0.62)
    static let brown = Color(red: 0.420, green: 0.227, blue: 0.122)       // #6B3A1F
    static let gold = Color(red: 0.878, green: 0.627, blue: 0.098)        // #E0A019
    static let cream = Color(red: 0.984, green: 0.925, blue: 0.831)       // #FBECD4
    static let line = Color(red: 0.165, green: 0.090, blue: 0.071).opacity(0.10)
    static let success = Color(red: 0.204, green: 0.553, blue: 0.341)
    static let danger = Color(red: 0.741, green: 0.231, blue: 0.188)

    static func accent(for app: CatalogApp) -> Color {
        guard let c = app.accentRGB else { return brown }
        return Color(red: c.r, green: c.g, blue: c.b)
    }
}

/// 主要按鈕（咖啡色實心）。
struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.brown
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 7)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.75 : 1)))
            .contentShape(Capsule())
    }
}

/// 次要按鈕（淡色外框）。
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(tint)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(Theme.cream.opacity(configuration.isPressed ? 1 : 0.7)))
            .overlay(Capsule().stroke(Theme.line))
            .contentShape(Capsule())
    }
}

/// 作品圖示：先用網路圖示，載不到時顯示名稱第一個字。
struct AppIconView: View {
    let app: CatalogApp
    let url: URL?
    var size: CGFloat = 64

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                    .fill(Theme.accent(for: app).gradient)
                    .overlay(Text(String(app.name.prefix(1)))
                        .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                        .foregroundStyle(.white))
                    .padding(size * 0.08)
            }
        }
        .frame(width: size, height: size)
    }
}
