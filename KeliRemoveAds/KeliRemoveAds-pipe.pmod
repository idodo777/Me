// 可莉广告过滤器（Pipe 新规范原生 .pmod 版）
// 上游作者：可莉
// 上游更新时间：2026-10-02 13:57:49
// 拦截数量：106（规则 21 + 本地回复 82 + 响应改写 3）；脚本数量：0
// 来源：https://hub.kelee.one/plugins/Remove_ads_by_keli.lpx
// 移植说明：[Rule] 原样进 layer.rules（重复 1 条去重，快递100 两条 REJECT-DICT 进 map_local 空字典）；
//   [Rewrite] reject/reject_dict/reject_img 进 layer.http.map_local；response mock/replace/jq 做 response handler；
//   [MitM] hostname 进 meta.mitm，layer.decrypt 同名单开启解密。Pipe mitm 只认 *.域名 通配：
//   api-mifit*.huami.com 改 *.huami.com（对应 pattern host 段收窄为 [^/]+\.huami\.com），
//   api-access.pangolin-sdk-toutiao*.com 与 lfd?-/sfd?- 三条非法通配删除（精确域名已在名单/无重写引用）；
//   补上游 MITM 漏列但重写需要的域名：api.yangkeduo.com、client-api-v2.oray.com、app.10099.com.cn、api.flydigi.com；
//   p.kuaidi100.com 为 http pattern，Pipe 同样要求 pattern host 在 meta.mitm 内，一并补入 mitm/decrypt；
//   sfo.mddcloud.com.cn 上游 pattern 误写 http?:（少 s），Pipe host 校验认不出报 outside meta.mitm，改 https?:。

export const meta = {
  api: 1,
  id: "me.idodo777.keli-remove-ads",
  name: "可莉广告过滤器",
  desc: "可莉自用的广告过滤器，拦截开屏/弹窗等广告。0.5",
  author: "可莉",
  version: "0.5",
  homepage: "https://hub.kelee.one",
  icon: "https://hub.kelee.one/icons/other/KeLee.png",
  system: ["ios"],
  permissions: ["rules", "mitm"],
  mitm: ["api.zcool.com.cn", "acs.m.goofish.com", "acs.m.taobao.com", "api-access.pangolin-sdk-toutiao.com", "*.huami.com", "api-mifit-cn2.huami.com", "api-mifit.huami.com", "api-overmind.youdao.com", "api.ahmobile.cn", "api.angkeduo.com", "api.jr.mi.com", "api.m.mi.com", "api.pinduoduo.com", "api.wfdata.club", "apiwz.midukanshu.com", "app.zhoudamozi.com", "cdke.youdao.com", "conf-darwin.xycdn.com", "dict.youdao.com", "ecard.shenzhentong.com", "ether-pack.pangolin-sdk-toutiao.com", "gromore.pangolin-sdk-toutiao.com", "gw.alicdn.com", "gw.chuangkit.com", "hfapp-service.qweather.net", "home.mi.com", "home.umetrip.com", "img.allahall.com", "img.dailmo.com", "iyes.youku.com", "m.qianbao.qq.com", "mercury-gateway.ixiaochuan.cn", "mob.mddcloud.com.cn", "mobads-pre-config.cdn.bcebos.com", "p0.pipi.cn", "qiye.gaoding.com", "sdk1xyajs.data.kuiniuca.com", "sfo.mddcloud.com.cn", "shopapi.io.mi.com", "shealthyapi.senssun.com", "t-dsp.pinduoduo.com", "toblog.ctobsnssdk.com", "tower.ubixioe.com", "umerp.umetrip.com", "us.l.qq.com", "lanfanapp.com", "api.xiachufang.com", "api.xiangji.qq.com", "video-dsp.pddpic.com", "images.pinduoduo.com", "client.app.coc.10086.cn", "cdn.cmgadx.com", "qadx.qinlinad.com", "watch.iot.mi.com", "cdn.web.chelaile.net.cn", "d.socdm.com", "m.client.10010.com", "cmds.omesoft.com", "api.fenxianglife.com", "api.yangkeduo.com", "client-api-v2.oray.com", "app.10099.com.cn", "api.flydigi.com", "p.kuaidi100.com"],
  connects: [],
};

