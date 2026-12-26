// @pipe-pmod 1 module
// 获取京东CK（Pipe .pmod 版）
// 上游作者: 用户提供，未署名（自研，无上游）
// 上游更新时间: 2026-12-15
// 拦截数量: 2（api.m.jd.com、mars.jd.com）；脚本数量: 1（handler 2 个）
// 来源: https://raw.githubusercontent.com/idodo777/Me/main/JDwskey/JDwskey.sgmodule
// 无抓取开关、默认抓取（用户例外令）。只抓取+存 Pipe storage+通知，不发任何网络请求。
// 点京东「我的」下拉刷新才抓：newUserInfo 响应 userInfoSns.pin 校验登录态通过才抓
// 本次请求头 wskey；mars 的 pt_key 只在校验后 120 秒内且 pt_pin 与登录 pin 一致时抓。
// 通知带完整可复制凭证（copy 字段+正文整串），手动发给 Muse 同步青龙。
/** @satisfies {PmodSubModule} */
export default {
  meta: {
    name: "获取京东CK",
    desc: "获取京东CK，抓 JD_COOKIE 与 JD_WSCK，通知带完整凭证，手动同步青龙。",
    author: "用户提供，未署名",
    version: "0.22",
    homepage: "https://github.com/idodo777/Me/tree/main/JDwskey",
    platforms: ["ios"],
  },
  configure(ctx) {
    ctx.http({ decrypt: { hosts: ["api.m.jd.com", "mars.jd.com"] } });
    ctx.handler("jdMyPage", {
      type: "response",
      url: "https://api.m.jd.com/client.action*",
      timeout: "10s",
      maxBytes: 1048576,
    });
    ctx.handler("jdMars", {
      type: "request",
      url: "https://mars.jd.com/log/sdk/v2*",
      timeout: "10s",
      maxBytes: 1048576,
    });
  },
  handlers: {
    jdMyPage: {
      async response(request, response, pipe) {
        if (!/[?&]functionId=newUserInfo(?:&|$)/.test(request.url)) return;
        await capture(request, pipe, async () => {
          const body = JSON.parse((await response.clone().text()) || "{}");
          const sns = body && body.userInfoSns ? body.userInfoSns : null;
          return sns ? sns.pin || sns.unickName || "" : "";
        });
      },
    },
    jdMars: {
      async request(request, pipe) {
        await capture(request, pipe, null);
      },
    },
  },
};

const VAR_COOKIE = "JD_COOKIE";
const VAR_WSCK = "JD_WSCK";
const VALID_TS = "jd_ck_my_valid_ts";
const VALID_PIN = "jd_ck_my_valid_pin";

function getCookieVal(cookie, name) {
  const m = String(cookie || "").match(new RegExp("(?:^|;\\s*)" + name + "=([^;]+)"));
  return m ? m[1].trim() : "";
}

async function capture(request, pipe, readSnsPin) {
  const getData = (k) => {
    const v = pipe.storage.get(k);
    return v == null ? "" : String(v);
  };
  const setData = (v, k) => pipe.storage.set(k, v);
  const appendAccount = (varName, keyName, entry, title) => {
    const list = getData(varName).split("\n").filter((x) => x.trim());
    const key = getCookieVal(entry, keyName);
    if (!key) return;
    if (!list.some((item) => getCookieVal(item, keyName) === key)) {
      list.push(entry);
      setData(list.join("\n"), varName);
    }
    // 15 秒节流:同一凭证 15 秒内只通知一次
    let h = 0;
    const fp = varName + "|" + key;
    for (let i = 0; i < fp.length; i++) h = ((h << 5) - h + fp.charCodeAt(i)) | 0;
    const tsKey = "jd_ck_notify_" + (h >>> 0);
    const now = Date.now();
    if (now - Number(getData(tsKey) || 0) < 15000) return;
    setData(String(now), tsKey);
    pipe.notify({
      title,
      subtitle: "✅ " + title + " 获取成功",
      body: entry + "\n点开通知长按复制整段发给豆豆同步青龙",
      copy: entry,
    });
  };

  const cookie = request.headers.get("cookie") || "";
  if (!cookie) return;
  let pin = "";
  if (readSnsPin) {
    let snsPin = "";
    try { snsPin = await readSnsPin(); } catch (e) {}
    if (!snsPin) {
      // 未登录/已退出:残留凭证不抓,清校验标记
      setData("", VALID_TS);
      setData("", VALID_PIN);
      setData("", "JD_WSKEY_TMP");
      return;
    }
    try { pin = decodeURIComponent(snsPin); } catch (e) { pin = snsPin; }
    setData(String(Date.now()), VALID_TS);
    setData(pin, VALID_PIN);
    setData("", "JD_WSKEY_TMP");
  } else {
    const ts = Number(getData(VALID_TS) || 0);
    pin = getData(VALID_PIN);
    if (!pin || Date.now() - ts > 120000) return;
  }

  const wskey = getCookieVal(cookie, "wskey");
  if (wskey && pin) {
    appendAccount(VAR_WSCK, "wskey", "pin=" + encodeURIComponent(pin) + ";wskey=" + wskey + ";", "京东 WSCK");
  }
  const ptKey = getCookieVal(cookie, "pt_key");
  const ptPin = getCookieVal(cookie, "pt_pin");
  if (ptKey && ptPin) {
    let ptPinDec = ptPin;
    try { ptPinDec = decodeURIComponent(ptPin); } catch (e) {}
    if (ptPinDec === pin) {
      appendAccount(VAR_COOKIE, "pt_key", "pt_pin=" + ptPin + ";pt_key=" + ptKey + ";", "京东 Cookie");
    }
  }
}
