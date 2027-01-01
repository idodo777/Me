// TalknTone 分流去广告（Pipe 原生 .pmod 版）
// 上游作者: eslco / LOWERTOP；上游更新时间: 2025-01-21 11:43
// 拦截数量: 29 条规则 + 27 条 URL 拦截；脚本数量: 0（handler 3 个）
// 来源: https://github.com/eslco/base/raw/main/module/Surge/Talkatone_Opt.sgmodule
// 按 Pipe 新规范（具名导出 meta + layer + handlers）重做，逻辑原样；
// 仅适用于登录 Talkatone 后使用，不适用于注册。
// 旧 reject-img / reject-200 / reject-dict 已按新规范改 handler 本地答复。

const TINY_GIF = new Uint8Array([
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00,
  0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0x21, 0xf9, 0x04, 0x01, 0x00,
  0x00, 0x00, 0x00, 0x2c, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,
  0x00, 0x02, 0x02, 0x44, 0x01, 0x00, 0x3b,
]);

export const meta = {
  api: 1,
  id: "me.idodo777.talkntone",
  name: "TalknTone",
  desc: "Talkatone分流去广告 1.2",
  author: "eslco / LOWERTOP",
  version: "1.2",
  homepage: "https://github.com/idodo777/Me/tree/main/talkatone",
  system: ["ios"],
  permissions: ["rules", "mitm"],
  mitm: [
    "alt-r.my.com",
    "imgx.jampp.com",
    "*.mobilefuse.com",
    "*.inner-active.mobi",
    "*.adsmoloco.com",
    "impression.link",
    "*.liftoff.io",
    "ads.pubmatic.com",
    "*.amazon-adsystem.com",
    "*.inmobi.com",
    "*.criteo.com",
    "*.appier.net",
    "*.appiersig.com",
    "app-analytics-services.com",
    "view.adjust.com",
    "*.smaato.net",
    "*.tappx.com",
    "googleads.g.doubleclick.net",
    "pagead2.googlesyndication-cn.com",
    "pubmatic.com",
    "smaato.net",
    "criteo.com",
  ],
  settings: [
    {
      key: "proxyPolicy",
      type: "policy",
      title: "分流策略",
      desc: "Talkatone 相关流量走哪个策略组，选你实际的组，如自建小鸡。不选默认直连。",
      default: "DIRECT",
    },
  ],
};