export const layer = {
  rules: [
    // Outlook
    "DOMAIN,acdn.adnxs.com,REJECT,pre-matching",
    "DOMAIN,mediation.adnxs.com,REJECT,pre-matching",
    "DOMAIN,sin3-ib.adnxs.com,REJECT,pre-matching",
    // 小米
    "DOMAIN,sdkconfig.ad.xiaomi.com,REJECT,pre-matching",
    "DOMAIN,data.mistat.xiaomi.com,REJECT,pre-matching",
    "DOMAIN,tracking.intl.miui.com,REJECT,pre-matching",
    // 通用广告
    "DOMAIN-SUFFIX,doubleclick-cn.net,REJECT,pre-matching",
    "DOMAIN-SUFFIX,doubleclick.net,REJECT,pre-matching",
    // 虎牙直播开屏广告
    "DOMAIN,business.msstatic.com,REJECT,pre-matching",
    "DOMAIN-SUFFIX,v1d.szbdyd.com,REJECT,pre-matching",
    "URL-REGEX,^http:\\/\\/cdn\\.wup\\.huya\\.com\\/launch\\/queryHttpDns$,REJECT",
    // 中国联通
    "DOMAIN-SUFFIX,m1.ad.10010.com,REJECT,pre-matching",
    // 中国电信
    "DOMAIN,ad.21cn.com,REJECT,pre-matching",
    "DOMAIN,ad.k.21cn.com,REJECT,pre-matching",
    "DOMAIN,admarket.21cn.com,REJECT,pre-matching",
    "DOMAIN,adshows.21cn.com,REJECT,pre-matching",
    "IP-CIDR,122.229.8.47/32,REJECT,no-resolve",
    "IP-CIDR,122.229.29.89/32,REJECT,no-resolve",
    // 亲邻开门
    "DOMAIN,mall-dsp2.qinlinkeji.com,REJECT,pre-matching",
    "DOMAIN,mallapi2.qinlinkeji.com,REJECT,pre-matching",
    // Pixiv - 作品底部广告
    "DOMAIN,open-pixon.ads-pixiv.net,REJECT,pre-matching",
  ],
  http: {
    map_local: [
      { pattern: "^http:\\/\\/p\\.kuaidi100\\.com\\/advertisement\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 快递100
      { pattern: "^http:\\/\\/p\\.kuaidi100\\.com\\/mobile\\/mobileapi\\.do", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 摩托范弹窗广告
      { pattern: "^https?:\\/\\/api-access\\.pangolin-sdk-toutiao\\.com\\/api\\/ad\\/union\\/sdk", status: 404, body: " " },
      // 车来了 - 为您推荐
      { pattern: "^https:\\/\\/cdn\\.web\\.chelaile\\.net\\.cn\\/info-flow\\/index\\.html", status: 404, body: " " },
      // 最右
      { pattern: "^http:\\/\\/mercury-gateway\\.ixiaochuan\\.cn\\/mercury\\/v1\\/ad\\/", status: 404, body: " " },
      // 小米
      { pattern: "^https?:\\/\\/api\\.m\\.mi\\.com\\/v\\d\\/app\\/start", status: 200, body: " " },
      { pattern: "^https?:\\/\\/api\\.jr\\.mi\\.com\\/v\\d\\/adv\\/", status: 200, body: " " },
      { pattern: "^https?:\\/\\/api\\.jr\\.mi\\.com\\/jr\\/api\\/playScreen", status: 200, body: " " },
      { pattern: "^https?:\\/\\/[^/]+\\.huami\\.com\\/discovery\\/mi\\/discovery\\/.+?_ad\\?", status: 200, body: " " },
      { pattern: "^https?:\\/\\/home\\.mi\\.com\\/cgi-op\\/api\\/v\\d\\/recommendation\\/banner", status: 404, body: " " },
      { pattern: "^https?:\\/\\/[^/]+\\.huami\\.com\\/discovery\\/mi\\/discovery\\/\\w+_ad\\?", status: 404, body: " " },
      { pattern: "^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/homepage_ad\\?", status: 200, headers: [["Content-Type", "image/gif"]], body_base64: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" },
      { pattern: "^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/sleep_ad\\?", status: 200, headers: [["Content-Type", "image/gif"]], body_base64: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" },
      { pattern: "^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/sport_summary_ad\\?", status: 200, headers: [["Content-Type", "image/gif"]], body_base64: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" },
      { pattern: "^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/sport_training_ad\\?", status: 200, headers: [["Content-Type", "image/gif"]], body_base64: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" },
      { pattern: "^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/step_detail_ad\\?", status: 200, headers: [["Content-Type", "image/gif"]], body_base64: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" },
      { pattern: "^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/training_video_ad\\?", status: 200, headers: [["Content-Type", "image/gif"]], body_base64: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" },
      // 小米有品
      { pattern: "^https:\\/\\/shopapi\\.io\\.mi\\.com\\/mtop\\/mf\\/resource\\/homePage\\/pageConfig", status: 200, body: " " },
      // 小米运动
      { pattern: "^https:\\/\\/api-mifit-cn2\\.huami\\.com\\/discovery\\/mi\\/cards\\/startpage_ad", status: 404, body: " " },
      // 米读
      { pattern: "^https:\\/\\/apiwz\\.midukanshu\\.com\\/advert\\/getPopup$", status: 404, body: " " },
      { pattern: "^https:\\/\\/apiwz\\.midukanshu\\.com\\/advert\\/treasureInfo$", status: 404, body: " " },
      { pattern: "^https:\\/\\/apiwz\\.midukanshu\\.com\\/config\\/getAds$", status: 404, body: " " },
      // 有兔阅读（米兔）
      { pattern: "^http:\\/\\/img\\.dailmo\\.com\\/img\\/61\\/23c7125bfe6166d69f3bff5b0ca4d31e\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.dailmo\\.com\\/img\\/50\\/edb40c6392f848df37f9c31d8a6f90f6\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.dailmo\\.com\\/img\\/6\\/90585d9e96c73dd49644af57d8501624\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.dailmo\\.com\\/img\\/5\\/6cb2aa237ce1f65944aa1ecb29fbdeef\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.allahall\\.com\\/img\\/61\\/23c7125bfe6166d69f3bff5b0ca4d31e\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.allahall\\.com\\/img\\/50\\/edb40c6392f848df37f9c31d8a6f90f6\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.allahall\\.com\\/img\\/6\\/90585d9e96c73dd49644af57d8501624\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.allahall\\.com\\/img\\/5\\/6cb2aa237ce1f65944aa1ecb29fbdeef\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/img\\.allahall\\.com\\/img\\/59\\/6a13a75dfe46ebfdac96bd27ef098885\\.jpg", status: 404, body: " " },
      { pattern: "^http:\\/\\/app\\.zhoudamozi\\.com\\/ad\\/.+", status: 200, body: " " },
      // 拼多多 //api.pinduoduo.com,api.yangkeduo.com
      { pattern: "^https:\\/\\/api\\.pinduoduo\\.com\\/api\\/cappuccino\\/splash", status: 404, body: " " },
      { pattern: "^https:\\/\\/api\\.yangkeduo\\.com\\/api\\/cappuccino\\/splash", status: 404, body: " " },
      // 闲鱼 //gw.alicdn.com,acs.m.taobao.com
      { pattern: "^https:\\/\\/gw\\.alicdn\\.com\\/mt\\/", status: 404, body: " " },
      { pattern: "^https:\\/\\/gw\\.alicdn\\.com\\/tfs\\/.+\\d{3,4}-\\d{4}", status: 404, body: " " },
      { pattern: "^https:\\/\\/gw\\.alicdn\\.com\\/tps\\/.+\\d{3,4}-\\d{4}", status: 404, body: " " },
      { pattern: "^https:\\/\\/acs\\.m\\.taobao\\.com\\/gw\\/mtop\\.taobao\\.idle\\.home\\.welcome", status: 404, body: " " },
      // QQ
      // QQ钱包广告 //m.qianbao.qq.com
      { pattern: "^https:\\/\\/m\\.qianbao\\.qq\\.com\\/services\\/walletHome\\/getQQshopData\\?", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      { pattern: "^https:\\/\\/m\\.qianbao\\.qq\\.com\\/services\\/walletHome\\/getGameData\\?", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // QQ钱包公益广告
      { pattern: "^https:\\/\\/m\\.qianbao\\.qq\\.com\\/services\\/walletHome\\/getFootData\\?", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 和风天气 hfapp-service.qweather.net
      { pattern: "^https:\\/\\/hfapp-service\\.qweather\\.net\\/v2\\.0\\/app\\/ad\\/list\\?", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 航旅纵横 @Dragon
      // 首页悬浮标签
      { pattern: "^http:\\/\\/home\\.umetrip\\.com\\/gateway\\/api\\/umetrip\\/native", status: 404, body: " " },
      // 我的页面轮播图
      { pattern: "^http:\\/\\/umerp\\.umetrip\\.com\\/gateway\\/api\\/umetrip\\/native", status: 404, body: " " },
      // 掌上英雄联盟 @𝑨梦 @𝑪𝒉𝒙𝒎𝟏𝟎𝟐𝟑
      { pattern: "^https?:\\/\\/us\\.l\\.qq\\.com\\/exapp", status: 200, body: " " },
      // 中国移动开屏广告 @MoonYuki
      { pattern: "^https:\\/\\/client\\.app\\.coc\\.10086\\.cn\\/biz-orange\\/DN\\/init\\/startInit$", status: 404, body: " " },
      // 有道词典 @安妮
      // 翻译广告
      { pattern: "^https:\\/\\/dict\\.youdao\\.com\\/course\\/tab\\/translateTab", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 听读训练
      { pattern: "^https:\\/\\/dict\\.youdao\\.com\\/homepage\\/tile", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 首次查词弹窗
      { pattern: "^https:\\/\\/api-overmind\\.youdao\\.com\\/openapi\\/get\\/luna\\/dict\\/dict-mobile\\/prod\\/dictCommonConfig", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 首页弹窗
      { pattern: "^https:\\/\\/cdke\\.youdao\\.com\\/course3\\/recommend\\/dict\\/startup", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 搜索预想
      { pattern: "^https:\\/\\/dict\\.youdao\\.com\\/commonsearch", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 会员优惠券弹窗
      { pattern: "^https:\\/\\/dict\\.youdao\\.com\\/vip\\/activity\\/couponinfo", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 首页左上角福利中心
      { pattern: "^https:\\/\\/dict\\.youdao\\.com\\/dictusertask\\/system", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 深圳通
      { pattern: "^https?:\\/\\/ecard\\.shenzhentong\\.com\\/wxweb\\/bwxppub2\\/QryAdvertList\\.do", status: 200, body: " " },
      // 埋堆堆 @Kuraki //sfo.mddcloud.com.cn,mob.mddcloud.com.cn,toblog.ctobsnssdk.com,t-dsp.pinduoduo.com,mobads-pre-config.cdn.bcebos.com,sdk1xyajs.data.kuiniuca.com,conf-darwin.xycdn.com,*.ubixioe.com
      { pattern: "^https?:\\/\\/mob\\.mddcloud\\.com\\.cn\\/adApi\\/advert\\/(first|third)part\\/advertList", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      { pattern: "^https?:\\/\\/t-dsp\\.pinduoduo\\.com", status: 200, body: " " },
      { pattern: "^https?:\\/\\/mobads-pre-config\\.cdn\\.bcebos\\.com\\/preload\\.php", status: 200, body: " " },
      { pattern: "^https?:\\/\\/sfo\\.mddcloud\\.com\\.cn\\/api\\/v2\\/sfo\\/popup_displays?", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      { pattern: "^https?:\\/\\/tower\\.ubixioe\\.com\\/mob\\/mediation", status: 404, body: " " },
      { pattern: "^https?:\\/\\/toblog\\.ctobsnssdk\\.com", status: 200, body: " " },
      { pattern: "^https?:\\/\\/conf-darwin\\.xycdn\\.com", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      { pattern: "^https?:\\/\\/sdk1xyajs\\.data\\.kuiniuca\\.com", status: 404, body: " " },
      // 创客贴设计 - 开屏广告
      { pattern: "^https:\\/\\/gw\\.chuangkit\\.com\\/team\\/app\\/common\\/ad\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 稿定设计 - 开屏广告
      { pattern: "^https:\\/\\/qiye\\.gaoding\\.com\\/api\\/v3\\/oc\\/v2\\/delivery-pits\\/ios-splash\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 猫眼 - 移除开屏广告、红包悬浮
      { pattern: "^https:\\/\\/p0\\.pipi\\.cn\\/(adAdmin|mediaplus\\/maoyantong_ads_fe)\\/\\w+\\.jpg\\?imageMogr2\\/quality\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      { pattern: "^https:\\/\\/p0\\.pipi\\.cn\\/(adAdmin|mediaplus\\/maoyantong_ads_fe)\\/\\w+\\.(jpg|png)\\?imageMogr2\\/thumbnail\\/(860x0|!165x165|!1049x1169)", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 站酷 - 开屏广告
      { pattern: "^https:\\/\\/api\\.zcool\\.com\\.cn\\/v\\d\\.\\d\\.\\d\\/common\\/open-screen", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 香山智能 - 开屏广告
      { pattern: "^https:\\/\\/shealthyapi\\.senssun\\.com\\/v1\\/app\\/banner\\/findByType\\?type=bottom$", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 懒饭 - 开屏广告
      { pattern: "^https:\\/\\/lanfanapp\\.com\\/api\\/v1\\/ads\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 向日葵 #开屏广告 #主机名client-api-v2.oray.com
      { pattern: "^https:\\/\\/client-api-v2\\.oray\\.com\\/materials\\/SLCC_IOS_STARTUP", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 向日葵 #首页文字广告
      { pattern: "^https:\\/\\/client-api-v2\\.oray\\.com\\/materials\\/SLCC_IOS_DEVICE", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 向日葵 #发现页广告
      { pattern: "^https:\\/\\/client-api-v2\\.oray\\.com\\/materials\\/SUNLOGIN_CLIENT_IOS_PROMOTION", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 10099
      { pattern: "^https:\\/\\/app\\.10099\\.com\\.cn\\/contact-web\\/api\\/version\\/getFlashScreenPage", status: 404, body: " " },
      // 飞智游戏厅 - 开屏广告
      { pattern: "^https:\\/\\/api\\.flydigi\\.com\\/android\\/v2\\/ad", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 水印相机 - 去开屏广告
      { pattern: "^https:\\/\\/api\\.xiangji\\.qq\\.com\\/splash$", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 央视频广告
      { pattern: "^https:\\/\\/cdn\\.cmgadx\\.com\\/sdk\\/pool\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 亲邻开门
      { pattern: "^https:\\/\\/qadx\\.qinlinad\\.com\\/ad\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 小米运动健康
      // 运动页面活动推广
      { pattern: "^https:\\/\\/watch\\.iot\\.mi\\.com\\/cgi-op\\/api\\/v1\\/watch\\/health\\/resource\\?business=MI_WATCH_SPORT", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 设备页面横幅推广
      { pattern: "^https:\\/\\/watch\\.iot\\.mi\\.com\\/cgi-op\\/api\\/v1\\/watch\\/health\\/resource\\?business=MI_HEALTH_DEVICE_TAB_PAGE", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 淘票票 - 开屏广告
      { pattern: "^https:\\/\\/acs\\.m\\.taobao\\.com\\/gw\\/mtop\\.film\\.mtopadvertiseapi\\.queryloadingbanner\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // 淘票票 - 弹窗
      { pattern: "^https:\\/\\/acs\\.m\\.taobao\\.com\\/gw\\/mtop\\.film\\.life\\.popup\\.get\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
      // Pixiv - 底栏广告
      { pattern: "^https:\\/\\/d\\.socdm\\.com\\/adsv\\/", status: 200, headers: [["Content-Type", "application/json"]], body: "{}" },
    ],
  },
  decrypt: ["api.zcool.com.cn", "acs.m.goofish.com", "acs.m.taobao.com", "api-access.pangolin-sdk-toutiao.com", "*.huami.com", "api-mifit-cn2.huami.com", "api-mifit.huami.com", "api-overmind.youdao.com", "api.ahmobile.cn", "api.angkeduo.com", "api.jr.mi.com", "api.m.mi.com", "api.pinduoduo.com", "api.wfdata.club", "apiwz.midukanshu.com", "app.zhoudamozi.com", "cdke.youdao.com", "conf-darwin.xycdn.com", "dict.youdao.com", "ecard.shenzhentong.com", "ether-pack.pangolin-sdk-toutiao.com", "gromore.pangolin-sdk-toutiao.com", "gw.alicdn.com", "gw.chuangkit.com", "hfapp-service.qweather.net", "home.mi.com", "home.umetrip.com", "img.allahall.com", "img.dailmo.com", "iyes.youku.com", "m.qianbao.qq.com", "mercury-gateway.ixiaochuan.cn", "mob.mddcloud.com.cn", "mobads-pre-config.cdn.bcebos.com", "p0.pipi.cn", "qiye.gaoding.com", "sdk1xyajs.data.kuiniuca.com", "sfo.mddcloud.com.cn", "shopapi.io.mi.com", "shealthyapi.senssun.com", "t-dsp.pinduoduo.com", "toblog.ctobsnssdk.com", "tower.ubixioe.com", "umerp.umetrip.com", "us.l.qq.com", "lanfanapp.com", "api.xiachufang.com", "api.xiangji.qq.com", "video-dsp.pddpic.com", "images.pinduoduo.com", "client.app.coc.10086.cn", "cdn.cmgadx.com", "qadx.qinlinad.com", "watch.iot.mi.com", "cdn.web.chelaile.net.cn", "d.socdm.com", "m.client.10010.com", "cmds.omesoft.com", "api.fenxianglife.com", "api.yangkeduo.com", "client-api-v2.oray.com", "app.10099.com.cn", "api.flydigi.com", "p.kuaidi100.com"],
};


export const handlers = {
  unicomSplashMock: {
    type: "response",
    host: "m.client.10010.com",
    url: "^https?://m\\.client\\.10010\\.com/mobileService/customer/accountListData\\.htm",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    handle(request, response, pipe) {
      return new Response('{"imgIndex":"0","adv":{"startup_adv":{"advCntList":[],"buttonList":[]}},"respCode":"0000"}', {
        status: 200,
        headers: [["Content-Type", "application/json"]],
      });
    },
  },
  hypnotistAdReplace: {
    type: "response",
    host: "cmds.omesoft.com",
    url: "^https?://cmds\\.omesoft\\.com/HypnotistWS\\.asmx",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        const text = await response.text();
        const next = text.replace(/<GetADResult>.*?<\/GetADResult>/, '<GetADResult>{"ret":0,"msg":"正常","err_code":0,"data":{"ad":[]}}</GetADResult>');
        if (next === text) return undefined;
        return new Response(next, response);
      } catch (e) { return undefined; }
    },
  },
  fenxiangPopupJq: {
    type: "response",
    host: "api.fenxianglife.com",
    url: "^https?://api\\.fenxianglife\\.com/njia/index/popup/v2",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        const obj = await response.json();
        if (obj && obj.data) obj.data.list = [];
        return new Response(JSON.stringify(obj), {
          status: response.status || 200,
          headers: [["Content-Type", "application/json"]],
        });
      } catch (e) { return undefined; }
    },
  },
};

