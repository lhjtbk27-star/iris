import SwiftUI

/// 沿用大玻璃的克制：浅色清爽底、内容实色卡片、玻璃只在系统导航层。
struct IrisBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        LinearGradient(
            colors: scheme == .dark
                ? [Color(red: 0.05, green: 0.06, blue: 0.10),
                   Color(red: 0.04, green: 0.05, blue: 0.08),
                   Color(red: 0.03, green: 0.04, blue: 0.07)]
                : [Color(red: 0.96, green: 0.97, blue: 0.99),
                   Color(red: 0.93, green: 0.95, blue: 0.98),
                   Color(red: 0.90, green: 0.93, blue: 0.97)],
            startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }
}

struct CardStyle: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.05), radius: 12, y: 4)
    }
}

extension View {
    func irisCard() -> some View { modifier(CardStyle()) }

    /// 顶栏硬边：导航栏背景常显，自带分割线（大玻璃 ui-23 定版经验）。
    func hardEdgeNavBar() -> some View {
        toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Iris 光球：通话页的呼吸动画主体（图标方向的界面延续）。
struct OrbView: View {
    var speaking: Bool
    var listening: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(
                    colors: [.cyan, .purple, .pink, .orange, .cyan],
                    center: .center))
                .opacity(0.85)
                .blur(radius: 2)
            Circle()
                .fill(RadialGradient(
                    colors: [.white.opacity(0.85), .white.opacity(0.05)],
                    center: UnitPoint(x: 0.35, y: 0.3),
                    startRadius: 4, endRadius: 90))
            Ellipse()
                .stroke(
                    LinearGradient(colors: [.cyan, .purple, .orange],
                                   startPoint: .leading, endPoint: .trailing),
                    lineWidth: 3)
                .frame(width: 210, height: 78)
                .rotationEffect(.degrees(-24))
        }
        .frame(width: 170, height: 170)
        .scaleEffect(pulse ? (speaking ? 1.10 : 1.04) : 0.98)
        .animation(.easeInOut(duration: speaking ? 0.55 : 1.4)
            .repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
        .opacity(listening || speaking ? 1 : 0.75)
    }
}
