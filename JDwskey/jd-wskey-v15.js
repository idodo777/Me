// 京东 wskey 同步（独立模块 JDwskey）0.15
// 打开京东 App 即抓 wskey，自动同步到青龙
// 触发：盯 api.m.jd.com + api-dd.jd.com 全站请求，请求 Cookie 里有 wskey 即抓
// 京东 wskey 抓取 + 自动同步到青龙（Egern 原生版）
// 上游参照: githubdulong/Script JDWSKey.js（Surge 版，更新 2024-04-28）
// pin 从响应体取（userInfoSns / "pin":"xxx" / $pin=xxx），wskey 与 pin 可分两次请求凑齐。
// 本模块只比变没变，比不出 wskey 是否过期——但存量 wskey 超过 10 分钟没在请求里出现过，
// 就当过期处理，直接报「已过期」让用户重登，不再拿旧值报「已是最新」误导。
// 触发: 打开京东 App 即抓（首页请求就带 wskey）；wskey 没变不重复传。
// 注意: 同步服务器地址与口令不在本文件里，由用户在模块设置页填写（CK_SYNC_URL / CK_SYNC_TOKEN）。
// 0.15 修：过期提醒误报——App 启动头一条请求常是 appPublishUpgrade（升级检查，本身不带 wskey），
//   存量一旧就直接报“已过期”，其实 App 后面就发 wskey。改为：只在同一轮 App 使用里连续 3 条请求都没 wskey 才报；
//   升版时清掉旧拼装存量，从 live 流量重建。拼装窗口仍为 10 分钟会话，响应体 pin 仍认 userId 兜底。
export default async function (ctx) {
  try {
    await main(ctx);
  } catch (e) {
    try {
      const now = Date.now();
      const last = Number(ctx.storage.get("jd_wskey_notify_crash") || 0);
      if (now - last >= 3600000) {
        ctx.storage.set("jd_wskey_notify_crash", String(now));
        ctx.notify({ title: "京东 wskey 模块出错", body: "脚本内部异常：" + (e && e.message ? e.message : String(e)) });
      }
    } catch (e2) {}
  }
  return {};
}

