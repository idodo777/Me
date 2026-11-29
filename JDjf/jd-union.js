// 京东 CK 自动捕获（Egern 版）3.0
// 2026-11-29 用户令：JDjf 去掉京粉相关内容，只保留自动捕获，并加 CK 失效提醒。
//   2.0 改动：删京粉转链（jdjf.js、jd-h5.js 已删）、删京粉联盟 ID / 京粉 Cookie /
//   JF_CONVERT 三个参数；本模块只做一件事——打开京东联盟站 union.jd.com 即抓
//   Cookie 存起来，并提醒 CK 是否失效。
// 触发：打开京东联盟站 union.jd.com 任一页面（须已登录京东账号）；
//   抓到新的 Cookie 就存起来并弹提醒；已是最新则节流提醒。
// CK 失效提醒：
//   ① 以前抓到过 CK（storage 里有 jd_union_cookie），现在打开联盟站，请求里
//      却没有登录凭证了 → 说明会话已过期，CK 失效，弹提醒并清掉存量，下次重抓；
//   ② 响应体明确提示未登录（请先登录/未登录/跳转登录页）且存量有 CK → 同样判失效。
//   第一次用（存量为空）且没凭证时，只报“未抓到”，不报“失效”，避免误报。
// 注意：本脚本只抓存 Cookie，不转链、不上传服务器；JDWSKEY 的 wskey 同步走
//   独立的 JDwskey 模块。
export default async function (ctx) {
  // 开关：只有明确写 "false" 才算关，其余一律当开（Egern 有时不传 env 值，
  // JDwskey 0.5 同款教训：undefined 也当开）
  const sw = ctx.env ? ctx.env.JDUNION : undefined;
  if (sw === "false" || sw === false || sw === 0 || sw === "0" || sw === "off") return {};

  const now = Date.now();
  const GAP = 3600000; // 1 小时
  function throttled(kind) {
    try {
      const last = Number(ctx.storage.get("jd_union_notify_" + kind) || 0);
      if (now - last < GAP) return true;
      ctx.storage.set("jd_union_notify_" + kind, String(now));
      return false;
    } catch (e) {
      return false;
    }
  }
  function loadStored() {
    try {
      return ctx.storage.get("jd_union_cookie") || "";
    } catch (e) {
      return "";
    }
  }
  function saveStored(v) {
    try {
      ctx.storage.set("jd_union_cookie", v);
    } catch (e) {}
  }
  function clearStored() {
    try {
      ctx.storage.set("jd_union_cookie", "");
    } catch (e) {}
  }
  function notifyExpired(reason) {
    if (throttled("expired")) return;
    ctx.notify({ title: "京东 CK 已失效", body: reason + "，请重新打开京粉 App 登录，联盟站会自动重抓" });
  }

  // ---- 请求里的 Cookie ----
  let cookie = "";
  try {
    const h = ctx.request.headers;
    if (h) {
      if (typeof h.get === "function") cookie = h.get("cookie") || h.get("Cookie") || "";
      if (!cookie) cookie = h["cookie"] || h["Cookie"] || "";
    }
  } catch (e) {}
  const hasCred = !!cookie && /pt_key|wskey|pt_pin/.test(cookie);
  const stored = loadStored();

  // ---- 失效判定 ①：以前有 CK，现在请求里没凭证了 ----
  if (!hasCred && stored) {
    clearStored();
    notifyExpired("联盟站请求里已没有登录凭证");
    return {};
  }

  // ---- 失效判定 ②：响应体明确提示未登录（且存量有 CK）----
  let bodyText = "";
  try {
    bodyText = await ctx.response.text();
  } catch (e) {}
  if (stored && bodyText && /请先登录|未登录|请登录|login_required|\"code\"\s*:\s*401|\"code\"\s*:\s*403/.test(bodyText)) {
    clearStored();
    notifyExpired("联盟站响应提示未登录");
    return {};
  }

  // ---- 没凭证：第一次用，只报未抓到，不报失效 ----
  if (!hasCred) {
    if (!throttled("miss")) {
      ctx.notify({ title: "京东 CK 未抓到", body: "本次请求里没有京东登录凭证，请先在联盟站登录京东账号" });
    }
    return {};
  }

  // ---- 有凭证：抓到，存起来 ----
  if (stored === cookie) {
    if (!throttled("same")) {
      ctx.notify({ title: "京东 CK 已是最新", body: "联盟站 Cookie 未变，继续用它" });
    }
    return {};
  }
  saveStored(cookie);
  ctx.notify({ title: "京东 CK 已捕获", body: "已存好，失效时会自动提醒" });
  return {};
}
