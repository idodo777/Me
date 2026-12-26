// @pipe-pmod 1 module
// 酷安去广告（Pipe .pmod 版）
// 上游作者: 小慧（转换自 ZenmoFeiShi / walala，补自 myouhi / xiaomaoJT）；上游更新时间: 2026-11-19
// 拦截数量: 27（规则 20 + 本地回复 1 + 头改写 0 + 体改写 6 + URL 拦截 0）；脚本数量: 0
// 来源: https://github.com/Yi-r8/Surge/blob/main/sgmodule/Kuan.sgmodule
// 无脚本；jq 用仓库 Egern 版的带类型守卫写法。规则全局生效（SDK 广告在其他 App 也拦）。
export default {
  meta: {
    "name": "酷安去广告",
    "desc": "去除酷安开屏广告、首页信息流、话题热议、搜索热词、我的页面推广卡片、帖子详情好物/赞助卡及评论区广告卡。",
    "author": "小慧（转换自 ZenmoFeiShi / walala，补自 myouhi / xiaomaoJT）",
    "version": "2026-11-19-v8",
    "homepage": "https://github.com/idodo777/Me/tree/main/Kuan",
    "platforms": [
      "ios"
    ]
  },
  configure(ctx) {
    ctx.rules([
      "DOMAIN-SUFFIX,gdt.qq.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,gdt.qq.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,gdtimg.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,gdtimg.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,pgdt.gtimg.cn,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,pgdt.gtimg.cn),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,ad.qq.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,ad.qq.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,e.qq.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,e.qq.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,tanx.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,tanx.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,kuaishouzt.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,kuaishouzt.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,open.e.kuaishou.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,open.e.kuaishou.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,kwaiad.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,kwaiad.com),(PROTOCOL,QUIC)),REJECT-DROP",
      "DOMAIN-SUFFIX,adkwai.com,REJECT-DROP",
      "AND,((DOMAIN-SUFFIX,adkwai.com),(PROTOCOL,QUIC)),REJECT-DROP"
    ]);
    ctx.http({
      "decrypt": {
        "hosts": [
          "api.coolapk.com"
        ]
      },
      "bodies": [
        {
          "match": "^https://api\\.coolapk\\.com/v6/main/init",
          "jq": "if (.data | type) != \"array\" then . else .data |= map(if (.extraDataArr | type) == \"object\" then .extraDataArr |= with_entries(select(.key | (startswith(\"--SplashAd\") or startswith(\"SplashAd\") or startswith(\"Ad.\")) | not)) elif (.extraDataArr | type) == \"array\" then .extraDataArr |= map(select(((.key // \"\") | (startswith(\"--SplashAd\") or startswith(\"SplashAd\") or startswith(\"Ad.\")) | not))) else . end) | del(.data[]? | select(.entityId == 944 or .entityId == 945 or .entityId == 24455 or .entityId == 36839 or .entityId == 1635 or .title == \"关注\")) | .data |= map(if .entities then .entities |= map(select(.entityId != 1635 and .entityId != 2261 and .entityId != 1633 and .entityId != 413 and .entityId != 417 and .entityId != 1754 and .entityId != 1966 and .entityId != 2274 and .entityId != 1170 and .entityId != 1175 and .entityId != 1190 and .entityId != 2258 and .title != \"关注\")) else . end) end"
        },
        {
          "match": "^https://api\\.coolapk\\.com/v6/main/indexV8",
          "jq": "if (.data | type) != \"array\" then . else .data |= map(select((.entityId != 32557 and .entityId != 29349 and .entityId != 28621) and (.entityTemplate != \"sponsorCard\") and (((.title // \"\") | test(\"值得买|红包\")) | not))) end"
        },
        {
          "match": "^https://api\\.coolapk\\.com/v6/page/dataList",
          "jq": "if (.data | type) != \"array\" then . else .data |= map(select(.title != \"话题热议\" and (.entityTemplate != \"sponsorCard\") and (.entityId != 36104 and .entityId != 24309 and .entityId != 12889 and .entityId != 21063 and .entityId != 35730 and .entityId != 35846 and .entityId != 28374 and .entityId != 28375 and .entityId != 27332 and .entityId != 20090 and .entityId != 28773 and .entityId != 29343 and .entityId != 21106)) | if (.entities | type) == \"array\" then (.entities |= map(select(.title != \"睡个好觉需要什么？\" and .entityTemplate != \"sponsorCard\"))) else . end) end"
        },
        {
          "match": "^https://api\\.coolapk\\.com/v6/account/loadConfig\\?key=my_page_card_config",
          "jq": "if (.data | type) != \"array\" then . else .data |= map(select(.entityType != \"textLink\" and (.entityId != 1001 and .entityId != 1003 and .entityId != 1004 and .entityId != 1005)) | if (.entities | type) == \"array\" then .entities |= map(select(.entityType != \"textLink\")) else . end) end"
        },
        {
          "match": "^https://api\\.coolapk\\.com/v6/feed/detail",
          "jq": "if (.data | type) != \"object\" then . else .data.include_goods = [] | .data.include_goods_ids = [] | .data.detailSponsorCard = [] | if (.data.hotReplyRows | type) == \"array\" then .data.hotReplyRows |= map(select(.id != null)) else . end | if (.data.topReplyRows | type) == \"array\" then .data.topReplyRows |= map(select(.id != null)) else . end end"
        },
        {
          "match": "^https://api\\.coolapk\\.com/v6/feed/replyList",
          "jq": "if (.data | type) != \"array\" then . else .data |= map(select(.id != null and .entityType != \"card\") | if (.replyRows | type) == \"array\" then .replyRows |= map(select(.id != null and .entityType != \"card\")) else . end) end"
        }
      ],
      "replies": [
        {
          "match": "(?i)^https://api\\.coolapk\\.com/v6/search\\?.*type=hotSearch",
          "status": 200,
          "headers": {
            "Content-Type": " application/json"
          },
          "text": "{}"
        }
      ]
    });
  },
};
