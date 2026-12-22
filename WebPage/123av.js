// 2026-12-13 11:04
// 123AV 广告过滤，移植自 luestr/userscripts 的 adblock/123av_adblock.user.js v1.0.0（作者：可莉）
// 原脚本是 document-start 油猴脚本；Loon 侧改 response 改写 HTML：
//   1. <head> 最前面注入原页面守卫（__pu2 播放器弹窗冷却、exoJsPop101 / AdProvider 占位、
//      跨源 window.open 拦截、广告链接/全屏覆盖层点击拦截、MutationObserver 清理广告节点），
//      赶在站点与播放器脚本之前执行，等价于 document-start
//   2. 注入隐藏样式（原隔离世界兜底的 CSS）
//   3. 摘除 HTML 里静态的广告 script / iframe / ins 标签
// 广告域名网络层拦截（原 @webRequest 取消列表）在 Rules/PornAds.lsr 里做 DOMAIN-SUFFIX

const url = $request.url;
const isTargetHost = /^https:\/\/(?:(?:www\.)?123av\.com|(?:[^\/]+\.)?sadie-shop\.site)\//i.test(url);
const isHtml = /^\s*(?:<!DOCTYPE html>|<html[\s>])/i.test($response.body || "");

if (isTargetHost && isHtml) {
  let body = $response.body;

  // 页面守卫（内容与上游 PAGE_GUARD 一致，仅整体缩进，方便日后对照同步）
  const PAGE_GUARD = `(function () {
    'use strict';
    var w = window;
    var d = document;
    if (w.__a114guard) return;
    w.__a114guard = true;

    var AD_HOSTS = ['magsrv.com', 'pemsrv.com', 'exoclick.com', 'exosrv.com',
      'exdynsrv.com', 'opoxv.com', 'exacdn.com', 'attacheatableoverlabor.com'];
    var AD_SELECTOR = [
      'script#popmagicldr',
      'script[src*="magsrv.com"]',
      'script[src*="pemsrv.com"]',
      'script[src*="exoclick.com"]',
      'script[src*="exosrv.com"]',
      'script[src*="attacheatableoverlabor.com"]',
      'iframe[src*="magsrv.com"]',
      'iframe[src*="pemsrv.com"]',
      'iframe[src*="exoclick.com"]',
      'iframe[src*="exosrv.com"]',
      'iframe[src*="attacheatableoverlabor.com"]',
      'ins[data-zoneid]',
      '[data-zoneid]',
      '[data-exo-idzone]'
    ].join(',');
    var OVERLAY_CANDIDATE = 'a[target="_blank"][style*="position"]';

    function isAdHost(hostname) {
      var host = String(hostname || '').toLowerCase();
      for (var i = 0; i < AD_HOSTS.length; i += 1) {
        var adHost = AD_HOSTS[i];
        if (host === adHost || host.slice(-(adHost.length + 1)) === '.' + adHost) return true;
      }
      return false;
    }

    function parseUrl(raw) {
      try {
        return new URL(String(raw), location.href);
      } catch (error) {
        return null;
      }
    }

    // 1) 播放器弹窗冷却：播放器脚本读取 localStorage.__pu2，提前写入当前时间即可阻止覆盖层。
    try {
      var now = Date.now();
      w.localStorage.setItem('__pu2', JSON.stringify([now, now, now]));
    } catch (error) {}

    // 2) ExoClick 初始化占位：它检测 exoJsPop101.add 判断是否已初始化，占位后直接退出。
    try {
      var exoSentinel = { add: function () {} };
      Object.defineProperty(w, 'exoJsPop101', {
        value: exoSentinel,
        writable: false,
        configurable: false
      });
    } catch (error) {
      try {
        w.exoJsPop101 = { add: function () {} };
      } catch (ignored) {}
    }

    // 3) AdProvider 惰性占位：内联脚本会 push 投放配置，push 变成空操作。
    try {
      if (typeof w.AdProvider === 'undefined') {
        var inertProvider = [];
        Object.defineProperty(inertProvider, 'push', {
          value: function () { return inertProvider.length; }
        });
        Object.defineProperty(w, 'AdProvider', {
          value: inertProvider,
          writable: true,
          configurable: true
        });
      }
    } catch (error) {}

    // 4) 跨源弹窗拦截：站点与播放器都不需要跨源 window.open 提供正常功能。
    var nativeOpen = w.open;
    function shouldBlockPopup(raw) {
      if (raw === undefined || raw === null) return false;
      var value = String(raw).trim();
      if (!value || value === '#' || value.indexOf('about:blank') === 0) return false;
      var url = parseUrl(value);
      if (!url) return false;
      if (url.protocol !== 'http:' && url.protocol !== 'https:') return false;
      if (isAdHost(url.hostname)) return true;
      return url.origin !== w.location.origin;
    }
    w.open = function (rawUrl) {
      if (shouldBlockPopup(rawUrl)) {
        console.debug('[123av-adblock] 已拦截弹窗', String(rawUrl));
        return null;
      }
      return nativeOpen.apply(w, arguments);
    };

    // 5) 点击拦截：全屏广告覆盖层与广告域链接在捕获阶段取消。
    function isAdLink(anchor) {
      if (!anchor || anchor.tagName !== 'A') return false;
      if (anchor.closest('[data-zoneid], [data-exo-idzone], #popmagicldr')) return true;
      var url = parseUrl(anchor.getAttribute('href') || anchor.href);
      return Boolean(url) && isAdHost(url.hostname);
    }

    function isFullscreenOverlay(anchor) {
      if (!anchor || anchor.tagName !== 'A') return false;
      var href = anchor.getAttribute('href');
      if (!href || href === '#') return false;
      var url = parseUrl(href);
      if (!url) return false;
      if (url.protocol !== 'http:' && url.protocol !== 'https:') return false;
      if (url.origin === w.location.origin) return false;

      var inlineStyle = anchor.getAttribute('style') || '';
      if (/position\\s*:\\s*fixed/i.test(inlineStyle)
        && /width\\s*:\\s*100%/i.test(inlineStyle)
        && /height\\s*:\\s*100%/i.test(inlineStyle)) {
        return true;
      }

      var computed;
      try {
        computed = w.getComputedStyle(anchor);
      } catch (error) {
        return false;
      }
      if (computed.position !== 'fixed' && computed.position !== 'absolute') return false;

      var rect = anchor.getBoundingClientRect();
      var viewportWidth = w.innerWidth || d.documentElement.clientWidth || 0;
      var viewportHeight = w.innerHeight || d.documentElement.clientHeight || 0;
      if (!viewportWidth || !viewportHeight) return false;
      if (rect.width < viewportWidth * 0.9 || rect.height < viewportHeight * 0.9) return false;

      var zIndex = parseInt(computed.zIndex, 10);
      return !isNaN(zIndex) && zIndex >= 1000;
    }

    function onPointer(event) {
      var path = typeof event.composedPath === 'function' ? event.composedPath() : [];
      if (!path.length) {
        for (var node = event.target; node; node = node.parentNode) path.push(node);
      }
      for (var i = 0; i < path.length; i += 1) {
        var anchor = path[i];
        if (!anchor || anchor.tagName !== 'A') continue;
        if (!isAdLink(anchor) && !isFullscreenOverlay(anchor)) continue;
        event.preventDefault();
        event.stopImmediatePropagation();
        anchor.remove();
        console.debug('[123av-adblock] 已拦截广告跳转', anchor.href);
        return;
      }
    }

    w.addEventListener('click', onPointer, true);
    w.addEventListener('auxclick', onPointer, true);

    // 6) DOM 清理：移除广告脚本、广告位与覆盖层，兼容 Turbo 换页。
    function cleanupSubtree(root) {
      if (!root) return;
      if (root.nodeType === 1) cleanupElement(root);
      if (typeof root.querySelectorAll !== 'function') return;
      var adNodes = root.querySelectorAll(AD_SELECTOR);
      for (var i = 0; i < adNodes.length; i += 1) adNodes[i].remove();
      var overlays = root.querySelectorAll(OVERLAY_CANDIDATE);
      for (var j = 0; j < overlays.length; j += 1) {
        if (isFullscreenOverlay(overlays[j])) overlays[j].remove();
      }
    }

    function cleanupElement(element) {
      if (element.matches(AD_SELECTOR)) {
        element.remove();
        return;
      }
      if (element.matches(OVERLAY_CANDIDATE) && isFullscreenOverlay(element)) {
        element.remove();
        return;
      }
      if (element.tagName === 'SCRIPT'
        && !element.getAttribute('src')
        && element.textContent.indexOf('adConfig') >= 0
        && element.textContent.indexOf('popMagic') >= 0) {
        element.remove();
      }
    }

    var observer = new MutationObserver(function (mutations) {
      for (var i = 0; i < mutations.length; i += 1) {
        var added = mutations[i].addedNodes;
        for (var j = 0; j < added.length; j += 1) cleanupSubtree(added[j]);
      }
    });
    observer.observe(d.documentElement, { childList: true, subtree: true });
    cleanupSubtree(d);
  })();`;

  // 摘除静态广告标签（守卫的 MutationObserver 是运行时兜底，这里先在 HTML 层拿掉，广告脚本根本不下发）
  const AD_HOST = "(?:magsrv|pemsrv|exoclick|exosrv|exdynsrv|opoxv|exacdn|attacheatableoverlabor)\\.com";
  body = body
    .replace(new RegExp(`<script\\b[^>]*\\bid=["']?popmagicldr\\b[^>]*>[\\s\\S]*?</script>`, "gi"), "")
    .replace(new RegExp(`<script\\b[^>]*\\bsrc=["'][^"']*${AD_HOST}[^"']*["'][^>]*>[\\s\\S]*?</script>`, "gi"), "")
    .replace(new RegExp(`<iframe\\b[^>]*\\bsrc=["'][^"']*${AD_HOST}[^"']*["'][^>]*>(?:\\s*</iframe>)?`, "gi"), "")
    .replace(/<ins\b[^>]*\bdata-zoneid\b[^>]*>[\s\S]*?<\/ins>/gi, "")
    // 内联广告配置脚本（原守卫 cleanupElement 的 adConfig + popMagic 特征；无 src 才删）
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, (tag) => {
      const openTag = tag.slice(0, tag.indexOf(">") + 1);
      return !/\bsrc\s*=/i.test(openTag) && tag.includes("adConfig") && tag.includes("popMagic") ? "" : tag;
    });

  // 守卫 + 隐藏样式注入 <head> 最前面
  const inject =
    "<script>" +
    PAGE_GUARD +
    "</script>" +
    "<style>" +
    "ins[data-zoneid], [data-zoneid], [data-exo-idzone], #popmagicldr," +
    'iframe[src*="magsrv.com"], iframe[src*="pemsrv.com"],' +
    'iframe[src*="exoclick.com"], iframe[src*="exosrv.com"],' +
    'iframe[src*="attacheatableoverlabor.com"] { display: none !important; }' +
    "</style>";
  if (/<head\b[^>]*>/i.test(body)) {
    body = body.replace(/<head\b[^>]*>/i, (tag) => tag + inject);
  } else if (/<html\b[^>]*>/i.test(body)) {
    body = body.replace(/<html\b[^>]*>/i, (tag) => tag + inject);
  } else {
    body = inject + body;
  }

  $done({ body });
} else {
  $done({});
}
