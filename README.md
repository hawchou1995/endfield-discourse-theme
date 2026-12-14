# QINGJU Frontier Archive（塔卫二前线档案站）

可独立安装的 Discourse 主题。界面基线与原生交互来自 Discourse 官方 Horizon 主题，卡片与表面的视觉语言改造自 Endspace（原版：<https://github.com/cloud-oc/endspace/tree/theme>）。

- 主题版本 `1.1.1`；最低 Discourse 版本 `2026.11.0`（等于该版本仍受支持，只有更低版本才被停用）。
- 基于 `discourse` 提交 `d452f325649fb2daae49cdc103180b10a3bd0f14`（`v2026.11.0`）的 `themes/horizon` 子树。
- 上游 Horizon 以 MIT 许可发布（Copyright (c) Design Team），许可文件原样保留。
- 非官方社区主题，与 Hypergryph、Gryphline、Discourse 均无隶属关系。

## 安装

1. 管理员 → 站点设置 → 外观 → 主题 → 安装 → **从 Git 仓库导入**，填仓库地址与发布分支，然后设为默认主题或供用户选择。
2. 推荐从 Git 导入，便于后续更新：`about.json` 的 `assets` / `modifiers` / `theme_site_settings` 只在 `RemoteTheme` 流程生效。
3. 新装主题默认取 `Endfield Archive` / `Endfield Archive Dark` 两套配色；主题自有的配色选择菜单里显示为 `QINGJU Archive` / `QINGJU Archive Dark`，而后台原生的颜色设置列表仍可能显示数据库原键名 `Endfield Archive` / `Endfield Archive Dark`。已存在的主题需管理员在主题设置里手动选。配色与设置键的内部名字保持旧名，改名会让升级后的主题认不出用户已选的配色。

## 首页横幅

- **核心欢迎横幅开启**（`enable_welcome_banner`，站点级，默认开）：核心渲染标题、说明与搜索框，主题只在其表面加档案站气质——边框、酸黄状态条，以及 `QINGJU` 大字重水印与网格。
- **核心欢迎横幅关闭**：主题渲染自己的入口档案头，只在站点首页出现，标题 `Talos-II Frontier Archive` / `塔卫二前线档案站`，同样带 `QINGJU` 大字重水印与网格。
- 第 2 种另受主题设置 `endfield_archive_banner`（默认开）控制；两种横幅不会同时出现。
- 只换可见字样：类名、主题设置键与配色库名都沿用 `endfield` / `Endfield` 前缀。

## 设置

| 设置 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `topic_card_high_context` | bool | `true` | 上游设置：卡片显示标签、摘要、已解决、指派人、票数，并启用档案站卡片结构 |
| `endfield_archive_banner` | bool | `true` | 核心横幅关闭时，在首页显示档案站入口 |

搜索保持核心原样：`theme_site_settings` 只保留 `search_experience: search_field`，主题不替换、不改写搜索控件。

## 视觉

- 话题卡片：只出文字，不渲染话题 `image_url` 的封面缩略图；头像、标题、标签、摘要与统计照旧。悬停或键盘聚焦时，正文区自左向右扫入酸黄 `#FBFB45` 底，顶部出现 6px 黑边，对角出现定位角标，正文与标题链接（含已访问状态）统一转深色。
- 桌面侧栏：收起为 `5rem` 窄轨，悬停或键盘聚焦展开到 `16rem`；左缘贴视口，主内容左侧已为展开宽度预留 `16rem` 净空，展开时不再挤动中栏。管理后台不套图标轨，保持原生常宽；后台侧栏链接的底色与文字成对锁定，避免与更强的配色覆盖撞成同色。
- 键盘：焦点环用零特异性 `:where(...)`，卡片 `overflow: visible`，焦点环与角标不会被裁切。
- 低动效：`prefers-reduced-motion: reduce` 下所有过渡关闭，直接到终态。
