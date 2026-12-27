// @pipe-pmod 1 module
// 皮皮虾去广告（Pipe .pmod 版）
// 上游作者: 可莉
// 上游更新时间: 2026-10-02 13:57:49
// 拦截数量: 5（本地回复 3 + 体改写 2）；脚本数量: 0（上游无 JS，纯重写）
// 来源: https://hub.kelee.one/plugins/PiPiXia_remove_ads.lpx

export default {
  meta: {
    name: "皮皮虾去广告",
    desc: "移除开屏广告、评论区广告、视频流广告，精简我的页面。",
    author: "可莉",
    version: "0.1",
    homepage: "https://hub.kelee.one",
    icon: "https://hub.kelee.one/icons/app/PiPiXia.png",
    platforms: ["ios"],
  },
  configure(ctx) {
    ctx.http({
      decrypt: { hosts: ["api.pipix.com", "api5-lq.pipix.com"] },
      replies: [
        { match: "(?i)^https://api(5-lq)?\\.pipix\\.com/api/ad/", json: {} },
        { match: "(?i)^https://api(5-lq)?\\.pipix\\.com/bds/banner/", json: {} },
        { match: "(?i)^https://api(5-lq)?\\.pipix\\.com/bds/feed/follow_feed/", json: {} },
      ],
      bodies: [
        { match: "(?i)^https://api(5-lq)?\\.pipix\\.com/bds/feed/stream/v2/", jq: "if (.data.data|type)==\"array\" then .data.data |= map(select(has(\"ad_info\")|not)) else . end" },
        { match: "(?i)^https://api(5-lq)?\\.pipix\\.com/bds/user/check_in/", jq: "if (.data.profile_entrances|type)==\"array\" then .data.profile_entrances |= map(select(.title != \"放心借\" and .title != \"洋钱罐借款\")) else . end | del(.data.pet_interface_message)" },
      ],
    });
  },
};
