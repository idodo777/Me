// 京东 wskey 同步（独立模块 JDwskey）0.6
// 2026-11-29 从 JDjf 1.3 分离出来，只做一件事：打开京东 App 即抓 wskey，自动同步到青龙
// 触发：盯 api.m.jd.com + api-dd.jd.com 全站请求，请求 Cookie 里有 wskey 即抓
// 京东 wskey 抓取 + 自动同步到青龙（Egern 原生版）
// 上游参照: githubdulong/Script JDWSKey.js（Surge 版，更新 2024-04-28）
// 改动:
//   1. Surge Env 桥接改写为 Egern 原生 ctx 写法；
//   2. 上传目标由 Telegram Bot 改为自家服务器接收器（POST /jd-wskey），
//      服务器收到后自动写青龙 JD_WSCK 并触发 wskey 转换；
//   3. pin 优先取响应体 userInfoSns.pin，取不到再用 unickName（上游原法）。
//      响应里没有 pt_pin（App Cookie 只有 wskey），pin 只能从响应体拿。
//   4. 每次触发都有通知：抓到/未变/未抓到/同步成功/同步失败，绝不静默。
//   5. 触发改宽（2026-11-27 HAR 实锤）：京东 App 16.1.90 启动/首页全程没调
//      newUserInfo（只在 basicConfig 响应里出现过这个名字），原先只盯
//      newUserInfo 的写法永远触发不了。现改盯 api.m.jd.com 全站请求，
//      只要请求 Cookie 里有 wskey 就抓；pin 从响应体里取（userInfoSns 或
//      "pin":"xxx" / $pin=xxx），取不到先存 wskey 待匹配。
//   6. 提醒节流：wskey 没变 / 没抓到 / 只有 wskey 没 pin 时，每 5 分钟最多提醒一次，
//      避免每个请求都弹。上传成功/失败每次都提醒（只在 wskey 变化时才上传）。
//      未填服务器地址/口令时每次都提醒（不节流），直到填好为止。
//   7. 跨请求自己凑齐（2026-11-27 用户令）：wskey 和 pin 不必出现在同一次请求里，
//      各自抓到就分别存起来（jd_wskey_piece / jd_pin_piece），两边齐了就自动
//      拼成 pin=...;wskey=...; 上传；wskey 轮换时新值覆盖旧值，pin 不变一直复用。
//   8. 0.2 修复（2026-11-29 用户报“没通知”）：未填 CK_SYNC_URL / CK_SYNC_TOKEN
//      时，以前藏在“wskey 未变”分支后面，wskey 没变就直接 return，永远不提醒
//      用户没填；现改成先检查配置，没填就每次都弹提醒，直到填好。
//   9. 0.3 诊断（2026-11-29 用户试 0.2 仍无通知）：加“模块已加载”首跑提醒，
//      更新到 0.3 后第一次打开京东必弹一次，证明脚本确实在跑；若连这条都
//      没有，说明模块根本没触发（Egern 没加载新脚本 / mitm 没拦到京东请求）。
//   10. 0.4 修复（2026-11-29 用户确认模块开/代理连/证书有，0.3 打开京东仍
//      啥也不弹）：开关判断放宽——JDWSKEY 可能是字符串 "true"、布尔 true，
//      旧写法只认字符串 "true"，布尔 true 会直接 return 静默；现三种都认。
//      另：开关若真是关的，弹一次“开关未开”提醒，不再静默。
//   11. 0.5 修复（2026-11-29 用户保存并开启后，脚本仍报 JDWSKEY=undefined）：
//      Egern 没把开关值传进脚本（ctx.env 里根本没有 JDWSKEY 这个键），
//      哪怕界面上开关是开着的、也点了保存。改成：只有明确写了 "false"/false
//      才算关，其余一律当开（undefined/空值也当开，因为 default_value 就是
//      "true"，用户界面上也是开的）。不再依赖 Egern 传值。
//   12. 0.6 修复（2026-11-29 用户报“先说已是最新、几分钟后又说已同步”）：
//       根因之一是先存后传——传失败了也已标记“已同步”，下次再来就误报
//       “已是最新”、再也不重试。改成传成功了才存，失败不存，下次重试。
//       另：本模块只能比“变没变”，比不出 wskey 有没有过期；App 刚重登时
//       头几分钟请求里可能还是旧 wskey，先报“已是最新”、新 wskey 到了
//       再报“已同步”，属正常时序，不是重复同步。
// 触发: 打开京东 App 即抓（首页请求就带 wskey）；wskey 没变不重复传。
// 注意: 同步服务器地址与口令不在本文件里，由用户在模块设置页填写（CK_SYNC_URL / CK_SYNC_TOKEN）。
export default async function (ctx) {
  // 0.5：只有明确关了才算关，其余一律当开（Egern 传不过来值时也不静默）
  const sw = ctx.env ? ctx.env.JDWSKEY : undefined;
  const disabled = sw === "false" || sw === false || sw === 0 || sw === "0" || sw === "off";
  if (disabled) {
    try {
      if (ctx.storage.get("jd_wskey_ver") !== "0.5-off") {
        ctx.storage.set("jd_wskey_ver", "0.5-off");
        ctx.notify({ title: "京东 wskey 开关未开", body: "模块里“京东 wskey 同步”开关是关的，打开后才抓" });
      }
    } catch (e) {}
    return {};
  }

  // 首跑提醒，证明脚本在跑（只弹一次，存版本号标记）
  try {
    if (ctx.storage.get("jd_wskey_ver") !== "0.6") {
      ctx.storage.set("jd_wskey_ver", "0.6");
      ctx.notify({ title: "京东 wskey 模块已加载", body: "0.6 已生效，打开京东 App 即抓 wskey" });
    }
  } catch (e) {}

  const SYNC_URL = (ctx.env.CK_SYNC_URL || "").replace(/\/+$/, "");
  const TOKEN = ctx.env.CK_SYNC_TOKEN || "";

  const now = Date.now();
  const NOTIFY_GAP = 300000; // 5 分钟
  function throttled(kind) {
    try {
      const last = Number(ctx.storage.get("jd_wskey_notify_" + kind) || 0);
      if (now - last < NOTIFY_GAP) return true;
      ctx.storage.set("jd_wskey_notify_" + kind, String(now));
      return false;
    } catch (e) {
      return false;
    }
  }
  function loadPiece(key) {
    try {
      return ctx.storage.get(key) || "";
    } catch (e) {
      return "";
    }
  }
  function savePiece(key, val) {
    try {
      ctx.storage.set(key, val);
    } catch (e) {}
  }

  // ---- 本次请求里能拿到什么 ----
  let cookie = "";
  try {
    cookie = ctx.request.headers.get("Cookie") || ctx.request.headers.get("cookie") || "";
  } catch (e) {}

  let wskey = "";
  const wskeyMatch = cookie.match(/wskey=([^;]+)/);
  if (wskeyMatch) wskey = wskeyMatch[1];

  let pin = "";
  let bodyText = "";
  try {
    bodyText = await ctx.response.text();
  } catch (e) {}
  if (bodyText) {
    // 1. 响应体 userInfoSns（原 newUserInfo 路）
    try {
      const obj = JSON.parse(bodyText);
      const sns = obj && obj.userInfoSns ? obj.userInfoSns : null;
      if (sns) {
        pin = sns.pin || sns.unickName || "";
        try {
          pin = decodeURIComponent(pin);
        } catch (e) {}
      }
    } catch (e) {}
    // 2. 响应体里的 pin 字段（HAR 实锤：secondFloor 响应 "pin":"393222200"，
    //    uniformRecommend9c 响应 $pin=393222200；secondFloor 那份是双重转义的，
    //    先在原文里找，找不到再去掉反斜杠找）
    if (!pin) {
      const tryPin = (t) => {
        const m =
          t.match(/"pin"\s*:\s*"([^"]+)"/) ||
          t.match(/\$pin=([A-Za-z0-9_]+)/) ||
          t.match(/[?&]pin=([^&"']+)/);
        return m ? m[1] : "";
      };
      pin = tryPin(bodyText) || tryPin(bodyText.replace(/\\/g, ""));
    }
  }

  // 3. 请求 URL 里的 pin= 参数
  if (!pin) {
    try {
      const m = String(ctx.request.url || "").match(/[?&]pin=([^&]+)/);
      if (m) pin = decodeURIComponent(m[1]);
    } catch (e) {}
  }
  // 4. Cookie 里的 pt_pin
  if (!pin) {
    const m = cookie.match(/pt_pin=([^;]+)/);
    if (m) {
      try {
        pin = decodeURIComponent(m[1]);
      } catch (e) {
        pin = m[1];
      }
    }
  }

  // ---- 跨请求凑齐：各存各的 ----
  let savedWskey = loadPiece("jd_wskey_piece") || loadPiece("jd_wskey_pending") || "";
  let savedPin = loadPiece("jd_pin_piece") || "";
  if (wskey) savedWskey = wskey;
  if (pin) savedPin = pin;
  if (wskey) savePiece("jd_wskey_piece", savedWskey);
  if (pin) savePiece("jd_pin_piece", savedPin);

  // ---- 齐了就上传 ----
  if (savedWskey && savedPin) {
    // 0.2：先检查配置，没填就每次都提醒，不藏在“未变”分支后面
    if (!SYNC_URL) {
      ctx.notify({ title: "京东 wskey 已抓取", body: "账号 " + savedPin + " 的 wskey 已抓到，但未填同步服务器地址，请在模块设置里填 CK_SYNC_URL" });
      return {};
    }
    if (!TOKEN) {
      ctx.notify({ title: "京东 wskey 已抓取", body: "账号 " + savedPin + " 的 wskey 已抓到，但未填同步口令，请在模块设置里填 CK_SYNC_TOKEN" });
      return {};
    }

    const value = "pin=" + savedPin + ";wskey=" + savedWskey + ";";
    const storeKey = "jd_wskey_" + savedPin;
    let old = null;
    try {
      old = ctx.storage.get(storeKey);
    } catch (e) {}
    if (old === value) {
      if (!throttled("same")) {
        ctx.notify({ title: "京东 wskey 已是最新", body: "账号 " + savedPin + " 的 wskey 未变，已同步过，无需重复同步" });
      }
      return {};
    }
    // 0.6 修复（2026-11-29 用户报“先说已是最新、几分钟后又说已同步”）：
    // 旧写法先存后传——传失败了也已标记“已同步”，下次再来就误报“已是最新”、
    // 再也不重试，青龙里留的还是旧 wskey。改成传成功了才存，失败不存，下次重试。
    try {
      const res = await ctx.http.post(SYNC_URL + "/jd-wskey", {
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ token: TOKEN, pin: savedPin, wskey: savedWskey }),
      });
      const data = JSON.parse(await res.text());
      if (data && data.ok) {
        try {
          ctx.storage.set(storeKey, value);
        } catch (e) {}
        ctx.notify({
          title: "京东 wskey 已同步",
          body:
            "账号 " +
            savedPin +
            " 已写入青龙" +
            (data.convert_triggered ? "，正在转换" : "（转换任务触发失败，请看青龙任务 413）"),
        });
      } else {
        ctx.notify({ title: "京东 wskey 同步失败", body: (data && data.error) || "服务器返回异常" });
      }
    } catch (e) {
      ctx.notify({
        title: "京东 wskey 同步失败",
        body: "连不上服务器：" + (e && e.message ? e.message : String(e)),
      });
    }
    return {};
  }

  // ---- 还没齐：报一半的进度（节流 5 分钟） ----
  if (savedWskey && !savedPin) {
    if (!throttled("half_wskey")) {
      ctx.notify({ title: "京东 wskey 已抓取", body: "wskey 已抓到，正在等带 pin 的请求来凑齐账号" });
    }
    return {};
  }
  if (!savedWskey && savedPin) {
    if (!throttled("half_pin")) {
      ctx.notify({ title: "京东 wskey 未抓到", body: "已取到账号 " + savedPin + "，正在等带 wskey 的请求" });
    }
    return {};
  }
  if (!throttled("miss")) {
    ctx.notify({ title: "京东 wskey 未抓到", body: "本次请求里没有 wskey，确认已登录京东" });
  }
  return {};
}
