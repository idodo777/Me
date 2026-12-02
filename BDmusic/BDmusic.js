// 汽水音乐去广告 —— Egern 版
// 来源: 用户 HTTPS Capture 抓包分析（2026-12-02）；手法参照仓库 TXvideo（腾讯视频净化）
// 机制（TXvideo 式多层净化，不只拦域名）：
//  ① 开屏拉取接口 /luna/advert/splash/brand/retrieve 与 /luna/advert/splash/launch/retrieve
//     返回 launches（为空即无开屏），把 launches 置空，网络层提前拦截；
//  ② 广告配置 /luna/ads/config 是服务器下发的开屏总开关，本脚本把它彻底清干净：
//     开屏 show_time_ms 5000→0（零秒，直接跳过）、拉取超时 3.5 秒/2 秒→100ms、
//     开屏 freq_per_day→0（今日不许出开屏）、开屏 ad_sources 置空（无广告源）、
//     splash_config 的 adn_groups 与 dsp_list 置空（无广告网络、无竞价）；
//     奖励视频 feed_ads_config.reward_duration 30→0（20 秒/30 秒领会员视频直接过，不用等）。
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

    // ② 广告配置：开屏彻底清干净（只动 ad_type=1 的开屏项，奖励 ad_type=2 的源与次数不动）；
    //    奖励视频时长 reward_duration 改 0（直接领，不用等 20 秒/30 秒）
    if (/\/luna\/ads\/config/.test(url)) {
      let changed = false;
      if (Array.isArray(o.ad_unit_configs)) {
        for (const cfg of o.ad_unit_configs) {
          if (!cfg || typeof cfg !== "object") continue;
          const scene = cfg.ad_supported_scene;
          if (!scene || scene.ad_type !== 1) continue;
          if (typeof cfg.show_time_ms === "number" && cfg.show_time_ms !== 0) {
            cfg.show_time_ms = 0;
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
          if (typeof cfg.freq_per_day === "number" && cfg.freq_per_day !== 0) {
            cfg.freq_per_day = 0;
            changed = true;
          }
          if (Array.isArray(cfg.ad_sources) && cfg.ad_sources.length !== 0) {
            cfg.ad_sources = [];
            changed = true;
          }
        }
      }
      if (o.splash_config && typeof o.splash_config === "object") {
        if (Array.isArray(o.splash_config.adn_groups) && o.splash_config.adn_groups.length !== 0) {
          o.splash_config.adn_groups = [];
          changed = true;
        }
        const dsp = o.splash_config.dsp_config;
        if (dsp && typeof dsp === "object" && Array.isArray(dsp.dsp_list) && dsp.dsp_list.length !== 0) {
          dsp.dsp_list = [];
          changed = true;
        }
      }
      if (o.feed_ads_config && typeof o.feed_ads_config === "object") {
        if (typeof o.feed_ads_config.reward_duration === "number" && o.feed_ads_config.reward_duration !== 0) {
          o.feed_ads_config.reward_duration = 0;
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
