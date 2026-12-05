# MagicBox（应用框架 + JSON 工具）实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 做出一个原生 Mac 工具箱，带可扩展的工具框架和第一个工具 JSON。

**Architecture:** 一个 Swift Package，三个 target：`JSONCore`（纯逻辑，无 UI）、`MagicBoxKit`（外壳、编辑器、工具）、`MagicBox`（启动入口）。脚本把可执行文件打包成 `MagicBox.app`。

**Tech Stack:** Swift 6.4、SwiftUI、AppKit `NSTextView`（TextKit 2）、Swift Testing。

**Spec:** `docs/superpowers/specs/2026-12-05-magicbox-json-design.md`

## Global Constraints

- 最低系统 `macOS 26`（`swift-tools-version: 6.2`，`.macOS(.v26)`）
- 不引入第三方库；应用不联网
- 只接受标准 JSON；注释和尾随逗号按错误处理
- 保留键顺序、重复键、数字原始写法、字符串原始转义
- 缩进默认 2 空格，可改 4
- 非法内容绝不改动
- 解析和高亮不阻塞主线程
- 界面文案用中文；动画 150–250 ms，遵从“减弱动态效果”
- 深色、浅色跟随系统
- 所有偏移量和范围一律用 UTF-16 单位（与 `NSString` 一致）

## Review Focus

1. 中文输入法正在组字时，高亮和校验不能打断或吞字（任务 5）
2. 后台解析返回时文本已经变了，旧结果必须丢弃（任务 5）
3. `\r\n` 换行的内容，行号和出错位置仍正确（任务 2）
4. 含 emoji 的内容，出错位置和高亮范围不偏移（任务 2、3）
5. 输入引号和连字符时不能被系统替换成弯引号、长破折号（任务 5）

## 文件结构

```
Package.swift
scripts/build-app.sh            打包 MagicBox.app
Resources/Info.plist
Sources/JSONCore/               Node / Parser / Formatter / Tokenizer / Structure
Sources/MagicBoxKit/Shell/      Tool、注册表、侧边栏、⌘K、悬浮条、状态栏、设置
Sources/MagicBoxKit/Editor/     CodeTextView、行号与折叠
Sources/MagicBoxKit/Tools/JSON/ JSONTool、JSONModel、视图、结构树
Sources/MagicBox/App.swift
Tests/JSONCoreTests/  Tests/MagicBoxKitTests/
```

---

### Task 1: 工程骨架与折叠实验

先验证最大风险。实验结论决定任务 6 的做法。

**Files:** Create `Package.swift`、`scripts/build-app.sh`、`Resources/Info.plist`、`Sources/MagicBox/App.swift`、`.gitignore`；各 target 一个占位源文件；实验代码放 `Spikes/Folding/`（独立可执行包，结束后删除）。

**Produces:** `scripts/build-app.sh` 生成 `build/MagicBox.app`（release、ad-hoc 签名、bundle id `local.magicbox.app`）。

- [ ] `git init`；`.gitignore` 含 `.build/`、`build/`、`.superpowers/`
- [ ] 建三个 target 和两个测试 target，应用显示一个空窗口
- [ ] 运行 `swift build && swift test && ./scripts/build-app.sh && open build/MagicBox.app`，预期：全部成功，窗口出现
- [ ] 折叠实验：TextKit 2 的 `NSTextView`，通过 `NSTextContentStorageDelegate.textContentManager(_:shouldEnumerate:options:)` 隐藏一段行
- [ ] 逐项记录结果：隐藏后滚动正常；光标上下移动跳过隐藏行；全选复制含隐藏内容；展开后布局恢复；1 MB 文本下折叠无明显卡顿
- [ ] 结论写入 `docs/superpowers/notes/folding-spike.md`。**任何一项不通过就停下来和用户商量**，不要自行换方案
- [ ] 删除 `Spikes/`，提交 `chore: scaffold package and verify folding approach`

### Task 2: JSON 解析器

**Files:** Create `Sources/JSONCore/Node.swift`、`Parser.swift`；Test `Tests/JSONCoreTests/ParserTests.swift`