export const layer = {
  decrypt: ["alt-r.my.com", "imgx.jampp.com", "*.mobilefuse.com", "*.inner-active.mobi", "*.adsmoloco.com", "impression.link", "*.liftoff.io", "ads.pubmatic.com", "*.amazon-adsystem.com", "*.inmobi.com", "*.criteo.com", "*.appier.net", "*.appiersig.com", "app-analytics-services.com", "view.adjust.com", "*.smaato.net", "*.tappx.com", "googleads.g.doubleclick.net", "pagead2.googlesyndication-cn.com", "pubmatic.com", "smaato.net", "criteo.com"],
  rules: [
    "DOMAIN-KEYWORD,googleads,REJECT",
    "DOMAIN-SUFFIX,googleads.g.doubleclick.net,REJECT",
    "DOMAIN-SUFFIX,googleads.g.doubleclick-cn.net,REJECT",
    "DOMAIN-SUFFIX,lh3.googleadsserving.cn,REJECT",
    "DOMAIN-SUFFIX,pagead2.googlesyndication-cn.com,REJECT",
    "DOMAIN-SUFFIX,pubmatic.com,REJECT",
    "DOMAIN-SUFFIX,smaato.net,REJECT",
    "DOMAIN-SUFFIX,criteo.com,REJECT",
    "DOMAIN-SUFFIX,au.w.inmobi.com,REJECT",
    { match: "DOMAIN-SUFFIX,talkatone.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,agkn.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tenor.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tktn.at", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tktn.be", to: { setting: "proxyPolicy" } },
    "DOMAIN-SUFFIX,inner-active.mobi,DIRECT",
    "DOMAIN-SUFFIX,crashlytics.com,DIRECT",
    "DOMAIN-SUFFIX,mobilefuse.com,DIRECT",
    "DOMAIN-SUFFIX,inmobi.com,DIRECT",
    "DOMAIN-SUFFIX,kochava.com,DIRECT",
    { match: "IP-CIDR,216.172.154.0/24,no-resolve", to: { setting: "proxyPolicy" } },
    { match: "IP-CIDR,23.19.73.39/32,no-resolve", to: { setting: "proxyPolicy" } },
    { match: "IP-CIDR,34.120.13.18/32,no-resolve", to: { setting: "proxyPolicy" } },
    { match: "IP-CIDR,23.253.145.244/32,no-resolve", to: { setting: "proxyPolicy" } },
    { match: "IP-CIDR,23.235.228.136/29,no-resolve", to: { setting: "proxyPolicy" } },
    { match: "IP-CIDR,72.18.158.120/29,no-resolve", to: { setting: "proxyPolicy" } },
    "IP-CIDR,205.164.56.0/24,DIRECT,no-resolve",
    "IP-CIDR,50.117.27.0/24,DIRECT,no-resolve",
    "IP-CIDR,63.251.124.0/24,DIRECT,no-resolve",
    "IP-CIDR,69.46.75.0/24,DIRECT,no-resolve",
  ],
};

export const handlers = {
  rejectImgMobilefuse: {
    type: "request",
    host: "*.mobilefuse.com",
    url: "^https?://(?:([^/]+\\.)*cdn\\.mobilefuse\\.com/|([^/]+\\.)*cdn2\\.inner-active\\.mobi/|([^/]+\\.)*cdn-f\\.adsmoloco\\.com/|([^/]+\\.)*impression\\.link/|([^/]+\\.)*impression-asia\\.liftoff\\.io/|([^/]+\\.)*wv\\.inner-active\\.mobi/|imgx\\.jampp\\.com/imgsrv/tn)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(TINY_GIF, { status: 200, headers: { "Content-Type": "image/gif" } });
    },
  },
  rejectImgInnerActive: {
    type: "request",
    host: "*.inner-active.mobi",
    url: "^https?://(?:([^/]+\\.)*cdn\\.mobilefuse\\.com/|([^/]+\\.)*cdn2\\.inner-active\\.mobi/|([^/]+\\.)*cdn-f\\.adsmoloco\\.com/|([^/]+\\.)*impression\\.link/|([^/]+\\.)*impression-asia\\.liftoff\\.io/|([^/]+\\.)*wv\\.inner-active\\.mobi/|imgx\\.jampp\\.com/imgsrv/tn)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(TINY_GIF, { status: 200, headers: { "Content-Type": "image/gif" } });
    },
  },
  rejectImgAdsmoloco: {
    type: "request",
    host: "*.adsmoloco.com",
    url: "^https?://(?:([^/]+\\.)*cdn\\.mobilefuse\\.com/|([^/]+\\.)*cdn2\\.inner-active\\.mobi/|([^/]+\\.)*cdn-f\\.adsmoloco\\.com/|([^/]+\\.)*impression\\.link/|([^/]+\\.)*impression-asia\\.liftoff\\.io/|([^/]+\\.)*wv\\.inner-active\\.mobi/|imgx\\.jampp\\.com/imgsrv/tn)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(TINY_GIF, { status: 200, headers: { "Content-Type": "image/gif" } });
    },
  },
  rejectImgImpression: {
    type: "request",
    host: "impression.link",
    url: "^https?://(?:([^/]+\\.)*cdn\\.mobilefuse\\.com/|([^/]+\\.)*cdn2\\.inner-active\\.mobi/|([^/]+\\.)*cdn-f\\.adsmoloco\\.com/|([^/]+\\.)*impression\\.link/|([^/]+\\.)*impression-asia\\.liftoff\\.io/|([^/]+\\.)*wv\\.inner-active\\.mobi/|imgx\\.jampp\\.com/imgsrv/tn)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(TINY_GIF, { status: 200, headers: { "Content-Type": "image/gif" } });
    },
  },
  rejectImgLiftoff: {
    type: "request",
    host: "*.liftoff.io",
    url: "^https?://(?:([^/]+\\.)*cdn\\.mobilefuse\\.com/|([^/]+\\.)*cdn2\\.inner-active\\.mobi/|([^/]+\\.)*cdn-f\\.adsmoloco\\.com/|([^/]+\\.)*impression\\.link/|([^/]+\\.)*impression-asia\\.liftoff\\.io/|([^/]+\\.)*wv\\.inner-active\\.mobi/|imgx\\.jampp\\.com/imgsrv/tn)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(TINY_GIF, { status: 200, headers: { "Content-Type": "image/gif" } });
    },
  },
  rejectImgJampp: {
    type: "request",
    host: "imgx.jampp.com",
    url: "^https?://(?:([^/]+\\.)*cdn\\.mobilefuse\\.com/|([^/]+\\.)*cdn2\\.inner-active\\.mobi/|([^/]+\\.)*cdn-f\\.adsmoloco\\.com/|([^/]+\\.)*impression\\.link/|([^/]+\\.)*impression-asia\\.liftoff\\.io/|([^/]+\\.)*wv\\.inner-active\\.mobi/|imgx\\.jampp\\.com/imgsrv/tn)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(TINY_GIF, { status: 200, headers: { "Content-Type": "image/gif" } });
    },
  },
  reject200Pubmatic: {
    type: "request",
    host: "ads.pubmatic.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Amazon: {
    type: "request",
    host: "*.amazon-adsystem.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Analytics: {
    type: "request",
    host: "app-analytics-services.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Appier: {
    type: "request",
    host: "*.appier.net",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Appiersig: {
    type: "request",
    host: "*.appiersig.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Inmobi: {
    type: "request",
    host: "*.inmobi.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Criteo: {
    type: "request",
    host: "*.criteo.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Smaato: {
    type: "request",
    host: "*.smaato.net",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200InnerActive: {
    type: "request",
    host: "*.inner-active.mobi",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Tappx: {
    type: "request",
    host: "*.tappx.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Mobilefuse: {
    type: "request",
    host: "*.mobilefuse.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  reject200Adjust: {
    type: "request",
    host: "view.adjust.com",
    url: "^https?://(?:([^/]+\\.)*ads\\.pubmatic\\.com/|([^/]+\\.)*amazon-adsystem\\.com/|([^/]+\\.)*app-analytics-services\\.com/|([^/]+\\.)*appier\\.net/|([^/]+\\.)*appiersig\\.com/|([^/]+\\.)*ads\\.inmobi\\.com/|([^/]+\\.)*bidder\\.criteo\\.com/|([^/]+\\.)*config\\.inmobi\\.com/|([^/]+\\.)*cr\\.adsappier\\.com/|([^/]+\\.)*ets-ap-southeast-1\\.track\\.smaato\\.net/|([^/]+\\.)*exchange-b-events\\.inner-active\\.mobi/|([^/]+\\.)*ins\\.track\\.tappx\\.com/|([^/]+\\.)*mfx\\.mobilefuse\\.com/|([^/]+\\.)*sdk-dnt\\.ad\\.smaato\\.net/|([^/]+\\.)*sdk-files\\.smaato\\.net/|([^/]+\\.)*sdk-hb-cfg\\.smaato\\.net/|([^/]+\\.)*ssp\\.api\\.tappx\\.com/|([^/]+\\.)*tappx\\.com/|([^/]+\\.)*view\\.adjust\\.com/)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response(null, { status: 200 });
    },
  },
  rejectDict: {
    type: "request",
    host: "alt-r.my.com",
    url: "^https?://(?:alt-r\\.my\\.com/mobile)",
    body: "none",
    timeoutMs: 60000,
    handle(request, pipe) {
      return new Response("{}", { status: 200, headers: { "Content-Type": "application/json" } });
    },
  },
};
