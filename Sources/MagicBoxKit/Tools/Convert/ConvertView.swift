import SwiftUI

struct ConvertView: View {
    @Bindable var tool: ConvertTool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("方向", selection: $tool.direction) {
                ForEach(Convert.Direction.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            HStack(spacing: 12) {
                PlainInput(text: $tool.input)
                    .boxed(placeholder: tool.input.isEmpty ? "输入内容" : nil)
                PlainInput(text: .constant(tool.output), editable: false)
                    .boxed(placeholder: tool.output.isEmpty ? "结果" : nil)
            }
        }
        .padding(20)
        .padding(.bottom, 56)
    }
}
