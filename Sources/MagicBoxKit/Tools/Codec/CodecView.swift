import SwiftUI

struct CodecView: View {
    @Bindable var tool: CodecTool

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Picker("方向", selection: $tool.encoding) {
                    Text("解码").tag(false)
                    Text("编码").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Picker("类型", selection: $tool.codec) {
                    if !tool.encoding { Text("自动").tag(Codec?.none) }
                    ForEach(Codec.allCases, id: \.self) { Text($0.rawValue).tag(Codec?.some($0)) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
            }
            .labelsHidden()

            PlainInput(text: $tool.input)
                .frame(maxHeight: .infinity)
                .boxed(placeholder: tool.input.isEmpty ? "输入内容" : nil)

            ScrollView {
                Text(tool.output)
                    .font(.system(size: 13, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(maxHeight: .infinity)
            .boxed(placeholder: tool.output.isEmpty ? "结果" : nil)
        }
        .padding(20)
        .padding(.bottom, 56)
    }
}

extension View {
    /// 浅底圆角框，空时显示提示。
    func boxed(placeholder: String?) -> some View {
        padding(4)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 12))
            .overlay(alignment: .topLeading) {
                if let placeholder {
                    Text(placeholder)
                        .foregroundStyle(.tertiary)
                        .padding(16)
                        .allowsHitTesting(false)
                }
            }
    }
}
