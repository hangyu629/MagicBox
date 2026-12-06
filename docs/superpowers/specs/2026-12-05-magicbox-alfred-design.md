# Alfred 集成

日期：2026-12-05　状态：已确认

- 链接 `magicbox://<工具id>[?paste=1]`：启动或切到应用并选中工具；只认已登记的工具。
- `paste=1`：应用自己读剪贴板（内容不进链接）。单编辑区工具整体替换并自动格式化，可 ⌘Z；Text Diff 左侧空填左侧，否则填右侧。剪贴板为空不改内容。
- Alfred 工作流（需 Powerpack）：关键词 `mb`，列表读应用启动时写出的 `~/Library/Application Support/MagicBox/alfred.json`。
- 安装：`scripts/install.sh` 到 `/Applications`；工作流：`python3 scripts/make-alfred-workflow.py` 后双击导入。
- 未选：Alfred 免费版自定义搜索（要逐条手动配置）。
