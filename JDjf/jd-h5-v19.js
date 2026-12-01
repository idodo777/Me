// 京东商品页转链（主路是京东 App）：item.m.jd.com 商品页 / item.jd.com 桌面版 / ware/view.action / ccc-x/dsp/nc 点击追踪 / in.m.jd.com 图文详情页 / api.m.jd.com shortUrl（购物车/订单/常购清单点商品时 App 生成分享链）
// 点开商品弹一条返利通知，点通知一键跳转到返利后的商品页；转链走联盟站 unionpc 接口（POST），Cookie 用 jd-union.js 从 union.jd.com 网页会话里抓的 flash+thor
// 同一商品 30 秒内只转一次，防重复弹；ccc-x 只认 ext 解出来是商品链接的才转；图文详情页按商品号转；shortUrl 只认 body 里 originUrl 是商品链接的才转

export default async function (ctx) {
const jfSw = ctx.env? ctx.env.JF_CONVERT: undefined;
if (jfSw === "false" || jfSw === false) return; // 只有明确关才停，undefined 当开（Egern 有时不传 env，旧写法 ctx.env 未定义会直接抛错静默）
const url = String((ctx.request && ctx.request.url) || "");
let productUrl = "";

// ① H5 商品页直链
if (/^https?:\/\/item\.m\.jd\.com\/product\/\d+\.html/.test(url)) {
productUrl = url;
}
// ①b 桌面版商品页
else if (/^https?:\/\/item\.jd\.com\/\d+\.html/.test(url)) {
productUrl = url;
}
// ①c 微信 H5 商品页（ware/view.action?wareId=）
else if (/^https?:\/\/item\.m\.jd\.com\/ware\/view\.action\?wareId=\d+/.test(url)) {
productUrl = url;
}
// ② 京东 App 商品页：图文详情页 in.m.jd.com/product/graphext/<商品号>.html（个人中心购买记录点进商品也会加载）
else if (/^https?:\/\/in\.m\.jd\.com\/product\/graphext\/(\d+)\.html/.test(url)) {
const gm = url.match(/\/graphext\/(\d+)\.html/);
productUrl = `https://item.m.jd.com/product/${gm[1]}.html`;
}
// ③ 京粉 H5 页点商品：ccc-x/dsp/nc 追踪，ext 是 base64 的商品链接
else if (/^https?:\/\/ccc-x\.jd\.com\/dsp\/nc/.test(url)) {
try {
const m = url.match(/[?&]ext=([^&]+)/);
if (!m) return;
let raw = m[1];
try {
raw = decodeURIComponent(raw);
} catch (e) {}
const dec = b64decode(raw);
// 追踪 ext 里可能是多种商品页地址，逐个认：移动版 / 桌面版 / view.action / 图文详情页 / lps 短链
const pm = dec.match(/https?:\/\/item\.m\.jd\.com\/product\/(\d+)\.html/);
const dm = dec.match(/https?:\/\/item\.jd\.com\/(\d+)\.html/);
const vm = dec.match(/https?:\/\/item\.m\.jd\.com\/ware\/view\.action\?wareId=(\d+)/);
const gm = dec.match(/https?:\/\/in\.m\.jd\.com\/product\/graphext\/(\d+)\.html/);
const lm = dec.match(/https?:\/\/lps\.jd\.com\/yh\/(\d+)/);
const hit = pm || dm || vm || gm || lm;
if (!hit) {
ctx.notify({ title: "京东京粉转链", body: "ext 不是商品链接：" + dec.slice(0, 80) });
return;
}
productUrl = "https://item.m.jd.com/product/" + hit[1] + ".html";
} catch (e) {
return;
}
}
// ④ 购物车/订单/常购清单点商品：App 打开商品页时调 shortUrl 生成分享链，POST body 里带 originUrl（商品页地址）
// 定位版：每条走不通的路都弹一条诊断，不再静默
else if (/^https?:\/\/api\.m\.jd\.com\/.*functionId=shortUrl/.test(url)) {
try {
const bodyText = await ctx.request.text();
if (!bodyText) {
ctx.notify({ title: "京东京粉转链", body: "shortUrl 诊断：规则已触发，但 body 为空" });
return;
}
const bm = bodyText.match(/(?:^|&)body=([^&]*)/);
if (!bm) {
ctx.notify({ title: "京东京粉转链", body: "shortUrl 诊断：body 长度 " + bodyText.length + "，无 body 参数" });
return;
}
let inner = bm[1];
try { inner = decodeURIComponent(inner); } catch (e) {}
let originUrl = "";
try {
const obj = JSON.parse(inner);
if (obj && obj.originUrl) originUrl = String(obj.originUrl);
} catch (e) {
const om = inner.match(/originUrl[^"]*"((?:\\.|[^"\\])*)/);
if (om) originUrl = om[1].replace(/\\\//g, "/");
}
if (!originUrl) {
ctx.notify({ title: "京东京粉转链", body: "shortUrl 诊断：body 有参数但解不出 originUrl，前 80 字：" + inner.slice(0, 80) });
return;
}
// originUrl 可能是多种商品页地址：移动版 / 桌面版 / 京东健康 diansong / view.action / 图文详情页 / lps 短链
const pm = originUrl.match(/https?:\/\/item\.m\.jd\.com\/product\/(\d+)\.html/);
const dm = originUrl.match(/https?:\/\/item\.jd\.com\/(\d+)\.html/);
const hm = originUrl.match(/https?:\/\/diansong\.jingdonghealth\.cn\/product\/(\d+)/);
const vm = originUrl.match(/https?:\/\/item\.m\.jd\.com\/ware\/view\.action\?wareId=(\d+)/);
const gm = originUrl.match(/https?:\/\/in\.m\.jd\.com\/product\/graphext\/(\d+)\.html/);
const lm = originUrl.match(/https?:\/\/lps\.jd\.com\/yh\/(\d+)/);
const hit = pm || dm || hm || vm || gm || lm;
if (!hit) {
ctx.notify({ title: "京东京粉转链", body: "shortUrl 诊断：originUrl 不是商品链接：" + originUrl.slice(0, 80) });
return;
}
productUrl = "https://item.m.jd.com/product/" + hit[1] + ".html";
} catch (e) {
return;
}
} else {
return;
}

// 同一商品 30 秒内只转一次（追踪可能连发两次）
let skuM = productUrl.match(/\/(\d+)\.html/);
if (!skuM) skuM = productUrl.match(/wareId=(\d+)/);
const sku = skuM? skuM[1]: productUrl;
try {
const last = ctx.storage.get("jd_h5_last") || "";
const parts = last.split("|");
if (parts[0] === sku && Date.now() - Number(parts[1] || 0) < 30000) {
ctx.notify({ title: "京东京粉转链", body: "该商品 30 秒内已转过，稍后再点" });
return;
}
ctx.storage.set("jd_h5_last", sku + "|" + String(Date.now()));
} catch (e) {}

const convCookie = getConvertCookie(ctx);

// 转链 8 秒硬超时：挂住也不拖死通知
const conv = await withTimeout(convert(ctx, productUrl, convCookie), 8000, "TIMEOUT");

let openUrl = "";
let msg = "";
if (conv === "TIMEOUT") {
msg = "转链超时（8 秒没返回）";
} else if (conv && typeof conv === "object") {
if (conv.msg) msg = conv.msg;
if (conv.convertURL) openUrl = conv.convertURL;
} else if (typeof conv === "string" && conv) {
msg = conv;
}
// 任何情况都弹一条，写清原因，杜绝“打开商品什么都没有”
if (!msg) msg = "该商品暂无返利信息";

if (openUrl) {
ctx.notify({ title: "京东京粉转链", body: msg, action: { type: "openUrl", url: openUrl}});
} else {
ctx.notify({ title: "京东京粉转链", body: msg});
}
// http_request 脚本不返回内容，原请求原样放行
}

// base64 解码（纯 JS，不依赖 atob）
function b64decode(input) {
let s = String(input || "").replace(/-/g, "+").replace(/_/g, "/");
while (s.length % 4) s += "=";
const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
let out = "";
for (let i = 0; i + 3 < s.length + 1 && i < s.length; i += 4) {
const a = chars.indexOf(s[i]);
const b = chars.indexOf(s[i + 1]);
const c = chars.indexOf(s[i + 2]);
const d = chars.indexOf(s[i + 3]);
if (a < 0 || b < 0) break;
const n = (a << 18) | (b << 12) | ((c < 0? 0: c) << 6) | (d < 0? 0: d);
out += String.fromCharCode((n >> 16) & 255);
if (c >= 0) out += String.fromCharCode((n >> 8) & 255);
if (d >= 0) out += String.fromCharCode(n & 255);
}
return out;
}

// 任意 promise 超时即返回 fallback，不抛错
function withTimeout(p, ms, fallback) {
return Promise.race([
p,
new Promise((resolve) => setTimeout(() => resolve(fallback), ms)),
]);
}

// 转链只用联盟站网页会话凭证（jd_union_web_cookie，flash+thor/pt_st）；京东 App 请求里的 wskey 与 App 的 pt_key 均不认

function getConvertCookie(ctx) {
try {
const u = ctx.storage.get("jd_union_web_cookie") || "";
if (u) return u;
} catch (e) {}
return "";
}

// ---------- 京粉转链（联盟站万能转链同款：appid=unionpc + loginType=3 + POST，不用 h5st） ----------

async function convert(ctx, url, cookie) {
if (!cookie) return "转链无联盟站凭证：请先在 Safari 打开一次 union.jd.com（登录状态），打开页面就会自动抓取";
let id;
if (url.includes("item.m.jd") || url.includes("item.jd")) {
let m = url.match(/(\d+)\.html/);
if (!m) m = url.match(/wareId=(\d+)/);
if (!m) return "";
id = m[1];
url = `https://item.m.jd.com/product/${id}.html`;
} else if (url.includes("m.jingxi") || url.includes("wq.jd.com")) {
const m = url.match(/sku=(\d+)/);
if (!m) return "";
id = m[1];
url = `https://wq.jd.com/item/view?sku=${id}`;
} else if (url.includes("kpl.m.jd")) {
const m = url.match(/wareId=(\d+)/);
if (!m) return "";
id = m[1];
url = `https://kpl.m.jd.com/product?wareId=${id}`;
}

const bodyObj = {
funName: "getSuperClickUrl",
param: { partialSuccess: 1, materialInfo: url, ext1: "200|100_3|"},
clientPageId: "jingfen_pc",
};
const t = Date.now();
const apiUrl =
`https://api.m.jd.com/api?functionId=ConvertSuperLink&appid=unionpc&_=${t}&loginType=3`;

let resp;
try {
resp = await ctx.http.post(apiUrl, {
headers: {
Cookie: cookie,
Referer: "https://union.jd.com/proManager/custompromotion",
"User-Agent":
"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
"content-type": "application/x-www-form-urlencoded",
},
body: "body=" + encodeURIComponent(JSON.stringify(bodyObj)),
});
} catch (e) {
return "转链请求失败（网络不通或被拦截）";
}

let data;
try {
data = JSON.parse(await resp.text());
} catch (e) {
const st = resp && resp.status? resp.status: "?";
if (String(st) === "403") return "转链被拒（403）：会话可能过期或被限流，请在 Safari 重新打开一次 union.jd.com 再试";
return "转链返回异常（状态 " + st + "）";
}

const d = data.data || {};
if (data.code === 200) {
const text = (d.formatContext || d.originalContext || "").trim();
if (!text) return { msg: "转链成功但无文案", convertURL: ""};
const lm = text.match(/https:\/\/u\.jd\.com\/[A-Za-z0-9]+/);
return { msg: text, convertURL: lm? lm[0]: ""};
}
return `转链失败（code ${data.code}）`;
}
