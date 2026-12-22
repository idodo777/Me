// 京东 CK 获取（Egern 版）0.19
// 原脚本：jd_ck_wsck.js（QuantumultX 版，用户提供，未署名）
// 抓 JD_COOKIE（pt_pin + pt_key）与 JD_WSCK（pin + wskey），只抓取 + 存 Egern + 通知
// 不自动同步、不发任何网络请求。抓到后手动发给 Muse，由 Muse 手动同步青龙。
// 用法：点京东 App「我的」下拉刷新才抓。只认我的页 newUserInfo 新返回的登录态
//   （响应体 userInfoSns.pin 校验通过）才捕获；退出/未登录的残留 Cookie 不抓。
//   mars 的 pt_key 只在我的页校验通过后 120 秒内、且 pt_pin 与登录 pin 一致时抓。
// 存储：ctx.storage（Egern 官方持久化接口）。ctx.env 是只读入参，脚本写不回去，
//   故凭证存在 storage 里；每抓到一个新账号，通知栏里给完整凭证，复制了发给 Muse。
// 键：JD_COOKIE / JD_WSCK（多账号换行拼串，与原脚本同一格式）
//    JD_PIN_TMP / JD_WSKEY_TMP（暂存：wskey 先到、pin 后到时配对用）
// pin 从请求体取：Egern request 脚本可读 ctx.request.text()（官方 API），
//   须 .sgmodule 里 requires-body=1；只在 Cookie 里没 pin 且是 client.action 请求时才读体。
//   若 pin 仍为空：Cookie 里通常有 pt_pin 可兜底；实在没有时，多刷几次京东 App 再抓。
// 上游作者：用户提供，未署名
// 更新时间：2026-12-15
// 拦截数量：2（api.m.jd.com、mars.jd.com）
// 脚本数量：1
// 上游来源：无（用户直接发的文件，无上游链接）

async function __main(ctx) {
  try {
    await main(ctx);
  } catch (e) {
    try {
      const now = Date.now();
      const last = Number(ctx.storage.get("jd_ck_notify_crash") || 0);
      if (now - last >= 3600000) {
        ctx.storage.set("jd_ck_notify_crash", String(now));
        ctx.notify({ title: "京东 CK 获取出错", body: "脚本内部异常：" + (e && e.message ? e.message : String(e)) });
      }
    } catch (e2) {}
  }
  return {};
}

const VAR_COOKIE = "JD_COOKIE";
const VAR_WSCK = "JD_WSCK";
const TMP_PIN = "JD_PIN_TMP";
const TMP_WSKEY = "JD_WSKEY_TMP";

function getCookieVal(cookie, name) {
  try {
    const m = cookie.match(new RegExp("(?:^|;\\s*)" + name + "=([^;]+)"));
    return m ? m[1].trim() : "";
  } catch (e) {
    return "";
  }
}

