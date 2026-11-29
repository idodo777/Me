// 京东 CK 自动捕获（Egern 版）4.0
// 2026-11-29 用户令：JDjf 去掉京粉相关内容，只保留自动捕获，并加 CK 失效提醒。
//   2.0 改动：删京粉转链（jdjf.js、jd-h5.js 已删）、删京粉联盟 ID / 京粉 Cookie /
//   JF_CONVERT 三个参数；本模块只做一件事——打开京东联盟站 union.jd.com 即抓
//   Cookie 存起来，并提醒 CK 是否失效。
//   2.1（用户令：自动返利跳转要保留）：恢复转链，本文件不变。
//   4.1（用户令：通知改成“京粉Cookie已获取”换行“账号：Xxxxxxx”）：捕获提醒显示账号
//   （从 Cookie 里取 pt_pin）。
//   4.0 修复（用户报“每次都会获取 10 次”）：以前拿整条 Cookie 字符串逐字比对，
//   联盟站一次打开会发十来个请求，每条请求的 Cookie 头都略有不同（多/少几个
//   字段、顺序不同），逐字比每次都判“变了”，于是连弹 10 条“已捕获”。
//   现改成只比身份字段（pt_key / pt_pin / wskey），这三样没变就当同一份 CK，
//   只存一次、只弹一次；“已捕获”再加 5 分钟节流兜底。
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
  const GAP = 3600000; // 1 小时（“已是最新 / 未抓到”类提醒）
  const CAPTURE_GAP = 300000; // 5 分钟（“已捕获”兜底节流）
  function throttled(kind, gap) {
    try {
      const last = Number(ctx.storage.get("jd_union_notify_" + kind) || 0);
      if (now - last < gap) return true;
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
    if (throttled("expired", GAP)) return;
    ctx.notify({ title: "京东 CK 已失效", body: reason + "，请重新打开京粉 App 登录，联盟站会自动重抓" });
  }

  // ---- 身份字段：只比 pt_key / pt_pin / wskey，忽略 Cookie 头里其他杂项 ----
  function identity(cookie) {
    const parts = [];
    try {
      for (const k of ["pt_key", "pt_pin", "wskey"]) {
        const m = cookie.match(new RegExp(k + "=([^;]+)"));
        if (m) parts.push(k + "=" + m[1]);
      }
    } catch (e) {}
    return parts.join(";");
  }

  // ---- 取账号（pt_pin）----
  function getPin(cookie) {
    try {
      const m = cookie.match(/pt_pin=([^;]+)/);
      if (m) return decodeURIComponent(m[1]);
    } catch (e) {}
    return "";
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
  if (stored && bodyText && /请先登录|未登录|请登录|login_required|"code"\s*:\s*401|"code"\s*:\s*403/.test(bodyText)) {
    clearStored();
    notifyExpired("联盟站响应提示未登录");
    return {};
  }

  // ---- 没凭证：第一次用，只报未抓到，不报失效 ----
  if (!hasCred) {
    if (!throttled("miss", GAP)) {
      ctx.notify({ title: "京东 CK 未抓到", body: "本次请求里没有京东登录凭证，请先在联盟站登录京东账号" });
    }
    return {};
  }

  // ---- 有凭证：按身份字段比对，同一份 CK 只存一次、只弹一次 ----
  const newId = identity(cookie);
  const oldId = identity(stored);
  if (oldId && newId && oldId === newId) {
    if (!throttled("same", GAP)) {
      const pin = getPin(cookie);
      ctx.notify({ title: "京粉Cookie已是最新", body: pin ? "账号：" + pin : "联盟站 Cookie 未变，继续用它" });
    }
    return {};
  }
  saveStored(cookie);
  if (throttled("captured", CAPTURE_GAP)) return {};
  const pin = getPin(cookie);
  ctx.notify({ title: "京粉Cookie已获取", body: pin ? "账号：" + pin : "已存好，失效时会自动提醒" });
  return {};
}
