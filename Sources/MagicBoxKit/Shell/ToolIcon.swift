import SwiftUI

/// 工具图标：单色线条符号，没有底色和阴影。
struct ToolIcon: View {
    let tool: any Tool

    var body: some View {
        Image(systemName: tool.symbol)
            .font(.system(size: 13, weight: .medium))
            // 用固定的文字色：.primary 在侧边栏里会被染成强调色
            .foregroundStyle(Color(nsColor: .labelColor).opacity(0.75))
            .frame(width: 20, height: 20)
    }
}
