# MagicBox

原生 macOS 开发者工具箱。纯 SwiftUI + AppKit，应用本身不联网。

![JSON 工具](docs/images/json.png)

## 工具

| 工具 | 能做什么 |
|---|---|
| **JSON** | 格式化、压缩；修复日志里丢失的引号转义；嵌套 JSON 字符串直接展开；错误定位；按层折叠；显示光标处路径；查找替换；按字段名提取并汇总所有值（⇧⌘E） |
| **SQL**（MySQL） | 格式化、压缩、关键字大小写；只改空白和大小写，字符串、注释、标识符原样保留。不做语法校验 |
| **Text Diff** | 左右并排直接编辑，行内差异高亮，自动换行对齐，查找替换 |
| **时间戳** | 秒 / 毫秒 / 微秒 / 纳秒与日期互转，本地时间与 UTC |
| **摘要** | MD5、SHA-1、SHA-256、SHA-512 与 HMAC，支持比对；密钥不落盘 |
| **编解码** | URL、Base64、Unicode 转义、HTML 实体，可自动连续解码 |
| **URL 解析** | 拆出参数表，嵌套链接可继续解析，参数复制为 JSON |
| **格式转换** | JSON 与 YAML、CSV 双向互转 |
| **cURL** | 粘贴 cURL 拆成方法、地址、参数、请求头、请求体；改任一项实时拼回 cURL；脱敏复制。内容不落盘 |

| SQL（橄榄深色） | Text Diff（Claude 配色） |
|---|---|
| ![SQL](docs/images/sql.png) | ![Text Diff](docs/images/text-diff.png) |

![时间戳](docs/images/timestamp.png)

## 安装

需要 **Apple 芯片、macOS 26 及以上**。

1. 从 [Releases](https://github.com/hangyu629/MagicBox/releases) 下载 `.dmg`。
2. 打开后把 MagicBox 拖进 Applications。
3. 应用未经 Apple 公证。首次打开被拦截时，到“系统设置 → 隐私与安全性”点“仍要打开”。

## 常用快捷键

| 按键 | 操作 |
|---|---|
| ⌘K | 搜索并切换工具 |
| ⇧⌘F / ⇧⌘M | 格式化 / 压缩（JSON、SQL） |
| ⌘↩ | 复制结果 |
| ⌘F / ⌥⌘F | 查找 / 查找并替换（JSON、SQL、Text Diff） |
| ⌥⌘1 / 2 / 3 / 0 | JSON 展开到第 1 / 2 / 3 层 / 全部 |
| ⌥⌘↑ / ⌥⌘↓ | 上一处 / 下一处差异 |
| ⌥⌘= / ⌥⌘- | 窗口更透明 / 更不透明 |
| ⌘, | 设置：主题、配色、透明度、缩进 |

## Alfred 集成

需要 Alfred Powerpack。双击 dmg 里（或 `integrations/alfred/` 下）的 `MagicBox.alfredworkflow` 导入，然后输入 `mb`：

- 选工具名直接跳转；
- 选“智能识别剪贴板”，应用判断内容类型后打开对应工具并填入。

先打开一次 MagicBox，工具列表才会出现。也可以直接使用链接 `magicbox://json`、`magicbox://clipboard`。

## 数据存放

为了重启后保留内容，输入过的文本以**明文**存在本机（`~/Library/Application Support/MagicBox/` 和应用偏好设置里）。HMAC 密钥不保存。处理敏感数据后请清空对应工具。

## 从源码构建

需要 Xcode 27（Swift 6.2）。

```sh
swift test                 # 运行测试
scripts/install.sh         # 构建并安装到 /Applications
scripts/package.sh         # 生成 dmg 和 zip 到 dist/
```

新增工具：在 `Sources/MagicBoxKit/Tools/` 下建文件夹实现 `Tool` 协议，再到 `ToolRegistry` 登记一行。

## 第三方库

| 库 | 用途 | 许可 |
|---|---|---|
| [Yams](https://github.com/jpsim/Yams) 6.3.0 | YAML 解析与生成 | MIT |

首次构建会从 GitHub 下载依赖。

## 现状与限制

- 个人自用项目，代码尚未经过独立审查。
- 窗口背景模糊使用了系统私有接口，不能上架 App Store，系统升级后可能失效（只影响模糊效果）。
- 界面语言为中文。