**Produces:**
```swift
public struct JSONNode: Sendable, Equatable { public let kind: Kind; public let range: Range<Int> }
public indirect enum Kind: Sendable, Equatable {   // 声明在 JSONNode 内部
    case object([JSONMember]), array([JSONNode]), string(String), number(String), bool(Bool), null
}  // string/number 存原文（字符串含引号）
public struct JSONMember: Sendable, Equatable { public let key: String; public let keyRange: Range<Int>; public let value: JSONNode }
public struct JSONParseError: Error, Sendable, Equatable {
    public let offset, line, column: Int   // line、column 从 1 起
    public let reason: Reason
    public var message: String             // 中文
}
// Reason: unexpectedEnd, unexpectedCharacter, trailingComma, comment,
//         unterminatedString, invalidEscape, invalidNumber, controlCharacterInString,
//         extraContent, tooDeep, empty
public enum JSONParser {
    public static let maxDepth = 512
    public static func parse(_ text: String) throws(JSONParseError) -> JSONNode
}
```

- [ ] 写失败测试：
  - `preservesOrderAndDuplicates`：`{"b":1,"a":2,"b":3}` 的 key 依次为 `"b" "a" "b"`
  - `keepsRawLexemes`：`12345678901234567890`、`1.50e+3`、`"中\/"` 原样保存
  - `acceptsTopLevelScalar`：`"x"`、`3`、`true`、`null`
  - `rejects`（参数化）：`[1,]`→trailingComma，`//a`→comment，`{"a":`→unexpectedEnd，`01`→invalidNumber，`"\q"`→invalidEscape，`{} {}`→extraContent，空串和纯空白→empty
  - `errorPositionCRLF`：`"{\r\n  \"a\": x\r\n}"` → line 2，column 8
  - `errorPositionEmoji`：`["😀", x]` → offset 7
  - `ignoresLeadingBOM`：`"\u{FEFF}{}"` 成功
  - `depthLimit`：512 层成功；513 层和 100_000 层抛 tooDeep；在 `Task.detached` 里执行不崩溃
- [ ] `swift test --filter ParserTests`，预期 FAIL
- [ ] 实现：在 `[UInt16]` 上递归下降（若 512 层在后台线程栈溢出，改用显式栈）
- [ ] 再跑测试，预期 PASS；提交 `feat: add lossless JSON parser`

### Task 3: 格式化、词法记号、结构信息

**Files:** Create `Sources/JSONCore/Formatter.swift`、`Tokenizer.swift`、`Structure.swift`；Test 同名 `*Tests.swift`

**Consumes:** `JSONNode`
**Produces:**
```swift
public enum JSONFormatter {
    public static func format(_ node: JSONNode, indent: Int) -> String
    public static func minify(_ node: JSONNode) -> String
}
public struct JSONToken: Sendable, Equatable { public enum Kind: Sendable { case key, string, number, literal, punctuation }; public let kind: Kind; public let range: Range<Int> }
public enum JSONTokenizer { public static func tokens(in text: String) -> [JSONToken] }  // 非法内容也能用
public struct FoldRegion: Sendable, Equatable { public let openLine, closeLine: Int; public let isObject: Bool; public let count: Int }
public enum JSONStructure {
    public static func foldRegions(of node: JSONNode, in text: String) -> [FoldRegion]  // 只含跨行容器
    public static func path(_ components: [PathComponent]) -> String
}
public enum PathComponent: Sendable, Equatable { case key(String), index(Int) }  // key 为去引号并解码后的文本
```

- [ ] 写失败测试：
  - `formats`：`{"a":[1,{}],"b":[]}`、indent 2 → `"{\n  \"a\": [\n    1,\n    {}\n  ],\n  \"b\": []\n}"`
  - `indent4`；`minifyRemovesAllInsignificantWhitespace`
  - `roundTripKeepsLexemes`：format 后再 minify 等于原压缩文本
  - `tokensDistinguishKeyFromString`；`tokensOnInvalidInput`（`{"a": "未闭合` 不崩溃）；`tokenRangesWithEmoji`（`["😀",1]` 中数字范围为 `6..<7`）
  - `foldRegions`：上面 `formats` 的输出得到根（count 2）和 `a`（count 2）两个区域
  - `paths`：`[.key("tools"), .index(0)]` → `$.tools[0]`；`[.key("a b")]` → `$["a b"]`
