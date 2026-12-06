# Alfred 集成

日期：2026-12-05　状态：已确认

- 链接 `magicbox://<工具id>`：启动或切到应用并选中工具；只认已登记的工具。
- `magicbox://clipboard`（2026-12-05 起取代各工具的粘贴版本）：应用读剪贴板，按各工具的识别分数跳到最像的一个并填入；认不出时打开搜索浮层让用户选，不乱猜。
- Alfred 工作流（需 Powerpack）：关键词 `mb`，列表读应用启动时写出的 `~/Library/Application Support/MagicBox/alfred.json`。
- 安装：`scripts/install.sh` 到 `/Applications`；工作流：`python3 scripts/make-alfred-workflow.py` 后双击导入。
- 未选：Alfred 免费版自定义搜索（要逐条手动配置）。
