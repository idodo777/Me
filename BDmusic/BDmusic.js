// 汽水音乐去广告 —— Egern 版
// 来源: 用户 HTTPS Capture 抓包分析（2026-12-02）
// 机制:
//  ① 开屏拉取接口 /luna/advert/splash/brand/retrieve 与 /luna/advert/splash/launch/retrieve
//     返回 launches（为空即无开屏），本脚本把 launches 置空，网络层提前拦截；
//  ② 广告配置 /luna/ads/config 里开屏的 show_time_ms=5000（开屏停 5 秒）、
//     cold/hot_realtime_load_timeout_ms（拉广告等 3.5 秒/2 秒）是 App 等待的根源，
//     本脚本把它们改到最小（1ms / 100ms），让 App 跳过开屏、不等超时，直接进首页。
//     其余字段原样保留；任何解析异常一律原样放行。

export default async function (ctx) {
  try {
    if (!ctx.response) return {};
    const url = (ctx.request && ctx.request.url) || "";
    let s = "";
    try {
      s = await ctx.response.text();
    } catch (e) {
      return {};
    }
    if (!s) return {};
    let o;
    try {
      o = JSON.parse(s);
    } catch (e) {
      return {};
    }
    if (!o || typeof o !== "object") return {};

    // ① 开屏拉取：launches 置空
    if (/\/luna\/advert\/splash\/(brand|launch)\/retrieve/.test(url)) {
      if (!Array.isArray(o.launches)) return {};
      if (o.launches.length === 0) return {};
      o.launches = [];
      return { body: JSON.stringify(o) };
    }

    // ② 广告配置：开屏展示时长与拉取超时改到最小
    if (/\/luna\/ads\/config/.test(url)) {
      if (!Array.isArray(o.ad_unit_configs)) return {};
      let changed = false;
      for (const cfg of o.ad_unit_configs) {
        if (!cfg || typeof cfg !== "object") continue;
        const scene = cfg.ad_supported_scene;
        if (!scene || scene.ad_type !== 1) continue;
        if (typeof cfg.show_time_ms === "number" && cfg.show_time_ms !== 1) {
          cfg.show_time_ms = 1;
          changed = true;
        }
        if (typeof cfg.cold_realtime_load_timeout_ms === "number" && cfg.cold_realtime_load_timeout_ms !== 100) {
          cfg.cold_realtime_load_timeout_ms = 100;
          changed = true;
        }
        if (typeof cfg.hot_realtime_load_timeout_ms === "number" && cfg.hot_realtime_load_timeout_ms !== 100) {
          cfg.hot_realtime_load_timeout_ms = 100;
          changed = true;
        }
      }
      if (!changed) return {};
      return { body: JSON.stringify(o) };
    }

    return {};
  } catch (e) {
    return {};
  }
}