async function main(ctx) {
  function log(m) {
    try {
      console.log("[jd-wskey] " + m);
    } catch (e) {}
  }
  // Egern 有时整个 ctx.env 都不传，0.7 直接读 ctx.env.CK_SYNC_URL 会抛错、全程静默
  const env = (ctx && ctx.env) || {};
  const sw = env.JDWSKEY;
  const disabled = sw === "false" || sw === false || sw === 0 || sw === "0" || sw === "off";
  if (disabled) {
    try {
      if (ctx.storage.get("jd_wskey_ver") !== "0.15-off") {
        ctx.storage.set("jd_wskey_ver", "0.15-off");
        ctx.notify({ title: "京东 wskey 开关未开", body: "模块里“京东 wskey 同步”开关是关的，打开后才抓" });
      }
    } catch (e) {}
    log("开关未开");
    return {};
  }

  // 每个版本只报一次“已加载”，证明模块在跑；刚报过这条的这轮不再弹第二条，
  // 下条请求再报状态，避免两条通知挤在同一轮里丢一条
  let pinged = false;
  try {
    if (ctx.storage.get("jd_wskey_ver") !== "0.15") {
      ctx.storage.set("jd_wskey_ver", "0.15");
      // 升版清掉旧拼装存量：旧存量时间戳会让第一条无 wskey 请求直接报过期，从 live 流量重建
      try {
        ctx.storage.set("jd_wskey_piece", "");
        ctx.storage.set("jd_wskey_piece_ts", "");
        ctx.storage.set("jd_pin_piece", "");
        ctx.storage.set("jd_wskey_no_wskey_runs", "");
        ctx.storage.set("jd_wskey_last_run_ts", "");
      } catch (e) {}
      ctx.notify({ title: "京东 wskey 模块已加载", body: "0.15 版已就绪，打开京东 App 即抓 wskey" });
      pinged = true;
    }
  } catch (e) {}
  if (pinged) {
    log("本轮只报已加载，状态下轮再报");
    return {};
  }

  const SYNC_URL = (env.CK_SYNC_URL || "").replace(/\/+$/, "");
  const TOKEN = env.CK_SYNC_TOKEN || "";
  log("配置: 地址=" + (SYNC_URL ? "已填" : "未填") + " 口令=" + (TOKEN ? "已填" : "未填"));

  const now = Date.now();
  const NOTIFY_GAP = 300000; // 5 分钟
  const LONG_GAP = 3600000; // 1 小时（配置类提醒）
  const ASSEMBLY_MS = 600000; // 10 分钟会话：wskey 与 pin 跨请求拼装窗口
  const EXPIRE_MS = 10000; // 10 秒（用户定：十秒查一次）：只用于日志报 wskey 流动状态，不卡上传拼装
  const SESSION_GAP_MS = 300000; // 5 分钟没请求即算新一轮 App 使用，无 wskey 计数清零
  const EXPIRED_MIN_RUNS = 3; // 同一轮里连续这么多条请求都没 wskey，才报过期
  function throttled(kind, gap) {
    try {
      const g = gap || NOTIFY_GAP;
      const last = Number(ctx.storage.get("jd_wskey_notify_" + kind) || 0);
      if (now - last < g) return true;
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

  // ---- 配置缺失提到最前面就提醒，不等凑齐才报 ----
  if (!SYNC_URL || !TOKEN) {
    if (!throttled("config", LONG_GAP)) {
      ctx.notify({
        title: "京东 wskey 同步配置未填",
        body: !SYNC_URL
          ? "未填同步服务器地址，请在模块设置里填 CK_SYNC_URL"
          : "未填同步口令，请在模块设置里填 CK_SYNC_TOKEN",
      });
    }
    log("配置未填，退出");
    return {};
  }

  // ---- 上传（wskey+pin 齐了就调） ----
  async function upload(savedWskey, savedPin) {
    const value = "pin=" + savedPin + ";wskey=" + savedWskey + ";";
    const storeKey = "jd_wskey_" + savedPin;
    let old = null;
    try {
      old = ctx.storage.get(storeKey);
    } catch (e) {}
    if (old === value) {
      log("wskey 未变，已同步过");
      if (!throttled("same")) {
        ctx.notify({ title: "京东 wskey 已是最新", body: "账号 " + savedPin + " 的 wskey 未变，已同步过，无需重复同步" });
      }
      return true;
    }
    // 传成功了才存，失败不存，下次重试。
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
        log("已同步，转换任务=" + (data.task || "?"));
        ctx.notify({
          title: "京东 wskey 已同步",
          body:
            "账号 " +
            savedPin +
            " 已写入青龙" +
            (data.convert_triggered ? "，正在转换" : "（转换任务触发失败，请看青龙任务 413）"),
        });
      } else {
        log("同步失败：" + ((data && data.error) || "服务器返回异常"));
        ctx.notify({ title: "京东 wskey 同步失败", body: (data && data.error) || "服务器返回异常" });
      }
    } catch (e) {
      log("同步失败：连不上服务器 " + (e && e.message ? e.message : String(e)));
      ctx.notify({
        title: "京东 wskey 同步失败",
        body: "连不上服务器：" + (e && e.message ? e.message : String(e)),
      });
    }
    return true;
  }

  // 存量 wskey 过期：App 当前不发 wskey，存的老值已不可信，别拿它报“已是最新”
  function expiredWarn() {
    log("存量 wskey 已过期：App 当前不发 wskey");
    if (!throttled("expired", NOTIFY_GAP)) {
      ctx.notify({
        title: "京东 wskey 已过期",
        body: "App 当前请求里没有 wskey，存的老 wskey 已过期，退出京东重新登录一次，登录后新 wskey 会自动同步",
      });
    }
  }

  // ---- 本次请求里能拿到什么 ----
  let cookie = "";
  try {
    const h = ctx.request.headers;
    if (h) {
      if (typeof h.get === "function") cookie = h.get("Cookie") || h.get("cookie") || "";
      if (!cookie) cookie = h["Cookie"] || h["cookie"] || "";
    }
  } catch (e) {}
  log("请求=" + String(ctx.request.url || "").slice(0, 80) + " cookie_len=" + cookie.length);

  let wskey = "";
  const wskeyMatch = cookie.match(/wskey=([^;]+)/);
  if (wskeyMatch) wskey = wskeyMatch[1];
  log("wskey=" + (wskey ? "有" : "无"));

  // 同一轮 App 使用里连续无 wskey 的请求数：App 启动头一条常是 appPublishUpgrade（本身不带 wskey），
  // 单条无 wskey 不能判过期；隔 5 分钟没请求即算新一轮，计数清零
  let noWskeyRuns = 0;
  try {
    const lastRun = Number(ctx.storage.get("jd_wskey_last_run_ts") || 0);
    noWskeyRuns = Number(ctx.storage.get("jd_wskey_no_wskey_runs") || 0);
    if (lastRun > 0 && now - lastRun > SESSION_GAP_MS) noWskeyRuns = 0;
    noWskeyRuns = wskey ? 0 : noWskeyRuns + 1;
    ctx.storage.set("jd_wskey_no_wskey_runs", String(noWskeyRuns));
    ctx.storage.set("jd_wskey_last_run_ts", String(now));
  } catch (e) {}
  log("本轮连续无 wskey 请求数=" + noWskeyRuns);

  let pin = "";
  // 1. 请求 URL 里的 pin= 参数
  try {
    const m = String(ctx.request.url || "").match(/[?&]pin=([^&]+)/);
    if (m) pin = decodeURIComponent(m[1]);
  } catch (e) {}
  // 2. Cookie 里的 pt_pin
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
  log("pin(请求/ Cookie)=" + (pin ? "有" : "无"));

  // ---- 跨请求凑齐：各存各的，wskey 记最后一次出现时间 ----
  let savedWskey = loadPiece("jd_wskey_piece") || loadPiece("jd_wskey_pending") || "";
  let savedPin = loadPiece("jd_pin_piece") || "";
  let pieceTs = Number(loadPiece("jd_wskey_piece_ts") || 0);
  if (wskey) {
    savedWskey = wskey;
    pieceTs = now;
  }
  if (pin) savedPin = pin;
  if (wskey) {
    savePiece("jd_wskey_piece", savedWskey);
    savePiece("jd_wskey_piece_ts", String(now));
  }
  if (pin) savePiece("jd_pin_piece", savedPin);
  const pieceFresh = pieceTs > 0 && now - pieceTs < EXPIRE_MS;
  const pieceInSession = pieceTs > 0 && now - pieceTs < ASSEMBLY_MS;
  // 存量只有 10 分钟内见过、或本次请求就带，才算能用；旧存量不参与上传和“已是最新”
  const pieceUsable = wskey !== "" || pieceInSession;
  const usableWskey = pieceUsable ? savedWskey : "";
  log("存量 wskey 新鲜度=" + (wskey ? "本次请求有" : pieceFresh ? "10 秒内见过" : pieceInSession ? "10 分钟内见过" : "过期/未见过"));

  // 注意：过期提醒不在这里先判——先走快路上传（拼装窗口 10 分钟），
  // 真正过期（wskey 超过 10 分钟没出现）由下面“齐了就上传”那节再报。
  // ---- 快路：Cookie/URL 里已凑齐，直接上传，不等读响应体 ----
  if (usableWskey && savedPin) {
    log("快路上传");
    await upload(usableWskey, savedPin);
    return {};
  }

  // ---- 响应体里找 pin，加 2 秒超时，空响应卡住也不等 ----
  let bodyText = "";
  try {
    bodyText = await Promise.race([
      ctx.response.text().catch(() => ""),
      new Promise((resolve) => setTimeout(() => resolve(""), 2000)),
    ]);
  } catch (e) {}
  log("body_len=" + bodyText.length);
  if (bodyText) {
    // 1. 响应体 userInfoSns（原 newUserInfo 路）
    try {
      const obj = JSON.parse(bodyText);
      const sns = obj && obj.userInfoSns ? obj.userInfoSns : null;
      if (sns) {
        pin = sns.pin || sns.unickName || sns.userId || "";
        try {
          pin = decodeURIComponent(pin);
        } catch (e) {}
      }
    } catch (e) {}
    // 2. 响应体里的 pin 字段（secondFloor 响应 "pin":"<pin>"，
    //    uniformRecommend9c 响应 $pin=<pin>；secondFloor 那份是双重转义的，
    //    先在原文里找，找不到再去掉反斜杠找；userId 仅作最后兜底——
    //    08:44 HAR 里未见 userId 字段，三式优先，userId 只在三式全 miss 时才用）
    if (!pin) {
      const tryPin = (t) => {
        const m =
          t.match(/"pin"\s*:\s*"([^"]+)"/) ||
          t.match(/\$pin=([A-Za-z0-9_]+)/) ||
          t.match(/[?&]pin=([^&"']+)/) ||
          t.match(/"userId"\s*:\s*"?([^",}\s]+)"?/);
        return m ? m[1] : "";
      };
      pin = tryPin(bodyText) || tryPin(bodyText.replace(/\\/g, ""));
    }
  }
  log("pin(响应体)=" + (pin ? "有" : "无"));
  if (pin) {
    savedPin = pin;
    savePiece("jd_pin_piece", savedPin);
  }

  // ---- 齐了就上传（存量过期同样先报过期，但须本轮已连续多条请求无 wskey 才报，
  //      单条 appPublishUpgrade 这类不带 wskey 的请求不算） ----
  if (savedWskey && savedPin) {
    if (!pieceUsable) {
      if (noWskeyRuns >= EXPIRED_MIN_RUNS) {
        expiredWarn();
      } else {
        log("存量旧、但本轮无 wskey 请求不足 " + EXPIRED_MIN_RUNS + " 条，先不报过期");
      }
      return {};
    }
    await upload(usableWskey, savedPin);
    return {};
  }

  // ---- 还没齐：报一半的进度（节流 5 分钟） ----
  if (usableWskey && !savedPin) {
    log("半截：有 wskey 缺 pin");
    if (!throttled("half_wskey")) {
      ctx.notify({ title: "京东 wskey 已抓取", body: "wskey 已抓到，正在等带 pin 的请求来凑齐账号" });
    }
    return {};
  }
  if (!usableWskey && savedPin) {
    log("半截：有 pin 缺 wskey");
    if (!throttled("half_pin")) {
      ctx.notify({ title: "京东 wskey 未抓到", body: "已取到账号 " + savedPin + "，正在等带 wskey 的请求" });
    }
    return {};
  }
  log("都没抓到");
  if (!throttled("miss")) {
    ctx.notify({ title: "京东 wskey 未抓到", body: "本次请求里没有 wskey，确认已登录京东" });
  }
  return {};
}
