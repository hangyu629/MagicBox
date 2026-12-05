import SwiftUI

/// 内容在上下边缘渐隐，悬浮控件不必靠实底也能看清。
struct EdgeFade: View {
    let edge: VerticalEdge
    let height: CGFloat

    var body: some View {
        let background = Color(nsColor: .textBackgroundColor)
        LinearGradient(stops: [.init(color: background, location: 0),
                               .init(color: background.opacity(0.92), location: edge == .bottom ? 0.6 : 0.2),
                               .init(color: background.opacity(0), location: 1)],
                       startPoint: edge == .bottom ? .bottom : .top,
                       endPoint: edge == .bottom ? .top : .bottom)
            .frame(height: height)
            .allowsHitTesting(false)
    }
}
