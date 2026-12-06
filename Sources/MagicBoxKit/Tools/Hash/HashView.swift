import SwiftUI

struct HashView: View {
    @Bindable var tool: HashTool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PlainInput(text: $tool.input)
                    .frame(height: 140)
                    .padding(6)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 12))
                    .overlay(alignment: .topLeading) {
                        if tool.input.isEmpty {
                            Text("要计算摘要的内容")
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 17)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                    }
                field { SecureField("HMAC 密钥（可选，不会保存）", text: $tool.key) }
                field { TextField("比对：粘贴已有的摘要值", text: $tool.expected) }
                VStack(spacing: 0) {
                    let match = tool.match
                    ForEach(tool.rows) { row in
                        ResultRow(label: row.label, value: row.value, labelWidth: 120,
                                  highlighted: row.label == match, copied: tool.copied == row.id) {
                            tool.copy(row.value, id: row.id)
                        }
                        Divider().opacity(0.5)
                    }
                }
            }
            .frame(maxWidth: 760)
            .padding(24)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
    }

    private func field(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .font(.system(size: 13, design: .monospaced))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 10))
    }
}
