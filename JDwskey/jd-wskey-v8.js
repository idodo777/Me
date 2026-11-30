// 京东 wskey 同步（独立模块 JDwskey）0.8
// 打开京东 App 即抓 wskey，自动同步到青龙
// 触发：盯 api.m.jd.com + api-dd.jd.com 全站请求，请求 Cookie 里有 wskey 即抓
// 京东 wskey 抓取 + 自动同步到青龙（Egern 原生版）
// 上游参照: githubdulong/Script JDWSKey.js（Surge 版，更新 2024-04-28）
// pin 从响应体取（userInfoSns / "pin":"xxx" / $pin=xxx），wskey 与 pin 可分两次请求凑齐。
// 本模块只比变没变，比不出 wskey 是否过期。
// 触发: 打开京东 App 即抓（首页请求就带 wskey）；wskey 没变不重复传。
// 注意: 同步服务器地址与口令不在本文件里，由用户在模块设置页填写（CK_SYNC_URL / CK_SYNC_TOKEN）。
// 0.8 修：① ctx.env 可能整个是 undefined，旧版直接读 ctx.env.CK_SYNC_URL 会抛错导致全程静默，
//   现全部经 env 安全读取；② 配置缺失（地址/口令未填）提到最前面就提醒，不等凑齐才报；
//   ③ 每个版本只报一次“已加载”，用来证明模块在跑（0.7 删掉的每次提醒不同，这个只报一次）；
//   ④ 全程包一层兜底，脚本内部出错也弹一条，不再悄悄死掉。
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
  // Egern 有时整个 ctx.env 都不传，旧版直接读 ctx.env.CK_SYNC_URL 会抛错、全程静默
  const env = (ctx && ctx.env) || {};
  const sw = env.JDWSKEY;
  const disabled = sw === "false" || sw === false || sw === 0 || sw === "0" || sw === "off";
  if (disabled) {
    try {
      if (ctx.storage.get("jd_wskey_ver") !== "0.8-off") {
        ctx.storage.set("jd_wskey_ver", "0.8-off");
        ctx.notify({ title: "京东 wskey 开关未开", body: "模块里“京东 wskey 同步”开关是关的，打开后才抓" });
      }
    } catch (e) {}
    return {};
  }

  // 每个版本只报一次“已加载”，证明模块在跑；没这条就说明模块没装上或没启用
  try {
    if (ctx.storage.get("jd_wskey_ver") !== "0.8") {
      ctx.storage.set("jd_wskey_ver", "0.8");
      ctx.notify({ title: "京东 wskey 模块已加载", body: "0.8 版已就绪，打开京东 App 即抓 wskey" });
    }
  } catch (e) {}

  const SYNC_URL = (env.CK_SYNC_URL || "").replace(/\/+$/, "");
  const TOKEN = env.CK_SYNC_TOKEN || "";

  const now = Date.now();
  const NOTIFY_GAP = 300000; // 5 分钟
  const LONG_GAP = 3600000; // 1 小时（配置类提醒）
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
    return {};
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
    // 2. 响应体里的 pin 字段（secondFloor 响应 "pin":"<pin>"，
    //    uniformRecommend9c 响应 $pin=<pin>；secondFloor 那份是双重转义的，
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