- [ ] 运行确认 FAIL → 实现 → 运行确认 PASS
- [ ] 提交 `feat: add formatter, tokenizer and structure helpers`

### Task 4: 应用外壳与工具框架

**Files:** Create `Sources/MagicBoxKit/Shell/{Tool,ToolRegistry,AppState,RootView,Sidebar,CommandPalette,ActionBar,StatusBar}.swift`；Test `Tests/MagicBoxKitTests/ShellTests.swift`

**Produces:**
```swift
@MainActor public protocol Tool: AnyObject, Identifiable {
    var id: String { get }; var name: String { get }; var symbol: String { get }
    var keywords: [String] { get }
    func detect(_ text: String) -> Double          // 0...1
    func makeView() -> AnyView
    var actions: [ToolAction] { get }              // 显示在悬浮条
    var status: ToolStatus? { get }
}
public struct ToolAction: Identifiable { public let id, title: String; public let shortcut: KeyboardShortcut?; public let isEnabled: Bool; public let run: @MainActor () -> Void }
public struct ToolStatus { public let isError: Bool; public let text: String; public let onClick: (@MainActor () -> Void)? }
@MainActor public enum ToolRegistry { public static func makeTools() -> [any Tool] }
public func searchTools(_ query: String, in tools: [any Tool]) -> [any Tool]
```
具体工具用 `@Observable`，外壳随其状态刷新。本任务用一个仅存在于测试里的假工具。

- [ ] 写失败测试：`searchMatchesNameAndKeywords`（不分大小写）；`emptyQueryReturnsAll`；`selectedToolRestored`（`AppState` 用注入的 `UserDefaults` 记住选中项）
- [ ] 确认 FAIL → 实现：`NavigationSplitView` 毛玻璃侧边栏，⌘K 浮层（上下键选择、回车确认、Esc 关闭），底部居中悬浮条（玻璃材质），单一主窗口
- [ ] `swift test` PASS；打包启动，截图确认深浅两种外观
- [ ] 提交 `feat: add app shell and tool framework`

### Task 5: 编辑器与 JSON 文本视图

**Files:** Create `Editor/{CodeTextView,LineNumberRuler,Highlighter}.swift`、`Tools/JSON/{JSONTool,JSONModel,JSONView}.swift`、`Shell/SettingsView.swift`；Modify `ToolRegistry.swift`；Test `Tests/MagicBoxKitTests/{JSONModelTests,CodeTextViewTests}.swift`

**Consumes:** 任务 2–4
**Produces:**
```swift
@MainActor @Observable final class JSONModel {
    var text: String
    private(set) var revision: Int
    private(set) var document: Result<JSONNode, JSONParseError>?
    var indent: Int                                   // 默认 2
    func validate() async                             // 后台解析，revision 不符则丢弃
    func apply(_ result: Result<JSONNode, JSONParseError>, for revision: Int)
    func formatted() -> String?; func minified() -> String?   // 非法返回 nil
    static func shouldAutoFormat(existing: String, selection: NSRange) -> Bool
}
```

- [ ] 写失败测试：
  - `autoFormatOnlyWhenEmptyOrAllSelected`
  - `invalidTextYieldsNilAndUnchanged`
  - `staleResultDiscarded`：旧 revision 的 `apply` 不改变 `document`
  - `pasteThenSingleUndoRestoresRaw`：粘贴 `{"a":1}` 得到格式化文本，`undo` 一次回到 `{"a":1}`
  - `noSmartSubstitutions`：引号、破折号、文本替换、自动纠错开关全部关闭
  - `highlightSkippedWhileComposing`：`hasMarkedText()` 为真时不改属性、不触发校验
  - `textPersists`：写入 `~/Library/Application Support/MagicBox/json.txt`（测试注入临时目录），新建 model 读回
