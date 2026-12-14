# frozen_string_literal: true

# 「塔卫二前线档案站」首页入口与 Endspace 话题卡片的回归用例。
#
# 依据 discourse v2026.11.0（d452f325649fb2daae49cdc103180b10a3bd0f14）源码：
# - spec/support/helpers.rb 的 upload_theme 内部调用 Theme#set_default!（theme.rb:422-430）
#   写入 SiteSetting.default_theme_id，上传后即为站点默认主题，全程不启用核心 Horizon；
#   入口挂在发现页布局的 discovery-list-controls-above（frontend/.../discovery/layout.gjs:58）。
# - spec/support/system/driver.rb 用示例元数据 mobile: 选移动驱动（390×664 视口、移动 UA），
#   小屏用例因此打 :mobile 标记，而不是只把桌面视口缩窄；color_scheme 元数据同样传给驱动，
#   由 application_helper.rb 输出 link.light-scheme / link.dark-scheme 与 data-scheme-id。
# - 两版驱动在用例内的 API 不同：v2026.11.0 是 page.driver.with_playwright_page，最新 latest 是
#   MiniCapybaraDriver::CDPDriver#with_browser_page；本文件一律走 with_theme_browser，
#   再用 emulate_media(colorScheme:) 切换明暗。
# - enable_welcome_banner 默认 true（config/site_settings.yml:4323）且是 themeable 设置，核心
#   欢迎横幅默认占住首页入口位，主题入口此时必须让位；themeable 设置不允许直接赋值 SiteSetting，
#   一律经 Themes::ThemeSiteSettingManager 写入。
# - 高信息卡片：card/high-context-topic-card.gjs 渲染
#   .topic-list-item.--high-context > td.hc-topic-card，正文在 .ef-card-body 里，标题仍是原生
#   .hc-topic-card__title.raw-topic-link；封面读 @topic.image_url，没有配图的话题不会带上它。
# - 封面用例挂站点自带真实图片 public/images/bubbles-bg.png（两版核心都有这张）：:image_upload
#   工厂依赖测试机 ImageMagick，WebMock 拦下的位图解码后 naturalWidth/Height 恒为 0。
# - 悬停、焦点与等待都用真实浏览器输入与终态轮询：悬停走 locator.hover、指针复位走
#   browser.mouse.move(0, 0)；CDP 侧没有 locator.focus，原生聚焦用
#   execute_script('document.querySelector(...).focus()') 打真实 focus 事件（不改状态类）；
#   动画终态一律用核心 wait_for(timeout:) { page.evaluate_script(JS 布尔) } 轮询，不 sleep 猜时间。
#
# 登录用户直接 /new-topic 发帖已由 spec/system/core_features_spec.rb 覆盖，本文件只做互补断言。
RSpec.describe "Endfield Frontier Archive theme" do
  let!(:theme) { upload_theme }
  let(:topic_page) { PageObjects::Pages::Topic.new }
  let(:light_scheme) { theme.color_schemes.find_by!(name: "Endfield Archive") }
  let(:dark_scheme) { theme.color_schemes.find_by!(name: "Endfield Archive Dark") }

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
    theme.update!(color_scheme_id: light_scheme.id, dark_color_scheme_id: dark_scheme.id)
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

      layout = browser_state
      expect(layout["bannerHeight"]).to be_positive
      expect_banner_above_topics(layout)
    end

    it "does not show the archive banner on a topic page" do
      topic_page.visit_topic(topic)

      expect(topic_page).to have_topic_title(topic.title)
      expect(page).to have_no_css(".endfield-archive-banner")
    end

    describe "Endspace topic cards" do
      # 卡片布局由主题设置决定；显式打开，避免默认值变化让断言语义漂移。
      before { enable_high_context_cards }

      it "keeps the card shell square with a 6px top rule that only shows when hot" do
        visit "/"

        expect(page).to have_css(card_body_selector, visible: :all)
        expect(page).to have_css(
          ".ef-card-body .hc-topic-card__title.raw-topic-link",
          visible: true,
        )

        state = browser_state
        # 直角：卡片外壳和正文单元格都不留圆角，与 Endspace 的工业方框一致。
        expect(state["itemRadius"]).to eq("0px")
        expect(state["cardRadius"]).to eq("0px")
        # 6px 黑顶边静息隐形：尺寸与底色本身就是契约。
        expect(state["content"]).not_to eq("none")
        expect(state["height"]).to eq("6px")
        expect(state["barOpacity"]).to eq(0.0)
        # 四条真实中文标题都在首屏列表里，长标题不撑出横向滚动。
        expect(state["titles"]).to include(
          topic.title,
          storm_log.title,
          supply_log.title,
          humidity_log.title,
        )
        expect_no_horizontal_scroll(state)

        capture_if_requested("home", width: 1440, height: 900)
      end

      it "does not reserve a cover box for a topic without an image" do
        visit "/"
        expect(page).to have_css(card_body_selector, visible: :all)

        state = browser_state
        # 这批测试数据都是纯文字话题：没有配图就不该出现空封面块占位。
        expect(state["coverCount"]).to eq(0)
        # 通用不变量：无论有没有图，都不能出现"有封面框却没有图"或"高度为 0"的封面。
        expect(state["emptyCovers"]).to eq(0)
        expect(state["cardCount"]).to be >= 4
      end

      it "reveals the acid-yellow sash on hover and on native title focus, then retracts" do
        visit "/"
        expect(page).to have_css(card_body_selector, visible: :all)

        at_rest = browser_state
        expect(at_rest["scaleX"]).to be_within(0.01).of(0)
        expect(at_rest["sashColor"]).to include("251, 251, 69")
        expect(at_rest["cellOpacity"]).to eq(0.0)

        # 真实鼠标悬停：黄底扫入后停在全宽。
        hover_in_browser(card_body_selector)
        expect_sash_hot
        capture_if_requested(
          "home-hover",
          width: 1440,
          height: 900,
          hover: card_body_selector,
          settle_card: 1,
        )

        # 鼠标移出列表，扫入层退回 0，证明这条断言来自真实指针位置而不是类名。
        park_mouse
        expect_sash_cold

        # 原生标题链接拿到焦点时同样给出反馈，且不依赖指针。
        focus_first_card_title
        expect_sash_hot
        focused = browser_state
        expect(focused["tag"]).to eq("A")
        expect(focused["insideCard"]).to be(true)

        # 收尾：焦点移走后反馈必须完全退干净，不给下一个用例留残留状态。
        blur_active_element
        expect_sash_cold
        expect(browser_state["insideCard"]).to be(false)
      end

      context "when a topic carries a cover image" do
        # 站点自带真实图片（两版核心的 public/images 都有这张）：挂真实上传，让核心自己算出
        # image_url 并下发，形态与生产一致；不伪造 DOM，也不依赖 ImageMagick。
        fab!(:cover_upload) do
          Fabricate(:upload, url: "/images/bubbles-bg.png", original_filename: "bubbles-bg.png")
        end
        fab!(:illustrated_topic) do
          # Topic#image_url 是 getter（读 image_upload），不是可写字段。
          illustrated = Fabricate(:topic_with_op, category: category, title: "旧城剖面图归档：外墙夹层与通风井实测")
          illustrated.update!(image_upload: cover_upload)
          illustrated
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

          state = browser_state
          expect(state["coverCount"]).to be_positive
          # 不比对文件名：核心可能改写或优化地址，只要求是站点真实地址且位图真的解码了。
          expect(state["src"]).to match(%r{\Ahttps?://})
          expect(state["naturalWidth"]).to be_positive
          expect(state["naturalHeight"]).to be_positive
          expect(state["display"]).not_to eq("none")
          expect(state["ratio"]).to be_within(0.05).of(16.0 / 9.0)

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

        state = browser_state
        expect_no_horizontal_scroll(state)
        expect_banner_above_topics(state)

        capture_if_requested("home", width: 390, height: 844)
      end
    end

    it "does not scroll horizontally at 320px" do
      resize_window(width: 320, height: 844) do
        visit "/"

        expect(page).to have_css(".endfield-archive-banner", visible: true)
        expect(page).to have_css(".topic-list-item", visible: :all)
        expect_no_horizontal_scroll(browser_state)
      end
    end

    it "keeps the keyboard focus target clear of the archive banner" do
      resize_window(width: 390, height: 844) do
        visit "/"
        expect(page).to have_css(".endfield-archive-banner", visible: true)

        page.send_keys(:tab)
        focus = browser_state

        expect(focus["tag"]).to be_present
        expect(focus["insideBanner"]).to be(false)
        expect(focus["covered"]).to be(false)
      end
    end

    describe "Endspace topic cards" do
      before { enable_high_context_cards }

      it "keeps the card square with a visible top rule at 390x844" do
        resize_window(width: 390, height: 844) do
          visit "/"

          expect(page).to have_css(card_cell_selector, visible: :all)

          state = browser_state
          expect(state["itemRadius"]).to eq("0px")
          expect(state["cardRadius"]).to eq("0px")
          expect(state["height"]).to eq("6px")
          # 长中文标题在小屏也不许撑出横向滚动。
          expect_no_horizontal_scroll(state)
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
      enable_high_context_cards

      resize_window(width: 1440, height: 900) do
        visit "/"

        expect(page).to have_css(sidebar_selector, visible: true)
        expect(page).to have_css(".topic-list-item.--high-context", visible: :all)

        collapsed = browser_state
        expect(collapsed["sidebar"]).to be_present
        expect(collapsed["sidebar"]["width"]).to be_positive
        expect(collapsed["visibleSidebarLinks"]).to be_positive
        expect(collapsed["list"]["width"]).to be_positive

        hover_in_browser(sidebar_link_selector)
        wait_for_sidebar_expanded(collapsed["sidebar"]["width"])

        expanded = browser_state
        # 侧栏真的展开了：宽度至少比收起态多 90px。
        expect(expanded["sidebar"]["width"]).to be >= collapsed["sidebar"]["width"] + 90
        # 展开只覆盖在内容之上，不许把中栏挤动一像素。
        expect(expanded["list"]["left"]).to eq(collapsed["list"]["left"])
        expect(expanded["list"]["width"]).to eq(collapsed["list"]["width"])
        expect(expanded["wrapper"]["left"]).to eq(collapsed["wrapper"]["left"])
        expect_no_horizontal_scroll(expanded)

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
      visit "/"
      expect(page).to have_css(
        "link.light-scheme[data-scheme-id='#{light_scheme.id}']",
        visible: false,
      )
      expect(page).to have_css(".topic-list-item", visible: :all)

      light = rendered_luminances
      expect(contrast_ratio(light)).to be >= 4.5

      switch_to_dark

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
      # 令牌必须解析成真实颜色：--ef-surface 取不到值时计算值会退化成 transparent，
      # 档案头就会露出页面底色。
      expect(light["bannerBackground"]).not_to include("rgba(0, 0, 0, 0)")
      expect((light["bannerBackgroundLuminance"] - light["background"]).abs).to be <= 0.02
      expect(contrast_ratio(light)).to be >= 4.5

      switch_to_dark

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

  def sidebar_selector
    "#main-outlet-wrapper .sidebar-wrapper"
  end

  def sidebar_link_selector
    "#{sidebar_selector} .sidebar-section-link"
  end

  # 浏览器句柄统一入口：v2026.11.0 的驱动暴露 with_playwright_page，最新 latest 的
  # MiniCapybaraDriver::CDPDriver 只暴露 with_browser_page。两者都支持 browser.mouse.move(0, 0)、
  # locator(selector).first.hover、emulate_media(colorScheme:) 与 set_viewport_size，因此按能力选 API。
  def theme_browser_api
    driver = page.driver
    return :cdp if driver.respond_to?(:with_browser_page)
    return :playwright if driver.respond_to?(:with_playwright_page)

    raise "当前驱动既没有 with_browser_page 也没有 with_playwright_page：#{driver.class}"
  end

  def with_theme_browser(&block)
    page.driver.public_send(
      theme_browser_api == :cdp ? :with_browser_page : :with_playwright_page,
      &block
    )
  end

  # 真实鼠标悬停：浏览器会把元素滚进视口并派发真正的指针事件，
  # 因此断言的是 :hover 生效后的计算样式，而不是被脚本改过的类名。
  def hover_in_browser(selector)
    with_theme_browser { |browser| browser.locator(selector).first.hover }
  end

  # 把指针挪出列表，避免上一个用例或截图流程的悬停残留污染画面。
  def park_mouse
    with_theme_browser { |browser| browser.mouse.move(0, 0) }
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

  def blur_active_element
    page.execute_script("document.activeElement && document.activeElement.blur()")
  end

  # 一切"等到某个浏览器条件成立"的等待都走这里：核心 wait_for 超时轮询 + evaluate_script
  # 返回布尔，块内不再嵌套打开驱动，也不用 sleep 猜时间。
  def wait_until(js, timeout: 5)
    wait_for(timeout: timeout) { page.evaluate_script(js) }
  end

  # 黄底扫入与 6px 黑顶边都是 300ms 过渡：轮询到两者都落到终态（scaleX 与顶边 opacity 到位）才返回。
  def wait_for_sash(scale, timeout: 5)
    wait_until(<<~JS, timeout: timeout)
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
        return Math.abs(bar - (target > 0.5 ? 1 : 0)) < 0.01;
      })()
    JS
  end

  # 展开本身是过渡：轮询到侧栏宽度真的比收起态宽出至少 90px 才返回。
  def wait_for_sidebar_expanded(collapsed_width, timeout: 5)
    wait_until(<<~JS, timeout: timeout)
      (() => {
        const sidebar = document.querySelector(#{sidebar_selector.to_json});
        if (!sidebar) return false;
        return sidebar.getBoundingClientRect().width >= #{collapsed_width.to_i + 90};
      })()
    JS
  end

  # 等封面位图真的解码完成（complete 且 naturalWidth > 0），代替对加载时间的猜测。
  def wait_for_cover_image
    wait_until(<<~JS)
      (() => {
        const image = document.querySelector(".hc-topic-card__cover-img");
        return Boolean(image && image.complete && image.naturalWidth > 0);
      })()
    JS
  end

  # 热态：黄底扫入到全宽、单元格遮罩与 6px 黑顶边都显形；冷态反之，三者都退干净。
  def expect_sash_hot
    wait_for_sash(1)
    state = browser_state
    expect(state["scaleX"]).to be_within(0.01).of(1)
    expect(state["cellOpacity"]).to eq(1.0)
    expect(state["barOpacity"]).to eq(1.0)
  end

  def expect_sash_cold
    wait_for_sash(0)
    state = browser_state
    expect(state["scaleX"]).to be_within(0.01).of(0)
    expect(state["cellOpacity"]).to eq(0.0)
    expect(state["barOpacity"]).to eq(0.0)
  end

  # 档案头不许压住首条话题，也不许把首条话题顶出首屏。
  def expect_banner_above_topics(state)
    expect(state["bannerBottom"]).to be <= state["firstTopicTop"]
    expect(state["firstTopicTop"]).to be < state["viewportHeight"]
  end

  # 长中文标题与展开后的侧栏都不许撑出横向滚动。
  def expect_no_horizontal_scroll(state)
    expect(state["scrollWidth"]).to be <= state["clientWidth"]
  end

  def contrast_ratio(sample)
    lighter, darker = [sample["text"].to_f, sample["background"].to_f].sort.reverse
    (lighter + 0.05) / (darker + 0.05)
  end

  # 整页实测的唯一入口：一次 evaluate_script 取回卡片状态、外壳盒模型、封面、焦点、
  # 侧栏布局、横向滚动、档案头位置与配色亮度，用例按需取字段，同一个读数里各断言互相对得上。
  # 颜色一律交给 canvas 合成（source-over，白底打底）后取 sRGB 8 位分量，Ruby 端不做字符串解析：
  # 正文取最近一层不透明祖先色；档案头标题自身透明，于是从标题往上逐层合成出它的落脚色。
  def browser_state
    page.evaluate_script(<<~JS)
      (() => {
        const root = document.documentElement;
        const scroll = { scrollWidth: root.scrollWidth, clientWidth: root.clientWidth };
        const style = (element, pseudo) => (element ? getComputedStyle(element, pseudo) : null);
        const box = (element) => {
          if (!element) return null;
          const rect = element.getBoundingClientRect();
          return {
            width: Math.round(rect.width),
            left: Math.round(rect.left),
            height: Math.round(rect.height),
            top: Math.round(rect.top),
          };
        };
        const item = document.querySelector(".topic-list-item.--high-context");
        const items = Array.from(document.querySelectorAll(".topic-list-item.--high-context"));
        const cell = document.querySelector(#{card_cell_selector.to_json});
        const body = document.querySelector(#{card_body_selector.to_json});
        const covers = Array.from(document.querySelectorAll(".hc-topic-card__cover"));
        const cover = covers[0] || null;
        const coverBox = cover ? cover.getBoundingClientRect() : null;
        const coverImage = cover ? cover.querySelector("img") : null;
        const sidebar = document.querySelector(#{sidebar_selector.to_json});
        const links = sidebar ? Array.from(sidebar.querySelectorAll(".sidebar-section-link")) : [];
        const banner = document.querySelector(".endfield-archive-banner");
        const bannerBox = banner ? banner.getBoundingClientRect() : null;
        const firstTopic = box(document.querySelector(".topic-list-item"));

        // 黄底扫入层（::before）与 6px 黑顶边（::after）；transform 可能是 none /
        // matrix(a, b, …) / matrix3d(...)，横向缩放分量在这里就取成数字。
        const sash = style(body, "::before");
        const bar = style(body, "::after");
        const transform = sash ? sash.transform : null;

        // 焦点终态：是谁、是否落在卡片里/档案头里、是否被别的元素盖住。
        const active = document.activeElement;
        const activeBox = active && active !== document.body ? active.getBoundingClientRect() : null;
        let covered = false;
        if (activeBox && activeBox.top >= 0 && activeBox.bottom <= window.innerHeight &&
            activeBox.width > 0 && activeBox.height > 0) {
          const hit = document.elementFromPoint(
            Math.round(activeBox.left + activeBox.width / 2),
            Math.round(activeBox.top + Math.min(activeBox.height, 8) / 2),
          );
          covered = !(hit === active || active.contains(hit));
        }

        const canvas = document.createElement("canvas");
        canvas.width = canvas.height = 1;
        const context = canvas.getContext("2d", { willReadFrequently: true });
        const paint = (cssColor) => {
          context.fillStyle = cssColor;
          context.fillRect(0, 0, 1, 1);
        };
        const channels = (cssColor) => {
          paint("#ffffff");
          paint(cssColor);
          const data = context.getImageData(0, 0, 1, 1).data;
          return [data[0], data[1], data[2]];
        };
        const luminanceOfChannels = (rgb) => {
          const weights = [0.2126, 0.7152, 0.0722];
          return rgb.reduce((sum, value, index) => {
            const scaled = value / 255;
            const linear = scaled <= 0.03928 ? scaled / 12.92 : Math.pow((scaled + 0.055) / 1.055, 2.4);
            return sum + linear * weights[index];
          }, 0);
        };
        const luminance = (cssColor) => luminanceOfChannels(channels(cssColor));
        const surface = (element) => {
          for (let node = element; node; node = node.parentElement) {
            const color = getComputedStyle(node).backgroundColor;
            if (color && color !== "rgba(0, 0, 0, 0)" && color !== "transparent") return color;
          }
          return "rgb(255, 255, 255)";
        };
        const composited = (element) => {
          const layers = [];
          for (let node = element; node; node = node.parentElement) {
            layers.push(getComputedStyle(node).backgroundColor);
          }
          paint("#ffffff");
          layers.reverse().forEach((layer) => paint(layer));
          const data = context.getImageData(0, 0, 1, 1).data;
          return [data[0], data[1], data[2]];
        };
        const textElement = document.querySelector(".topic-list-item") || document.body;
        const title = document.querySelector(".endfield-archive-banner__title");
        const titleRgb = title ? composited(title) : null;
        const bannerBackground = banner ? getComputedStyle(banner).backgroundColor : null;

        return {
          ...scroll,
          // 卡片外壳：盒子、圆角、标题与封面统计。
          itemRadius: item ? getComputedStyle(item).borderTopLeftRadius : null,
          cardRadius: cell ? getComputedStyle(cell).borderTopLeftRadius : null,
          cardCount: items.length,
          coverCount: covers.length,
          emptyCovers: covers.filter(
            (element) => !element.querySelector("img") || element.getBoundingClientRect().height < 1,
          ).length,
          titles: Array.from(document.querySelectorAll(".hc-topic-card__title")).map((element) =>
            element.textContent.trim(),
          ),
          // 卡片状态。
          scaleX: !transform || transform === "none"
            ? 1
            : parseFloat(transform.slice(transform.indexOf("(") + 1).split(",")[0]),
          sashColor: sash ? sash.backgroundColor : null,
          content: bar ? bar.content : null,
          height: bar ? bar.height : null,
          barOpacity: bar ? parseFloat(bar.opacity) : null,
          cellOpacity: cell ? parseFloat(style(cell, "::before").opacity) : 0,
          // 封面盒子：是否真有图、是否被 onerror 隐藏、宽高比与真实像素。
          src: coverImage ? coverImage.currentSrc || coverImage.getAttribute("src") : null,
          naturalWidth: coverImage ? coverImage.naturalWidth : 0,
          naturalHeight: coverImage ? coverImage.naturalHeight : 0,
          broken: cover ? cover.classList.contains("--broken") : null,
          display: cover ? getComputedStyle(cover).display : null,
          ratio: coverBox && coverBox.height > 0 ? coverBox.width / coverBox.height : 0,
          // 焦点；焦点还在 body 上时整块为 null。
          tag: activeBox ? active.tagName : null,
          insideCard: Boolean(active && cell && active !== cell && cell.contains(active)),
          insideBanner: Boolean(active && active.closest(".endfield-archive-banner")),
          covered,
          // 侧栏与中栏：悬停前后各取一次，比较侧栏是否真的展开、中栏是否被挤动。
          sidebar: box(sidebar),
          list: box(document.querySelector(".topic-list")),
          wrapper: box(document.querySelector("#main-outlet-wrapper")),
          // 收起态只露图标、展开态才带文字，两种状态都算"看得见"。
          visibleSidebarLinks: links.filter((link) => {
            const rect = link.getBoundingClientRect();
            return rect.width > 0 && rect.height > 0;
          }).length,
          // 档案头与首条话题的位置。
          bannerHeight: bannerBox ? Math.round(bannerBox.height) : 0,
          bannerBottom: bannerBox ? Math.round(bannerBox.bottom) : -1,
          firstTopicTop: firstTopic ? firstTopic.top : -1,
          viewportHeight: window.innerHeight,
          // 配色亮度。
          bodyText: luminance(getComputedStyle(textElement).color),
          bodyBackground: luminance(surface(textElement)),
          titleText: title ? luminance(getComputedStyle(title).color) : null,
          titleBackground: titleRgb ? luminanceOfChannels(titleRgb) : null,
          backgroundRgb: titleRgb,
          bannerBackground,
          bannerBackgroundLuminance: bannerBackground ? luminance(bannerBackground) : null,
        };
      })()
    JS
  end

  def rendered_luminances
    state = browser_state
    { "text" => state["bodyText"], "background" => state["bodyBackground"] }
  end

  def archive_banner_title_sample
    state = browser_state
    {
      "text" => state["titleText"],
      "background" => state["titleBackground"],
      "backgroundRgb" => state["backgroundRgb"],
      "bannerBackground" => state["bannerBackground"],
      "bannerBackgroundLuminance" => state["bannerBackgroundLuminance"],
    }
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
      raise RSpec::Expectations::ExpectationNotMetError,
            "写入 enable_welcome_banner 失败：#{result.inspect_steps}"
    end

    expect(SiteSetting.enable_welcome_banner(theme_id: theme.id)).to eq(enabled)
  end

  # 卡片布局由主题设置决定；显式打开，避免默认值变化让断言语义漂移。
  def enable_high_context_cards
    theme.update_setting(:topic_card_high_context, true)
    theme.save!
  end

  # 切到暗色偏好并重新加载：两版驱动都走 with_theme_browser + emulate_media(colorScheme:)。
  def switch_to_dark
    with_theme_browser { |browser| browser.emulate_media(colorScheme: "dark") }
    page.refresh
  end

  # 真实渲染截图，默认关闭：常规 CI 既不写文件也不打印大块内容。
  #
  #   ENDFIELD_CAPTURE=1 bin/rspec spec/system/endfield_archive_spec.rb
  #
  # 输出 tmp/theme-screenshots/raw/{device}-endfield-frontier-archive-{mode}-{label}.png，
  # 目录与命名沿用核心 spec/support/theme_screenshot_marker.rb 的约定，但保留精确的
  # 1440x900 / 390x844 视口（marker 会把高度固定为 1200，尺寸不合验收要求）。
  # hover: 传入选择器时先用真实指针悬停；settle_card 传 1 时再等黄底扫入与黑顶边落到热态终态
  # （卡片镜头）。不传 hover 则把鼠标移出列表，避免残留悬停污染画面。
  # 视口、悬停、等待、截图各开一次驱动句柄，块内不再嵌套调用驱动。截图：Playwright 支持
  # animations: "disabled"，把有限动画快进到终态；CDP 驱动只支持 screenshot(path: path)，
  # 动画终态已由上面的等待保证。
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
      hover_in_browser(hover)
      wait_for_sash(settle_card) if settle_card
    else
      park_mouse
      wait_for_sash(0)
    end

    animations = theme_browser_api == :playwright ? { animations: "disabled" } : {}
    with_theme_browser { |browser| browser.screenshot(path: path, **animations) }

    puts "📸 #{path}"
  end
end
