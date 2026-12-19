// WebPage 网页去广告（Egern 版）· myblockads.js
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
// 2026-12-13 23:47
// 网页元素 #===id, .===class, .div > p:has(> a[target="_blank"])

const url = $request.url;
const isHtml = /^\s*<!DOCTYPE html>/i.test($response.body);

if (isHtml) {
  let body = $response.body;

  if (/^https:\/\/(?:18hlw\.com|8olbt\.imsatcmn\.cc|heiliao\.com)\//.test(url)) {
    // 黑料网：addbox底部常驻按钮 application-popup广告弹窗 footer页脚信息 gotoclick信息流广告 infomation首页底部推广 list-sec底部推广栏目 relation大家都在搜
    // 新版（heiliao.com）广告系统：SSP 广告位 .ssp-placement（article_1 信息流 710x240 / btnads_1 底部 710x80，ssp-site/ssp-bootstrap 填充）、
    // PGX 推广位 .pgx-slot（b1 横幅 / float 悬浮轮播 .slider-banners，pgx-renderer 拉 pgx-feed.json 渲染，详情页另有 .slf-ad-list-type-a / .recommend-software）、
    // 底部弹窗 .component-advertises（bottom-popup-ads-core + bottom_popup_poll 拉 popup-feed.json）、web-sdk 广告 SDK（/api/sdk/ad/request）
    // 先关 SSP 开关并摘掉广告脚本让广告位根本不填充，再用 CSS 收起空容器
    body = body
      .replace(/window\.__SSP_ENABLED__\s*=\s*true/, "window.__SSP_ENABLED__ = false")
      .replace(
        /<script[^>]*\bsrc="[^"]*(?:ssp-site|ssp-bootstrap|pgx-renderer|bottom-popup-ads-core|bottom_popup_poll|web-sdk-)[^"]*"[^>]*><\/script>/g,
        ""
      );
    const cssBlock = `
      <style>
        #copy-img,
        #copy-success,
        #notice_container,
        .addbox,
        .application-popup,
        .article-tags,
        .client-only-placeholder > p:has(> img[alt="710X240"]),
        .client-only-placeholder > p:has(> img[alt="710X240"]) + p,
        .client-only-placeholder > p:has(> img[alt="812X400"]),
        .component-advertises,
        .editormd-preview blockquote,
        .editormd-preview p a,
        .footer,
        .gotoclick,
        .infomation,
        .list-sec,
        .pgx-slot,
        .recommend-software,
        .relation,
        .slider-banners,
        .slf-ad-list-type-a,
        .ssp-placement,
        .xqbj-footer { 
          display: none !important; 
        } 
      </style>
    </head>`;
    body = body.replace(/<\/head>/, cssBlock);
  } else if (/^https:\/\/(?:[a-z]{8}\.111107\d\.xyz|yhg007\.com)\/hash\/(?:[a-fA-F0-9]{40}|[A-Z2-7]{32})\.html/.test(url)) {
    // 移花宫：搜索结果页面

    // 1. 磁力链接直接显示：从 #magnetLink 的 data-hash 拼出磁力链，替换占位文字
    //    （完整模式 textarea 里是「点击按钮后显示并复制磁力链接」；精简模式该块会被第 4 步整块删掉，此步无副作用）
    const ta = body.match(/(<textarea\b[^>]*\bid="magnetLink"[^>]*>)([\s\S]*?)(<\/textarea>)/i);
    if (ta) {
      const hm = ta[1].match(/\bdata-hash="([^"]+)"/i);
      if (hm) body = body.replace(ta[0], ta[1] + `magnet:?xt=urn:btih:${hm[1]}` + ta[3]);
    }

    body = body
      // 2. 移花宫引路人：<section class="zsky-publish-links-mini ..." aria-label="移花宫引路人">…</section>（内无嵌套 section）
      .replace(/<section\b[^>]*\baria-label="移花宫引路人"[^>]*>[\s\S]*?<\/section>/g, "")
      // 3. 推荐应用：<section class="zsky-app-ads-mini ..." aria-label="推荐应用">…</section>（内无嵌套 section）
      .replace(/<section\b[^>]*\baria-label="推荐应用"[^>]*>[\s\S]*?<\/section>/g, "")
      // 4. 使用磁力链接（仅精简模式）：<div class="tbox"><div class="ssbox"><div class="title"><h3>使用磁力链接</h3>…（连续 4 个 </div> 收尾：down_btn/content/ssbox/tbox）
      .replace(
        /<div class="tbox">\s*<div class="ssbox">\s*<div class="title">\s*<h3>使用磁力链接<\/h3>\s*<\/div>[\s\S]*?<\/div>\s*<\/div>\s*<\/div>\s*<\/div>/g,
        ""
      )
      // 5. 底部广告：<div class="zsky-terminal-code-ad-root">…</div>，用自带的 start/end 注释锚定整块
      .replace(
        /<div class="zsky-terminal-code-ad-root"[^>]*><!--zsky-terminal-code-ad:start-->[\s\S]*?<!--zsky-terminal-code-ad:end--><\/div>/g,
        ""
      );
    /* 
    // 要定位的文本
    const targetText = "下载BT种子文件";
    const pos = body.indexOf(targetText);
    if (pos !== -1) {
      // 向前找到包含该文本的 <div class="tbox"> 开始标签
      const tboxStart = body.lastIndexOf('<div class="tbox">', pos);
      if (tboxStart !== -1) {
        // 截取该 tbox 之前的所有内容
        let newBody = body.substring(0, tboxStart);
        // 原始页面以 <div class="wrapper"> 开头，需要补上闭合标签
        newBody += "</div></body></html>";
        // 将修改后的内容赋给 body 变量
        body = newBody;
      }
    }
    */
  } else if (/^https:\/\/(?:[a-z]{8}\.111107\d\.xyz|yhg007\.com)\/search-[^/]+\.html/.test(url)) {
    // 移花宫：底部透明广告

    // 1. 破坏隐形点击层脚本特征：
    // 将生成的隐形方块图层从顶层 (z-index:10) 丢到底层，并彻底禁用其鼠标/触摸事件
    body = body.replace(/z-index:10;/g, "z-index:-9999;pointer-events:none;");
    body = body.replace(/opacity:0.01;/g, "opacity:0;pointer-events:none;");

    // 2. 精准清空广告脚本逻辑：
    // 只清空带 `data-zsky-ad-code` 标记的脚本内容，但保留 <script> 标签本身以防检测
    body = body.replace(/(<script[^>]*data-zsky-ad-code[^>]*>)([\s\S]*?)(<\/script>)/gi, "$1/* ad blocked */$3");

    // 3. 注入安全 CSS 补丁：
    // 在表层视觉上隐藏广告容器，但强行保留 1px 的高度，用来骗过“反广告屏蔽”的高度检测
    const safeCss = `
      <style>
        /* 处理原生广告容器 */
        .zsky-custom-ad-code {
          opacity: 0 !important;
          height: 1px !important;
          min-height: 1px !important;
          margin: 0 !important;
          padding: 0 !important;
          pointer-events: none !important;
          overflow: hidden !important;
        }
        /* 双保险：屏蔽任何漏网的动态生成劫持块 */
        div[style*="position:fixed"][style*="opacity"],
        [class^="idpmi"] {
          display: none !important;
          pointer-events: none !important;
          z-index: -9999 !important;
        }
      </style>
    </head>`;

    // 将 CSS 注入到网页 <head> 的末尾
    body = body.replace(/<\/head>/i, safeCss);

    /* 
    // 1. 移除生成固定定位透明广告区域的脚本（特征：包含 oeexaywx_b 与 position:fixed）
    body = body.replace(/<script>if\(\!\/\^Mac\|Win\/\.test\(navigator\.platform\)\)\{[\s\S]*?<\/script>/g, "");
    // 2. 移除混淆的大型广告脚本（特征：以 !function(){function a(a){var b={ 开头）
    body = body.replace(/<script>!function\(\)\{function a\(a\)\{var b=\{[\s\S]*?<\/script>/g, "");
    // 3. 可选：移除任何包含可疑广告域或关键字的脚本（进一步净化）
    body = body.replace(/<script[\s\S]*?(otwaahn\.com|3791kc|oeexaywx_b)[\s\S]*?<\/script>/gi, "");
    */
  } else if (/^https:\/\/(?:baihubi\.com|baihuse\.com|paipancon\.com|wumaob\.com|wumaobi\.com|wumaobi\.org)\//.test(url)) {
    // 无毛逼（发布页前 6 个备用域名同站同模板）：广告全靠注入脚本（弹窗/底部动态/信息流创意均为运行时生成，HTML 里无静态广告节点），逐个摘除加载器与检测脚本
    body = body
      // 弹窗网络加载器（内联注入 unfortunateheart 轮换域名脚本）
      .replace(/<script[^>]*>(?:(?!<\/script>)[\s\S])*?unfortunateheart\.com(?:(?!<\/script>)[\s\S])*?<\/script>/g, "")
      // Popunder 引擎（webpack 打包，options 内含 wellgroomed-imagination 轮换域名，点击弹窗、频控 3 次/小时）
      .replace(/<script[^>]*>(?:(?!<\/script>)[\s\S])*?wellgroomed-imagination\.com(?:(?!<\/script>)[\s\S])*?<\/script>/g, "")
      // WASM 广告 SDK（decodeURI 混淆 + wasm 载荷，版本 1.1.90-st；标签带 data-cfasync 属性）
      .replace(/<script[^>]*>!function\(\)\{"use strict";for\(var t=decodeURI\("[\s\S]*?<\/script>/g, "")
      // 静态广告脚本标签（轮换域名 in.js）
      .replace(/<script[^>]*src="\/\/[^"/]+\/in\.js"[^>]*><\/script>/g, "")
      // 反屏蔽检测（fetch 谷歌广告域名探活，命中后 5% 概率往 #body 前插「检测到广告屏蔽器」提示块）
      .replace(/<script[^>]*>(?:(?!<\/script>)[\s\S])*?hasAdBlock(?:(?!<\/script>)[\s\S])*?<\/script>/g, "")
      // 站内推广 moechat：删展示脚本与广告位本体（首次点击弹出、每天一次）
      .replace(/<script[^>]*>(?:(?!<\/script>)[\s\S])*?moechatClickTime(?:(?!<\/script>)[\s\S])*?<\/script>/g, "")
      .replace(/<div\b[^>]*\bid=moechat_ads\b[^>]*>[\s\S]*?<\/div>/g, "");
    // 详情页「加入vip高清无广告」开通按钮：连同居中容器整块摘除（纯展示元素，不影响播放）
    body = body.replace(/<div class=text-center><a href=\/user\/buy><button[^>]*>[^<]*高清无广告[^<]*<\/button><\/a><\/div>/g, "");
  } else if (/^https:\/\/javdb\.com\//.test(url)) {
    // JavDB：去除顶部域名, 底部下载提醒, 播放页广告, 年龄验证弹窗, 底部官方App横幅
    // 年龄验证弹窗：服务器按请求有无 over18 cookie 决定是否下发该节点（无痕/清 cookie 必现），整块删除；以弹窗内独有的 /over18?respond=1 确认链接锚定块尾，CSS 再兜底
    body = body.replace(
      /<div\b[^>]*\bover18-modal\b[^>]*>[\s\S]*?\/over18\?respond=1[\s\S]*?<\/footer>\s*<\/div>\s*<\/div>/,
      ""
    );
    const cssBlock = `
      <style>
        .app-banner,
        .app-desktop-banner, 
        .moj-content,
        .over18-modal,
        .sda-content,
        .sub-header { 
          display: none !important; 
        } 
      </style>
    </head>`;
    body = body.replace(/<\/head>/, cssBlock);
  } else if (/^https:\/\/javranking\.cc\/(?:en|zh-hans)\//.test(url)) {
    // 什么值得冲 JavRanking
    body = body
      // Spot A：<aside class="spot-a-wrapper" data-spot-a>…</aside>（内无嵌套 aside，非贪婪到第一个 </aside> 即整块）
      .replace(/<aside\b[^>]*\bdata-spot-a\b[^>]*>[\s\S]*?<\/aside>/g, "")
      // Spot A（现行版）：站点已去掉 data-spot-a 属性，通栏改为 <aside class="spot-a-wrapper"> 直跳赞助页（如轻舟VPN），按类名整块删
      .replace(/<aside\b[^>]*\bclass="[^"]*\bspot-a-wrapper\b[^"]*"[^>]*>[\s\S]*?<\/aside>/g, "")
      // 通栏自带的点击统计小脚本（只给 .spot-a-bar 绑 plausible 上报，通栏删掉后已无目标，顺手摘除）
      .replace(/<script\b[^>]*>(?:(?!<\/script>)[\s\S])*?\.spot-a-bar\b(?:(?!<\/script>)[\s\S])*?<\/script>/g, "")
      // Spot B：<li class="sponsor-grid-slot"><article data-spot-b>…</article><script>…</script></li>（内无嵌套 li）
      .replace(
        /<li\b[^>]*\bclass="[^"]*\bsponsor-grid-slot\b[^"]*"[^>]*>[\s\S]*?<\/li>/g,
        ""
      )
      // 兜底：不在 grid 里的独立 Spot B 大卡
      .replace(/<article\b[^>]*\bdata-spot-b\b[^>]*>[\s\S]*?<\/article>/g, "")
      // 兜底：游离的赞助弹窗（正常都在上面两块内部、已随块删掉）
      .replace(
        /<dialog\b[^>]*\bclass="[^"]*\b(?:spot-dialog|sponsor-dialog)\b[^"]*"[^>]*>[\s\S]*?<\/dialog>/g,
        ""
      )
      // Spot C：<aside class="page-shell spot-c-slot" data-spot-c>…</aside>（内无嵌套 aside，非贪婪到第一个 </aside> 即整块）
      // 按槽位属性删：槽位是通用的，轮换成其他赞助商也一样移除，不只限 AI风月
      .replace(/<aside\b[^>]*\bdata-spot-c\b[^>]*>[\s\S]*?<\/aside>/g, "")
      // 兜底：带 spot-c-slot 类的 aside（属性顺序/写法变化时）
      .replace(
        /<aside\b[^>]*\bclass="[^"]*\bspot-c-slot\b[^"]*"[^>]*>[\s\S]*?<\/aside>/g,
        ""
      )
      // 年龄验证：页尾 <div class="age-gate" data-age-gate> 整块（内含 dialog/actions 两层 div，以 decline 按钮锚定块尾）；遮罩模糊就在该元素自身，删掉即无弹窗
      .replace(
        /<div\b[^>]*\bdata-age-gate\b[^>]*>[\s\S]*?data-age-gate-decline\b[^>]*>[^<]*<\/button>\s*<\/div>\s*<\/div>\s*<\/div>/g,
        ""
      )
      // 年龄验证的控制脚本（读 localStorage、给 body 加 age-gate-visible 锁滚动、焦点陷阱）；头部那段同名脚本只管 dataset 标记与语言切换，不动
      .replace(/<script\b[^>]*>(?:(?!<\/script>)[\s\S])*?\bdata-age-gate-accept\b(?:(?!<\/script>)[\s\S])*?<\/script>/g, "")
      // 通栏删掉后清掉 <main> 上的预留高度类，不然顶部多出 --spot-bar-height(2.25rem) 空白
      // 外部 CSS：main.has-spot-top,main.has-sponsor-banner{padding-top:calc(var(--header-height) + var(--spot-bar-height))}
      // 只改 <main> 标签本身的属性，不碰正文/CSS 里的同名字样
      .replace(/<main\b[^>]*>/g, (tag) =>
        tag
          .replace(/\s*\bhas-spot-top\b/g, "")
          .replace(/\s*\bhas-sponsor-banner\b/g, "")
      );
  } else if (/^https:\/\/m\.douban\.com\/(?:movie|tv)\/subject\//.test(url)) {
    // 豆瓣：全屏透明遮罩是百度联盟 DUP 的插屏广告（hdfjym.js 渲染：position:fixed、z-index:2147483647、background:rgba(0,0,0,0.5) 的全屏层 + 28px 圆形×关闭图标，创意透明/未填充时只剩遮罩挡住整页，频控 30 分钟）
    // 插屏与正文三处信息流广告共用同一套 at3 加载器（加载器再拉 hdfjym.js 本体），HTML 里摘除加载器后 DUP 无入口，遮罩与信息流广告一并消失
    body = body
      // 简介下方与页尾两处广告位是无 id 的包裹 div（position:relative;margin:0 -18px），「广告」标识是包裹内与加载器平级的绝对定位 div，只摘加载器会剩标识贴在简介右下角，整块包裹删除
      .replace(
        /<div style="position: relative;margin: 0 -18px">[\s\S]*?<\/script>(?:\s*<div style="padding: 4px;[^>]*>[^<]*广告<\/div>)?\s*<\/div>/g,
        ""
      )
      // 静态加载器（简介下方 e_kewu.js、短评下方 f.js，均为普通 script 标签）
      .replace(/<script[^>]*src="\/\/at3\.doubanio\.com\/[^"]*"[^>]*><\/script>/g, "")
      // 中部广告位 r.js 藏在 adData 的 JSON 字符串里（引号/斜杠为三重转义形态），按转义形态整标签摘除
      .replace(
        /<script type=[\\]{3}"text[\\]{3}\/javascript[\\]{3}" src=[\\]{3}"[\\]{3}\/[\\]{3}\/at3\.doubanio\.com[\\]{3}\/common[\\]{3}\/hc_zelu[\\]{3}\/static[\\]{3}\/er[\\]{3}\/resource[\\]{3}\/r\.js[\\]{3}"><[\\]{3}\/script>/g,
        ""
      )
      // 中部广告位本体：ad.release.js 会往该 div 里塞一个 iframe 并撑出高度，加载器摘掉后只剩空白占位（短评与推荐之间的大片空白），整块删除（渲染器对 slot 不存在只打日志、会跳过）
      .replace(/<div id="dale_talion_subject_[^"]*"[^>]*><\/div>/g, "");
    // 兜底：广告位节点写法变化时用 CSS 收起，不占高度
    const cssBlock = `
      <style>
        [id^="dale_talion_subject"] {
          display: none !important;
        }
      </style>
    </head>`;
    body = body.replace(/<\/head>/, cssBlock);
  } else if (/^https:\/\/www\.(?:hgeme|xn--wcv59z)\.com\//.test(url)) {
    // 观影：移除机场推荐横幅广告
    let injectCode = `
      <style>
        #bads {
          display: none !important;
          opacity: 0 !important;
        }
      </style>
      <script>
        localStorage.setItem("bads", Date.now());
      </script>
      </head>
    `;
    body = body.replace(/<\/head>/i, injectCode);
  }

  $done({ body });
} else {
  $done({});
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
