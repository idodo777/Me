// 汽水音乐去广告 —— Egern 版
// 来源: 用户 HTTPS Capture 抓包分析（2026-12-02）
// 机制: 开屏广告由 /luna/advert/splash/brand/retrieve 与 /luna/advert/splash/launch/retrieve 下发；
//       响应体 launches 为空时 App 不显示开屏。本脚本把 launches 置空，
//       在网络层提前拦截（开屏未渲染、无闪烁），其余字段原样保留。

export default async function (ctx) {
  try {
    if (!ctx.response) return {};
    let s = "";
    try {
      s = await ctx.response.text();
    } catch (e) {
      return {};
    }
    if (!s || s.indexOf("launches") < 0) return {};
    let o;
    try {
      o = JSON.parse(s);
    } catch (e) {
      return {};
    }
    if (!o || typeof o !== "object" || !Array.isArray(o.launches)) return {};
    if (o.launches.length === 0) return {};
    o.launches = [];
    return { body: JSON.stringify(o) };
  } catch (e) {
    return {};
  }
}
