// 获取QQ音乐CK（Pipe .pmod 版）
// 上游作者: MaYIHEI
// 上游更新时间: 2026-12-11
// 拦截数量: 1（u6.y.qq.com）；脚本数量: 1（handler 1 个:抓取）
// 来源: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js
// 无抓取开关，默认抓取；通知给完整凭证，手动发给豆豆同步青龙。凭证不进仓库。

export const meta = {
  api: 1,
  id: "me.idodo777.qqmusic-ck",
  name: "获取QQ音乐CK",
  desc: "获取QQ音乐CK，默认抓取，通知给完整凭证。0.20",
  author: "MaYIHEI",
  version: "0.20",
  homepage: "https://github.com/MaYIHEI/paperclip",
  system: ["ios"],
  permissions: ["mitm"],
  mitm: ["u6.y.qq.com"],
};

export const layer = {
  decrypt: ["u6.y.qq.com"],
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

export const handlers = {
  qqCapture: {
    type: "request",
    host: "u6.y.qq.com",
    url: "^https://u6\\.y\\.qq\\.com/cgi-bin/musics\\.fcg\\?.*(EveryDaySignLvzScore|GetSignInSummary)",
    body: "none",
    maxSize: 8388608,
    timeoutMs: 60000,
    handle(request, pipe) {
      try {
        // HTTP/2 多个 cookie 头合并时可能残留 "cookie:" 脏前缀，拼回标准串
        const cookie = cookieOf(request.headers).replace(/(^|;\s*)cookie:\s*/gi, "$1");
        const authst = (/qm_keyst=([^;]+)/.exec(cookie) || [])[1] || "";
        const uin = (/\buin=o?(\d+)/.exec(cookie) || [])[1] || "";
        const refreshKey = (/refresh_key=([^;]+)/.exec(cookie) || [])[1] || "";
        const loginType = (/tmeLoginType=([^;]+)/.exec(cookie) || [])[1] || "1";
        if (!authst || !uin) return undefined;
        const old = (() => { try { return JSON.parse(pipe.storage.get("qqmusic_ck_snap") || "{}"); } catch (e) { return {}; } })();
        const saved = { uin, authst, refresh_key: refreshKey || old.refresh_key || "", login_type: loginType, ts: Date.now() };
        pipe.storage.set("qqmusic_ck_snap", JSON.stringify(saved));
        // 15秒节流:同一凭证15秒内只通知一次
        let h = 0; const fp = uin + "|" + authst;
        for (let i = 0; i < fp.length; i++) h = ((h << 5) - h + fp.charCodeAt(i)) | 0;
        const tsKey = "qqmusic_ck_notify_" + (h >>> 0);
        const now = Date.now();
        if (now - Number(pipe.storage.get(tsKey) || 0) >= 15000) {
          pipe.storage.set(tsKey, String(now));
          try {
            pipe.notify({
              title: "获取QQ音乐CK",
              subtitle: "✅ QQ音乐 Cookie 获取成功",
              body: "uin: " + uin + "\nauthst: " + authst + "\nrefresh_key: " + saved.refresh_key + "\nlogin_type: " + loginType + "\n点开通知长按复制整段发给豆豆同步青龙",
            });
          } catch (e) {}
        }
      } catch (e) {}
      return undefined;
    },
  },
};
