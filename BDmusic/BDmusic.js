// 汽水音乐去广告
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

    // 开屏拉取：launches 置空
    if (/\/luna\/advert\/splash\/(brand|launch)\/retrieve/.test(url)) {
      if (!Array.isArray(o.launches)) return {};
      if (o.launches.length === 0) return {};
      o.launches = [];
      return { body: JSON.stringify(o) };
    }

    // 奖励拉取：每条广告时长归零
    if (/\/luna\/advert\/incentive\/retrieve/.test(url)) {
      let changed = false;
      const m = o.ad_infos_map;
      if (m && typeof m === "object") {
        for (const k of Object.keys(m)) {
          const g = m[k];
          if (!g || !Array.isArray(g.ad_infos)) continue;
          for (const ai of g.ad_infos) {
            if (ai && typeof ai.launch_duration === "number" && ai.launch_duration !== 1) {
              ai.launch_duration = 1;
              changed = true;
            }
            const ci = ai && ai.creative_info;
            if (ci && Array.isArray(ci.video_list) && ci.video_list.length !== 0) {
              ci.video_list = [];
              changed = true;
            }
          }
        }
      }
      if (!changed) return {};
      return { body: JSON.stringify(o) };
    }

    // 奖励配置：时长归零
    if (/\/luna\/advert\/incentive\/config/.test(url)) {
      const f = o.feed_advert_config;
      if (!f || typeof f.advert_duration !== "number" || f.advert_duration === 1) return {};
      f.advert_duration = 1;
      return { body: JSON.stringify(o) };
    }

    // 广告配置：开屏清干净（只动 ad_type=1，奖励不动）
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
      if (o.feed_ads_config && typeof o.feed_ads_config === "object") {
        if (typeof o.feed_ads_config.reward_duration === "number" && o.feed_ads_config.reward_duration !== 1) {
          o.feed_ads_config.reward_duration = 1;
          changed = true;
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
      if (!changed) return {};
      return { body: JSON.stringify(o) };
    }

    return {};
  } catch (e) {
    return {};
  }
}