- [ ] 确认 FAIL → 实现。要点：
  - 粘贴先插入原文，再作为单独的撤销组做格式化
  - 格式化、压缩走可撤销的文本替换
  - 高亮只处理可见范围
  - 出错行加底色；状态栏 `有效的 JSON · N 行 · X B` 或 `第 L 行第 C 列：原因`，点击跳转
  - 动作与快捷键：格式化 ⇧⌘F、压缩 ⇧⌘M、复制 ⌘↩（成功后标题变“已复制”约 1.2 秒）；⌘F 用系统查找栏
  - 空白提示 `粘贴 JSON 即可开始`；设置页选缩进 2 / 4
  - 内容非法时格式化、压缩的 `isEnabled` 为 false，复制仍可用（测试 `actionsDisabledWhenInvalid`）
  - `detect`：解析成功返回 1.0；以 `{` 或 `[` 开头返回 0.5；否则 0
- [ ] `swift test` PASS；打包启动手动走一遍并截图
- [ ] 提交 `feat: add JSON text editor tool`

### Task 6: 代码折叠

按任务 1 的结论实现。

**Files:** Create `Editor/FoldingController.swift`；Modify `CodeTextView.swift`、`LineNumberRuler.swift`；Test `Tests/MagicBoxKitTests/FoldingTests.swift`

**Consumes:** `JSONStructure.foldRegions`
**Produces:**
```swift
@MainActor final class FoldingController {
    var regions: [FoldRegion]
    func toggle(openLine: Int); func unfoldAll()
    func isHidden(line: Int) -> Bool
    func placeholder(forOpenLine: Int) -> String?
}
```

- [ ] 写失败测试：`foldHidesInnerAndCloseLines`；`placeholderText`（数组 `… 2 项 ]`，对象 `… 2 项 }`，原闭合行有逗号则带逗号）；`nestedFoldStaysAfterOuterReopen`；`editUnfoldsAll`；`copyAllIncludesFoldedText`
- [ ] 确认 FAIL → 实现：行号旁箭头；跳到错误或查找命中隐藏行时自动展开
- [ ] `swift test` PASS；手动验证任务 1 记录的各项并截图
- [ ] 提交 `feat: add JSON folding`

### Task 7: 结构树视图

**Files:** Create `Tools/JSON/{TreeModel,TreeView}.swift`；Modify `JSONView.swift`、`JSONTool.swift`；Test `Tests/MagicBoxKitTests/TreeModelTests.swift`

**Consumes:** `JSONNode`、`JSONStructure.path`
**Produces:**
```swift
struct TreeRow: Identifiable, Equatable { let id: String; let depth: Int; let label: String; let preview: String; let path: String; let isExpandable: Bool }
struct TreeModel { init(root: JSONNode); var rows: [TreeRow] { get }; mutating func toggle(_ id: String); func valueText(_ id: String) -> String? }
```

- [ ] 写失败测试：`rowsShowPaths`（`$.tools[0]`）；`duplicateKeysHaveDistinctIds`；`collapseRemovesDescendants`；`valueTextIsFormattedSubtree`；`hugeArrayStartsCollapsed`（子项超过 200 的容器默认折叠）
- [ ] 确认 FAIL → 实现：只生成可见行，列表惰性渲染；右上角 `文本|结构` 开关（⌘1 / ⌘2）；底部显示路径，可复制路径或值；内容非法时“结构”不可用
- [ ] `swift test` PASS；截图确认
- [ ] 提交 `feat: add JSON tree view`

### Task 8: 性能与打磨验收

**Files:** Create `Tests/JSONCoreTests/PerformanceTests.swift`、`scripts/make-samples.swift`、`docs/superpowers/notes/acceptance.md`

- [ ] 写测试：生成 1 MB 样本，`parse` + `format` + `tokens` 在 release 下总计 < 150 ms
- [ ] `swift test -c release --filter PerformanceTests`，超标则优化到通过
- [ ] 生成样本：1 MB 缩进版、1 MB 单行版、10 MB、10 万层嵌套
- [ ] 在打包后的应用里逐个粘贴：1 MB ≤ 200 ms 出结果且滚动、输入流畅；单行版不冻结；10 MB 显示“处理中…”且界面可操作；嵌套样本给出错误提示
- [ ] 动画检查：150–250 ms，开启“减弱动态效果”后无位移动画（系统开关请用户来拨）
- [ ] 对照设计文档第 5、8 节逐条记录到 `acceptance.md`，深浅外观各一张截图；未达标项如实写明
- [ ] 提交 `test: add performance checks and acceptance record`
