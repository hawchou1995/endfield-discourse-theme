import Component from "@glimmer/component";
import { service } from "@ember/service";
import { i18n } from "discourse-i18n";
import { defaultHomepage } from "discourse/lib/utilities";
import { settings, themePrefix } from "virtual:theme";

const TOPIC_ROUTE_PREFIX = "discovery.";

// 首页入口档案头。
// 只挂在核心公开出口 discovery-list-controls-above 上，只在站点首页渲染，
// 并且在核心欢迎横幅已经占据该页面时不重复展示。
export default class EndfieldArchiveBanner extends Component {
  @service router;
  @service siteSettings;

  get isSiteHomepage() {
    return this.router.currentRouteName === `discovery.${defaultHomepage()}`;
  }

  // 核心欢迎横幅在本页是否会显示。
  // 依据固定提交的 frontend/discourse/app/components/welcome-banner.gjs：
  //   shouldDisplay = enable_welcome_banner && matchesLocation && displayForRoute
  // matchesLocation 恒为真——application.gjs 在 below_site_header 与
  // above_topic_content 两处无条件渲染 <WelcomeBanner>，两个位置都被占用。
  // displayForRoute 的分支照抄 welcome-banner.gjs 的 #shouldDisplayForRoute。
  get coreWelcomeBannerVisible() {
    if (!this.siteSettings.enable_welcome_banner) {
      return false;
    }

    const route = this.router.currentRouteName;

    switch (this.siteSettings.welcome_banner_page_visibility) {
      case "top_menu_pages":
        return (this.siteSettings.top_menu || "")
          .split("|")
          .some((item) => `${TOPIC_ROUTE_PREFIX}${item}` === route);
      case "homepage":
        return route === `${TOPIC_ROUTE_PREFIX}${defaultHomepage()}`;
      case "discovery":
        return typeof route === "string" && route.startsWith(TOPIC_ROUTE_PREFIX);
      case "all_pages":
        // 保守处理：核心在该分支还会排除一张核心内部的排除名单，
        // 这里不复刻那张名单，一律视作核心横幅已占位，避免重复入口。
        return true;
      default:
        return false;
    }
  }

  get shouldDisplay() {
    return (
      settings.endfield_archive_banner === true &&
      this.isSiteHomepage &&
      !this.coreWelcomeBannerVisible
    );
  }

  <template>
    {{#if this.shouldDisplay}}
      <section
        class="endfield-archive-banner"
        aria-labelledby="endfield-archive-banner-title"
      >
        <div class="endfield-archive-banner__body">
          <p class="endfield-archive-banner__label">
            {{i18n (themePrefix "endfield_archive.banner_label")}}
          </p>
          <h2
            class="endfield-archive-banner__title"
            id="endfield-archive-banner-title"
          >
            {{i18n (themePrefix "endfield_archive.banner_title")}}
          </h2>
          <p class="endfield-archive-banner__copy">
            {{i18n (themePrefix "endfield_archive.banner_copy")}}
          </p>
        </div>
        <div class="endfield-archive-banner__survey" aria-hidden="true"></div>
      </section>
    {{/if}}
  </template>
}
