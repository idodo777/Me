// 2026-12-26 09:12
// TwiXive (twixive.net) 去广告：首次年龄确认弹窗、浮窗/横幅/粘性广告、跳转弹窗
// 机制（2026-12-26 Loon 抓包 345 实证）：
//   1. 年龄弹窗看 localStorage twixive_age_verification:v1==="confirmed"，
//      守卫赶在站点 bootstrap 前预写该键并置 data-age-verification，弹窗不出现
//   2. 广告 9 个 placement（insight/jefty）由 data.twixive.net/runtime/ad-delivery-v4.json
//      下发、素材经 api.twixive.net/api/partner-content/insight/proxy/ 自有域名代理
//      （ssp-bid/dsp-image/ssp-track/dsp-track），bnctag.js 也镜像在 assets.twixive.net；
//      本脚本清空 placements，插件 [Rule] 再 REJECT partner-content 与直连广告域
//   3. 跨源 window.open 只放行 X/Twitter 本体与 twimg 媒体，其余拦截防跳转广告
// 广告域名：bance.jp、shinobi.jp、jp1media.com、im-apps.net（在 Rules/PornAds.lsr）

const url = $request.url;
const isTargetHost = /^https:\/\/(?:www\.)?twixive\.net\//i.test(url);
const isHtml = /^\s*(?:<!DOCTYPE html>|<html[\s>])/i.test($response.body || "");

