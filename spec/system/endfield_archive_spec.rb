# frozen_string_literal: true

# 「塔卫二前线档案站」首页入口与基础交互的回归用例。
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
# - spec/support/system/driver.rb:60 把示例元数据 color_scheme 传给 Playwright；
#   app/helpers/application_helper.rb:1139 在未强制配色时以 (prefers-color-scheme: dark)
#   选中暗色样式表，:1269-1277 输出 link.light-scheme / link.dark-scheme 与 data-scheme-id。
# - config/site_settings.yml:4323 enable_welcome_banner 默认 true，
#   welcome_banner_page_visibility 默认 top_menu_pages，top_menu 默认含 latest，
#   因此核心欢迎横幅（frontend/.../welcome-banner.gjs:341 的 .welcome-banner）默认就占住
#   首页入口位；主题入口此时必须让位（fallback 不重复）。
#   enable_welcome_banner 同时是 themeable 设置（config/site_settings.yml:4326），
#   lib/site_setting_extension.rb:753 不允许直接赋值 SiteSetting，本文件用下面的
#   set_welcome_banner 走 Themes::ThemeSiteSettingManager 写入。
#
# 登录用户直接 /new-topic 发帖已由 spec/system/core_features_spec.rb 的
# "creates a new topic" 覆盖，本文件只做互补断言。
RSpec.describe "Endfield Frontier Archive theme" do
  let!(:theme) { upload_theme }
  let(:topic_page) { PageObjects::Pages::Topic.new }

  fab!(:category) { Fabricate(:category, name: "勘测记录") }
  fab!(:topic) { Fabricate(:topic_with_op, category: category, title: "塔卫二勘测日志：四号站外环结构复核与第三批补给清单") }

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
  end

  it "leaves the homepage entry to the core welcome banner when it is enabled" do
    set_welcome_banner(true)

    visit "/"

    expect(page).to have_css(".welcome-banner", visible: true)
    expect(page).to have_no_css(".endfield-archive-banner")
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

      page.driver.with_playwright_page { |pw_page| pw_page.emulate_media(colorScheme: "dark") }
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

      page.driver.with_playwright_page { |pw_page| pw_page.emulate_media(colorScheme: "dark") }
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
  def capture_if_requested(label, width:, height:)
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

    page.driver.with_playwright_page do |pw_page|
      pw_page.set_viewport_size(width: width, height: height)
      pw_page.screenshot(path: path)
    end

    puts "📸 #{path}"
  end
end
