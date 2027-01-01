// 获取京东CK（Pipe .pmod 版）
// 上游作者: 用户提供，未署名
// 上游更新时间: 2026-12-15
// 拦截数量: 2（api.m.jd.com、mars.jd.com）；脚本数量: 1（handler 2 个:我的页校验抓取+mars抓取）
// 来源: 无（用户直接发的文件，无上游链接）
// 无抓取开关，默认抓取；只在点「我的」校验登录态后抓，完整凭证在模块面板看。凭证不进仓库。

export const meta = {
  api: 1,
  id: "me.idodo777.jd-ck",
  name: "获取京东CK",
  desc: "获取京东CK，抓 JD_COOKIE 与 JD_WSCK，默认抓取，面板给完整凭证。0.24",
  author: "用户提供，未署名",
  version: "0.24",
  system: ["ios"],
  permissions: ["mitm", "notify"],
  mitm: ["api.m.jd.com", "mars.jd.com"],
};

export const layer = {
  decrypt: ["api.m.jd.com", "mars.jd.com"],
  // 通知需 notify 权限（真机实证，非手册写的 system）；通知给完整凭证，面板也可看/复制。
  panels: [{ name: "jdCkStatus", title: "京东CK", content: "点开看已抓凭证", script: "jdCkStatus", refresh: "10m" }],
};

const cookieOf = (headers) => {
  try {
    if (headers && typeof headers.get === "function") return headers.get("cookie") || "";
    if (headers && typeof headers.entries === "function") {
      const parts = [];
      for (const [k, v] of headers.entries()) if (String(k).toLowerCase() === "cookie") parts.push(v);
      return parts.join("; ");
    }
    return (headers && (headers.Cookie || headers.cookie)) || "";
  } catch (e) { return ""; }
};
const val = (cookie, name) => {
  const m = cookie.match(new RegExp("(?:^|;\\s*)" + name + "=([^;]+)"));
  return m ? m[1].trim() : "";
};

const appendAccount = (pipe, varName, keyName, entry, title, desc) => {
  const list = (pipe.storage.get(varName) || "").split("\n").filter((x) => x.trim());
  const key = val(entry, keyName);
  if (!key) return;
  if (!list.some((item) => val(item, keyName) === key)) {
    list.push(entry);
    pipe.storage.set(varName, list.join("\n"));
  }
  // 15秒节流:同一凭证15秒内只通知一次
  let h = 0; const fp = varName + "|" + key;
  for (let i = 0; i < fp.length; i++) h = ((h << 5) - h + fp.charCodeAt(i)) | 0;
  const tsKey = "jd_ck_notify_" + (h >>> 0);
  const now = Date.now();
  if (now - Number(pipe.storage.get(tsKey) || 0) < 15000) return;
  pipe.storage.set(tsKey, String(now));
  try { pipe.notify({ title: title + " 获取成功", body: desc }); } catch (e) {}
  try { pipe.log?.info?.(title + " 获取成功，凭证已存，点模块面板复制"); } catch (e) {}
};

const capture = (pipe, cookie, pin) => {
  const wskey = val(cookie, "wskey");
  if (wskey && pin) {
    appendAccount(pipe, "JD_WSCK", "wskey", "pin=" + encodeURIComponent(pin) + ";wskey=" + wskey + ";",
      "京东 WSCK", "pin: " + pin + "\nwskey: " + wskey);
  }
  const ptKey = val(cookie, "pt_key");
  const ptPin = val(cookie, "pt_pin");
  if (ptKey && ptPin) {
    let dec = ptPin;
    try { dec = decodeURIComponent(ptPin); } catch (e) {}
    if (dec === pin) {
      appendAccount(pipe, "JD_COOKIE", "pt_key", "pt_pin=" + ptPin + ";pt_key=" + ptKey + ";",
        "京东 Cookie", "pt_pin: " + ptPin + "\npt_key: " + ptKey);
    }
  }
};

export const handlers = {
  jdCkStatus: {
    type: "run",
    handle(_input, pipe) {
      const wsck = pipe.storage.get("JD_WSCK") || "未抓到";
      const cookie = pipe.storage.get("JD_COOKIE") || "未抓到";
      return pipe.panel.info("京东CK", "JD_WSCK:\n" + wsck + "\n\nJD_COOKIE:\n" + cookie + "\n\n复制整段发给豆豆同步青龙");
    },
  },
  jdMyPage: {
    type: "response",
    host: "api.m.jd.com",
    url: "^https?://api\\.m\\.jd\\.com/client\\.action\\?functionId=newUserInfo",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        // 只认我的页这次新返回的登录态，未登录残留不抓并清校验标记
        let snsPin = "";
        try {
          const body = JSON.parse((await response.text()) || "{}");
          const sns = body && body.userInfoSns ? body.userInfoSns : null;
          if (sns) snsPin = sns.pin || sns.unickName || "";
        } catch (e) {}
        if (!snsPin) {
          pipe.storage.set("jd_ck_my_valid_ts", "");
          pipe.storage.set("jd_ck_my_valid_pin", "");
          return undefined;
        }
        let pin = snsPin;
        try { pin = decodeURIComponent(snsPin); } catch (e) {}
        pipe.storage.set("jd_ck_my_valid_ts", String(Date.now()));
        pipe.storage.set("jd_ck_my_valid_pin", pin);
        capture(pipe, cookieOf(request.headers), pin);
      } catch (e) {}
      return undefined;
    },
  },
  jdMars: {
    type: "request",
    host: "mars.jd.com",
    url: "^https?://mars\\.jd\\.com/log/sdk/v2",
    body: "none",
    maxSize: 8388608,
    timeoutMs: 60000,
    handle(request, pipe) {
      try {
        // mars 本身不证明登录态：只在我的页校验通过后 120 秒内抓
        const ts = Number(pipe.storage.get("jd_ck_my_valid_ts") || 0);
        const pin = pipe.storage.get("jd_ck_my_valid_pin") || "";
        if (pin && Date.now() - ts <= 120000) capture(pipe, cookieOf(request.headers), pin);
      } catch (e) {}
      return undefined;
    },
  },
};
