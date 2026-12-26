// @pipe-pmod 1 module
// 基础依赖 3in1（Pipe .pmod 版）
// 上游作者: ChavyLeung · sub-store-org · Script-Hub-Org
// 上游更新时间: 脚本直连上游，2026-12-26 核查 7 个地址全部存活（HTTP 200）
// 拦截数量: 0；脚本数量: 7（脚本部分未移植，见下）
// 来源: https://github.com/idodo777/Me/tree/main/Base3in1
// 缺口（重要）: 7 条脚本原靠 script-path 直连上游远程加载；Pipe 新手册明确无远程加载脚本、无 eval，
// handler 必须内嵌代码。Sub-Store 明确被手册点名 eval 依赖跑不了；Script Hub/BoxJS 要用须把上游原文
// 内嵌（本文件未内嵌，体积与更新方式都变）。本文件只保留解密域名与 Notify 参数声明，装上不会有
// script.hub/sub.store/boxjs 的前端与转换功能，不要当已移植。脚本 pattern 清单在文件尾注释。
/** @satisfies {PmodSubModule<{ notify: string }>} */
export default {
  meta: {
    name: "基础依赖 3in1",
    desc: "BoxJS、Sub-Store、Script Hub 基础依赖。脚本部分因 Pipe 不能远程加载、Sub-Store 依赖 eval，未移植；本件只有解密域名与参数声明。",
    author: "ChavyLeung · sub-store-org · Script-Hub-Org",
    version: "0.2",
    homepage: "https://github.com/idodo777/Me/tree/main/Base3in1",
    platforms: ["ios"],
  },
  settings: {
    notify: {
      type: "choice",
      title: "Script Hub 通知",
      desc: "转换脚本的 Notify 参数。脚本部分未移植时暂不生效。",
      options: ["开启通知", "关闭通知", "跟随链接"],
      default: "关闭通知",
    },
  },
  configure(ctx) {
    ctx.http({
      decrypt: { hosts: ["script.hub", "*.script.hub", "sub.store", "boxjs.com", "boxjs.net", "*.boxjs.com", "*.boxjs.net"] },
    });
  },
};

// 未移植脚本清单（7 条，pattern 与上游地址原文；Pipe 无远程加载）:
//   Script Hub 前端 = type=http-request, pattern=^https?://script\.hub/($|edit/|reload), script-path=https://raw.githubusercontent.com/Script-Hub-Org/Script-Hub/main/script-hub.js, timeout=300
//   Script Hub 重写转换 = type=http-request, pattern=^https?://script\.hub/file/_start_/.+type=(?:qx-rewrite|surge-module|loon-plugin|all-module), script-path=https://raw.githubusercontent.com/Script-Hub-Org/Script-Hub/main/Rewrite-Parser.js, timeout=300, argument=Notify={{{Notify}}}
//   Script Hub 规则集转换 = type=http-request, pattern=^https?://script\.hub/file/_start_/.+type=rule-set, script-path=https://raw.githubusercontent.com/Script-Hub-Org/Script-Hub/main/rule-parser.js, timeout=300, argument=Notify={{{Notify}}}
//   Script Hub 脚本转换 = type=http-request, pattern=^https?://script\.hub/convert/, script-path=https://raw.githubusercontent.com/Script-Hub-Org/Script-Hub/main/script-converter.js, timeout=300
//   Sub-Store Core = type=http-request, pattern=^https?://sub\.store/((download)|api/(preview|sync|(utils/node-info))), script-path=https://github.com/sub-store-org/Sub-Store/releases/latest/download/sub-store-1.min.js, requires-body=true, timeout=600
//   Sub-Store Simple = type=http-request, pattern=^https?://sub\.store, script-path=https://github.com/sub-store-org/Sub-Store/releases/latest/download/sub-store-0.min.js, requires-body=true, timeout=600
//   BoxJS = type=http-request, pattern=^https?://(.+\.)?boxjs\.(com|net), script-path=https://raw.githubusercontent.com/chavyleung/scripts/master/box/chavy.boxjs.js, requires-body=true, timeout=120
