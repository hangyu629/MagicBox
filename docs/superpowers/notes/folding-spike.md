# 折叠实验结论（TextKit 2）

做法：`NSTextContentStorageDelegate.textContentManager(_:shouldEnumerate:options:)` 对隐藏段落返回 false。
切换后需在编辑事务里对 `textStorage` 标记 `.editedAttributes`，再 `invalidateLayout` 并 `layoutViewport()`。

| 项目 | 结果 |
|---|---|
| 隐藏后滚动正常 | 通过 |
| 光标上下移动跳过隐藏行 | 通过 |
| 全选复制含隐藏内容 | 通过（需用 `writablePasteboardTypes`） |
| 展开后布局恢复 | 通过 |
| 1 MB 下折叠耗时 | 约 37 ms，展开约 2 ms |

任务 6 必须处理：光标**左右**移动会进入隐藏区间，需要在选区变化时跳过。
