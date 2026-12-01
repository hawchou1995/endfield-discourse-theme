import { apiInitializer } from "discourse/lib/api";
import EndfieldArchiveBanner from "../components/endfield-archive-banner.gjs";

// 挂到核心公开出口，只在 discovery 布局出现；组件自身再收窄到站点首页。
export default apiInitializer((api) => {
  api.renderInOutlet("discovery-list-controls-above", EndfieldArchiveBanner);
});
