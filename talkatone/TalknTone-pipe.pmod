// TalknTone 分流去广告（Pipe 原生 .pmod 版）
// 上游作者: eslco / LOWERTOP；上游更新时间: 2025-01-21 11:43
// 拦截数量: 56 条规则；脚本数量: 0
// 来源: https://github.com/eslco/base/raw/main/module/Surge/Talkatone_Opt.sgmodule
// 仅适用于登录 Talkatone 后使用，不适用于注册。
// 1.3 修复去广告不生效：上游 REJECT-TINYGIF/REJECT-200 是域名规则层拦截，
// 旧版误转成需解密触发的 handler，广告 SDK 的 HTTPS 解不开就全放行，
// 且 inner-active/mobilefuse/inmobi 父域名 DIRECT 规则在后兜底放行。
// 现改回规则层：TINYGIF 原样（Pipe 内置策略），REJECT-200 改 REJECT
// （Pipe 无此策略），alt-r.my.com/imgx.jampp.com 两条 URL 重写改域名规则，
// 不再需要 mitm/decrypt/handler。
// 1.4 修复 1.3 仍有广告：REJECT-TINYGIF 只对明文 HTTP 回 1x1 图、HTTPS 只拒绝，
// 且无 pre-matching 时要等连接建立才拦，子域名规则一旦没命中就落到
// inner-active/mobilefuse/inmobi 父域名 DIRECT 放行。现广告规则全改
// REJECT,pre-matching（DNS 查询阶段先拒绝），三个广告 SDK 父域名整域
// REJECT,pre-matching 不再直连；crashlytics/kochava 直连保留上游原样。

export const meta = {
  api: 1,
  id: "me.idodo777.talkntone",
  name: "TalknTone",
  desc: "Talkatone分流去广告 1.4",
  author: "eslco / LOWERTOP",
  version: "1.4",
  homepage: "https://github.com/idodo777/Me/tree/main/talkatone",
  system: ["ios"],
  permissions: ["rules"],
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
  rules: [
    // 图片类广告资源 (上游 REJECT-TINYGIF，改 REJECT,pre-matching)
    "DOMAIN-SUFFIX,cdn.mobilefuse.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,cdn2.inner-active.mobi,REJECT,pre-matching",
    "DOMAIN-SUFFIX,cdn-f.adsmoloco.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,impression.link,REJECT,pre-matching",
    "DOMAIN-SUFFIX,impression-asia.liftoff.io,REJECT,pre-matching",
    "DOMAIN-SUFFIX,wv.inner-active.mobi,REJECT,pre-matching",
    "DOMAIN,imgx.jampp.com,REJECT,pre-matching",
    // API 接口类请求 (上游 REJECT-200，改 REJECT,pre-matching)
    "DOMAIN-SUFFIX,ads.pubmatic.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,amazon-adsystem.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,app-analytics-services.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,appier.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,appiersig.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,ads.inmobi.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,bidder.criteo.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,config.inmobi.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,cr.adsappier.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,ets-ap-southeast-1.track.smaato.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,exchange-b-events.inner-active.mobi,REJECT,pre-matching",
    "DOMAIN-SUFFIX,ins.track.tappx.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,mfx.mobilefuse.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,sdk-dnt.ad.smaato.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,sdk-files.smaato.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,sdk-hb-cfg.smaato.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,ssp.api.tappx.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,tappx.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,view.adjust.com,REJECT,pre-matching",
    "DOMAIN,alt-r.my.com,REJECT,pre-matching",
    // 完全阻止 (上游 REJECT-DROP，改 REJECT,pre-matching)
    "DOMAIN-KEYWORD,googleads,REJECT,pre-matching",
    "DOMAIN-SUFFIX,googleads.g.doubleclick.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,googleads.g.doubleclick-cn.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,lh3.googleadsserving.cn,REJECT,pre-matching",
    "DOMAIN-SUFFIX,pagead2.googlesyndication-cn.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,pubmatic.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,smaato.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,criteo.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,au.w.inmobi.com,REJECT,pre-matching",
    // 分流
    { match: "DOMAIN-SUFFIX,talkatone.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,agkn.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tenor.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tktn.at", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tktn.be", to: { setting: "proxyPolicy" } },
    // 广告 SDK 父域名整域拦截；其余直连保留上游原样
    "DOMAIN-SUFFIX,inner-active.mobi,REJECT,pre-matching",
    "DOMAIN-SUFFIX,crashlytics.com,DIRECT",
    "DOMAIN-SUFFIX,mobilefuse.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,inmobi.com,REJECT,pre-matching",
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
