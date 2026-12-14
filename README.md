# QINGJU Frontier Archive

QINGJU 社区主题，以 [Discourse Horizon](https://github.com/discourse/discourse/tree/d452f325649fb2daae49cdc103180b10a3bd0f14/themes/horizon) 为界面基线，并采用 [Endspace](https://github.com/cloud-oc/endspace/tree/theme) 的卡片与表面视觉语言。

- 版本：`1.1.2`；最低 Discourse 版本：`2026.11.0`。
- 上游基线：Discourse `v2026.11.0` 的 `themes/horizon`。
- Horizon 以 MIT 许可发布；其许可文件随主题保留。
- 非官方社区主题，与 Hypergryph、Gryphline、Discourse 均无隶属关系。

## 安装

在 Discourse 管理后台的“外观 → 主题”中导入本主题。主题配色为 `Endfield Archive`、`Endfield Archive Dark`；已有主题可在主题设置中选择配色。主题自带菜单显示为 `QINGJU Archive`。

## 首页

升级后主题不再注入档案站横幅。关闭 Discourse 原生欢迎横幅开关时，公告下方直接显示话题导航；无需重新安装主题。

## 设置

| 设置 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `topic_card_high_context` | bool | `true` | 在话题卡片上显示标签、摘要、已解决状态、指派用户和投票数，并启用档案站卡片结构 |

搜索使用 Discourse 原生控件，主题设置保留 `search_experience: search_field`。

## 视觉

- 话题卡片不显示 `image_url` 封面缩略图；头像、标题、标签、摘要与统计保持显示。悬停或键盘聚焦时，正文区域显示酸黄强调色。
- 桌面侧栏收起为 `5rem`，悬停或键盘聚焦时展开至 `16rem`；管理后台保持原生宽度。
- 键盘焦点环使用零特异性的 `:where(...)` 规则。
- 启用 `prefers-reduced-motion: reduce` 时关闭过渡和动画。
