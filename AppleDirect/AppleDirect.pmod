// @pipe-pmod 1 module
// Hey苹果直连（Pipe .pmod 版）
// 上游作者: Hey-sayiwanna；上游更新时间: 未标注（上游与本地逐字相同）
// 拦截数量: 34（规则 34 + 本地回复 0 + 头改写 0 + 体改写 0 + URL 拦截 0）；脚本数量: 0
// 来源: https://github.com/Hey-sayiwanna/Surge-Modules/blob/main/AppleDirect.sgmodule
// 纯规则，无脚本、无解密。
export default {
  meta: {
    "name": "Hey苹果直连",
    "desc": "v9：App Store、Apple Music、图书和云上贵州 iCloud 纯白名单直连提速（原说明只给 iPad 用）。",
    "author": "Hey-sayiwanna",
    "version": "9",
    "homepage": "https://github.com/idodo777/Me/tree/main/AppleDirect",
    "platforms": [
      "ios"
    ]
  },
  configure(ctx) {
    ctx.rules([
      "DOMAIN,fides-pol.apple.com,REJECT-NO-DROP,pre-matching",
      "DOMAIN-SUFFIX,apps.apple.com,DIRECT",
      "DOMAIN,itunes.apple.com,DIRECT",
      "DOMAIN,iosapps.itunes.apple.com,DIRECT",
      "DOMAIN,osxapps.itunes.apple.com,DIRECT",
      "DOMAIN,pd.itunes.apple.com,DIRECT",
      "DOMAIN,se-edge.itunes.apple.com,DIRECT",
      "DOMAIN,se.itunes.apple.com,DIRECT",
      "DOMAIN,se2.itunes.apple.com,DIRECT",
      "DOMAIN,apptrailers.itunes.apple.com,DIRECT",
      "DOMAIN,search.itunes.apple.com,DIRECT",
      "DOMAIN,su.itunes.apple.com,DIRECT",
      "DOMAIN,ppq.apple.com,DIRECT",
      "DOMAIN-SUFFIX,mzstatic.com,DIRECT",
      "DOMAIN-SUFFIX,cdn-apple.com,DIRECT",
      "DOMAIN-SUFFIX,music.apple.com,DIRECT",
      "AND,((DOMAIN-SUFFIX,applemusic.com),(NOT,((DOMAIN,tv.applemusic.com)))),DIRECT",
      "DOMAIN-SUFFIX,blobstore.apple.com,DIRECT",
      "DOMAIN,aod.itunes.apple.com,DIRECT",
      "DOMAIN,aod-ssl.itunes.apple.com,DIRECT",
      "DOMAIN,audio.itunes.apple.com,DIRECT",
      "DOMAIN,audio-ssl.itunes.apple.com,DIRECT",
      "DOMAIN,mvod.itunes.apple.com,DIRECT",
      "DOMAIN,streamingaudio.itunes.apple.com,DIRECT",
      "DOMAIN,musicstatus.itunes.apple.com,DIRECT",
      "DOMAIN,radio.itunes.apple.com,DIRECT",
      "DOMAIN,radio-services.itunes.apple.com,DIRECT",
      "DOMAIN,radio-activity.itunes.apple.com,DIRECT",
      "DOMAIN-SUFFIX,books.apple.com,DIRECT",
      "DOMAIN,books.itunes.apple.com,DIRECT",
      "DOMAIN-SUFFIX,apple-ibooks.cn,DIRECT",
      "DOMAIN-SUFFIX,icloud.com.cn,DIRECT",
      "DOMAIN-SUFFIX,icloud-content.com.cn,DIRECT",
      "DOMAIN-SUFFIX,apple.com.cn,DIRECT"
    ]);
  },
};
