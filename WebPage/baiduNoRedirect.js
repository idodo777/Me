// WebPage 网页去广告（Egern 版）· baiduNoRedirect.js
// 原作: RuCu6 · 上游: https://rucu6.pages.dev/Plugins/webpage.lpx
// 上游更新: 2026-12-13 · 移植: 上游逻辑原样,外层桥接 $request/$response/$done 到 Egern ctx
export default async function (ctx) {
  const __headers = {};
  try { ctx.request.headers.forEach((v, k) => { __headers[k] = v; }); } catch (e) {}
  globalThis.$request = { url: ctx.request.url, method: ctx.request.method, headers: __headers };
  let __body = "";
  try { __body = await ctx.response.text(); } catch (e) {}
  const __rh = {};
  try { ctx.response.headers.forEach((v, k) => { __rh[k] = v; }); } catch (e) {}
  globalThis.$response = { status: ctx.response.status, statusCode: ctx.response.status, headers: __rh, body: __body };
  globalThis.$persistentStore = {
    read: (k) => { try { const v = ctx.storage.get(k); return v == null ? null : v; } catch (e) { return null; } },
    write: (v, k) => { try { ctx.storage.set(k, v == null ? "" : String(v)); return true; } catch (e) { return false; } },
  };
  globalThis.$notification = { post: (t, s, b) => { try { ctx.notify({ title: String(t ?? ""), subtitle: s ? String(s) : undefined, body: String(b ?? "") }); } catch (e) {} } };
  const __mk = (m) => (opts, cb) => { (async () => { try {
    const o = typeof opts === "string" ? { url: opts } : (opts || {});
    const r = await ctx.http[m](o.url, { headers: o.headers || {}, body: o.body, timeout: 8000 });
    const text = await r.text(); const h = {};
    try { r.headers.forEach((v, k) => { h[k] = v; }); } catch (e) {}
    cb(null, { status: r.status, statusCode: r.status, headers: h, body: text }, text);
  } catch (e) { cb(String(e && e.message || e), null, null); } })(); };
  globalThis.$httpClient = { get: __mk("get"), post: __mk("post") };
  globalThis.$environment = { "surge-version": "5.20.0" };
  globalThis.$argument = {};
  let __doneVal, __finish;
  const __donePromise = new Promise((r) => { __finish = r; });
  globalThis.$done = (v) => { __doneVal = v; __finish(); };
  // ---------- 上游脚本（原样） ----------
/*
引用地址 https://github.com/app2smile/rules/blob/master/js/baidu-no-redirect.js

[rewrite_local]
^https?:\/\/boxer\.baidu\.com\/scheme\?scheme url script-response-header https://gitlab.com/RuCu6/QuanX/-/raw/main/Scripts/baidu/baiduNoRedirect.js

[mitm]
hostname = boxer.baidu.com
*/

const method = $request.method;
const statusCode = $response.statusCode;
const url = $request.url;
let headers = $response.headers;

if (method === "GET" && statusCode === "HTTP/1.1 302 Found" && headers.hasOwnProperty("Location")) {
  if (headers.Location.includes(".apple.com")) {
    let tokenData = getUrlParamValue(url, "tokenData");
    if (tokenData !== null) {
      let tokenDataObj = JSON.parse(decodeURIComponent(tokenData));
      headers.Location = tokenDataObj.url;
    }
  }
}
$done({ headers: headers });

function getUrlParamValue(url, queryName) {
  return Object.fromEntries(
    url
      .substring(url.indexOf("?") + 1)
      .split("&")
      .map((pair) => pair.split("="))
  )[queryName];
}

  // ---------- 桥接收尾 ----------
  await Promise.race([__donePromise, new Promise((r) => setTimeout(r, 9000))]);
  if (__doneVal && typeof __doneVal === "object") {
    if (__doneVal.abort) return { response: { status: 404, body: "" } };
    const __out = {};
    if (__doneVal.body != null) __out.body = __doneVal.body;
    if (__doneVal.headers) __out.headers = __doneVal.headers;
    if (__doneVal.status || __doneVal.statusCode) __out.status = __doneVal.status || __doneVal.statusCode;
    if (Object.keys(__out).length) return __out;
  }
  return {};
}