if (/^https:\/\/data\.twixive\.net\/runtime\/ad-delivery-v4\.json/i.test(url)) {
  try {
    const cfg = JSON.parse($response.body || "{}");
    cfg.placements = {};
    cfg.mixedPlacements = [];
    if (cfg.additionalGroups) {
      for (const k of Object.keys(cfg.additionalGroups)) {
        cfg.additionalGroups[k].placements = {};
        cfg.additionalGroups[k].mixedPlacements = [];
      }
    }
    $done({ body: JSON.stringify(cfg) });
  } catch (e) {
    $done({});
  }
} else if (isTargetHost && isHtml) {
  let body = $response.body;

  const PAGE_GUARD = `(function () {
    'use strict';
    var w = window;
    var d = document;
    if (w.__twixiveGuard) return;
    w.__twixiveGuard = true;
    try { w.localStorage.setItem('twixive_age_verification:v1', 'confirmed'); } catch (e) {}
    try { d.documentElement.setAttribute('data-age-verification', 'confirmed'); } catch (e) {}

    var AD_HOSTS = ['bance.jp', 'shinobi.jp', 'jp1media.com', 'im-apps.net'];
    var OPEN_ALLOW = ['x.com', 'twitter.com', 'twimg.com'];
    var AD_SELECTOR = [
      '[id^="bnc_ad_"]',
      'script[src*="bance.jp"]', 'iframe[src*="bance.jp"]',
      'script[src*="shinobi.jp"]', 'iframe[src*="shinobi.jp"]',
      'script[src*="jp1media.com"]', 'iframe[src*="jp1media.com"]',
      'script[src*="im-apps.net"]', 'iframe[src*="im-apps.net"]',
      'ins[data-zoneid]'
    ].join(',');

    function hostMatch(hostname, list) {
      var host = String(hostname || '').toLowerCase();
      for (var i = 0; i < list.length; i += 1) {
        if (host === list[i] || host.slice(-(list[i].length + 1)) === '.' + list[i]) return true;
      }
      return false;
    }
    function parseUrl(raw) {
      try { return new URL(String(raw), location.href); } catch (e) { return null; }
    }

    // 1) bnctag 惰性占位：内联投放代码 push/config/publish 全部空转
    try {
      var inert = { cmd: { push: function () { return 0; } }, config: function () {}, publish: function () {} };
      Object.defineProperty(w, 'bnctag', { value: inert, writable: false, configurable: false });
    } catch (e) { try { w.bnctag = inert; } catch (ignored) {} }

    // 2) 跳转弹窗拦截：同源与 X/twimg 放行（原帖/下载），其余跨源 window.open 拦掉
    var nativeOpen = w.open;
    w.open = function (rawUrl) {
      if (rawUrl !== undefined && rawUrl !== null && String(rawUrl).trim()) {
        var u = parseUrl(rawUrl);
        if (u && (u.protocol === 'http:' || u.protocol === 'https:') &&
            u.origin !== w.location.origin && !hostMatch(u.hostname, OPEN_ALLOW)) {
          return null;
        }
      }
      return nativeOpen.apply(w, arguments);
    };

    // 3) 广告链接点击拦截
    d.addEventListener('click', function (ev) {
      var a = ev.target && ev.target.closest ? ev.target.closest('a[href]') : null;
      if (!a) return;
      var u = parseUrl(a.getAttribute('href'));
      if (u && hostMatch(u.hostname, AD_HOSTS)) {
        ev.preventDefault();
        ev.stopPropagation();
      }
    }, true);

    // 4) 年龄确认：自动点肯定按钮让站点自己记状态；残留遮罩隐藏并恢复滚动
    var ageClicked = false;
    var AGE_TEXT = /年[齡齢]確認|您已滿\\s*18|18\\s*歳以上|Are you (over )?18|over 18/i;
    var YES_TEXT = /^(是|はい|Yes|YES|同意|確認|18歳以上です|I am over 18)$/;
    function handleAgeGate() {
      var nodes = d.querySelectorAll('div, section, dialog');
      for (var i = 0; i < nodes.length; i += 1) {
        var el = nodes[i];
        if (!el.textContent || el.textContent.length > 600 || !AGE_TEXT.test(el.textContent)) continue;
        var btns = el.querySelectorAll('button, a');
        var yes = null;
        for (var j = 0; j < btns.length; j += 1) {
          if (YES_TEXT.test(String(btns[j].textContent || '').trim())) { yes = btns[j]; break; }
        }
        if (!yes) continue;
        if (!ageClicked) {
          ageClicked = true;
          yes.click();
          setTimeout(handleAgeGate, 800);
        } else {
          var box = el;
          while (box && box !== d.body) {
            var pos = w.getComputedStyle(box).position;
            if (pos === 'fixed' || pos === 'absolute') break;
            box = box.parentElement;
          }
          if (box && box !== d.body) box.style.setProperty('display', 'none', 'important');
          d.documentElement.style.removeProperty('overflow');
          if (d.body) d.body.style.removeProperty('overflow');
        }
        return;
      }
    }

    // 5) 广告节点清理（含只包广告的空白壳与 fixed/sticky 浮窗）
    function cleanAds(root) {
      if (!root || !root.querySelectorAll) return;
      root.querySelectorAll(AD_SELECTOR).forEach(function (el) {
        var shell = el.parentElement;
        el.remove();
        if (shell && shell !== d.body && !shell.textContent.trim() &&
            !shell.querySelector('img, video, a')) shell.remove();
      });
      root.querySelectorAll('a[href]').forEach(function (a) {
        var u = parseUrl(a.getAttribute('href'));
        if (u && hostMatch(u.hostname, AD_HOSTS)) a.remove();
      });
    }

    function scan() { handleAgeGate(); cleanAds(d); }
    var timer = null;
    function schedule() {
      if (timer) return;
      timer = setTimeout(function () { timer = null; scan(); }, 120);
    }
    if (d.documentElement) {
      new MutationObserver(schedule).observe(d.documentElement, { childList: true, subtree: true });
    }
    d.addEventListener('DOMContentLoaded', scan);
    scan();
  })();`;

  const HIDE_CSS = [
    '[id^="bnc_ad_"]',
    'div:has(> [id^="bnc_ad_"])',
    '.__isboostSideSlideShow', '[class*="__isboostTimerReload"]', '.age-verification-checking',
    'iframe[src*="bance.jp"]', 'iframe[src*="shinobi.jp"]',
    'iframe[src*="jp1media.com"]', 'iframe[src*="im-apps.net"]',
    'ins[data-zoneid]'
  ].join(',') + '{display:none!important}' +
    // 站点底栏 fixed h-16+safe-area，正文容器只留 pb-8，划到底末尾内容被底栏盖住；移动端补足底部留白
    '@media (max-width:639px){.pc-side-rail-safe-content{padding-bottom:calc(96px + env(safe-area-inset-bottom))!important}}';

  // 摘除静态广告 script/iframe/ins 标签
  body = body.replace(/<script\b[^>]*\bsrc=["'][^"']*(?:bance\.jp|shinobi\.jp|jp1media\.com|im-apps\.net)[^"']*["'][^>]*>[\s\S]*?<\/script>/gi, "");
  body = body.replace(/<iframe\b[^>]*\bsrc=["'][^"']*(?:bance\.jp|shinobi\.jp|jp1media\.com|im-apps\.net)[^"']*["'][^>]*>(?:[\s\S]*?<\/iframe>)?/gi, "");
  body = body.replace(/<ins\b[^>]*\bdata-zoneid=[^>]*>[\s\S]*?<\/ins>/gi, "");

  const inject = "<script>" + PAGE_GUARD + "</script><style>" + HIDE_CSS + "</style>";
  if (/<head[^>]*>/i.test(body)) {
    body = body.replace(/<head[^>]*>/i, function (m) { return m + inject; });
  } else {
    body = inject + body;
  }
  $done({ body: body });
} else {
  $done({});
}
