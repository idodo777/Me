// 京东京粉转链（Egern 版）1.4
// 上游作者：Tartarus2014（脚本）/ sempliciy（Surge 模块）；unionId 写法参照 x-dr/ntchat_code api/jd.py
// 上游更新：脚本 2021-11-03；模块 2022-06-08
// 拦截数量：1（api.m.jd.com）
// 脚本数量：2（本文件：一键转京粉返利链接；jd-union.js 京粉 CK 捕获）
// 上游来源：https://github.com/sempliciy/Quantumult-X/blob/master/Surge/JD_Pirce.sgmodule
// 脚本来源：https://github.com/Tartarus2014/Script/blob/master/jf_Convert.js
//          https://github.com/x-dr/ntchat_code/blob/main/api/jd.py（unionId 写法）
// 用法：打开京东商品详情，弹一条返利通知，点通知一键跳转到返利后的商品页；
//   打开京东联盟（京粉 App / union.jd.com）即抓京粉 CK 供转链用。
// Cookie：转链只用已捕获的完整 Cookie（jd_union_cookie），从不用请求里的 wskey。
// 联盟 ID：2.1 已删 JD_UNION_ID 手动字段，unionId 不传，靠服务器从 Cookie 反查账号。
// 注意：转链只对已开通京东联盟（京粉）的账号生效；未开通会提示“暂无返利信息”。
// 2.1（2026-11-29 用户令：自动返利跳转要保留）：2.0 误删转链，本版恢复；
//   京粉联盟 ID / 京粉 Cookie 两个手动字段已删，转链只用已捕获的 CK；
//   没抓到 CK 时提示去联盟站抓，不再让填 JD_COOKIE。

export default async function (ctx) {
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

  // ① 京粉 CK 捕获：联盟接口请求（京粉 App 的 union / jingfen 接口）顺手抓
  //     受 JDUNION 开关管（1.2）：关了就不抓也不弹
  if ((ctx.env && ctx.env.JDUNION) !== "false" && /union|jingfen/i.test(url) && cookie) {
    saveUnionCookie(ctx, cookie);
  }

  // ② 商品页才转链（上游写法：只认 functionId 精确等于 wareBusiness / lite_wareBusiness /
  //    wareBusiness.style / pingou_item；子串匹配会误触别的接口——0.9 两条“解析失败”就是这么来的）
  //    2.2 补漏（用户报“有些链接没返利通知，微信跳过来的也没有”）：
  //    有些商品详情走别的 functionId，不在白名单里，旧写法直接 return 静默，
  //    用户就看不到任何通知。现加内容兜底：白名单外的请求也看一眼响应体，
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
  if ((ctx.env.JF_CONVERT ?? "true") === "false") return;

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
    // 2.2 兜底：白名单外的也试着从详情结构里抠 shareUrl
    if (!shareUrl && !isWare) {
      shareUrl =
        (commodity && commodity.data && commodity.data.property && commodity.data.property.shareUrl) ||
        (others.property && others.property.shareUrl) ||
        domain.h5Url ||
        "";
    }
    // 2.3（2026-11-29 用户发 HAR 实锤）：微信跳过来的商品，shareUrl 不在最后一层，
    //   在 commonBaseInfo.data.property.shareUrl；再加正则是最后兜底。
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

// ---------- 京粉 CK 捕获（联盟接口请求顺手抓） ----------

// 2.4（2026-11-29 用户报“更新 2.3 还是 11 条通知，内容也没改”）：
//   根因找错地方了——弹 11 条的不是 jd-union.js，是 jdjf.js 自己的 saveUnionCookie，
//   它还拿整条 Cookie 逐字比对（每条请求 Cookie 都略有不同，每次都判“变了”），
//   通知还是老文案“京粉 CK 已捕获”。改成与 jd-union.js 4.1 同款：
//   只比身份字段（pt_key/pt_pin/wskey），三样没变就当同一份，不存不弹；
//   新 CK 才存，通知改成“京粉Cookie已获取 + 账号”，5 分钟节流兜底。
function saveUnionCookie(ctx, cookie) {
  try {
    const old = ctx.storage.get("jd_union_cookie") || "";
    const idOf = (c) => {
      const parts = [];
      try {
        for (const k of ["pt_key", "pt_pin", "wskey"]) {
          const m = c.match(new RegExp(k + "=([^;]+)"));
          if (m) parts.push(k + "=" + m[1]);
        }
      } catch (e) {}
      return parts.join(";");
    };
    if (old && idOf(old) && idOf(old) === idOf(cookie)) return;
    ctx.storage.set("jd_union_cookie", cookie);
    try {
      const last = Number(ctx.storage.get("jd_union_notify_captured") || 0);
      if (Date.now() - last < 300000) return;
      ctx.storage.set("jd_union_notify_captured", String(Date.now()));
    } catch (e) {}
    let pin = "";
    try {
      const m = cookie.match(/pt_pin=([^;]+)/);
      if (m) pin = decodeURIComponent(m[1]);
    } catch (e) {}
    ctx.notify({ title: "京粉Cookie已获取", body: pin ? "账号：" + pin : "已存好，失效时会自动提醒" });
  } catch (e) {}
}

// ---------- 转链 Cookie 优先级（上游写法：只用 BoxJS 里存好的完整 Cookie，从不用请求里带的 Cookie；
//   京东 App 请求里只有 wskey，ConvertSuperLink 不认 wskey，拿去撞只会 403） ----------
//   只用已捕获的 CK（jd_union_cookie）；没抓到就返回 ""，convert() 会提示去联盟站抓。

function getConvertCookie(ctx) {
  try {
    const u = ctx.storage.get("jd_union_cookie") || "";
    if (u) return u;
  } catch (e) {}
  return "";
}

// ---------- 京粉转链 ----------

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
