// @pipe-pmod 1 module
// 获取QQ音乐CK（Pipe .pmod 版，只抓 CK，签到归青龙）
// 上游作者: MaYIHEI
// 上游更新时间: 2026-12-11（SCRIPT_VERSION 2026-12-11.r2，已核对为最新）
// 拦截数量: 1（u6.y.qq.com）；脚本数量: 1（handler 1 个）
// 来源: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js
// 无抓取开关、默认抓取（用户例外令）；无定时任务。抓取逻辑照上游 getCookie() 原样移植：
// 提取 qm_keyst/uin/refresh_key/tmeLoginType 与金币活动 ID，存 qqmusic_data，
// 通知带完整可复制凭证（copy 字段+正文整段），15 秒节流。
/** @satisfies {PmodSubModule} */
export default {
  meta: {
    name: "获取QQ音乐CK",
    desc: "获取QQ音乐CK，通知带完整凭证，手动同步青龙。签到归青龙。",
    author: "MaYIHEI",
    version: "0.20",
    homepage: "https://github.com/MaYIHEI/paperclip",
    platforms: ["ios"],
  },
  configure(ctx) {
    ctx.http({ decrypt: { hosts: ["u6.y.qq.com"] } });
    ctx.handler("qqCookie", {
      type: "request",
      url: "https://u6.y.qq.com/cgi-bin/musics.fcg*",
      timeout: "10s",
      maxBytes: 1048576,
    });
  },
  handlers: {
    qqCookie: {
      async request(request, pipe) {
        if (!/[?&].*(EveryDaySignLvzScore|GetSignInSummary)/.test(request.url)) return;
        let bodyText = "";
        try { bodyText = await request.clone().text(); } catch (e) {}
        capture(request.headers.get("cookie") || "", bodyText, pipe);
      },
    },
  },
};

const CK_KEY = "qqmusic_data";

function normalizeCookie(raw) {
  if (!raw) return "";
  const parts = Array.isArray(raw) ? raw : String(raw).split(/\r?\n/);
  return parts
    .map((p) => String(p).replace(/^cookie\s*:\s*/i, "").trim())
    .filter(Boolean)
    .join("; ");
}

function getCoinSignConfig(rawBody) {
  if (!rawBody) return {};
  try {
    const body = typeof rawBody === "string" ? JSON.parse(rawBody) : rawBody;
    const reqs = body && typeof body === "object" ? Object.values(body) : [];
    const matches = reqs.filter(
      (item) => item && item.module === "music.actCenter.ActCenterSignNewSvr" && item.param && item.param.ActID,
    );
    const req = matches[0];
    const sceneReq = matches.find((item) => item.param.ScenesID);
    return req
      ? { actID: String(req.param.ActID), sceneID: sceneReq ? String(sceneReq.param.ScenesID) : "" }
      : {};
  } catch (e) {
    return {};
  }
}

function capture(rawCookie, bodyText, pipe) {
  const cookie = normalizeCookie(rawCookie);
  const authst = (/qm_keyst=([^;]+)/.exec(cookie) || [])[1] || "";
  const uin = (/\buin=o?(\d+)/.exec(cookie) || [])[1] || "";
  const refreshKey = (/refresh_key=([^;]+)/.exec(cookie) || [])[1] || "";
  const loginType = (/tmeLoginType=([^;]+)/.exec(cookie) || [])[1] || "1";
  if (!authst || !uin) {
    const miss = [!authst && "qm_keyst", !uin && "uin"].filter(Boolean).join("、");
    pipe.notify({
      title: "QQ音乐",
      subtitle: "⚠️ QQ音乐 Cookie 未获取",
      body: `请求里缺 ${miss}(登录方式 tmeLoginType=${loginType}),确认 App 已登录后重进页面;仍不行请截图反馈`,
    });
    return;
  }
  let old = {};
  try { old = JSON.parse(pipe.storage.get(CK_KEY) || "{}") || {}; } catch (e) {}
  const coin = getCoinSignConfig(bodyText);
  const saved = {
    ...old,
    uin,
    authst,
    refresh_key: refreshKey || old.refresh_key || "",
    login_type: loginType,
    coin_act_id: coin.actID || old.coin_act_id || "",
    coin_scene_id: coin.sceneID || old.coin_scene_id || "",
    ts: Date.now(),
  };
  const ckChanged = (old.refresh_key || old.authst) !== (refreshKey || authst);
  pipe.storage.set(CK_KEY, JSON.stringify(saved));
  if (ckChanged) pipe.storage.set("qqmusic_ck", String(Date.now()));
  pipe.storage.set("qqmusic_status", "");
  // 15 秒节流:同一凭证 15 秒内只通知一次
  const fp = uin + "|" + authst;
  let h = 0;
  for (let i = 0; i < fp.length; i++) h = ((h << 5) - h + fp.charCodeAt(i)) | 0;
  const tsKey = "qqmusic_ck_notify_" + (h >>> 0);
  const now = Date.now();
  if (now - Number(pipe.storage.get(tsKey) || 0) < 15000) return;
  pipe.storage.set(tsKey, String(now));
  const text = `uin: ${uin}\nauthst: ${authst}\nrefresh_key: ${saved.refresh_key}\nlogin_type: ${loginType}`;
  pipe.notify({
    title: "QQ音乐",
    subtitle: "✅ QQ音乐 Cookie 获取成功",
    body: text + "\n点开通知长按复制整段发给豆豆同步青龙",
    copy: text,
  });
}