async function main(ctx) {
  function log(m) {
    try {
      console.log("[jd-ck] " + m);
    } catch (e) {}
  }
  const env = (ctx && ctx.env) || {};
  const sw = env["抓取开关"];
  const off = sw === "0" || sw === "false" || sw === false || sw === 0 || sw === "off";
  if (off) {
    try {
      if (ctx.storage.get("jd_ck_off_noticed") !== "1") {
        ctx.storage.set("jd_ck_off_noticed", "1");
        ctx.notify({ title: "京东 CK 获取未开", body: "模块里“抓取开关”是关的，打开后才抓" });
      }
    } catch (e) {}
    log("开关未开");
    return {};
  }
  try {
    ctx.storage.set("jd_ck_off_noticed", "");
  } catch (e) {}

  function getData(k) {
    try {
      return ctx.storage.get(k) || "";
    } catch (e) {
      return "";
    }
  }
  function setData(v, k) {
    try {
      ctx.storage.set(k, v);
    } catch (e) {}
  }
  function getList(name) {
    const val = getData(name);
    return val ? val.split("\n").filter((x) => x.trim()) : [];
  }
  function setList(name, list) {
    setData(list.join("\n"), name);
  }
  function appendAccount(varName, keyName, entry, title, desc) {
    const list = getList(varName);
    const key = getCookieVal(entry, keyName);
    if (!key) return false;
    let exists = false;
    for (const item of list) {
      if (getCookieVal(item, keyName) === key) { exists = true; break; }
    }
    if (!exists) { list.push(entry); setList(varName, list); }
    // 15秒节流:同一凭证15秒内只通知一次
    let _h = 0; const _fp = varName + "|" + key;
    for (let i = 0; i < _fp.length; i++) _h = ((_h << 5) - _h + _fp.charCodeAt(i)) | 0;
    const _tsKey = "jd_ck_notify_" + (_h >>> 0);
    const _now = Date.now(); const _last = Number(getData(_tsKey) || 0);
    if (_now - _last < 15000) { log(title + " 15秒内已通知过同一凭证，跳过"); return !exists; }
    setData(String(_now), _tsKey);
    try {
      ctx.notify({ title: title, subtitle: "✅ " + title + " 获取成功", body: desc + "\n点开通知长按复制整段发给豆豆同步青龙" });
    } catch (e) {}
    log("成功抓取: " + entry);
    return true;
  }
  let cookie = "";
  try {
    const h = ctx.request.headers;
    if (h) {
      if (typeof h.get === "function") cookie = h.get("Cookie") || h.get("cookie") || "";
      if (!cookie) cookie = h["Cookie"] || h["cookie"] || "";
    }
  } catch (e) {}
  if (!cookie) return;

  const url = String((ctx.request && ctx.request.url) || "");
  const isMyPage = url.indexOf("api.m.jd.com/client.action") !== -1 && /[?&]functionId=newUserInfo(?:&|$)/.test(url);
  const isMars = url.indexOf("mars.jd.com/log/sdk/v2") !== -1;
  if (!isMyPage && !isMars) return;

  const VALID_TS = "jd_ck_my_valid_ts";
  const VALID_PIN = "jd_ck_my_valid_pin";
  let pin = "";

  if (isMyPage) {
    // 只认我的页这次新返回的登录态：响应体没有 userInfoSns.pin = 未登录/已退出，
    // 请求头里残留的旧 wskey 一律不抓，并清掉之前的校验标记。
    let snsPin = "";
    try {
      const body = JSON.parse((await ctx.response.text()) || "{}");
      const sns = body && body.userInfoSns ? body.userInfoSns : null;
      if (sns) snsPin = sns.pin || sns.unickName || "";
    } catch (e) {}
    if (!snsPin) {
      setData("", VALID_TS);
      setData("", VALID_PIN);
      setData("", TMP_WSKEY);
      log("我的页未返回登录态，残留凭证不抓");
      return;
    }
    try { pin = decodeURIComponent(snsPin); } catch (e) { pin = snsPin; }
    setData(String(Date.now()), VALID_TS);
    setData(pin, VALID_PIN);
    setData("", TMP_WSKEY);
  } else {
    // mars 日志请求本身不证明登录态：只在我的页刚校验通过后短窗口内才抓 pt_key
    const ts = Number(getData(VALID_TS) || 0);
    pin = getData(VALID_PIN) || "";
    if (!pin || Date.now() - ts > 120000) {
      log("未经我的页登录校验，mars 残留凭证不抓");
      return;
    }
  }

  // 取本次请求头里的新凭证（不合成、不复用暂存的旧 wskey）
  const wskey = getCookieVal(cookie, "wskey");
  if (wskey && pin) {
    appendAccount(VAR_WSCK, "wskey", "pin=" + encodeURIComponent(pin) + ";wskey=" + wskey + ";",
      "京东 WSCK", "pin: " + pin + "\nwskey: " + wskey);
  }

  const ptKey = getCookieVal(cookie, "pt_key");
  const ptPin = getCookieVal(cookie, "pt_pin");
  if (ptKey && ptPin) {
    let ptPinDec = ptPin;
    try { ptPinDec = decodeURIComponent(ptPin); } catch (e) {}
    if (ptPinDec === pin) {
      appendAccount(VAR_COOKIE, "pt_key", "pt_pin=" + ptPin + ";pt_key=" + ptKey + ";",
        "京东 Cookie", "pt_pin: " + ptPin + "\npt_key: " + ptKey);
    } else {
      log("pt_pin 与我的页登录 pin 不一致，不抓");
    }
  }

}

// ---- Pipe/Surge 兼容垫片: 把 Surge $ API 桥成 Egern ctx ----
(async () => {
  const __realDone = $done; const __realNotify = $notification; const __realStore = $persistentStore; const __realHttp = $httpClient;
  const __h = (typeof $request !== "undefined" && $request.headers) || {};
  const __headers = {
    get: (k) => { for (const n in __h) if (n.toLowerCase() === String(k).toLowerCase()) return __h[n]; return null; },
    getAll: (k) => { const v = __headers.get(k); return v == null ? null : [v]; },
    forEach: (cb) => { for (const n in __h) cb(__h[n], n); },
  };
  const __env = {};
  try { String(typeof $argument !== "undefined" ? $argument : "").split("&").forEach(p => { const i = p.indexOf("="); if (i > 0) __env[p.slice(0, i)] = p.slice(i + 1); }); } catch (e) {}
  const __http = {};
  ["get","post","put","delete","head","patch","options"].forEach(m => {
    __http[m] = (opt) => new Promise((resolve, reject) => {
      const o = typeof opt === "string" ? { url: opt } : (opt || {});
      __realHttp[m]({ url: o.url, headers: o.headers || {}, body: o.body }, (err, resp, data) => {
        if (err) return reject(new Error(String(err)));
        resolve({ status: resp && resp.status, headers: (resp && resp.headers) || {}, text: async () => data || "", json: async () => JSON.parse(data || "{}") });
      });
    });
  });
  const __ctx = {
    env: __env,
    storage: { get: (k) => __realStore.read(k), set: (k, v) => __realStore.write(String(v), k) },
    notify: (o) => __realNotify.post((o && o.title) || "", (o && o.subtitle) || "", (o && o.body) || ""),
    http: __http,
  };
  if (typeof $request !== "undefined") __ctx.request = { url: $request.url, method: $request.method, headers: __headers, text: async () => $request.body || "" };
  if (typeof $response !== "undefined") __ctx.response = { status: $response.status, headers: $response.headers || {}, text: async () => $response.body || "" };
  try { await __main(__ctx); } catch (e) {}
  __realDone({});
})();
