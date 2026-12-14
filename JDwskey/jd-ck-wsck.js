// 京东 CK 获取（Egern 版）0.18
// 原脚本：jd_ck_wsck.js（QuantumultX 版，用户提供，未署名）
// 抓 JD_COOKIE（pt_pin + pt_key）与 JD_WSCK（pin + wskey），只抓取 + 存 Egern + 通知
// 不自动同步、不发任何网络请求。抓到后手动发给 Muse，由 Muse 手动同步青龙。
// 用法：打开京东 App「我的」下拉刷新，点首页下拉刷新，多试几次；WSCK 难抓
// 存储：ctx.storage（Egern 官方持久化接口）。ctx.env 是只读入参，脚本写不回去，
//   故凭证存在 storage 里；每抓到一个新账号，通知栏里给完整凭证，复制了发给 Muse。
// 键：JD_COOKIE / JD_WSCK（多账号换行拼串，与原脚本同一格式）
//    JD_PIN_TMP / JD_WSKEY_TMP（暂存：wskey 先到、pin 后到时配对用）
// pin 从请求体取：Egern request 脚本可读 ctx.request.text()（官方 API），
//   须 .sgmodule 里 requires-body=1；只在 Cookie 里没 pin 且是 client.action 请求时才读体。
//   若 pin 仍为空：Cookie 里通常有 pt_pin 可兜底；实在没有时，多刷几次京东 App 再抓。
// 上游作者：用户提供，未署名
// 更新时间：2026-12-07
// 拦截数量：2（api.m.jd.com、mars.jd.com）
// 脚本数量：1
// 上游来源：无（用户直接发的文件，无上游链接）

export default async function (ctx) {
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
  async function getBodyPin() {
    let body = "";
    try {
      if (ctx.request && typeof ctx.request.text === "function") body = (await ctx.request.text()) || "";
    } catch (e) {}
    if (!body) return "";
    let text = body;
    try {
      text = decodeURIComponent(body);
    } catch (e) {}
    const enc = (v) => (v && v.indexOf("%") > -1 ? v : encodeURIComponent(v));
    let m = text.match(/"userId"\s*:\s*"([^"]+)"/);
    if (m) return enc(m[1]);
    m = body.match(/(?:^|&)userId=([^&]+)/);
    if (m) return enc(m[1]);
    m = text.match(/(?:^|[?&])pin=([^&]+)/);
    if (m) return enc(m[1]);
    return "";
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
  const isClientAction = url.indexOf("api.m.jd.com/client.action") !== -1;

  // 1) 取 pin：Cookie 里优先，其次从请求体 userId 里取
  let pin =
    getCookieVal(cookie, "pin") ||
    getCookieVal(cookie, "pt_pin") ||
    getCookieVal(cookie, "pwdt_id") ||
    "";
  if (!pin && isClientAction) pin = await getBodyPin();
  if (pin) {
    if ((getData(TMP_PIN) || "") !== pin) setData(pin, TMP_PIN);
  }

  // 2) 取 wskey → JD_WSCK
  const wskey = getCookieVal(cookie, "wskey");
  if (wskey) {
    if (pin) {
      appendAccount(VAR_WSCK, "wskey", "pin=" + pin + ";wskey=" + wskey + ";",
        "京东 WSCK", "pin: " + pin + "\nwskey: " + wskey);
    } else {
      // 暂时没拿到 pin，先存起来，等后面请求拿到 pin 再合成
      const stash = getList(TMP_WSKEY);
      if (stash.indexOf(wskey) === -1) {
        stash.push(wskey);
        setList(TMP_WSKEY, stash);
        log("暂未取到 pin，已暂存 wskey");
      }
    }
  }

  // 3) 取 pt_pin / pt_key → JD_COOKIE
  const ptKey = getCookieVal(cookie, "pt_key");
  const ptPin = getCookieVal(cookie, "pt_pin");
  if (ptKey && ptPin) {
    appendAccount(VAR_COOKIE, "pt_key", "pt_pin=" + ptPin + ";pt_key=" + ptKey + ";",
      "京东 Cookie", "pt_pin: " + ptPin + "\npt_key: " + ptKey);
    if (!pin) pin = ptPin;
  }

  // 4) 若之前暂存过 wskey，现在有 pin 了，合成并写入 JD_WSCK
  const finalPin = pin || getData(TMP_PIN) || "";
  if (finalPin) {
    const stash = getList(TMP_WSKEY);
    if (stash.length) {
      let changed = false;
      for (const w of stash) {
        if (appendAccount(VAR_WSCK, "wskey", "pin=" + finalPin + ";wskey=" + w + ";",
          "京东 WSCK", "pin: " + finalPin + "\nwskey: " + w)) {
          changed = true;
        }
      }
      if (changed) setData("", TMP_WSKEY);
    }
  }
}
