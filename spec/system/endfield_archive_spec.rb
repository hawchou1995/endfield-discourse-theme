# frozen_string_literal: true

# 「塔卫二前线档案站」首页入口与 Endspace 话题卡片的回归用例。
#
# 依据 discourse v2026.11.0（d452f325649fb2daae49cdc103180b10a3bd0f14）源码：
# - spec/support/helpers.rb 的 upload_theme(set_theme_as_default: true) 内部调用
#   Theme#set_default!（app/models/theme.rb:422-430）写入 SiteSetting.default_theme_id，
#   因此上传后即为站点默认主题，全程不需要、也不启用核心自带的 Horizon。
# - frontend/discourse/app/components/discovery/layout.gjs:58 的公开出口
#   discovery-list-controls-above 是本主题入口的挂载点，只在发现页布局出现。
# - spec/support/system/driver.rb:37 用示例元数据 mobile: 选择移动驱动（390×664 视口、
#   移动 UA），rails_helper.rb:231 按 metadata 注册驱动；小屏用例因此打 :mobile 标记，
#   而不是只把桌面视口缩窄。
# - spec/support/system/driver.rb:60 把示例元数据 color_scheme 传给驱动；
#   app/helpers/application_helper.rb:1139 在未强制配色时以 (prefers-color-scheme: dark)
#   选中暗色样式表，:1269-1277 输出 link.light-scheme / link.dark-scheme 与 data-scheme-id。
#   两版驱动在用例内的 API 不同：v2026.11.0 是 page.driver.with_playwright_page，
#   最新 latest 是 MiniCapybaraDriver::CDPDriver#with_browser_page。本文件的用例一律走
#   下面的 with_theme_browser 辅助（按驱动能力选 API），再 emulate_media(colorScheme:) 切换。
# - config/site_settings.yml:4323 enable_welcome_banner 默认 true，
#   welcome_banner_page_visibility 默认 top_menu_pages，top_menu 默认含 latest，
#   因此核心欢迎横幅（frontend/.../welcome-banner.gjs:341 的 .welcome-banner）默认就占住
#   首页入口位；主题入口此时必须让位（fallback 不重复）。
#   enable_welcome_banner 同时是 themeable 设置（config/site_settings.yml:4326），
#   lib/site_setting_extension.rb:753 不允许直接赋值 SiteSetting，本文件用下面的
#   set_welcome_banner 走 Themes::ThemeSiteSettingManager 写入。
# - 高信息卡片：模板 javascripts/discourse/components/card/high-context-topic-card.gjs 渲染
#   .topic-list-item.--high-context > td.hc-topic-card，正文包在 .ef-card-body 里，标题仍是
#   原生 .hc-topic-card__title.raw-topic-link；封面读 @topic.image_url，该字段来自
#   app/serializers/listable_topic_serializer.rb 的 attributes :image_url（Topic#image_url(enqueue_if_missing:)），
#   没有配图的话题不会带上它。
# - spec/fabricators/upload_fabricator.rb 的 :image_upload 工厂依赖测试机装有 ImageMagick
#   才能生成可解码位图。封面用例因此不用工厂位图，改挂站点自带真实图片
#   public/images/bubbles-bg.png（v2026.11.0 与最新 latest 两版都有这张文件），
#   由核心按真实文件下发，naturalWidth / naturalHeight 才是真的解码结果。
# - 悬停、焦点与等待都用真实浏览器输入与终态轮询：悬停走 locator.hover、指针复位走
#   browser.mouse.move(0, 0)；CDP 侧没有 locator.focus 与 wait_for_function，原生聚焦统一用
#   page.execute_script('document.querySelector(...).focus()') 打真实 focus 事件（不改任何状态类）；
#   动画终态一律用核心的 wait_for(timeout: 5) { page.evaluate_script(...JS 布尔...) } 轮询到 true，
#   不用 sleep 猜时间，也不在等待里嵌套调用驱动。
#
# 登录用户直接 /new-topic 发帖已由 spec/system/core_features_spec.rb 的
# "creates a new topic" 覆盖，本文件只做互补断言。
RSpec.describe "Endfield Frontier Archive theme" do
  let!(:theme) { upload_theme }
  let(:topic_page) { PageObjects::Pages::Topic.new }

  fab!(:category) { Fabricate(:category, name: "勘测记录") }
  fab!(:topic) { Fabricate(:topic_with_op, category: category, title: "塔卫二勘测日志：四号站外环结构复核与第三批补给清单") }
  # 首屏需要多条真实话题：卡片高度、中文长标题换行与封面留白都要用真数据才测得出来。
  fab!(:storm_log) do
    Fabricate(:topic_with_op, category: category, title: "外环磁暴窗口期：三号中继站临时断电与恢复记录")
  end
  fab!(:supply_log) { Fabricate(:topic_with_op, category: category, title: "北岸升降机导轨磨损测量报告（第二次复测）") }
  fab!(:humidity_log) do
    Fabricate(:topic_with_op, category: category, title: "档案库恒湿机组更换滤芯后的连续七十二小时记录")
  end

  before do
    SiteSetting.default_locale = "zh_CN"
    # 明确绑定主题自带的两套配色，避免落到站点默认配色上让颜色断言语义失真。
    theme.update!(
      color_scheme_id: theme.color_schemes.find_by!(name: "Endfield Archive").id,
      dark_color_scheme_id: theme.color_schemes.find_by!(name: "Endfield Archive Dark").id,
    )
  end

  describe "for anonymous visitors" do
    before { set_welcome_banner(false) }

    it "shows the archive banner above the topic list on the homepage" do
      visit "/"

      expect(page).to have_css(".endfield-archive-banner", visible: true)
      expect(page).to have_css(".endfield-archive-banner__title", text: "塔卫二前线档案站", visible: true)
      # 入口是纯展示区域，不伪装成按钮，也不抢键盘焦点。
      expect(page).to have_no_css(".endfield-archive-banner a, .endfield-archive-banner button")
      expect(page).to have_css(".topic-list-item", visible: :all)

      capture_if_requested("home", width: 1440, height: 900)
    end

    it "never overlaps the topic list with the archive banner" do
      visit "/"
      expect(page).to have_css(".topic-list-item", visible: :all)

      layout = banner_layout
      expect(layout["bannerHeight"]).to be_positive
      expect(layout["bannerBottom"]).to be <= layout["firstTopicTop"]
      expect(layout["firstTopicTop"]).to be < layout["viewportHeight"]
    end

    it "does not show the archive banner on a topic page" do
      topic_page.visit_topic(topic)

      expect(topic_page).to have_topic_title(topic.title)
      expect(page).to have_no_css(".endfield-archive-banner")
    end

    describe "Endspace topic cards" do
      before do
        # 卡片布局由主题设置决定；显式打开，避免默认值变化让断言语义漂移。
        theme.update_setting(:topic_card_high_context, true)
        theme.save!
      end

      it "keeps the card shell square with a 6px top rule that only shows when hot" do
        visit "/"

        expect(page).to have_css(
          ".topic-list-item.--high-context td.hc-topic-card .ef-card-body",
          visible: :all,
        )
        expect(page).to have_css(
          ".ef-card-body .hc-topic-card__title.raw-topic-link",
          visible: true,
        )

        shell = card_shell_metrics
        # 直角：卡片外壳和正文单元格都不留圆角，与 Endspace 的工业方框一致。
        expect(shell["itemRadius"]).to eq("0px")
        expect(shell["cardRadius"]).to eq("0px")

        # 6px 黑顶边静息隐形，hot 态显形；尺寸与底色本身就是契约。
        rule = pseudo_style(card_body_selector, "::after")
        expect(rule["content"]).not_to eq("none")
        expect(rule["height"]).to eq("6px")
        expect(rule["opacity"]).to eq("0")

        # 四条真实中文标题都在首屏列表里，长标题不撑出横向滚动。
        expect(shell["titles"]).to include(
          topic.title,
          storm_log.title,
          supply_log.title,
          humidity_log.title,
        )
        expect(shell["scrollWidth"]).to be <= shell["clientWidth"]

        capture_if_requested("home", width: 1440, height: 900)
      end

      it "does not reserve a cover box for a topic without an image" do
        visit "/"
        expect(page).to have_css(card_body_selector, visible: :all)

        shell = card_shell_metrics
        # 这批测试数据都是纯文字话题：没有配图就不该出现空封面块占位。
        expect(shell["coverCount"]).to eq(0)
        # 通用不变量：无论有没有图，都不能出现"有封面框却没有图"或"高度为 0"的封面。
        expect(shell["emptyCovers"]).to eq(0)
        expect(shell["cardCount"]).to be >= 4
      end

      it "reveals the acid-yellow sash on hover and on native title focus, then retracts" do
        visit "/"
        expect(page).to have_css(card_body_selector, visible: :all)

        at_rest = pseudo_style(card_body_selector, "::before")
        expect(scale_x(at_rest["transform"])).to be_within(0.01).of(0)
        expect(at_rest["backgroundColor"]).to include("251, 251, 69")
        expect(pseudo_style(card_cell_selector, "::before")["opacity"]).to eq("0")

        # 真实鼠标悬停：黄底扫入后停在全宽。
        hover_first_card
        wait_for_sash_scale(1)
        expect(scale_x(pseudo_style(card_body_selector, "::before")["transform"])).to be_within(
          0.01,
        ).of(1)
        expect(pseudo_style(card_cell_selector, "::before")["opacity"]).to eq("1")
        expect(pseudo_style(card_body_selector, "::after")["opacity"]).to eq("1")

        capture_if_requested(
          "home-hover",
          width: 1440,
          height: 900,
          hover: card_body_selector,
          settle_card: 1,
        )

        # 鼠标移出列表，扫入层退回 0，证明这条断言来自真实指针位置而不是类名。
        park_mouse
        wait_for_sash_scale(0)
        expect(scale_x(pseudo_style(card_body_selector, "::before")["transform"])).to be_within(
          0.01,
        ).of(0)
        expect(pseudo_style(card_body_selector, "::after")["opacity"]).to eq("0")

        # 原生标题链接拿到焦点时同样给出反馈，且不依赖指针。
        focus_first_card_title
        wait_for_sash_scale(1)
        active = active_element_state
        expect(active["tag"]).to eq("A")
        expect(active["insideCard"]).to be(true)
        expect(scale_x(pseudo_style(card_body_selector, "::before")["transform"])).to be_within(
          0.01,
        ).of(1)
        expect(pseudo_style(card_cell_selector, "::before")["opacity"]).to eq("1")
        expect(pseudo_style(card_body_selector, "::after")["opacity"]).to eq("1")

        # 收尾：焦点移走后反馈必须完全退干净，不给下一个用例留残留状态。
        blur_active_element
        wait_for_sash_scale(0)
        expect(scale_x(pseudo_style(card_body_selector, "::before")["transform"])).to be_within(
          0.01,
        ).of(0)
        expect(pseudo_style(card_cell_selector, "::before")["opacity"]).to eq("0")
        expect(pseudo_style(card_body_selector, "::after")["opacity"]).to eq("0")
        expect(active_element_state["insideCard"]).to be(false)
      end

      context "when a topic carries a cover image" do
        # 站点自带真实图片（v2026.11.0 与最新 latest 的 public/images 都有这张）：
        # WebMock 拦下的位图没有真实字节，解码后 naturalWidth/Height 恒为 0，
        # 因此封面用例不伪造 DOM，也不依赖 ImageMagick，而是挂一张核心能真下发的图片。
        fab!(:cover_upload) do
          Fabricate(:upload, url: "/images/bubbles-bg.png", original_filename: "bubbles-bg.png")
        end
        fab!(:illustrated_topic) do
          created = Fabricate(:topic_with_op, category: category, title: "旧城剖面图归档：外墙夹层与通风井实测")
          # Topic#image_url 是 getter（topic.rb 里读 image_upload），不是可写字段；
          # 这里挂真实上传，让核心自己算出 image_url 并下发，形态与生产一致。
          created.update!(image_upload: cover_upload)
          created
        end

        it "renders the native topic image as a 16:9 cover" do
          visit "/"

          expect(page).to have_css(
            ".topic-list-item.--high-context .hc-topic-card__cover",
            visible: :all,
          )
          # 封面走懒加载：先把它真的滚进视口，再等位图解码完成，
          # 免得"没进视口所以没加载"被当成解码失败。
          page.execute_script(<<~JS)
            (() => {
              const cover = document.querySelector(".hc-topic-card__cover");
              if (cover) cover.scrollIntoView({ block: "center" });
            })()
          JS
          wait_for_cover_image

          cover = cover_metrics
          expect(cover["coverCount"]).to be_positive
          # 不比对文件名：核心可能改写或优化地址，只要求是站点真实地址且位图真的解码了。
          expect(cover["src"]).to match(%r{\Ahttps?://})
          expect(cover["naturalWidth"]).to be_positive
          expect(cover["naturalHeight"]).to be_positive
          expect(cover["display"]).not_to eq("none")
          expect(cover["ratio"]).to be_within(0.05).of(16.0 / 9.0)

          capture_if_requested("cover", width: 1440, height: 900)
        end
      end
    end
  end

  describe "on a mobile device", :mobile do
    before { set_welcome_banner(false) }

    it "keeps the topic list on the first screen at 390x844" do
      resize_window(width: 390, height: 844) do
        visit "/"

        expect(page).to have_css(".endfield-archive-banner", visible: true)
        expect(page).to have_css(".topic-list-item", visible: :all)

        layout = banner_layout
        expect(layout["scrollWidth"]).to be <= layout["clientWidth"]
        expect(layout["bannerBottom"]).to be <= layout["firstTopicTop"]
        expect(layout["firstTopicTop"]).to be < layout["viewportHeight"]

        capture_if_requested("home", width: 390, height: 844)
      end
    end

    it "does not scroll horizontally at 320px" do
      resize_window(width: 320, height: 844) do
        visit "/"

        expect(page).to have_css(".endfield-archive-banner", visible: true)
        expect(page).to have_css(".topic-list-item", visible: :all)

        layout = banner_layout
        expect(layout["scrollWidth"]).to be <= layout["clientWidth"]
      end
    end

    it "keeps the keyboard focus target clear of the archive banner" do
      resize_window(width: 390, height: 844) do
        visit "/"
        expect(page).to have_css(".endfield-archive-banner", visible: true)

        page.send_keys(:tab)
        focus = focused_element

        expect(focus).to be_present
        expect(focus["insideBanner"]).to be(false)
        expect(focus["covered"]).to be(false)
      end
    end

    describe "Endspace topic cards" do
      before do
        theme.update_setting(:topic_card_high_context, true)
        theme.save!
      end

      it "keeps the card square with a visible top rule at 390x844" do
        resize_window(width: 390, height: 844) do
          visit "/"

          expect(page).to have_css(
            ".topic-list-item.--high-context td.hc-topic-card",
            visible: :all,
          )

          shell = card_shell_metrics
          expect(shell["itemRadius"]).to eq("0px")
          expect(shell["cardRadius"]).to eq("0px")
          expect(pseudo_style(card_body_selector, "::after")["height"]).to eq("6px")
          # 长中文标题在小屏也不许撑出横向滚动。
          expect(shell["scrollWidth"]).to be <= shell["clientWidth"]
        end
      end
    end

    describe "with the core welcome banner enabled" do
      before { set_welcome_banner(true) }

      it "leaves the mobile entry to the core welcome banner only" do
        resize_window(width: 390, height: 844) do
          visit "/"

          expect(page).to have_css(".welcome-banner", visible: true)
          expect(page).to have_no_css(".endfield-archive-banner")
          expect(page).to have_css(".topic-list-item", visible: :all)

          capture_if_requested("mobile-core", width: 390, height: 844)
        end
      end
    end
  end

  describe "for a signed-in member" do
    fab!(:user) { Fabricate(:user, refresh_auto_groups: true) }

    before do
      set_welcome_banner(false)
      sign_in(user)
    end

    it "keeps the native sidebar next to the archive banner on the homepage" do
      visit "/"

      expect(page).to have_css(".endfield-archive-banner", visible: true)
      expect(page).to have_css("#sidebar-section-content-categories", visible: :all)
      expect(page).to have_css(".topic-list-item", visible: :all)
    end

    it "expands the sidebar on hover without squeezing the topic column" do
      theme.update_setting(:topic_card_high_context, true)
      theme.save!

      resize_window(width: 1440, height: 900) do
        visit "/"

        expect(page).to have_css(sidebar_selector, visible: true)
        expect(page).to have_css(".topic-list-item.--high-context", visible: :all)

        collapsed = layout_metrics
        expect(collapsed["sidebar"]).to be_present
        expect(collapsed["sidebar"]["width"]).to be_positive
        expect(collapsed["visibleSidebarLinks"]).to be_positive
        expect(collapsed["list"]["width"]).to be_positive

        hover_sidebar_link
        wait_for_sidebar_expanded(collapsed["sidebar"]["width"])

        expanded = layout_metrics
        # 侧栏真的展开了：宽度至少比收起态多 90px。
        expect(expanded["sidebar"]["width"]).to be >= collapsed["sidebar"]["width"] + 90
        # 展开只覆盖在内容之上，不许把中栏挤动一像素。
        expect(expanded["list"]["left"]).to eq(collapsed["list"]["left"])
        expect(expanded["list"]["width"]).to eq(collapsed["list"]["width"])
        expect(expanded["wrapper"]["left"]).to eq(collapsed["wrapper"]["left"])
        expect(expanded["scrollWidth"]).to be <= expanded["clientWidth"]

        capture_if_requested(
          "sidebar-expanded",
          width: 1440,
          height: 900,
          hover: sidebar_link_selector,
        )
      end
    end
  end

  it "leaves the homepage entry to the core welcome banner when it is enabled" do
    set_welcome_banner(true)

    visit "/"

    expect(page).to have_css(".welcome-banner", visible: true)
    expect(page).to have_no_css(".endfield-archive-banner")

    capture_if_requested("home-core", width: 1440, height: 900)
  end

  it "hides the archive banner when the endfield_archive_banner setting is off" do
    set_welcome_banner(false)
    theme.update_setting(:endfield_archive_banner, false)
    theme.save!

    visit "/"

    expect(page).to have_css(".topic-list-item", visible: :all)
    expect(page).to have_no_css(".endfield-archive-banner")
  end

  describe "color palettes" do
    before { set_welcome_banner(false) }

    it "serves both palettes and keeps body text above 4.5:1" do
      light_scheme = theme.color_schemes.find_by!(name: "Endfield Archive")
      dark_scheme = theme.color_schemes.find_by!(name: "Endfield Archive Dark")

      visit "/"
      expect(page).to have_css(
        "link.light-scheme[data-scheme-id='#{light_scheme.id}']",
        visible: false,
      )
      expect(page).to have_css(".topic-list-item", visible: :all)

      light = rendered_luminances
      expect(contrast_ratio(light)).to be >= 4.5

      # 两版驱动的统一入口：CDP 走 with_browser_page，v2026.11.0 走 with_playwright_page。
      with_theme_browser { |browser| browser.emulate_media(colorScheme: "dark") }
      page.refresh

      expect(page).to have_css(
        "link.dark-scheme[data-scheme-id='#{dark_scheme.id}']",
        visible: false,
      )
      expect(page).to have_css(".topic-list-item", visible: :all)

      dark = rendered_luminances
      expect(dark["background"]).not_to be_within(0.001).of(light["background"])
      expect(contrast_ratio(dark)).to be >= 4.5

      capture_if_requested("home", width: 1440, height: 900)
    end

    it "composites the archive banner title over a palette-driven surface" do
      visit "/"
      expect(page).to have_css(".endfield-archive-banner__title", visible: true)

      light = archive_banner_title_sample
      # 令牌必须解析成真实颜色：--ef-surface 取不到值时，计算值会退化成 transparent，
      # 档案头就会露出页面底色。
      expect(light["bannerBackground"]).not_to include("rgba(0, 0, 0, 0)")
      expect((light["bannerBackgroundLuminance"] - light["background"]).abs).to be <= 0.02
      expect(contrast_ratio(light)).to be >= 4.5

      with_theme_browser { |browser| browser.emulate_media(colorScheme: "dark") }
      page.refresh

      expect(page).to have_css(".endfield-archive-banner__title", visible: true)

      dark = archive_banner_title_sample
      expect(dark["bannerBackground"]).not_to include("rgba(0, 0, 0, 0)")
      expect((dark["bannerBackgroundLuminance"] - dark["background"]).abs).to be <= 0.02
      expect(contrast_ratio(dark)).to be >= 4.5

      # 深色档案头必须比浅色暗，且两者差别足够明显：只跟着核心变量走的表面才做得到。
      expect(dark["background"]).to be < light["background"]
      expect((light["background"] - dark["background"]).abs).to be >= 0.2
      channel_delta =
        light["backgroundRgb"].zip(dark["backgroundRgb"]).map { |a, b| (a - b).abs }.max
      expect(channel_delta).to be >= 0x40
    end
  end

  # —— Endspace 卡片的选择器与实测工具 ——

  def card_cell_selector
    ".topic-list-item.--high-context td.hc-topic-card"
  end

  def card_body_selector
    "#{card_cell_selector} > .ef-card-body"
  end

  def card_title_selector
    "#{card_cell_selector} .hc-topic-card__title a, #{card_cell_selector} a.hc-topic-card__title"
  end

  # 浏览器句柄统一入口：v2026.11.0 的驱动暴露 with_playwright_page，最新 latest 的
  # MiniCapybaraDriver::CDPDriver 只暴露 with_browser_page。两者都支持
  # browser.mouse.move(0, 0)、locator(selector).first.hover、emulate_media(colorScheme:)
  # 与 set_viewport_size，所以按驱动能力选 API，用例内不再出现具体驱动名。
  def theme_browser_api
    driver = page.driver
    if driver.respond_to?(:with_browser_page)
      :cdp
    elsif driver.respond_to?(:with_playwright_page)
      :playwright
    else
      raise "当前驱动既没有 with_browser_page 也没有 with_playwright_page：#{driver.class}"
    end
  end

  def with_theme_browser(&block)
    driver = page.driver
    if theme_browser_api == :cdp
      driver.with_browser_page(&block)
    else
      driver.with_playwright_page(&block)
    end
  end

  # 真实鼠标悬停：浏览器会把元素滚进视口并派发真正的指针事件，
  # 因此断言的是 :hover 生效后的计算样式，而不是被脚本改过的类名。
  def hover_first_card
    with_theme_browser { |browser| browser.locator(card_body_selector).first.hover }
  end

  def sidebar_selector
    "#main-outlet-wrapper .sidebar-wrapper"
  end

  def sidebar_link_selector
    "#{sidebar_selector} .sidebar-section-link"
  end

  # 侧栏的真实可见链接：收起态只露图标、展开态才带文字，两种状态都算"看得见"。
  def hover_sidebar_link
    with_theme_browser { |browser| browser.locator(sidebar_link_selector).first.hover }
  end

  # 展开本身是过渡：轮询到侧栏宽度真的比收起态宽出至少 90px 才返回，不 sleep 猜时间。
  def wait_for_sidebar_expanded(collapsed_width, timeout: 5)
    wait_for(timeout: timeout) { page.evaluate_script(<<~JS) }
        (() => {
          const sidebar = document.querySelector(#{sidebar_selector.to_json});
          if (!sidebar) return false;
          return sidebar.getBoundingClientRect().width >= #{collapsed_width.to_i + 90};
        })()
      JS
  end

  # 原生焦点：直接在真实标题链接上调用 focus()，浏览器自己派发 focus 事件、走 :focus-within
  # 分支。CDP 驱动的 locator 没有 focus，因此统一用 execute_script；只聚焦，不改任何状态类。
  def focus_first_card_title
    page.execute_script(<<~JS)
      (() => {
        const title = document.querySelector(#{card_title_selector.to_json});
        if (title) title.focus();
      })()
    JS
  end

  # 把指针挪出列表，避免上一个用例或截图流程的悬停残留污染画面。
  def park_mouse
    with_theme_browser { |browser| browser.mouse.move(0, 0) }
  end

  def blur_active_element
    page.execute_script("document.activeElement && document.activeElement.blur()")
  end

  # 黄底扫入与 6px 黑顶边都是 300ms 过渡：轮询到两者都落到终态
  # （黄层 scaleX 到位、顶边 opacity 到位）才返回，不写 sleep 猜时间。
  # 等待只用 Capybara 的 wait_for + evaluate_script，块里不再嵌套打开驱动。
  def wait_for_sash_scale(scale, timeout: 5)
    wait_for(timeout: timeout) { page.evaluate_script(<<~JS) }
        (() => {
          const body = document.querySelector(#{card_body_selector.to_json});
          if (!body) return true;
          const target = #{scale.to_f};
          const sash = getComputedStyle(body, "::before").transform;
          if (sash && sash !== "none") {
            const current = parseFloat(sash.slice(sash.indexOf("(") + 1).split(",")[0]);
            if (Math.abs(current - target) >= 0.01) return false;
          }
          const bar = parseFloat(getComputedStyle(body, "::after").opacity);
          const expected = target > 0.5 ? 1 : 0;
          return Math.abs(bar - expected) < 0.01;
        })()
      JS
  end

  # 一次取回卡片外壳的盒子、圆角与封面情况。
  def card_shell_metrics
    page.evaluate_script(<<~JS)
      (() => {
        const item = document.querySelector(".topic-list-item.--high-context");
        const cell = document.querySelector(#{card_cell_selector.to_json});
        const radius = (element) =>
          element ? getComputedStyle(element).borderTopLeftRadius : null;
        const covers = Array.from(document.querySelectorAll(".hc-topic-card__cover"));
        const emptyCovers = covers.filter(
          (cover) => !cover.querySelector("img") || cover.getBoundingClientRect().height < 1,
        ).length;
        const root = document.documentElement;
        return {
          itemRadius: radius(item),
          cardRadius: radius(cell),
          cardCount: document.querySelectorAll(".topic-list-item.--high-context").length,
          coverCount: covers.length,
          emptyCovers: emptyCovers,
          titles: Array.from(document.querySelectorAll(".hc-topic-card__title")).map((element) =>
            element.textContent.trim(),
          ),
          scrollWidth: root.scrollWidth,
          clientWidth: root.clientWidth,
        };
      })()
    JS
  end

  # 封面盒子：是否真有图、是否被 onerror 隐藏、宽高比与真实像素。
  def cover_metrics
    page.evaluate_script(<<~JS)
      (() => {
        const covers = Array.from(document.querySelectorAll(".hc-topic-card__cover"));
        const cover = covers[0] || null;
        const image = cover ? cover.querySelector("img") : null;
        const box = cover ? cover.getBoundingClientRect() : null;
        return {
          coverCount: covers.length,
          src: image ? image.currentSrc || image.getAttribute("src") : null,
          naturalWidth: image ? image.naturalWidth : 0,
          naturalHeight: image ? image.naturalHeight : 0,
          broken: cover ? cover.classList.contains("--broken") : null,
          display: cover ? getComputedStyle(cover).display : null,
          ratio: box && box.height > 0 ? box.width / box.height : 0,
        };
      })()
    JS
  end

  # 等封面位图真的解码完成（complete 且 naturalWidth > 0），代替对加载时间的猜测。
  def wait_for_cover_image
    wait_for(timeout: 5) { page.evaluate_script(<<~JS) }
        (() => {
          const image = document.querySelector(".hc-topic-card__cover-img");
          return Boolean(image && image.complete && image.naturalWidth > 0);
        })()
      JS
  end

  def active_element_state
    page.evaluate_script(<<~JS)
      (() => {
        const element = document.activeElement;
        const cell = document.querySelector(#{card_cell_selector.to_json});
        return {
          tag: element ? element.tagName : null,
          insideCard: Boolean(element && cell && element !== cell && cell.contains(element)),
        };
      })()
    JS
  end

  # 侧栏与中栏的盒子：悬停前后各取一次，比较侧栏是否真的展开、中栏是否被挤动。
  def layout_metrics
    page.evaluate_script(<<~JS)
      (() => {
        const rect = (element) => {
          if (!element) return null;
          const box = element.getBoundingClientRect();
          return {
            width: Math.round(box.width),
            left: Math.round(box.left),
            height: Math.round(box.height),
          };
        };
        const sidebar = document.querySelector(#{sidebar_selector.to_json});
        const links = sidebar ? Array.from(sidebar.querySelectorAll(".sidebar-section-link")) : [];
        const visibleLinks = links.filter((link) => {
          const box = link.getBoundingClientRect();
          return box.width > 0 && box.height > 0;
        }).length;
        const root = document.documentElement;
        return {
          sidebar: rect(sidebar),
          list: rect(document.querySelector(".topic-list")),
          wrapper: rect(document.querySelector("#main-outlet-wrapper")),
          visibleSidebarLinks: visibleLinks,
          scrollWidth: root.scrollWidth,
          clientWidth: root.clientWidth,
        };
      })()
    JS
  end

  # 某个元素上的伪元素计算样式。颜色/尺寸一律读浏览器算出来的值，Ruby 端不做解析。
  def pseudo_style(selector, pseudo)
    page.evaluate_script(<<~JS)
      (() => {
        const element = document.querySelector(#{selector.to_json});
        if (!element) return null;
        const style = getComputedStyle(element, #{pseudo.to_json});
        return {
          content: style.content,
          width: style.width,
          height: style.height,
          opacity: style.opacity,
          transform: style.transform,
          backgroundColor: style.backgroundColor,
        };
      })()
    JS
  end

  # transform 可能是 none / matrix(a, b, c, d, e, f) / matrix3d(...)，取横向缩放分量。
  def scale_x(transform)
    value = transform.to_s
    return 1.0 if value.empty? || value == "none"

    start = value.index("(")
    finish = value.rindex(")")
    return 1.0 if start.nil? || finish.nil?

    value[(start + 1)...finish].split(",").first.to_f
  end

  # 见文件头：enable_welcome_banner 是 themeable 设置，直接写 SiteSetting 会抛
  # InvalidSettingAccess，只能经 Themes::ThemeSiteSettingManager 写入并立即回读断言。
  def set_welcome_banner(enabled)
    result =
      Themes::ThemeSiteSettingManager.call(
        params: {
          theme_id: theme.id,
          name: :enable_welcome_banner,
          value: enabled,
        },
        guardian: Discourse.system_user.guardian,
      )
    if result.failure?
      raise RSpec::Expectations::ExpectationNotMetError.new(
              "写入 enable_welcome_banner 失败：#{result.inspect_steps}",
            )
    end
    expect(SiteSetting.enable_welcome_banner(theme_id: theme.id)).to eq(enabled)
  end

  def banner_layout
    page.evaluate_script(<<~JS)
      (() => {
        const root = document.documentElement;
        const banner = document.querySelector(".endfield-archive-banner");
        const firstTopic = document.querySelector(".topic-list-item");
        const bannerRect = banner ? banner.getBoundingClientRect() : null;
        const topicRect = firstTopic ? firstTopic.getBoundingClientRect() : null;
        return {
          bannerHeight: bannerRect ? Math.round(bannerRect.height) : 0,
          bannerBottom: bannerRect ? Math.round(bannerRect.bottom) : -1,
          firstTopicTop: topicRect ? Math.round(topicRect.top) : -1,
          viewportHeight: window.innerHeight,
          scrollWidth: root.scrollWidth,
          clientWidth: root.clientWidth,
        };
      })()
    JS
  end

  def focused_element
    page.evaluate_script(<<~JS)
      (() => {
        const element = document.activeElement;
        if (!element || element === document.body) {
          return null;
        }
        const rect = element.getBoundingClientRect();
        const inViewport = rect.top >= 0 && rect.bottom <= window.innerHeight;
        let covered = false;
        if (inViewport && rect.width > 0 && rect.height > 0) {
          const hit = document.elementFromPoint(
            Math.round(rect.left + rect.width / 2),
            Math.round(rect.top + Math.min(rect.height, 8) / 2),
          );
          covered = !(hit === element || element.contains(hit));
        }
        return {
          tag: element.tagName,
          insideBanner: Boolean(element.closest(".endfield-archive-banner")),
          covered,
        };
      })()
    JS
  end

  # 浏览器可能把计算色表达成 rgb()/color(srgb …)/oklch() 等，Ruby 端不做字符串解析：
  # 先在 canvas 上把颜色合成到白底再取 sRGB 8 位分量，随后直接算出相对亮度。
  def rendered_luminances
    page.evaluate_script(<<~JS)
      (() => {
        const toSrgb = (cssColor) => {
          const canvas = document.createElement("canvas");
          canvas.width = 1;
          canvas.height = 1;
          const context = canvas.getContext("2d", { willReadFrequently: true });
          context.fillStyle = "#ffffff";
          context.fillRect(0, 0, 1, 1);
          context.fillStyle = cssColor;
          context.fillRect(0, 0, 1, 1);
          const [red, green, blue] = context.getImageData(0, 0, 1, 1).data;
          return [red, green, blue];
        };
        const luminance = (cssColor) => {
          const channels = toSrgb(cssColor).map((value) => {
            const scaled = value / 255;
            return scaled <= 0.03928 ? scaled / 12.92 : Math.pow((scaled + 0.055) / 1.055, 2.4);
          });
          return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
        };
        const effectiveBackground = (element) => {
          let node = element;
          while (node) {
            const color = getComputedStyle(node).backgroundColor;
            if (color && color !== "rgba(0, 0, 0, 0)" && color !== "transparent") {
              return color;
            }
            node = node.parentElement;
          }
          return "rgb(255, 255, 255)";
        };
        const element = document.querySelector(".topic-list-item") || document.body;
        return {
          text: luminance(getComputedStyle(element).color),
          background: luminance(effectiveBackground(element)),
        };
      })()
    JS
  end

  def contrast_ratio(sample)
    lighter, darker = [sample["text"].to_f, sample["background"].to_f].sort.reverse
    (lighter + 0.05) / (darker + 0.05)
  end

  # 档案头标题与它下面真正被画出来的颜色。
  # 标题自身的 background 是透明的，因此从标题往上收集各层 background-color，
  # 用画布按 source-over 从最外层往内合成，得到"文字实际落在什么颜色上"。
  # 颜色解析一律交给画布，Ruby 端不做字符串解析（理由同 rendered_luminances）。
  def archive_banner_title_sample
    page.evaluate_script(<<~JS)
      (() => {
        const canvas = document.createElement("canvas");
        canvas.width = 1;
        canvas.height = 1;
        const context = canvas.getContext("2d", { willReadFrequently: true });
        const paint = (cssColor) => {
          context.fillStyle = cssColor;
          context.fillRect(0, 0, 1, 1);
        };
        const srgb = (cssColor) => {
          paint("#ffffff");
          paint(cssColor);
          const data = context.getImageData(0, 0, 1, 1).data;
          return [data[0], data[1], data[2]];
        };
        const luminanceOfChannels = (channels) => {
          const weights = [0.2126, 0.7152, 0.0722];
          return channels.reduce((sum, value, index) => {
            const scaled = value / 255;
            const linear = scaled <= 0.03928 ? scaled / 12.92 : Math.pow((scaled + 0.055) / 1.055, 2.4);
            return sum + linear * weights[index];
          }, 0);
        };
        const luminance = (cssColor) => luminanceOfChannels(srgb(cssColor));
        const composited = (element) => {
          const layers = [];
          for (let node = element; node; node = node.parentElement) {
            layers.push(getComputedStyle(node).backgroundColor);
          }
          paint("#ffffff");
          for (const layer of layers.reverse()) {
            paint(layer);
          }
          const data = context.getImageData(0, 0, 1, 1).data;
          return [data[0], data[1], data[2]];
        };

        const title = document.querySelector(".endfield-archive-banner__title");
        const bannerBackground = getComputedStyle(
          document.querySelector(".endfield-archive-banner"),
        ).backgroundColor;
        const backgroundRgb = composited(title);
        return {
          text: luminance(getComputedStyle(title).color),
          background: luminanceOfChannels(backgroundRgb),
          backgroundRgb,
          bannerBackground,
          bannerBackgroundLuminance: luminance(bannerBackground),
        };
      })()
    JS
  end

  # 真实渲染截图，默认关闭：常规 CI 既不写文件也不打印大块内容。
  #
  #   ENDFIELD_CAPTURE=1 bin/rspec spec/system/endfield_archive_spec.rb
  #
  # 输出 tmp/theme-screenshots/raw/{device}-endfield-frontier-archive-{mode}-{label}.png，
  # 目录与命名沿用核心 spec/support/theme_screenshot_marker.rb 的约定，但保留精确的
  # 1440x900 / 390x844 视口（marker 会把高度固定为 1200，尺寸不合验收要求）。
  #
  # hover: 传入选择器时先用真实指针悬停；settle_card 传 1 时再等黄底扫入与黑顶边
  #   落到热态终态（卡片镜头）。不传 hover 则把鼠标移出列表，避免残留悬停污染画面。
  # 视口、悬停、等待、截图各开一次驱动句柄，块内不再嵌套调用驱动。
  # 截图：Playwright 支持 animations: "disabled"，把有限动画快进到终态；
  #   CDP 驱动只支持 screenshot(path: path)，动画终态已由上面的等待保证。
  def capture_if_requested(label, width:, height:, hover: nil, settle_card: nil)
    return unless ENV["ENDFIELD_CAPTURE"] == "1"

    output_dir = ENV["SCREENSHOTS_DIR"] || Rails.root.join("tmp/theme-screenshots").to_s
    raw_dir = File.join(output_dir, "raw")
    FileUtils.mkdir_p(raw_dir)

    mode =
      page.evaluate_script(
        "window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'",
      )
    device = width > 1000 ? "desktop" : "mobile"
    path = File.join(raw_dir, "#{device}-endfield-frontier-archive-#{mode}-#{label}.png")

    with_theme_browser { |browser| browser.set_viewport_size(width: width, height: height) }

    if hover
      with_theme_browser { |browser| browser.locator(hover).first.hover }
      wait_for_sash_scale(settle_card) if settle_card
    else
      park_mouse
      wait_for_sash_scale(0)
    end

    with_theme_browser do |browser|
      if theme_browser_api == :playwright
        browser.screenshot(path: path, animations: "disabled")
      else
        browser.screenshot(path: path)
      end
    end

    puts "📸 #{path}"
  end
end
