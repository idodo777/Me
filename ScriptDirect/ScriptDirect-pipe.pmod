// 脚本直达合集（Pipe 原生 .pmod 版）
// 墨鱼 ddgksf2013.top/scripts/*.js、rewrite/*.conf：只认 Surge/Loon/Quantumult X 等客户端 UA，
// 浏览器 UA 返回 302 跳主页。改 UA 为 Surge 直达源码。
// 可莉 hub.kelee.one/plugins/*.lpx：返回 application/octet-stream，浏览器只下载不显示；
// kelee.one 本站另有 UA 门（浏览器 403）。改 UA 为 Loon，响应头改 text/plain + inline 直显。
// 只匹配脚本/插件直链，两站主页和其他页面不受影响。

export const meta = {
  api: 1,
  id: "me.idodo777.script-direct",
  name: "脚本直达合集",
  desc: "浏览器直达墨鱼/可莉脚本源码，不跳主页不下载 0.3",
  author: "聪明豆",
  version: "0.3",
  homepage: "https://github.com/idodo777/Me/tree/main/ScriptDirect",
  system: ["ios"],
  permissions: ["mitm"],
  mitm: ["ddgksf2013.top", "hub.kelee.one", "kelee.one"],
};

// meta.mitm 只是权限声明，layer.decrypt 才是真正开启解密的名单（2027-01-01 糖心实测）
export const layer = {
  decrypt: ["ddgksf2013.top", "hub.kelee.one", "kelee.one"],
};

const uaHandler = (host, url, ua) => ({
  type: "request",
  host,
  url,
  methods: ["GET"],
  body: "none",
  maxSize: 8388608,
  timeoutMs: 60000,
  handle(request) {
    const headers = new Headers(request.headers);
    headers.set("User-Agent", ua);
    return new Request(request.url, { method: request.method, headers });
  },
});

const plainHandler = (host, url) => ({
  type: "response",
  host,
  url,
  methods: ["GET"],
  body: "buffered",
  maxSize: 8388608,
  timeoutMs: 60000,
  async handle(request, response) {
    const headers = new Headers(response.headers);
    headers.set("Content-Type", "text/plain; charset=utf-8");
    headers.set("Content-Disposition", "inline");
    headers.delete("Content-Length");
    headers.delete("Content-Encoding");
    return new Response(await response.text(), { status: response.status, headers });
  },
});

const KELEE_HUB = "^https://hub\\.kelee\\.one/plugins/[^?#]+\\.lpx(?:\\?.*)?$";
const KELEE_MAIN = "^https://kelee\\.one/Tool/Loon/Lpx/[^?#]+\\.lpx(?:\\?.*)?$";
const LOON_UA = "Loon/786 CFNetwork/1568.200.51 Darwin/24.1.0";

export const handlers = {
  ddgksfUA: uaHandler(
    "ddgksf2013.top",
    "^https://ddgksf2013\\.top/(?:scripts/[^?#]+\\.js|rewrite/[^?#]+\\.conf)(?:\\?.*)?$",
    "Surge iOS/3374"
  ),
  keleeHubUA: uaHandler("hub.kelee.one", KELEE_HUB, LOON_UA),
  keleeMainUA: uaHandler("kelee.one", KELEE_MAIN, LOON_UA),
  keleeHubPlain: plainHandler("hub.kelee.one", KELEE_HUB),
  keleeMainPlain: plainHandler("kelee.one", KELEE_MAIN),
};
