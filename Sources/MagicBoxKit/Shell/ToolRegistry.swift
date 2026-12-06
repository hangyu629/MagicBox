/// 新增工具：建一个文件夹实现 `Tool`，在这里加一行。
@MainActor public enum ToolRegistry {
    public static func makeTools() -> [any Tool] {
        [JSONTool(), SQLTool(), TextDiffTool(), TimestampTool(), HashTool(), CodecTool(), URLTool(), ConvertTool(), CurlTool()]
    }
}
