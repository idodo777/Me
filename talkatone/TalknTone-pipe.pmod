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

export const meta = {
  api: 1,
  id: "me.idodo777.talkntone",
  name: "TalknTone",
  desc: "Talkatone分流去广告 1.3",
  author: "eslco / LOWERTOP",
  version: "1.3",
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
    // 图片类广告资源 (REJECT-TINYGIF，上游原样)
    "DOMAIN-SUFFIX,cdn.mobilefuse.com,REJECT-TINYGIF",
    "DOMAIN-SUFFIX,cdn2.inner-active.mobi,REJECT-TINYGIF",
    "DOMAIN-SUFFIX,cdn-f.adsmoloco.com,REJECT-TINYGIF",
    "DOMAIN-SUFFIX,impression.link,REJECT-TINYGIF",
    "DOMAIN-SUFFIX,impression-asia.liftoff.io,REJECT-TINYGIF",
    "DOMAIN-SUFFIX,wv.inner-active.mobi,REJECT-TINYGIF",
    "DOMAIN,imgx.jampp.com,REJECT-TINYGIF",
    // API 接口类请求 (上游 REJECT-200，Pipe 无此策略改 REJECT)
    "DOMAIN-SUFFIX,ads.pubmatic.com,REJECT",
    "DOMAIN-SUFFIX,amazon-adsystem.com,REJECT",
    "DOMAIN-SUFFIX,app-analytics-services.com,REJECT",
    "DOMAIN-SUFFIX,appier.net,REJECT",
    "DOMAIN-SUFFIX,appiersig.com,REJECT",
    "DOMAIN-SUFFIX,ads.inmobi.com,REJECT",
    "DOMAIN-SUFFIX,bidder.criteo.com,REJECT",
    "DOMAIN-SUFFIX,config.inmobi.com,REJECT",
    "DOMAIN-SUFFIX,cr.adsappier.com,REJECT",
    "DOMAIN-SUFFIX,ets-ap-southeast-1.track.smaato.net,REJECT",
    "DOMAIN-SUFFIX,exchange-b-events.inner-active.mobi,REJECT",
    "DOMAIN-SUFFIX,ins.track.tappx.com,REJECT",
    "DOMAIN-SUFFIX,mfx.mobilefuse.com,REJECT",
    "DOMAIN-SUFFIX,sdk-dnt.ad.smaato.net,REJECT",
    "DOMAIN-SUFFIX,sdk-files.smaato.net,REJECT",
    "DOMAIN-SUFFIX,sdk-hb-cfg.smaato.net,REJECT",
    "DOMAIN-SUFFIX,ssp.api.tappx.com,REJECT",
    "DOMAIN-SUFFIX,tappx.com,REJECT",
    "DOMAIN-SUFFIX,view.adjust.com,REJECT",
    "DOMAIN,alt-r.my.com,REJECT",
    // 完全阻止 (REJECT-DROP，上游原样)
    "DOMAIN-KEYWORD,googleads,REJECT-DROP",
    "DOMAIN-SUFFIX,googleads.g.doubleclick.net,REJECT-DROP",
    "DOMAIN-SUFFIX,googleads.g.doubleclick-cn.net,REJECT-DROP",
    "DOMAIN-SUFFIX,lh3.googleadsserving.cn,REJECT-DROP",
    "DOMAIN-SUFFIX,pagead2.googlesyndication-cn.com,REJECT-DROP",
    "DOMAIN-SUFFIX,pubmatic.com,REJECT-DROP",
    "DOMAIN-SUFFIX,smaato.net,REJECT-DROP",
    "DOMAIN-SUFFIX,criteo.com,REJECT-DROP",
    "DOMAIN-SUFFIX,au.w.inmobi.com,REJECT-DROP",
    // 分流
    { match: "DOMAIN-SUFFIX,talkatone.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,agkn.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tenor.com", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tktn.at", to: { setting: "proxyPolicy" } },
    { match: "DOMAIN-SUFFIX,tktn.be", to: { setting: "proxyPolicy" } },
    // 直连（广告子域名已在上方先拦）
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
