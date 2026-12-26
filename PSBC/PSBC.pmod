// @pipe-pmod 1 module
// 邮储银行去开屏广告（Pipe .pmod 版）
// 上游作者: 豆豆大人；上游更新时间: 2026-12-19
// 拦截数量: 1（规则 0 + 本地回复 0 + 头改写 0 + 体改写 0 + URL 拦截 1）；脚本数量: 0
// 来源: https://github.com/idodo777/Me/tree/main/PSBC
// Egern 版 reject-dict 转 urls action。
export default {
  meta: {
    "name": "邮储银行去开屏广告",
    "desc": "拦截开屏广告。",
    "author": "豆豆大人",
    "version": "0.1",
    "homepage": "https://github.com/idodo777/Me/tree/main/PSBC",
    "platforms": [
      "ios"
    ]
  },
  configure(ctx) {
    ctx.http({
      "decrypt": {
        "hosts": [
          "login-service.mobile-bank.psbc.com"
        ]
      },
      "urls": [
        {
          "match": "^https://login-service\\.mobile-bank\\.psbc\\.com(?::443)?/sn00/api/public/v1/getStartUpAdvPicture/T020078(?:\\?.*)?$",
          "action": "reject-dict"
        }
      ]
    });
  },
};
