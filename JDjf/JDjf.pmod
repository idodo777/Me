// @pipe-pmod 1 module
// 京东京粉（Pipe .pmod 版）
// 上游作者: Tartarus2014 / sempliciy（本地多版重做）；上游更新时间: 脚本 2021-11-03；模块 2022-06-08；本地 3.16
// 拦截数量: 6；脚本数量: 3
// 来源: https://github.com/idodo777/Me/tree/main/JDjf
// 三个本地脚本全内嵌：jdjf.js + jd-union-v8.js + jd-h5-v19.js。api.m.jd.com 响应上两个 handler 都会跑，各自按 functionId 过滤（Pipe 每请求全跑）。

// Egern ctx 垫片：原脚本逻辑原样，只把 ctx.env/storage/notify/http/request/response 接到 Pipe handler。
function __plainHeaders(h){const o={};try{for(const k of h.keys())o[k.toLowerCase()]=h.get(k);}catch(e){}o.get=(n)=>{try{return h.get(n);}catch(e){return o[String(n).toLowerCase()]||null;}};return o;}
function __wrapMsg(m){if(!m)return undefined;return{url:m.url,method:m.method,status:m.status,headers:__plainHeaders(m.headers),text:()=>m.clone().text(),json:()=>m.clone().json(),arrayBuffer:()=>m.clone().arrayBuffer(),bytes:async()=>new Uint8Array(await m.clone().arrayBuffer())};}
async function __fetch(method,url,opts={}){const o={method,headers:opts.headers||{}};if(opts.body!==undefined)o.body=typeof opts.body==='string'||opts.body instanceof Uint8Array?opts.body:JSON.stringify(opts.body);if(opts.policy)o.policy=opts.policy;if(opts.followRedirect===false||opts.redirect==='manual')o.redirect='manual';if(opts.timeout)o.signal=AbortSignal.timeout(opts.timeout);const r=await fetch(url,o);return{status:r.status,headers:__plainHeaders(r.headers),text:()=>r.clone().text(),json:()=>r.clone().json(),arrayBuffer:()=>r.clone().arrayBuffer(),bytes:async()=>new Uint8Array(await r.clone().arrayBuffer())};}
function __ctx(pipe,opts={}){return{env:opts.env||{},widgetFamily:opts.family,device:opts.device||{isDarkMode:false},
storage:{get:(k)=>pipe.storage.get(k)??null,set:(k,v)=>pipe.storage.set(k,v),getJSON:(k)=>{const v=pipe.storage.get(k);return v===undefined?null:v;},setJSON:(k,v)=>pipe.storage.set(k,v)},
notify:(n)=>pipe.notify({title:n.title,subtitle:n.subtitle,body:n.body,url:n.url||(n.action&&n.action.url),copy:n.copy}),
http:{get:(u,o)=>__fetch('GET',u,o),post:(u,o)=>__fetch('POST',u,o)},
request:__wrapMsg(opts.request),response:__wrapMsg(opts.response),abort:()=>({__abort:true})};}
function __apply(result,response){if(!result||typeof result!=='object')return undefined;if(result.__abort)return Response.error();if(result.body!==undefined||result.status!==undefined){const st=result.status||(response&&response.status)||200;return new Response(st===204||st===205||st===304?null:(result.body??null),{status:st,headers:result.headers||(response?Object.fromEntries(response.headers.entries()):{})});}return undefined;}
function __widgetText(o,lines=[]){if(!o||typeof o!=='object')return lines;if(o.type==='text'&&o.text)lines.push(String(o.text));for(const c of o.children||[])__widgetText(c,lines);return lines;}
const jdjfScript = (() => {
// 京东京粉转链（Egern 版）
// 上游：Tartarus2014（脚本）/ sempliciy（Surge 模块），上游更新：脚本 2021-11-03；模块 2022-06-08
// 用法：打开京东商品详情，弹一条返利通知，点通知一键跳转到返利后的商品页；打开京粉 App 即抓 CK 供转链用
// 转链只用已捕获的完整 Cookie（jd_union_cookie），从不用请求里的 wskey；未开通京粉的账号会提示“暂无返利信息”

return async function (ctx) {
  const url = String((ctx.request && ctx.request.url) || "");
  let cookie = "";
  try {
    const h = ctx.request.headers;
    if (h) {
      if (typeof h.get === "function") cookie = h.get("cookie") || "";
      if (!cookie) cookie = h["cookie"] || h["Cookie"] || "";
    }
  } catch (e) {}
  // body 读一次，供商品解析用
  let bodyText = "";
  try {
    bodyText = await ctx.response.text();
  } catch (e) {}

  // 商品页才转链：只认 functionId 精确等于 wareBusiness / lite_wareBusiness / wareBusiness.style / pingou_item；
  // 白名单外的也看响应体，是商品详情结构（有 floors 且抠得出 shareUrl）就照样转，否则静默
  //    只要是商品详情结构（有 floors 且能抠出 shareUrl）就照样转；
  //    不是详情结构就静默返回，不弹、不转。
  let rawFid = "";
  try {
    const fm = url.match(/[?&]functionId=([^&]+)/);
    if (fm) rawFid = decodeURIComponent(fm[1]);
  } catch (e2) {}
  const isPingou = rawFid === "pingou_item";
  const isHealth = rawFid === "wareBusiness.style";
  const isWare =
    rawFid === "wareBusiness" || rawFid === "lite_wareBusiness" || isPingou || isHealth;
  const jfSw = ctx.env ? ctx.env.JF_CONVERT : undefined;
  if (jfSw === "false" || jfSw === false) return; // 只有明确关才停，undefined 当开（Egern 有时不传 env，旧写法 ctx.env 未定义会直接抛错静默）

  let obj;
  try {
    obj = JSON.parse(bodyText);
  } catch (e) {
    // 解析失败只对白名单内的报，非白名单的直接静默（不是商品详情）
    if (!isWare) return;
    // 诊断：报清状态码、编码、长度、functionId 与响应头 60 字，定位到底是空响应、验证页还是编码问题
    let st = "?";
    let enc = "?";
    try {
      st = String(ctx.response && ctx.response.status);
    } catch (e2) {}
    try {
      const h = ctx.response && ctx.response.headers;
      if (h && typeof h.get === "function") {
        enc = h.get("content-encoding") || h.get("Content-Encoding") || "?";
      }
    } catch (e2) {}
    const len = bodyText ? bodyText.length : 0;
    const head = bodyText ? bodyText.replace(/[\r\n\t]+/g, " ").slice(0, 60) : "";
    ctx.notify({
      title: "京东京粉转链",
      body: `解析失败：${st} ${enc} 长度=${len} ${rawFid || "?"}「${head || "（空）"}」`,
    });
    return;
  }

  const floors = (obj && obj.floors) || [];
  const commodity = floors[floors.length - 1];
  const others = (obj && obj.others) || {};
  const domain = (obj && obj.domain) || {};
  let shareUrl = "";
  try {
    if (isPingou) {
      shareUrl = domain.h5Url || "";
    } else if (isHealth) {
      shareUrl = (others.property && others.property.shareUrl) || "";
    } else {
      shareUrl =
        (commodity && commodity.data && commodity.data.property && commodity.data.property.shareUrl) || "";
    }
    // 白名单外的也从详情结构里抠 shareUrl
    if (!shareUrl && !isWare) {
      shareUrl =
        (commodity && commodity.data && commodity.data.property && commodity.data.property.shareUrl) ||
        (others.property && others.property.shareUrl) ||
        domain.h5Url ||
        "";
    }
    // shareUrl 也可能在 commonBaseInfo.data.property.shareUrl；再加全文正则兜底
    if (!shareUrl) {
      try {
        const cb = (obj && obj.commonBaseInfo && obj.commonBaseInfo.data && obj.commonBaseInfo.data.property) || {};
        shareUrl = cb.shareUrl || "";
      } catch (e) {}
    }
    if (!shareUrl) {
      try {
        const rm = bodyText.match(/"shareUrl"\s*:\s*"(https:\/\/item\.m\.jd\.com\/product\/\d+\.html)"/);
        if (rm) shareUrl = rm[1];
      } catch (e) {}
    }
  } catch (e) {
    shareUrl = "";
  }
  if (!shareUrl) {
    if (!isWare) return; // 非白名单且无 shareUrl：不是商品详情，静默
    ctx.notify({ title: "京东京粉转链", body: "没取到商品链接，商品页结构可能变了" });
    return;
  }

  const autoScheme = isHealth ? "openApp.jdHealth" : "openjd";
  const convCookie = getConvertCookie(ctx);

  // 转链 4 秒硬超时：挂住也不拖死通知
  let conv = await withTimeout(convert(ctx, shareUrl, convCookie, autoScheme, false), 4000, "TIMEOUT");
  if (conv === "useJXOrigin" && isPingou) {
    conv = await withTimeout(convert(ctx, shareUrl, convCookie, autoScheme, true), 4000, "TIMEOUT");
  }

  let openUrl = "";
  let msg = "";
  if (conv === "TIMEOUT") {
    msg = "转链超时（4 秒没返回）";
  } else if (conv && typeof conv === "object") {
    if (conv.msg) msg = conv.msg;
    if (conv.convertURL) openUrl = conv.convertURL;
  } else if (typeof conv === "string" && conv) {
    msg = conv;
  }
  // 任何情况都弹一条，写清原因，杜绝“打开商品什么都没有”
  if (!msg) msg = "该商品暂无返利信息";

  if (openUrl) {
    ctx.notify({ title: "京东京粉转链", body: msg, action: { type: "openUrl", url: openUrl } });
  } else {
    ctx.notify({ title: "京东京粉转链", body: msg });
  }
  // 不返回任何内容，原响应原样放行
}

// 任意 promise 超时即返回 fallback，不抛错
function withTimeout(p, ms, fallback) {
  return Promise.race([
    p,
    new Promise((resolve) => setTimeout(() => resolve(fallback), ms)),
  ]);
}

// 转链只用已捕获的 CK（jd_union_cookie）；京东 App 请求里只有 wskey，ConvertSuperLink 不认，拿去撞只会 403

function getConvertCookie(ctx) {
  try {
    const u = ctx.storage.get("jd_union_cookie") || "";
    if (u) return u;
  } catch (e) {}
  return "";
}

// 转链（ConvertSuperLink）

async function convert(ctx, url, cookie, autoScheme, isOriginJXURL) {
  if (!cookie) return "转链无完整 Cookie：请先打开京粉/联盟站抓取 CK";
  let id;
  if (url.includes("item.m.jd") || url.includes("item.jd")) {
    let m = url.match(/(\d+)\.html/);
    if (!m) m = url.match(/wareId=(\d+)/); // 微信 H5 是 /ware/view.action?wareId=
    if (!m) return "";
    id = m[1];
    url = `https://item.m.jd.com/product/${id}.html`;
  } else if (url.includes("m.jingxi") || url.includes("wq.jd.com")) {
    const m = url.match(/sku=(\d+)/);
    if (!m) return "";
    id = m[1];
    url = `https://wq.jd.com/item/view?sku=${id}`;
    if (isOriginJXURL) url = `https://m.jingxi.com/item/jxview?sku=${id}`;
    autoScheme = "openapp.jdpingou";
  } else if (url.includes("kpl.m.jd")) {
    const m = url.match(/wareId=(\d+)/);
    if (!m) return "";
    id = m[1];
    url = `https://kpl.m.jd.com/product?wareId=${id}`;
    autoScheme = "browser";
  }

  const body = {
    funName: "getSuperClickUrl",
    param: {
      materialInfo: url,
      ext1: "200|100_3|",
    },
  };
  const t = Date.now();
  // 上游同款 encodeURI（不用 encodeURIComponent），其余参数与上游逐字一致
  const apiUrl =
    `https://api.m.jd.com/api?functionId=ConvertSuperLink&appid=u&_=${t}&body=` +
    encodeURI(JSON.stringify(body)) +
    `&loginType=2`;

  let resp;
  try {
    resp = await ctx.http.get(apiUrl, {
      headers: {
        Cookie: cookie,
        Referer: "https://servicewechat.com/wxf463e50cd384beda/114/page-frame.html",
        "User-Agent":
          "Mozilla/5.0 (iPhone; CPU iPhone OS 13_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.4(0x18000429) NetType/WIFI Language/zh_CN",
        "content-type": "application/json",
      },
    });
  } catch (e) {
    return "转链请求失败（网络不通或被拦截）";
  }

  let data;
  try {
    data = JSON.parse(await resp.text());
  } catch (e) {
    return "转链返回异常（接口被墙/403）";
  }

  const d = data.data || {};
  if (data.code === 200) {
    const r = {};
    const scheme = autoScheme;
    if (d.promotionUrl) {
      r.msg = `💴 预计返利 ➩ ${d.wlCommission} ║🏷 返利率 ➩ ${d.wlCommissionShare}%`;
      r.convertURL =
        scheme === "browser"
          ? d.promotionUrl
          : `${scheme}://virtual?params=%7B%22category%22:%22jump%22,%22des%22:%22m%22,%22sourceValue%22:%22babel-act%22,%22sourceType%22:%22babel%22,%22url%22:%22${d.promotionUrl}%22%7D`;
    } else {
      r.msg = `😤 该商品暂无详细返利，${(d.formatContext || "").trim()}`;
      r.convertURL =
        scheme === "browser"
          ? d.originalContext
          : `${scheme}://virtual?params=%7B%22category%22:%22jump%22,%22des%22:%22m%22,%22sourceValue%22:%22babel-act%22,%22sourceType%22:%22babel%22,%22url%22:%22${d.originalContext}%22%7D`;
    }
    return r;
  } else if (data.code === 105) {
    if (autoScheme === "openapp.jdpingou") return "useJXOrigin";
    return "";
  } else if (data.code === 430) {
    return "账号未开通京粉，转链不可用";
  } else {
    return `转链失败（code ${data.code}）`;
  }
}

})();
const unionScript = (() => {
// 京东 CK 自动捕获：两路分开存，互不干扰
// ① App 路：京粉 App 的 union_message 请求里抓 pt_key/pt_pin/wskey，存 jd_union_cookie（供旧转链与失效提醒用）
// ② 网页路：union.jd.com 网页请求里抓 flash+thor（或 pt_st），存 jd_union_web_cookie（供 jd-h5 转链 unionpc 接口用）
// 只比身份字段，三样没变不存不弹；“已捕获”5 分钟节流兜底
return async function (ctx) {
  // 开关：只有明确写 "false" 才算关，其余一律当开（Egern 有时不传 env 值）
  const sw = ctx.env ? ctx.env.JDUNION : undefined;
  if (sw === "false" || sw === false || sw === 0 || sw === "0" || sw === "off") return {};

  const now = Date.now();
  const GAP = 3600000; // 1 小时（“未抓到 / 已失效”类提醒）
  const SAME_GAP = 5000; // 5 秒（“已是最新”提醒，用户要求每次打开都看得到）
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
  function loadStored(key) {
    try {
      return ctx.storage.get(key) || "";
    } catch (e) {
      return "";
    }
  }
  function saveStored(key, v) {
    try {
      ctx.storage.set(key, v);
    } catch (e) {}
  }
  function clearStored(key) {
    try {
      ctx.storage.set(key, "");
    } catch (e) {}
  }

  // ---- 请求里的 Cookie 与链接 ----
  let cookie = "";
  try {
    const h = ctx.request.headers;
    if (h) {
      if (typeof h.get === "function") cookie = h.get("cookie") || h.get("Cookie") || "";
      if (!cookie) cookie = h["cookie"] || h["Cookie"] || "";
    }
  } catch (e) {}
  let reqUrl = "";
  try {
    reqUrl = String((ctx.request && ctx.request.url) || "");
  } catch (e) {}

  // ================= ① App 路：只处理 union_message 请求 =================
  if (/functionId=union_message/.test(reqUrl)) {
    const hasCred = !!cookie && /pt_key|wskey|pt_pin/.test(cookie);
    const stored = loadStored("jd_union_cookie");
    function identityApp(c) {
      const parts = [];
      try {
        for (const k of ["pt_key", "pt_pin", "wskey"]) {
          const m = c.match(new RegExp(k + "=([^;]+)"));
          if (m) parts.push(k + "=" + m[1]);
        }
      } catch (e) {}
      return parts.join(";");
    }
    function getPin(c) {
      try {
        const m = c.match(/pt_pin=([^;]+)/);
        if (m) return decodeURIComponent(m[1]);
      } catch (e) {}
      return "";
    }
    function notifyExpired(reason) {
      if (throttled("expired", GAP)) return;
      ctx.notify({ title: "京东 CK 已失效", body: reason + "，请重新打开京粉 App 登录，联盟站会自动重抓" });
    }
    // 失效判定 ①：以前有 CK，现在请求里没凭证了
    if (!hasCred && stored) {
      clearStored("jd_union_cookie");
      notifyExpired("联盟站请求里已没有登录凭证");
      return {};
    }
    // 失效判定 ②：响应体明确提示未登录（且存量有 CK）
    let bodyText = "";
    try {
      bodyText = await ctx.response.text();
    } catch (e) {}
    if (stored && bodyText && /请先登录|未登录|请登录|login_required|"code"\s*:\s*401|"code"\s*:\s*403/.test(bodyText)) {
      clearStored("jd_union_cookie");
      notifyExpired("联盟站响应提示未登录");
      return {};
    }
    // 没凭证：第一次用，只报未抓到，不报失效
    if (!hasCred) {
      if (!throttled("miss", GAP)) {
        ctx.notify({ title: "京东 CK 未抓到", body: "本次请求里没有京东登录凭证，请先在联盟站登录京东账号" });
      }
      return {};
    }
    // 有凭证：按身份字段比对，同一份 CK 只存一次、只弹一次
    const newId = identityApp(cookie);
    const oldId = identityApp(stored);
    if (oldId && newId && oldId === newId) {
      if (!throttled("same", SAME_GAP)) {
        const pin = getPin(cookie);
        ctx.notify({ title: "京粉Cookie已是最新", body: pin ? "账号：" + pin : "联盟站 Cookie 未变，继续用它" });
      }
      return {};
    }
    saveStored("jd_union_cookie", cookie);
    if (throttled("captured", CAPTURE_GAP)) return {};
    const pin = getPin(cookie);
    ctx.notify({ title: "京粉Cookie已获取", body: pin ? "账号：" + pin : "已存好，失效时会自动提醒" });
    return {};
  }

  // ================= ② 网页路：只处理 union.jd.com 请求 =================
  if (/^https?:\/\/union\.jd\.com\//.test(reqUrl)) {
    // 转链只认 flash + thor（或 pt_st）；网页请求里没有 pt_key，别拿 App 的标准来判
    const flashM = cookie.match(/flash=([^;]+)/);
    const thorM = cookie.match(/thor=([^;]+)/);
    const ptStM = cookie.match(/pt_st=([^;]+)/);
    const storedWeb = loadStored("jd_union_web_cookie");
    const hasWeb = !!(flashM && (thorM || ptStM));
    if (!hasWeb) {
      // 网页会话里没凭证：存量还在说明会话刚过期，清掉并提醒；从没抓到过只报一次
      if (storedWeb) {
        clearStored("jd_union_web_cookie");
        if (!throttled("web_expired", GAP)) {
          ctx.notify({ title: "联盟站转链凭证已失效", body: "请在 Safari 重新打开一次 union.jd.com，打开页面就会自动重抓" });
        }
      } else if (!throttled("web_miss", GAP)) {
        ctx.notify({ title: "联盟站转链凭证未抓到", body: "本次打开联盟站没有登录凭证，请先在 Safari 登录京东账号" });
      }
      return {};
    }
    // 只存转链要用的最小凭证，不存整条 Cookie
    const webCookie = thorM
      ? `flash=${flashM[1]}; thor=${thorM[1]}`
      : `flash=${flashM[1]}; pt_st=${ptStM[1]}`;
    const newId = flashM[1];
    let oldId = "";
    try {
      const m = storedWeb.match(/flash=([^;]+)/);
      if (m) oldId = m[1];
    } catch (e) {}
    if (oldId && newId && oldId === newId) {
      if (!throttled("web_same", SAME_GAP)) {
        ctx.notify({ title: "联盟站转链凭证已是最新", body: "打开商品即可转链" });
      }
      return {};
    }
    saveStored("jd_union_web_cookie", webCookie);
    if (throttled("web_captured", CAPTURE_GAP)) return {};
    ctx.notify({ title: "联盟站转链凭证已获取", body: "打开京东商品即可自动转链" });
    return {};
  }

  return {};
}

})();
const h5Script = (() => {
// 京东商品页转链（主路是京东 App）：item.m.jd.com 商品页 / item.jd.com 桌面版 / ware/view.action / ccc-x/dsp/nc 点击追踪 / in.m.jd.com 图文详情页 / api.m.jd.com shortUrl（购物车/订单/常购清单点商品时 App 生成分享链）
// 点开商品弹一条返利通知，点通知一键跳转到返利后的商品页；转链走联盟站 unionpc 接口（POST），Cookie 用 jd-union.js 从 union.jd.com 网页会话里抓的 flash+thor
// 同一商品 30 秒内只转一次，防重复弹；ccc-x 只认 ext 解出来是商品链接的才转；图文详情页按商品号转；shortUrl 只认 body 里 originUrl 是商品链接的才转

return async function (ctx) {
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

})();

const __env=(pipe)=>({JF_CONVERT:pipe.settings.jfConvert?"true":"false",JDUNION:pipe.settings.jdUnion?"true":"false"});
export default {
  meta:{name:"京东京粉",desc:"京东商品一键转京粉返利链接，自动捕获联盟站凭证。",author:"Tartarus2014",version:"3.17",homepage:"https://github.com/idodo777/Me/tree/main/JDjf",platforms:["ios"]},
  settings:{
    jfConvert:{type:"switch",title:"京粉转链",desc:"打开商品自动转京粉返利链接，点通知一键跳转。",default:true},
    jdUnion:{type:"switch",title:"CK 自动捕获",desc:"打开京粉/联盟站即抓 Cookie 供转链用；失效时自动提醒。",default:true},
  },
  connects:["api.m.jd.com"],
  configure(ctx){
    ctx.http({decrypt:{hosts:["api.m.jd.com","union.jd.com","item.m.jd.com","item.jd.com","ccc-x.jd.com","in.m.jd.com"]}});
    ctx.handler("convert",{type:"response",url:"*://api.m.jd.com/*",timeout:"30s"});
    ctx.handler("unionWeb",{type:"response",url:"*://union.jd.com/*",timeout:"30s"});
    ctx.handler("unionApp",{type:"response",url:"*://api.m.jd.com/*",timeout:"30s"});
    ctx.handler("h5ItemM",{type:"request",url:"*://item.m.jd.com/product/*"});
    ctx.handler("h5Item",{type:"request",url:"*://item.jd.com/*"});
    ctx.handler("h5View",{type:"request",url:"*://item.m.jd.com/ware/view.action*"});
    ctx.handler("h5Click",{type:"request",url:"*://ccc-x.jd.com/dsp/nc*"});
    ctx.handler("h5Graph",{type:"request",url:"*://in.m.jd.com/product/graphext/*"});
    ctx.handler("h5Short",{type:"request",url:"*://api.m.jd.com/*",timeout:"30s"});
  },
  handlers:{
    convert:{response:async(request,response,pipe)=>{await jdjfScript(__ctx(pipe,{request,response,env:__env(pipe)}));}},
    unionWeb:{response:async(request,response,pipe)=>{await unionScript(__ctx(pipe,{request,response,env:__env(pipe)}));}},
    unionApp:{response:async(request,response,pipe)=>{await unionScript(__ctx(pipe,{request,response,env:__env(pipe)}));}},
    h5ItemM:{request:async(request,pipe)=>{await h5Script(__ctx(pipe,{request,env:__env(pipe)}));}},
    h5Item:{request:async(request,pipe)=>{await h5Script(__ctx(pipe,{request,env:__env(pipe)}));}},
    h5View:{request:async(request,pipe)=>{await h5Script(__ctx(pipe,{request,env:__env(pipe)}));}},
    h5Click:{request:async(request,pipe)=>{await h5Script(__ctx(pipe,{request,env:__env(pipe)}));}},
    h5Graph:{request:async(request,pipe)=>{await h5Script(__ctx(pipe,{request,env:__env(pipe)}));}},
    h5Short:{request:async(request,pipe)=>{await h5Script(__ctx(pipe,{request,env:__env(pipe)}));}},
  },
};
