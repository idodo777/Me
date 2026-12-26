// @pipe-pmod 1 module
// 禁止iOS检测更新（Pipe .pmod 版）
// 上游作者: 豆豆大人；上游更新时间: 2026-12-22
// 拦截数量: 3（规则 3 + 本地回复 0 + 头改写 0 + 体改写 0 + URL 拦截 0）；脚本数量: 0
// 来源: https://github.com/idodo777/Me/tree/main/iOSNoUpdate
// 纯规则。
export default {
  meta: {
    "name": "禁止iOS检测更新",
    "desc": "拦截系统更新检测（mesu/gdmf/swscan 三域名）。已下载更新包与红点须手动删包。",
    "author": "豆豆大人",
    "version": "0.1",
    "homepage": "https://github.com/idodo777/Me/tree/main/iOSNoUpdate",
    "platforms": [
      "ios"
    ]
  },
  configure(ctx) {
    ctx.rules([
      "DOMAIN,mesu.apple.com,REJECT",
      "DOMAIN,gdmf.apple.com,REJECT",
      "DOMAIN,swscan.apple.com,REJECT"
    ]);
  },
};
