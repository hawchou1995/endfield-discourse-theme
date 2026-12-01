# Endfield Frontier Archive（塔卫二前线档案站）

可独立安装的 Discourse 主题：界面基线与原生交互来自 Discourse 官方 Horizon 主题，在其上叠加一层终末地档案站视觉。
**非官方社区主题**，与 Hypergryph、Gryphline、Discourse 均无隶属关系；不复制官方标志、字体、原画或外链媒体。

上游基线：`discourse/discourse` 提交 `d452f325649fb2daae49cdc103180b10a3bd0f14`（`v2026.11.0`）的 `themes/horizon` 子树，导出件 SHA256 `AA6CF16794F2D76E2C1D1526B074620B0165ADF69C4A7D8DF2C542E7C0F22A0D`（124 路径）。上游 `LICENSE`（MIT，Copyright (c) Design Team）原样保留。

## 安装

管理员 → 站点设置 → 外观 → 主题 → 安装 → **从 Git 仓库导入**，填仓库地址与发布分支，然后设为默认或供用户选择。

- 必须走 Git 导入：`about.json` 的 `assets` / `modifiers` / `theme_site_settings` 只在 `RemoteTheme` 流程生效。`assets/endfield-survey.svg` 由该流程上传并以 `$endfield_survey` 注入主题 SCSS；本地 zip 导入时工程图自动隐藏，SCSS 不会编译失败。
- 最低版本 `2026.11.0` 的实际语义（`Theme#supported?` → `Discourse.has_needed_version?`，即 `Gem::Version.new(current) >= Gem::Version.new(needed)`）：**等于 `2026.11.0` 仍受支持**，只有更低版本才被自动停用；该判断仅对带 `remote_theme` 元数据的 Git 导入生效。
- 新装默认配色：`about.json` 里 `Endfield Archive`、`Endfield Archive Dark` 排在最前，`RemoteTheme` 在新建主题时取 `ordered_schemes` 的首个浅色与首个深色作为主题默认（`remote_theme.rb` 的 `update_theme_color_schemes`），因此新装即档案站配色。**已存在**的主题不会被改写配色，需管理员在主题设置里手动选 `Endfield Archive` / `Endfield Archive Dark`。

## 两种首页横幅

主题不会同时给出两个主横幅，只会有一个：

1. **核心欢迎横幅开启**（`enable_welcome_banner`，站点级）：核心渲染自带的标题、说明与搜索框，主题不重复渲染入口，只在 `.welcome-banner__wrap` 表面层加档案站气质——换掉下边框色、加一条 3px 酸黄状态条，大屏（≥1200px）再加一个压到内容层之下的原创工程图水印。不改文案、不加第二个标题或区域、不动搜索控件。
2. **核心欢迎横幅关闭**：主题渲染自己的入口档案头 `.endfield-archive-banner`，只在**站点首页**（`discovery.` + `defaultHomepage()`）出现，标题 `Talos-II Frontier Archive` / `塔卫二前线档案站`。

第 2 种还受主题设置 `endfield_archive_banner`（默认开）控制。判定"核心横幅是否已占据本页"照抄固定提交的 `welcome-banner.gjs`（`shouldDisplay = enable_welcome_banner && matchesLocation && displayForRoute`，而 `application.gjs:74,111` 无条件渲染两个位置，故 `matchesLocation` 恒真）。`welcome_banner_page_visibility = all_pages` 时保守视作核心已占位，不复刻核心内部排除名单。

主题不强制 `enable_welcome_banner`，站点侧开关仍是唯一的横幅选择器。

## 设置

| 设置 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `topic_card_high_context` | bool | `true` | 上游设置：话题卡片显示标签、摘要、已解决、指派人、票数 |
| `endfield_archive_banner` | bool | `true` | 核心横幅关闭时，在首页显示档案站入口 |

`theme_site_settings` 保留 `search_experience: search_field`（上游行为，`themeable: true`，可撤销）。

## 视觉与实现边界

- 配色：酸黄 `#FBFB45` 只用于状态、当前项与入口区段签，配深字 `#17170C`；正文与链接颜色来自配色自身。强调底文字仅在 `Endfield Archive Dark`（`secondary = 17181A`）内改为深字 `#101210`，其余配色（含 Horizon/Marigold 等）保持上游白字。
- 令牌 `scss/endfield-tokens.scss`：表面、墨色与分隔线一律引用核心 CSS 变量 `--primary` / `--secondary` / `--tertiary`，混合由 `color-mix()` 现算，因此浏览器切换深色时跟着核心变量走，深浅共用一份定义；分隔线为正文墨色的 16% / 38% 淡混合；`:focus-visible` 用零特异性 `:where()`，深色描边 + 酸黄外圈，不覆盖核心焦点样式。系统用例会取 `.endfield-archive-banner__title` 的真实计算色向上合成，断言深色档案头比浅色暗且两态文字都 ≥ 4.5:1。
- 表面 `scss/endfield-surfaces.scss`：只改边框、分隔线、等宽编号与长标题换行；侧栏当前项与导航当前项用「深色描边 + 酸黄短线」双层标记，深浅配色都可见；不改阅读顺序、编辑器控件与导航路径。
- 入口 `scss/endfield-archive.scss` + `components/endfield-archive-banner.gjs`：切角贴在最底层（`z-index: 0`），内容层在其上，键盘焦点环不会被切角覆盖；≤768px 收窄、≤390px 移除工程图，320px 无横向滚动。
- 组件使用严格模板，`i18n` 来自 `discourse-i18n`，文案键经 `themePrefix`；`scss/endfield-survey.svg` 为原创手绘 SVG（无脚本、无外部引用、无位图），以 `mask-image` 使用。

## 已知限制

1. 默认站点（核心横幅开启）只会看到核心横幅的档案站表面，不会看到独立入口档案头；需要独立档案头就关闭核心 `enable_welcome_banner`。
2. 若核心把 `--accent-text-color` 的编译结果烘焙成默认配色的值，深色配色的深字覆盖会退回上游白字；这是纯样式回退，不影响功能。
3. `modifiers.svg_icons` 含 `fire`，固定提交的核心 sprite 未定义该图标；不影响安装，仅热门徽标缺图标。
4. 上游 Horizon 子树以 CRLF 存储，`git diff --check` 需配合 `git -c core.whitespace=cr-at-eol`。
5. 未在真实 Discourse 实例、RSpec 或前端构建中验证；对比度为构建期计算值（正文/次要/链接在两种配色下均 ≥4.5:1）。
