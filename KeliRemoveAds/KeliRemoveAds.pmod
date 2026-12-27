// @pipe-pmod 1 module
// 可莉广告过滤器（Pipe .pmod 版）
// 上游作者: 可莉
// 上游更新时间: 2026-10-02 13:57:49
// 拦截数量: 105（规则 21 + 本地回复 82 + 体改写 2）；脚本数量: 0
// 来源: https://hub.kelee.one/plugins/Remove_ads_by_keli.lpx
// 上游无脚本，纯规则+重写+MITM，逐项手工移植：规则原样进 ctx.rules（重复 1 条去重，URL-REGEX 的 REJECT-DICT 改 replies 空字典）；
// request reject(404/200)/reject_dict/reject_img 全进 replies 按上游顺序首个命中（404/200 空文本、空字典、gif），避开 urls reject-* 与重叠条目抢先的官方警告；
// response mock json 改 replies，body.replace 改 bodies replace，json.jq 改 bodies jq（加存在判断防新增字段）；
// MITM hostname 进 decrypt.hosts（去重），另补上游 MITM 漏列但 https 重写需要的域名: api.flydigi.com, app.10099.com.cn, client-api-v2.oray.com。

export default {
  meta: {
    "name": "可莉广告过滤器",
    "desc": "可莉自用的广告过滤器，拦截开屏/弹窗等广告。",
    "author": "可莉",
    "version": "0.1",
    "homepage": "https://hub.kelee.one",
    "icon": "https://hub.kelee.one/icons/other/KeLee.png",
    "platforms": [
      "ios"
    ]
  },
  configure(ctx) {
    ctx.rules([
      "DOMAIN,acdn.adnxs.com,REJECT",
      "DOMAIN,mediation.adnxs.com,REJECT",
      "DOMAIN,sin3-ib.adnxs.com,REJECT",
      "DOMAIN,sdkconfig.ad.xiaomi.com,REJECT",
      "DOMAIN,data.mistat.xiaomi.com,REJECT",
      "DOMAIN,tracking.intl.miui.com,REJECT",
      "DOMAIN-SUFFIX,doubleclick-cn.net,REJECT",
      "DOMAIN-SUFFIX,doubleclick.net,REJECT",
      "DOMAIN,business.msstatic.com,REJECT",
      "DOMAIN-SUFFIX,v1d.szbdyd.com,REJECT",
      "URL-REGEX,^http:\\/\\/cdn\\.wup\\.huya\\.com\\/launch\\/queryHttpDns$,REJECT",
      "DOMAIN-SUFFIX,m1.ad.10010.com,REJECT",
      "DOMAIN,ad.21cn.com,REJECT",
      "DOMAIN,ad.k.21cn.com,REJECT",
      "DOMAIN,admarket.21cn.com,REJECT",
      "DOMAIN,adshows.21cn.com,REJECT",
      "IP-CIDR,122.229.8.47/32,REJECT,no-resolve",
      "IP-CIDR,122.229.29.89/32,REJECT,no-resolve",
      "DOMAIN,mall-dsp2.qinlinkeji.com,REJECT",
      "DOMAIN,mallapi2.qinlinkeji.com,REJECT",
      "DOMAIN,open-pixon.ads-pixiv.net,REJECT"
    ]);
    ctx.http({
      "decrypt": {
        "hosts": [
          "api.zcool.com.cn",
          "acs.m.goofish.com",
          "acs.m.taobao.com",
          "api-access.pangolin-sdk-toutiao*.com",
          "api-access.pangolin-sdk-toutiao.com",
          "api-mifit*.huami.com",
          "api-mifit-cn2.huami.com",
          "api-mifit.huami.com",
          "api-overmind.youdao.com",
          "api.ahmobile.cn",
          "api.angkeduo.com",
          "api.jr.mi.com",
          "api.m.mi.com",
          "api.pinduoduo.com",
          "api.wfdata.club",
          "apiwz.midukanshu.com",
          "app.zhoudamozi.com",
          "cdke.youdao.com",
          "conf-darwin.xycdn.com",
          "dict.youdao.com",
          "ecard.shenzhentong.com",
          "ether-pack.pangolin-sdk-toutiao.com",
          "gromore.pangolin-sdk-toutiao.com",
          "gw.alicdn.com",
          "gw.chuangkit.com",
          "hfapp-service.qweather.net",
          "home.mi.com",
          "home.umetrip.com",
          "img.allahall.com",
          "img.dailmo.com",
          "iyes.youku.com",
          "lfd?-analytics.bytescm.com",
          "lfd?-cdn-tos.bytescm.com",
          "m.qianbao.qq.com",
          "mercury-gateway.ixiaochuan.cn",
          "mob.mddcloud.com.cn",
          "mobads-pre-config.cdn.bcebos.com",
          "p0.pipi.cn",
          "qiye.gaoding.com",
          "sdk1xyajs.data.kuiniuca.com",
          "sfd?-fe-tos.pglstatp-toutiao.com",
          "sfo.mddcloud.com.cn",
          "shopapi.io.mi.com",
          "shealthyapi.senssun.com",
          "t-dsp.pinduoduo.com",
          "toblog.ctobsnssdk.com",
          "tower.ubixioe.com",
          "umerp.umetrip.com",
          "us.l.qq.com",
          "lanfanapp.com",
          "api.xiachufang.com",
          "api.xiangji.qq.com",
          "video-dsp.pddpic.com",
          "images.pinduoduo.com",
          "client.app.coc.10086.cn",
          "cdn.cmgadx.com",
          "qadx.qinlinad.com",
          "watch.iot.mi.com",
          "cdn.web.chelaile.net.cn",
          "d.socdm.com",
          "m.client.10010.com",
          "cmds.omesoft.com",
          "api.fenxianglife.com",
          "api.flydigi.com",
          "app.10099.com.cn",
          "client-api-v2.oray.com"
        ]
      },
      "replies": [
        {
          "match": "^http:\\/\\/p\\.kuaidi100\\.com\\/mobile\\/mobileapi\\.do",
          "json": {}
        },
        {
          "match": "^http:\\/\\/p\\.kuaidi100\\.com\\/advertisement\\/",
          "json": {}
        },
        {
          "match": "(?i)^https?:\\/\\/api-access\\.pangolin-sdk-toutiao\\.com\\/api\\/ad\\/union\\/sdk",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/cdn\\.web\\.chelaile\\.net\\.cn\\/info-flow\\/index\\.html",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/mercury-gateway\\.ixiaochuan\\.cn\\/mercury\\/v1\\/ad\\/",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/api\\.m\\.mi\\.com\\/v\\d\\/app\\/start",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/api\\.jr\\.mi\\.com\\/v\\d\\/adv\\/",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/api\\.jr\\.mi\\.com\\/jr\\/api\\/playScreen",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit.+?\\.huami\\.com\\/discovery\\/mi\\/discovery\\/.+?_ad\\?",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/home\\.mi\\.com\\/cgi-op\\/api\\/v\\d\\/recommendation\\/banner",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/(api-mifit|api-mifit-\\w+)\\.huami\\.com\\/discovery\\/mi\\/discovery\\/\\w+_ad\\?",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/homepage_ad\\?",
          "gif": true
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/sleep_ad\\?",
          "gif": true
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/sport_summary_ad\\?",
          "gif": true
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/sport_training_ad\\?",
          "gif": true
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/step_detail_ad\\?",
          "gif": true
        },
        {
          "match": "(?i)^https?:\\/\\/api-mifit\\.huami\\.com\\/discovery\\/mi\\/discovery\\/training_video_ad\\?",
          "gif": true
        },
        {
          "match": "(?i)^https:\\/\\/shopapi\\.io\\.mi\\.com\\/mtop\\/mf\\/resource\\/homePage\\/pageConfig",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/api-mifit-cn2\\.huami\\.com\\/discovery\\/mi\\/cards\\/startpage_ad",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/apiwz\\.midukanshu\\.com\\/advert\\/getPopup$",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/apiwz\\.midukanshu\\.com\\/advert\\/treasureInfo$",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/apiwz\\.midukanshu\\.com\\/config\\/getAds$",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.dailmo\\.com\\/img\\/61\\/23c7125bfe6166d69f3bff5b0ca4d31e\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.dailmo\\.com\\/img\\/50\\/edb40c6392f848df37f9c31d8a6f90f6\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.dailmo\\.com\\/img\\/6\\/90585d9e96c73dd49644af57d8501624\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.dailmo\\.com\\/img\\/5\\/6cb2aa237ce1f65944aa1ecb29fbdeef\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.allahall\\.com\\/img\\/61\\/23c7125bfe6166d69f3bff5b0ca4d31e\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.allahall\\.com\\/img\\/50\\/edb40c6392f848df37f9c31d8a6f90f6\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.allahall\\.com\\/img\\/6\\/90585d9e96c73dd49644af57d8501624\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.allahall\\.com\\/img\\/5\\/6cb2aa237ce1f65944aa1ecb29fbdeef\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/img\\.allahall\\.com\\/img\\/59\\/6a13a75dfe46ebfdac96bd27ef098885\\.jpg",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/app\\.zhoudamozi\\.com\\/ad\\/.+",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/api\\.(pinduoduo|yangkeduo)\\.com\\/api\\/cappuccino\\/splash",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/gw\\.alicdn\\.com\\/mt\\/",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/gw\\.alicdn\\.com\\/tfs\\/.+\\d{3,4}-\\d{4}",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/gw\\.alicdn\\.com\\/tps\\/.+\\d{3,4}-\\d{4}",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/acs\\.m\\.taobao\\.com\\/gw\\/mtop\\.taobao\\.idle\\.home\\.welcome",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/m\\.qianbao\\.qq\\.com\\/services\\/walletHome\\/getQQshopData\\?",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/m\\.qianbao\\.qq\\.com\\/services\\/walletHome\\/getGameData\\?",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/m\\.qianbao\\.qq\\.com\\/services\\/walletHome\\/getFootData\\?",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/hfapp-service\\.qweather\\.net\\/v2\\.0\\/app\\/ad\\/list\\?",
          "json": {}
        },
        {
          "match": "(?i)^http:\\/\\/home\\.umetrip\\.com\\/gateway\\/api\\/umetrip\\/native",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^http:\\/\\/umerp\\.umetrip\\.com\\/gateway\\/api\\/umetrip\\/native",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/us\\.l\\.qq\\.com\\/exapp",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/client\\.app\\.coc\\.10086\\.cn\\/biz-orange\\/DN\\/init\\/startInit$",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/dict\\.youdao\\.com\\/course\\/tab\\/translateTab",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/dict\\.youdao\\.com\\/homepage\\/tile",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/api-overmind\\.youdao\\.com\\/openapi\\/get\\/luna\\/dict\\/dict-mobile\\/prod\\/dictCommonConfig",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/cdke\\.youdao\\.com\\/course3\\/recommend\\/dict\\/startup",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/dict\\.youdao\\.com\\/commonsearch",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/dict\\.youdao\\.com\\/vip\\/activity\\/couponinfo",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/dict\\.youdao\\.com\\/dictusertask\\/system",
          "json": {}
        },
        {
          "match": "(?i)^https?:\\/\\/ecard\\.shenzhentong\\.com\\/wxweb\\/bwxppub2\\/QryAdvertList\\.do",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/mob\\.mddcloud\\.com\\.cn\\/adApi\\/advert\\/(first|third)part\\/advertList",
          "json": {}
        },
        {
          "match": "(?i)^https?:\\/\\/t-dsp\\.pinduoduo\\.com",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/mobads-pre-config\\.cdn\\.bcebos\\.com\\/preload\\.php",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^http?:\\/\\/sfo\\.mddcloud\\.com\\.cn\\/api\\/v2\\/sfo\\/popup_displays?",
          "json": {}
        },
        {
          "match": "(?i)^https?:\\/\\/tower\\.ubixioe\\.com\\/mob\\/mediation",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/toblog\\.ctobsnssdk\\.com",
          "status": 200,
          "text": ""
        },
        {
          "match": "(?i)^https?:\\/\\/conf-darwin\\.xycdn\\.com",
          "json": {}
        },
        {
          "match": "(?i)^https?:\\/\\/sdk1xyajs\\.data\\.kuiniuca\\.com",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/gw\\.chuangkit\\.com\\/team\\/app\\/common\\/ad\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/qiye\\.gaoding\\.com\\/api\\/v3\\/oc\\/v2\\/delivery-pits\\/ios-splash\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/p0\\.pipi\\.cn\\/(adAdmin|mediaplus\\/maoyantong_ads_fe)\\/\\w+\\.jpg\\?imageMogr2\\/quality\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/p0\\.pipi\\.cn\\/(adAdmin|mediaplus\\/maoyantong_ads_fe)\\/\\w+\\.(jpg|png)\\?imageMogr2\\/thumbnail\\/(860x0|!165x165|!1049x1169)",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/api\\.zcool\\.com\\.cn\\/v\\d\\.\\d\\.\\d\\/common\\/open-screen",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/shealthyapi\\.senssun\\.com\\/v1\\/app\\/banner\\/findByType\\?type=bottom$",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/lanfanapp\\.com\\/api\\/v1\\/ads\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/client-api-v2\\.oray\\.com\\/materials\\/SLCC_IOS_STARTUP",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/client-api-v2\\.oray\\.com\\/materials\\/SLCC_IOS_DEVICE",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/client-api-v2\\.oray\\.com\\/materials\\/SUNLOGIN_CLIENT_IOS_PROMOTION",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/app\\.10099\\.com\\.cn\\/contact-web\\/api\\/version\\/getFlashScreenPage",
          "status": 404,
          "text": ""
        },
        {
          "match": "(?i)^https:\\/\\/api\\.flydigi\\.com\\/android\\/v2\\/ad",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/api\\.xiangji\\.qq\\.com\\/splash$",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/cdn\\.cmgadx\\.com\\/sdk\\/pool\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/qadx\\.qinlinad\\.com\\/ad\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/watch\\.iot\\.mi\\.com\\/cgi-op\\/api\\/v1\\/watch\\/health\\/resource\\?business=MI_WATCH_SPORT",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/watch\\.iot\\.mi\\.com\\/cgi-op\\/api\\/v1\\/watch\\/health\\/resource\\?business=MI_HEALTH_DEVICE_TAB_PAGE",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/acs\\.m\\.taobao\\.com\\/gw\\/mtop\\.film\\.mtopadvertiseapi\\.queryloadingbanner\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/acs\\.m\\.taobao\\.com\\/gw\\/mtop\\.film\\.life\\.popup\\.get\\/",
          "json": {}
        },
        {
          "match": "(?i)^https:\\/\\/d\\.socdm\\.com\\/adsv\\/",
          "json": {}
        },
        {
          "match": "(?i)^https?://m\\.client\\.10010\\.com/mobileService/customer/accountListData\\.htm",
          "json": {
            "imgIndex": "0",
            "adv": {
              "startup_adv": {
                "advCntList": [],
                "buttonList": []
              }
            },
            "respCode": "0000"
          }
        }
      ],
      "bodies": [
        {
          "match": "(?i)^https?://cmds\\.omesoft\\.com/HypnotistWS\\.asmx",
          "replace": [
            {
              "find": "<GetADResult>.*?</GetADResult>",
              "with": "<GetADResult>{\"ret\":0,\"msg\":\"正常\",\"err_code\":0,\"data\":{\"ad\":[]}}</GetADResult>"
            }
          ]
        },
        {
          "match": "(?i)^https?://api\\.fenxianglife\\.com/njia/index/popup/v2",
          "jq": "if (.data|type)==\"object\" then .data.list=[] else . end"
        }
      ]
    });
  },
};
