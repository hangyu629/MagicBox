import SwiftUI

struct CurlView: View {
    @Bindable var tool: CurlTool
    private static let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PlainInput(text: $tool.curl)
                    .frame(height: 150)
                    .boxed(placeholder: tool.curl.isEmpty ? "粘贴 cURL，或在下面填写请求" : nil)

                HStack(spacing: 8) {
                    Picker("方法", selection: $tool.request.method) {
                        ForEach(Self.methods + (Self.methods.contains(tool.request.method) ? [] : [tool.request.method]),
                                id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    TextField("地址", text: $tool.request.url)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, design: .monospaced))
                        .autocorrectionDisabled()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8))
                }

                section("参数", add: { tool.request.params.append(CurlParam()) }) {
                    ForEach($tool.request.params) { $param in
                        row($param.name, $param.value, "名称", "值") {
                            tool.request.params.removeAll { $0.id == param.id }
                        }
                    }
                }
                section("请求头", add: { tool.request.headers.append(CurlHeader()) }) {
                    ForEach($tool.request.headers) { $header in
                        row($header.name, $header.value, "名称", "值") {
                            tool.request.headers.removeAll { $0.id == header.id }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    label("请求体")
                    PlainInput(text: $tool.request.body)
                        .frame(height: 110)
                        .boxed(placeholder: tool.request.body.isEmpty ? "没有请求体" : nil)
                }

                HStack(spacing: 18) {
                    Toggle("跟随重定向 (-L)", isOn: $tool.request.location)
                    Toggle("忽略证书 (-k)", isOn: $tool.request.insecure)
                    Toggle("请求压缩 (--compressed)", isOn: $tool.request.compressed)
                }
                .toggleStyle(.checkbox)
                .font(.callout)
            }
            .frame(maxWidth: 860)
            .padding(24)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
    }

    private func section(_ title: String, add: @escaping () -> Void, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                label(title)
                Spacer()
                Button(action: add) { Image(systemName: "plus") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("添加\(title)")
            }
            rows()
        }
    }

    private func row(_ name: Binding<String>, _ value: Binding<String>, _ namePrompt: String, _ valuePrompt: String,
                     remove: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            cell(name, namePrompt).frame(maxWidth: 240)
            cell(value, valuePrompt)
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
    }

    private func cell(_ text: Binding<String>, _ prompt: String) -> some View {
        TextField(prompt, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 13, design: .monospaced))
            .autocorrectionDisabled()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8))
    }
}
