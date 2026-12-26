// @pipe-pmod 1 module
// Paperclip · Cookie 抓取合集 3/4（Pipe .pmod 版）
// 上游作者: MaYIHEI
// 上游更新时间: 2026-12-11（lpx 最后提交；cmcc.js 2026-12-23.r15、amap.js 2026-12-25 为本次同步的新版）
// 拦截数量: 0；脚本数量: 15（本件；全集 44 条分 4 件）
// 来源: https://github.com/MaYIHEI/paperclip/tree/main/loon/paperclip-cookie
// 同步上游: 44 条 pattern 与仓库版相同；JS 仅 cmcc、amap 两件更新，其余 37 件与仓库版逐字相同；
//   上游 3 条 header 条件（龙湖 x-lf-channel L0/C2、北京华联 referer）仓库 Surge 版丢失，本版在 handler 内补回。
// 脚本总量 386771 字节，经官方 shim 内嵌上游原文；每应用一个开关，抓到后关掉对应开关或整个子模块。
// 注意: ppmt/tuhu 脚本含 eval（下载 CryptoJS 后 eval 等），Pipe eval 抛错，这两件可能跑不通，未真机验。
/** @satisfies {PmodSubModule<Record<string, boolean>>} */
/** Headers as the script knows them: a plain object. Here names ignore case. @param {Headers} headers */
const plain = (headers) => {
  const key = (/** @type {any} */ name) => (typeof name === "string" ? name.toLowerCase() : name);
  /** @type {Record<string, any>} */
  const all = Object.fromEntries([...headers.keys()].map((name) => [key(name), headers.get(name)]));
  return new Proxy(all, {
    has: (_, name) => key(name) in all,
    get: (_, name) => all[key(name)],
    set: (_, name, value) => ((all[key(name)] = value), true),
    deleteProperty: (_, name) => delete all[key(name)],
  });
};

/** Writes back the headers that the script changed. @param {Headers} headers @param {Record<string, any>} wanted */
const apply = (headers, wanted) => {
  const next = new Map(Object.entries(wanted).map(([name, value]) => [name.toLowerCase(), value]));
  for (const name of new Set([...headers.keys(), ...next.keys()])) {
    if (/^(content-length|content-encoding|transfer-encoding)$/i.test(name)) continue; // Pipe writes these.
    const value = next.get(name.toLowerCase());
    if (value == null) headers.delete(name);
    else if (headers.get(name) !== String(value)) headers.set(name, String(value));
  }
};

/** Runs a script as Surge does. Gives what it passed to $done. @param {() => void} script @param {Pipe} pipe @param {Record<string, any>} given */
const surge = (script, pipe, given) =>
  new Promise((resolve, reject) => {
    const call = (/** @type {string} */ method) => async (/** @type {any} */ asked, /** @type {Function} */ done) => {
      /** @type {any[]} */
      let answer;
      try {
        const { url, headers, body, policy, timeout = 5, ...rest } = typeof asked === "string" ? { url: asked } : asked;
        const reply = await fetch(url, {
          method, headers, policy,
          body: body?.constructor === Object ? JSON.stringify(body) : body,
          redirect: rest["auto-redirect"] === false ? "manual" : "follow",
          signal: AbortSignal.timeout(timeout * 1000),
        });
        const data = rest["binary-mode"] ? await reply.bytes() : await reply.text();
        answer = [null, { status: reply.status, statusCode: reply.status, headers: plain(reply.headers) }, data];
      } catch (error) {
        answer = [String(error), {}, null];
      }
      try { done?.(...answer); } catch (error) { reject(error); }
    };
    const { system, language, model } = pipe.device;
    Object.assign(globalThis, {
      $request: undefined, $response: undefined, $argument: undefined, $input: undefined,
      $environment: { system, language, "device-model": model, "surge-version": "5.0", "surge-build": "3000" },
      $script: { name: pipe.script.name, type: pipe.script.type, startTime: Date.now() / 1000 },
      $persistentStore: {
        read: (/** @type {string} */ key) => pipe.storage.get(key) ?? null,
        write: (/** @type {any} */ value, /** @type {string} */ key) => {
          if (value == null) pipe.storage.delete(key);
          else pipe.storage.set(key, String(value));
          return true;
        },
      },
      $notification: {
        post: (/** @type {any} */ title, /** @type {any} */ subtitle, /** @type {any} */ body, /** @type {any} */ more) =>
          pipe.notify({ title, subtitle, body, url: more?.url, copy: more?.text }),
      },
      $httpClient: Object.fromEntries(
        ["get", "post", "put", "delete", "head", "options", "patch"].map((name) => [name, call(name.toUpperCase())]),
      ),
      $utils: { ungzip: pipe.gunzip, geoip: (/** @type {string} */ ip) => pipe.ip(ip).country },
      $done: resolve,
      ...given,
    });
    script.call(globalThis);
  });

/**
 * One request or reply through a script. `read`: "text" for requires-body, "bytes" with binary-body-mode, else nothing.
 * @param {() => void} script @param {Pipe} pipe
 * @param {{ request: Request, response?: Response, read?: "text" | "bytes", argument?: any }} given
 * @returns {Promise<any>}
 */
const exchange = async (script, pipe, { request, response, read, argument }) => {
  const message = response ?? request;
  const body = read && (await message.clone()[read]());
  const { url, method } = request;
  const $request = { url, method, headers: plain(request.headers), body: response ? undefined : body };
  const $response = response && { status: response.status, headers: plain(response.headers), body };
  const result = await surge(script, pipe, { $request, $response, $argument: argument });
  if (!result || result.abort) return Response.error();
  const next = result.response ?? result;
  if (!response && result.response) {
    const answer = new Response(next.body || null, { status: next.status ?? 200 });
    apply(answer.headers, next.headers ?? {});
    return answer;
  }
  /** @type {any} */
  let changed = message;
  if (next.body !== undefined && next.body !== body) {
    changed = response ? new Response(next.body, response) : new Request(request, { body: next.body });
  }
  if (next.headers) apply(changed.headers, next.headers);
  if (response && next.status) changed.status = next.status;
  if (!response && next.url) changed.url = next.url;
  return changed;
};

export default {
  meta: {
    name: "Paperclip Cookie 抓取 3/4",
    desc: "抓取签到脚本 Cookie（第 3 件，共 4 件需全装）。进 App 页面收到获取成功后关掉对应开关。",
    author: "MaYIHEI",
    version: "0.2",
    homepage: "https://github.com/MaYIHEI/paperclip/tree/main/loon/paperclip-cookie",
    platforms: ["ios"],
  },
  settings: {
    tenvideo: { type: "switch", title: "腾讯视频 Cookie", default: true },
    mihoyo: { type: "switch", title: "米游社 Cookie", default: true },
    qqmusic: { type: "switch", title: "QQ音乐 Cookie", default: true },
    tingtingfm: { type: "switch", title: "听听FM Cookie", default: true },
    wps: { type: "switch", title: "WPS Cookie", default: true },
    dreame: { type: "switch", title: "追觅 Cookie", default: true },
    baidunetdisk: { type: "switch", title: "百度网盘 Cookie", default: true },
    laifen: { type: "switch", title: "徕芬 Cookie", default: true },
    sfexpress: { type: "switch", title: "顺丰速运 Cookie", default: true },
    hellobike: { type: "switch", title: "哈啰 Cookie", default: true },
    tuhu: { type: "switch", title: "途虎养车 Cookie", default: true },
    haidilao: { type: "switch", title: "海底捞 Cookie", default: true },
    bhg: { type: "switch", title: "北京华联 Cookie", default: true },
    lhtj: { type: "switch", title: "龙湖天街 Cookie", default: true },
    wedome: { type: "switch", title: "味多美 Cookie", default: true }
  },
  connects: ["a.china-smartech.com", "account.wps.cn", "api.day.app", "api.hellobike.com", "api.tuhu.cn", "app-gw.shuye.com", "cl-gateway.tuhu.cn", "cn-wxmall.dreame.tech", "film.video.qq.com", "gw2c-hw-open.longfor.com", "longzhu.longfor.com", "m.hellobike.com", "mall-gw.laifen.net", "mall.laifen.net", "mcs-mimp-web.sf-express.com", "pan.baidu.com", "pbaccess.video.qq.com", "scrm-b.zjian.net", "servicewechat.com", "superapp-public.kiwa-tech.com", "tingtingfm.vbegin.com.cn", "tuhu.xn--ug8h.eu.org", "u.y.qq.com", "u6.y.qq.com", "vip.video.qq.com", "xunting.vbegin.com.cn"],
  configure(ctx) {
    ctx.http({ decrypt: { hosts: ["a.china-smartech.com", "api-takumi.mihoyo.com", "api-takumi.miyoushe.com", "api.hellobike.com", "api.tuhu.cn", "app-gw.shuye.com", "ccsp-egmas.sf-express.com", "cn-wxmall.dreame.tech", "gw2c-hw-open.longfor.com", "pan.baidu.com", "pbaccess.video.qq.com", "personal-act.wps.cn", "scrm-b.zjian.net", "superapp-public.kiwa-tech.com", "u6.y.qq.com", "vip.video.qq.com", "xunting.vbegin.com.cn"] } });
    if (ctx.settings.tenvideo) ctx.handler("tenvideo", { type: "request", url: ["https://pbaccess.video.qq.com/*"], timeout: "30s" });
    if (ctx.settings.mihoyo) ctx.handler("mihoyo", { type: "response", url: ["https://api-takumi.miyoushe.com/*", "https://api-takumi.mihoyo.com/*"], timeout: "30s" });
    if (ctx.settings.qqmusic) ctx.handler("qqmusic", { type: "request", url: ["https://u6.y.qq.com/*"], timeout: "30s" });
    if (ctx.settings.tingtingfm) ctx.handler("tingtingfm", { type: "request", url: ["https://xunting.vbegin.com.cn/*"], timeout: "30s" });
    if (ctx.settings.wps) ctx.handler("wps", { type: "request", url: ["https://personal-act.wps.cn/*"], timeout: "30s" });
    if (ctx.settings.dreame) ctx.handler("dreame", { type: "request", url: ["https://cn-wxmall.dreame.tech/*"], timeout: "30s" });
    if (ctx.settings.baidunetdisk) ctx.handler("baidunetdisk", { type: "request", url: ["https://pan.baidu.com/*"], timeout: "30s" });
    if (ctx.settings.laifen) ctx.handler("laifen", { type: "request", url: ["https://app-gw.shuye.com/*"], timeout: "30s" });
    if (ctx.settings.sfexpress) ctx.handler("sfexpress", { type: "request", url: ["https://ccsp-egmas.sf-express.com/*"], timeout: "30s" });
    if (ctx.settings.hellobike) ctx.handler("hellobike", { type: "request", url: ["https://api.hellobike.com/*"], timeout: "30s" });
    if (ctx.settings.tuhu) ctx.handler("tuhu", { type: "request", url: ["https://api.tuhu.cn/*"], timeout: "30s" });
    if (ctx.settings.haidilao) ctx.handler("haidilao", { type: "request", url: ["https://superapp-public.kiwa-tech.com/*"], timeout: "30s" });
    if (ctx.settings.bhg) ctx.handler("bhg", { type: "request", url: ["https://a.china-smartech.com/*"], timeout: "30s" });
    if (ctx.settings.lhtj) ctx.handler("lhtj", { type: "request", url: ["https://gw2c-hw-open.longfor.com/*"], timeout: "30s" });
    if (ctx.settings.wedome) ctx.handler("wedome", { type: "response", url: ["https://scrm-b.zjian.net/*"], timeout: "30s" });
  },
  handlers: {
    tenvideo: {
      request(request, pipe) {
        if (!/^https:\/\/pbaccess\.video\.qq\.com\//i.test(request.url)) return;
        return exchange(script_tenvideo_tenvideo, pipe, { request, read: undefined });
      },
    },
    mihoyo: {
      response(request, response, pipe) {
        if (!/^https:\/\/api-takumi\.(miyoushe|mihoyo)\.com\/(binding\/api\/getUserGameRolesByStoken|event\/luna\/)/i.test(request.url)) return;
        return exchange(script_mihoyo_mihoyo_cookie, pipe, { request, response, read: undefined });
      },
    },
    qqmusic: {
      request(request, pipe) {
        if (!/^https:\/\/u6\.y\.qq\.com\/cgi-bin\/musics\.fcg\?.*(EveryDaySignLvzScore|GetSignInSummary)/i.test(request.url)) return;
        return exchange(script_qqmusic_qqmusic, pipe, { request, read: undefined });
      },
    },
    tingtingfm: {
      request(request, pipe) {
        if (!/^https:\/\/xunting\.vbegin\.com\.cn\/sns\/app/i.test(request.url)) return;
        return exchange(script_tingtingfm_tingtingfm, pipe, { request, read: undefined });
      },
    },
    wps: {
      request(request, pipe) {
        if (!/^https:\/\/personal-act\.wps\.cn\/activity-rubik\/activity\/page_info/i.test(request.url)) return;
        return exchange(script_wps_wps_cookie, pipe, { request, read: undefined });
      },
    },
    dreame: {
      request(request, pipe) {
        if (!/^https:\/\/cn-wxmall\.dreame\.tech\/main\/my\/info/i.test(request.url)) return;
        return exchange(script_dreame_dreame, pipe, { request, read: undefined });
      },
    },
    baidunetdisk: {
      request(request, pipe) {
        if (!/^https:\/\/pan\.baidu\.com\/coins\/taskcenter\/signinlist/i.test(request.url)) return;
        return exchange(script_baidunetdisk_baidunetdisk, pipe, { request, read: undefined });
      },
    },
    laifen: {
      request(request, pipe) {
        if (!/^https:\/\/app-gw\.shuye\.com\/member\/user\/profile/i.test(request.url)) return;
        return exchange(script_laifen_laifen, pipe, { request, read: undefined });
      },
    },
    sfexpress: {
      request(request, pipe) {
        if (!/^https:\/\/ccsp-egmas\.sf-express\.com\/cx-app-member\/member\/app\/user\/universalSign/i.test(request.url)) return;
        return exchange(script_sfexpress_sfexpress, pipe, { request, read: undefined });
      },
    },
    hellobike: {
      request(request, pipe) {
        if (!/^https:\/\/api\.hellobike\.com\/api\?common\.welfare\./i.test(request.url)) return;
        return exchange(script_hellobike_hellobike, pipe, { request, read: undefined });
      },
    },
    tuhu: {
      request(request, pipe) {
        if (!/https:\/\/api\.tuhu\.cn\/User\/(GetMemberSignInInfoAsync|GetRightsList)/i.test(request.url)) return;
        return exchange(script_tuhu_tuhu, pipe, { request, read: undefined });
      },
    },
    haidilao: {
      request(request, pipe) {
        if (!/^https:\/\/superapp-public\.kiwa-tech\.com\/activity\/wxapp\/signin\/(query|querySite|querySwitch|queryFragment|signin)/i.test(request.url)) return;
        return exchange(script_haidilao_haidilao, pipe, { request, read: undefined });
      },
    },
    bhg: {
      request(request, pipe) {
        if (!/https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm/i.test(request.url)) return;
        if (!/wx1b1dda695dff82c8/.test(request.headers.get("referer") || "")) return;
        return exchange(script_bhg_bhg, pipe, { request, read: undefined });
      },
    },
    lhtj: {
      request(request, pipe) {
        if (!/^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$/i.test(request.url)) return;
        if (request.headers.get("x-lf-channel") !== "C2") return;
        return exchange(script_lhtj_lhtj, pipe, { request, read: undefined });
      },
    },
    wedome: {
      response(request, response, pipe) {
        if (!/^https:\/\/scrm-b\.zjian\.net\/api\/member\/(minaLogin|find)/i.test(request.url)) return;
        return exchange(script_wedome_wedome, pipe, { request, response, read: undefined });
      },
    },
  },
};

function script_tenvideo_tenvideo() {
/**
 * 腾讯视频 · VIP 每日签到(V力值)
 *
 * 抓取:微信开「腾讯视频」小程序(或 Safari 登录 v.qq.com),抓 cookie
 * 签到:cron 自动续期后签到
 *
 * @Author: @WowYiJiu
 * @Modifier: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = pbaccess.video.qq.com, vip.video.qq.com
 * [Script]
 * request if ${url} ~= /^https:\/\/pbaccess\.video\.qq\.com\//i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js") with tag="腾讯视频 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tenvideo.png"
 * cron "10 0 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js") with tag="腾讯视频签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tenvideo.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = pbaccess.video.qq.com, vip.video.qq.com
 * [Script]
 * 腾讯视频 Cookie = type=http-request,pattern=^https:\/\/pbaccess\.video\.qq\.com\/,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tenvideo.png
 * 腾讯视频签到 = type=cron,cronexp=10 0 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tenvideo.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = pbaccess.video.qq.com, vip.video.qq.com
 * [rewrite_local]
 * ^https:\/\/pbaccess\.video\.qq\.com\/ url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js
 * [task_local]
 * 10 0 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js, tag=腾讯视频签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tenvideo.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 腾讯视频签到
 *       cron: '10 0 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "pbaccess.video.qq.com"
 *     - "vip.video.qq.com"
 *   script:
 *     - match: ^https:\/\/pbaccess\.video\.qq\.com\/
 *       name: 腾讯视频 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   腾讯视频签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tenvideo/tenvideo.js
 *     interval: 86400
 */

const $ = new Env("腾讯视频");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 tenvideo_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("tenvideo_detail"), st = get("tenvideo_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "tenvideo_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/tenvideo 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("tenvideo_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK = "tenvideo_cookie"; // 完整 cookie(含 vqq_refresh_token 等),刷新后滚动更新

// 用小程序的账号刷新接口(只需 vuid/vusession/vurefresh,不要 qimei,网页/小程序 cookie 都适用)
const REFRESH_URL = "https://pbaccess.video.qq.com/trpc.anywhere_door.account.Account/Refresh?vplatform=5";
const CHECKIN_URL = "https://vip.video.qq.com/rpc/trpc.new_task_system.task_system.TaskSystem/CheckIn?rpc_data=%7B%7D";
const UA =
    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1";

$.messages = [];

// ============ Cookie 抓取(rewrite 模式)============

// 登录态下 pbaccess.video.qq.com 的请求带齐 vqq_refresh_token / openid / vusession / _qimei_* 等
function captureAuth() {
    try {
        if ($request.method === "OPTIONS") return;
        const cookie = normalizeCookie(lowerKeys($request.headers)["cookie"]);
        const hasRT = /vqq_refresh_token=/.test(cookie);
        $.log(`[capture] 触发 ${($request.url || "").split("?")[0]} cookie长度=${cookie.length} refresh_token=${hasRT ? "有" : "无"}`);
        if (hasRT) {
            const ckChanged = ((($.getdata(CK) || "").match(/vqq_refresh_token=([^;]+)/) || [])[1]) !== (cookie.match(/vqq_refresh_token=([^;]+)/) || [])[1];
            $.setdata(cookie, CK);
            if (ckChanged) $.setdata(String(Date.now()), "tenvideo_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
            $.setdata("", "tenvideo_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
            $.msg($.name, "✅ 腾讯视频 Cookie 获取成功", "可关掉网页,cron 自动签到");
            return;
        }
        // 仅看 Warning 日志也能确认"到底触发没":触发但没 refresh_token 时节流通知一次
        const now = Date.now();
        if (now - +($.getdata("tenvideo_cap_ts") || 0) > 8000) {
            $.setdata(String(now), "tenvideo_cap_ts");
            $.msg($.name, "⏳ 抓到请求但没 refresh_token", "确认已登录 + 用桌面版网站,换会员页刷新再试");
        }
    } catch (e) {
        $.log(`[ERROR] 抓取异常: ${e}`);
    }
}

// ============ 签到(先刷新 vusession 再 CheckIn)============

async function checkin() {
    let cookie = $.getdata(CK);
    if (!cookie) {
        saveStatus("none", "未抓取 Cookie");
        throw new Error(`[${SCRIPT_VERSION}] 未配置 Cookie,请先登录 v.qq.com 抓取`);
    }

    // 1) Account/Refresh:用 refresh_token 换新 vusession(vusession 仅 2 小时)
    const vuid = getCookieVal(cookie, "vqq_vuserid") || getCookieVal(cookie, "v_vuserid");
    const vusession = getCookieVal(cookie, "vqq_vusession") || getCookieVal(cookie, "v_vusession");
    const vurefresh = getCookieVal(cookie, "vqq_refresh_token") || getCookieVal(cookie, "v_t_refresh_token");
    $.log(`[检测] 版本=${SCRIPT_VERSION}  vuid=${vuid || "空"}  vusession=${vusession ? "有" : "无"}  refresh_token=${vurefresh ? "有" : "无"}`);
    if (!vurefresh) {
        saveStatus("cookie", "Cookie 缺 refresh_token");
        throw new Error(`[${SCRIPT_VERSION}] cookie 缺 refresh_token,重抓`);
    }

    const body = JSON.stringify({ vuid: Number(vuid) || vuid, vusession: vusession, vurefresh: vurefresh });
    const rf = await req("POST", REFRESH_URL, cookie, body);
    debug(rf, "Account/Refresh");
    const rdata = (rf && (rf.data || rf)) || {};
    const newVusession = rdata.vusession;
    if (!newVusession) {
        saveStatus(rf ? "cookie" : "fail", rf ? "刷新登录态失败" : "请求异常");
        throw new Error(
            `[${SCRIPT_VERSION}] 刷新 vusession 失败: ${rf ? JSON.stringify(rf).slice(0, 180) : "无响应"}\n👉 重进腾讯视频小程序/网页抓 Cookie`
        );
    }
    // 用新 vusession + 新 refresh_token(若返回)更新 cookie;合并 Set-Cookie
    cookie = setCookieVal(cookie, "vqq_vusession", newVusession);
    cookie = setCookieVal(cookie, "v_vusession", newVusession);
    const newRefresh = rdata.vurefresh || rdata.refresh_token;
    if (newRefresh) {
        cookie = setCookieVal(cookie, "vqq_refresh_token", newRefresh);
        cookie = setCookieVal(cookie, "v_t_refresh_token", newRefresh);
    }
    cookie = mergeSetCookie(cookie, rf.headers);
    $.setdata(cookie, CK);
    $.log(`[刷新] 新 vusession 末8=${newVusession.slice(-8)}  refresh_token 滚动=${newRefresh ? "是" : "否"}`);

    // 2) CheckIn 签到
    const res = await req("GET", CHECKIN_URL, cookie, null);
    $.log(`[响应] ${res ? JSON.stringify(res).slice(0, 200) : "无响应"}`);
    const tag = `[${SCRIPT_VERSION}]`;
    if (res && res.ret === 0 && res.check_in_score != null) {
        saveStatus("ok", `+${res.check_in_score} V力值`);
        $.title = "✅ 签到成功";
        $.messages.push(`✅ 签到:+${res.check_in_score} V力值`);
    } else if (res && (res.ret === -2002 || /已签|already/i.test(res.err_msg || ""))) {
        saveStatus("ok", "今日已签到");
        $.title = "✨ 今日已签到";
        $.messages.push("✅ 签到:今日已签到");
    } else if (res && /not login|登录|token|auth|-1009|-10001/i.test(JSON.stringify(res))) {
        saveStatus("cookie", "签到鉴权失败");
        $.title = "🚫 Cookie 已失效";
        $.messages.push(`❌ 签到:鉴权失败(vusession 未被接受)`, `ℹ️ ${tag} ${JSON.stringify(res).slice(0, 160)}`);
    } else {
        saveStatus("fail", res ? `签到失败 ret=${res.ret}${res.err_msg || res.msg ? ` ${res.err_msg || res.msg}` : ""}`.slice(0, 40) : "签到无响应");
        $.title = "❌ 签到失败";
        $.messages.push(`❌ 签到:${res ? "失败" : "无响应"}`, ...(res ? [`ℹ️ ${tag} ${JSON.stringify(res).slice(0, 160)}`] : []));
    }
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === "fail" && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = "cookie";
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata("tenvideo_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("tenvideo_status", keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: "腾讯视频", author: "MaYIHEI", run: "http://1.1.1.1/checkin/tenvideo", open: "https://apps.apple.com/app/id458318329" });
}

// ============ 请求 ============

function req(method, url, cookie, body) {
    return new Promise((resolve) => {
        const headers = {
            Cookie: cookie,
            accept: "application/json, text/plain, */*",
            "accept-language": "zh-CN,zh;q=0.9",
            origin: "https://film.video.qq.com",
            referer: "https://film.video.qq.com/",
            "User-Agent": UA,
        };
        const opts = { url, headers };
        if (method === "POST") {
            headers["content-type"] = "application/json";
            opts.body = body || "{}";
        }
        const fn = method === "POST" ? $.post : $.get;
        fn.call($, opts, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${method} ${url.split("?")[0]}: ${$.toStr(err)}`);
                return resolve(null);
            }
            const out = typeof data === "string" ? safeJSON(data) : data;
            if (out && resp) out.headers = resp.headers; // 把响应头(Set-Cookie)带回去
            resolve(out);
        });
    });
}

function safeJSON(s) {
    try {
        return JSON.parse(s);
    } catch {
        $.log(`[ERROR] 响应解析失败: ${(s || "").slice(0, 200)}`);
        return null;
    }
}

// ============ Cookie 工具 ============

function normalizeCookie(raw) {
    if (!raw) return "";
    const parts = Array.isArray(raw) ? raw : String(raw).split(/\r?\n/);
    return parts
        .map((p) => String(p).replace(/^cookie\s*:\s*/i, "").trim())
        .filter(Boolean)
        .join("; ");
}

function getCookieVal(cookie, name) {
    const m = new RegExp(`(?:^|[;\\s])${name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}=([^;]+)`).exec(cookie || "");
    return m ? m[1] : "";
}

function setCookieVal(cookie, name, value) {
    const re = new RegExp(`(^|;\\s*)${name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}=[^;]*`);
    if (re.test(cookie)) return cookie.replace(re, `$1${name}=${value}`);
    return (cookie ? cookie + "; " : "") + `${name}=${value}`;
}

// 把响应的 Set-Cookie 合并进已存 cookie(refresh_token/access_token 等滚动时跟上)
function mergeSetCookie(cookie, headers) {
    try {
        if (!headers) return cookie;
        const sc = headers["Set-Cookie"] || headers["set-cookie"];
        if (!sc) return cookie;
        const list = Array.isArray(sc) ? sc : String(sc).split(/\n/);
        for (const line of list) {
            const m = /^\s*([^=;\s]+)=([^;]*)/.exec(String(line).replace(/^set-cookie:\s*/i, ""));
            if (m && m[1] && m[2] && !/expires|domain|path|max-age|priority/i.test(m[1])) {
                cookie = setCookieVal(cookie, m[1], m[2]);
            }
        }
    } catch (e) {
        $.log(`[WARN] 合并 Set-Cookie 失败: ${e}`);
    }
    return cookie;
}

function lowerKeys(obj) {
    if (!obj) return {};
    return Object.fromEntries(Object.entries(obj).map(([k, v]) => [k.toLowerCase(), v]));
}

function debug(content, title = "debug") {
    if (($.getdata("tenvideo_debug") || "false") !== "true") return;
    $.log(`\n----- ${title} -----`);
    $.log(typeof content === "string" ? content : $.toStr(content));
    $.log(`----- end -----\n`);
}

// ============ 入口 ============

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    captureAuth();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("tenvideo_clear") || "false")) {
            $.setdata("", CK);
            $.setdata("false", "tenvideo_clear");
            $.messages.push("✅ Cookie 已清除，请重新抓取");
            return;
        }
        await checkin();
    })()
        .catch((e) => {
            $.messages.push(e.message || String(e));
            $.logErr(e);
        })
        .finally(() => {
            if ($.messages.length) $.msg($.name, $.title || "", $.messages.join("\n"));
            $.done();
        });
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// prettier-ignore
function Env(t,e){class s{constructor(t){this.env=t}send(t,e="GET"){t="string"==typeof t?{url:t}:t;let s=this.get;return"POST"===e&&(s=this.post),new Promise((e,a)=>{s.call(this,t,(t,s,r)=>{t?a(t):e(s)})})}get(t){return this.send.call(this.env,t)}post(t){return this.send.call(this.env,t,"POST")}}return new class{constructor(t,e){this.name=t,this.http=new s(this),this.data=null,this.dataFile="box.dat",this.logs=[],this.isMute=!1,this.isNeedRewrite=!1,this.logSeparator="\n",this.encoding="utf-8",this.startTime=(new Date).getTime(),Object.assign(this,e),this.log("",`🔔${this.name}, 开始!`)}getEnv(){return"undefined"!=typeof $environment&&$environment["surge-version"]?"Surge":"undefined"!=typeof $environment&&$environment["stash-version"]?"Stash":"undefined"!=typeof module&&module.exports?"Node.js":"undefined"!=typeof $task?"Quantumult X":"undefined"!=typeof $loon?"Loon":"undefined"!=typeof $rocket?"Shadowrocket":void 0}isNode(){return"Node.js"===this.getEnv()}isQuanX(){return"Quantumult X"===this.getEnv()}isSurge(){return"Surge"===this.getEnv()}isLoon(){return"Loon"===this.getEnv()}isShadowrocket(){return"Shadowrocket"===this.getEnv()}isStash(){return"Stash"===this.getEnv()}toObj(t,e=null){try{return JSON.parse(t)}catch{return e}}toStr(t,e=null){try{return JSON.stringify(t)}catch{return e}}getjson(t,e){let s=e;const a=this.getdata(t);if(a)try{s=JSON.parse(this.getdata(t))}catch{}return s}setjson(t,e){try{return this.setdata(JSON.stringify(t),e)}catch{return!1}}getScript(t){return new Promise(e=>{this.get({url:t},(t,s,a)=>e(a))})}loaddata(){if(!this.isNode())return{};{this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e);if(!s&&!a)return{};{const a=s?t:e;try{return JSON.parse(this.fs.readFileSync(a))}catch(t){return{}}}}}writedata(){if(this.isNode()){this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e),r=JSON.stringify(this.data);s?this.fs.writeFileSync(t,r):a?this.fs.writeFileSync(e,r):this.fs.writeFileSync(t,r)}}getdata(t){return this.getval(t)}setdata(t,e){return this.setval(t,e)}getval(t){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.read(t);case"Quantumult X":return $prefs.valueForKey(t);case"Node.js":return this.data=this.loaddata(),this.data[t];default:return this.data&&this.data[t]||null}}setval(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.write(t,e);case"Quantumult X":return $prefs.setValueForKey(t,e);case"Node.js":return this.data=this.loaddata(),this.data[e]=t,this.writedata(),!0;default:return this.data&&this.data[e]||null}}initGotEnv(t){this.got=this.got?this.got:require("got"),this.cktough=this.cktough?this.cktough:require("tough-cookie"),this.ckjar=this.ckjar?this.ckjar:new this.cktough.CookieJar,t&&(t.headers=t.headers?t.headers:{},void 0===t.headers.Cookie&&void 0===t.cookieJar&&(t.cookieJar=this.ckjar))}get(t,e=(()=>{})){switch(t.headers&&(delete t.headers["Content-Type"],delete t.headers["Content-Length"],delete t.headers["content-type"],delete t.headers["content-length"]),t.params&&(t.url+="?"+this.queryStr(t.params)),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient.get(t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let s=require("iconv-lite");this.initGotEnv(t),this.got(t).on("redirect",(t,e)=>{try{if(t.headers["set-cookie"]){const s=t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString();s&&this.ckjar.setCookieSync(s,null),e.cookieJar=this.ckjar}}catch(t){this.logErr(t)}}).then(t=>{const{statusCode:a,statusCode:r,headers:i,rawBody:o}=t,n=s.decode(o,this.encoding);e(null,{status:a,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:a,response:r}=t;e(a,r,r&&s.decode(r.rawBody,this.encoding))})}}post(t,e=(()=>{})){const s=t.method?t.method.toLocaleLowerCase():"post";switch(t.body&&t.headers&&!t.headers["Content-Type"]&&!t.headers["content-type"]&&(t.headers["content-type"]="application/x-www-form-urlencoded"),t.headers&&(delete t.headers["Content-Length"],delete t.headers["content-length"]),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient[s](t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":t.method=s,this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let a=require("iconv-lite");this.initGotEnv(t);const{url:r,...i}=t;this.got[s](r,i).then(t=>{const{statusCode:s,statusCode:r,headers:i,rawBody:o}=t,n=a.decode(o,this.encoding);e(null,{status:s,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:s,response:r}=t;e(s,r,r&&a.decode(r.rawBody,this.encoding))})}}time(t,e=null){const s=e?new Date(e):new Date;let a={"M+":s.getMonth()+1,"d+":s.getDate(),"H+":s.getHours(),"m+":s.getMinutes(),"s+":s.getSeconds(),"q+":Math.floor((s.getMonth()+3)/3),S:s.getMilliseconds()};/(y+)/.test(t)&&(t=t.replace(RegExp.$1,(s.getFullYear()+"").substr(4-RegExp.$1.length)));for(let e in a)new RegExp("("+e+")").test(t)&&(t=t.replace(RegExp.$1,1==RegExp.$1.length?a[e]:("00"+a[e]).substr((""+a[e]).length)));return t}queryStr(t){let e="";for(const s in t){let a=t[s];null!=a&&""!==a&&("object"==typeof a&&(a=JSON.stringify(a)),e+=`${s}=${a}&`)}return e=e.substring(0,e.length-1),e}msg(e=t,s="",a="",r){const i=t=>{switch(typeof t){case void 0:return t;case"string":switch(this.getEnv()){case"Surge":case"Stash":default:return{url:t};case"Loon":case"Shadowrocket":return t;case"Quantumult X":return{"open-url":t};case"Node.js":return}case"object":switch(this.getEnv()){case"Surge":case"Stash":case"Shadowrocket":default:{let e=t.url||t.openUrl||t["open-url"];return{url:e}}case"Loon":{let e=t.openUrl||t.url||t["open-url"],s=t.mediaUrl||t["media-url"];return{openUrl:e,mediaUrl:s}}case"Quantumult X":{let e=t["open-url"]||t.url||t.openUrl,s=t["media-url"]||t.mediaUrl,a=t["update-pasteboard"]||t.updatePasteboard;return{"open-url":e,"media-url":s,"update-pasteboard":a}}case"Node.js":return}default:return}};if(!this.isMute)switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:$notification.post(e,s,a,i(r));break;case"Quantumult X":$notify(e,s,a,i(r));break;case"Node.js":}if(!this.isMuteLog){let t=["","==============📣系统通知📣=============="];t.push(e),s&&t.push(s),a&&t.push(a),console.log(t.join("\n")),this.logs=this.logs.concat(t)}}log(...t){t.length>0&&(this.logs=[...this.logs,...t]),console.log(t.join(this.logSeparator))}logErr(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:this.log("",`❗️${this.name}, 错误!`,t);break;case"Node.js":this.log("",`❗️${this.name}, 错误!`,t.stack)}}wait(t){return new Promise(e=>setTimeout(e,t))}done(t={}){const e=(new Date).getTime(),s=(e-this.startTime)/1e3;switch(this.log("",`🔔${this.name}, 结束! 🕛 ${s} 秒`),this.log(),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:$done(t);break;case"Node.js":process.exit(1)}}}(t,e)}
}

function script_mihoyo_mihoyo_cookie() {
/**
 * 米游社 · Cookie 抓取
 *
 * 抓取①:打开「米游社」APP → 进「我的」页,抓游戏角色列表(http-response)
 * 抓取②:进任意游戏签到页手动签一次,抓签到所需 Cookie
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 */

const $ = new Env("米游社 [Cookie]");

const KEY_STOKEN_COOKIE   = 'mhy_stoken_cookie';     // 仅作记录用,主脚本不再依赖
const KEY_GAME_ROLES      = 'mhy_game_roles';        // 角色列表 (从 stoken 接口响应抠出来)
const KEY_WEB_COOKIE      = 'mhy_web_cookie';
const KEY_WEB_HEADERS     = 'mhy_web_headers';

(function main() {
    if (!$request) {
        $.log('[ERROR] 该脚本仅作为 http-request 重写脚本运行');
        $.done();
        return;
    }
    if ($request.method === 'OPTIONS') {
        $.done();
        return;
    }

    const url = $request.url;
    const headers = $request.headers || {};
    const cookie = headers.Cookie || headers.cookie || '';

    // 抓取 1: 从 getUserGameRolesByStoken 响应里抠出角色列表
    // 注意: 这里需要 http-response 模式 (requires-body=true),$response 可用
    if (/api-takumi\.miyoushe\.com\/binding\/api\/getUserGameRolesByStoken/.test(url)) {
        try {
            if (!$response || !$response.body) {
                $.log('[WARN] stoken 接口没有响应体,可能 Loon 没开 requires-body');
                $.done(); return;
            }
            const data = JSON.parse($response.body);
            if (data.retcode !== 0 || !data.data || !Array.isArray(data.data.list)) {
                $.log(`[WARN] stoken 接口响应不正常: retcode=${data.retcode}`);
                $.done(); return;
            }
            const roles = data.data.list.map(x => ({
                game_biz: x.game_biz,
                region: x.region,
                game_uid: x.game_uid,
                nickname: x.nickname,
                region_name: x.region_name,
            }));
            $.setdata(JSON.stringify(roles), KEY_GAME_ROLES);
            $.setdata(cookie, KEY_STOKEN_COOKIE);  // 仍存一份,供调试参考
            $.log(`[INFO] 角色列表已存: ${roles.length} 个角色`);
            roles.forEach(r => $.log(`  ${r.game_biz} ${r.nickname} (${r.game_uid})`));
            notify();
        } catch (e) { $.log('[ERROR] stoken 响应解析失败: ' + e); }
        $.done(); return;
    }

    // 抓取 2: web 签到 cookie + headers
    // 米哈游已不再把 cookie_token 放进「请求 Cookie」,改为在 luna 接口的「响应 Set-Cookie」里下发,
    // 所以这里从 $response 的 Set-Cookie 抠 cookie_token_v2 + account_mid_v2 + account_id_v2 拼成 web cookie。
    if (/api-takumi\.mihoyo\.com\/event\/luna\/(?:[a-z0-9]+\/)?(info|home|sign)(?:[/?]|$)/.test(url)) {
        try {
            const setCookie = readSetCookie($response && $response.headers);
            const want = ['cookie_token_v2', 'account_mid_v2', 'account_id_v2'];
            const parts = [];
            for (const name of want) {
                const m = setCookie.match(new RegExp(name + '=([^;]+)'));
                if (m) parts.push(name + '=' + m[1].trim());
            }
            if (parts.length < want.length) {
                $.log(`[WARN] Set-Cookie 缺字段,只拿到 ${parts.length}/${want.length},跳过(进游戏签到页等几秒再试)`);
                $.done(); return;
            }
            const ckChanged = ((($.getdata(KEY_WEB_COOKIE) || '').match(/cookie_token_v2=([^;]+)/) || [])[1]) !== (parts.join('; ').match(/cookie_token_v2=([^;]+)/) || [])[1];
            $.setdata(parts.join('; '), KEY_WEB_COOKIE);
            if (ckChanged) $.setdata(String(Date.now()), 'mihoyo_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
            $.setdata(JSON.stringify(headers), KEY_WEB_HEADERS);  // header 模板(DS / x-rpc-* / UA)仍从请求头取
            $.setdata('', 'mihoyo_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
            $.log(`[INFO] web cookie 已存: ${parts.length}字段 headers ${Object.keys(headers).length}个`);
            notify();
        } catch (e) { $.log('[ERROR] web cookie: ' + e); }
        $.done(); return;
    }

    $.done();
})();

// Set-Cookie 在不同核心里 header 名大小写不定、值可能是字符串或数组,统一拼成一段字符串
function readSetCookie(respHeaders) {
    if (!respHeaders) return '';
    let out = '';
    for (const k in respHeaders) {
        if (k.toLowerCase() === 'set-cookie') {
            const v = respHeaders[k];
            out += (Array.isArray(v) ? v.join('; ') : v) + '; ';
        }
    }
    return out;
}

function notify() {
    const has1 = !!$.getdata(KEY_GAME_ROLES);
    const has2 = !!$.getdata(KEY_WEB_COOKIE);
    const status = `${has1 ? '✅' : '⏳'}角色 ${has2 ? '✅' : '⏳'}签到`;

    let next = '';
    if (!has1) next = '\n👉 米游社 APP → 我的';
    else if (!has2) next = '\n👉 进任一游戏签到页面手动签到';
    else next = '\n✨ 全部就绪,可关闭本脚本';

    $.msg('米游社 Cookie', status, next);
}


// @Chavy minimal Env
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_qqmusic_qqmusic() {
/**
 * QQ 音乐 · 绿钻成长值 + 金币中心签到与每日任务
 *
 * 抓取:打开 QQ 音乐 →「我的 / 会员 / 每日签到」或「金币中心 / 每日签到」,抓 Cookie
 * 签到:cron 自动续期后完成两套签到,并领取已完成的每日任务奖励
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = u6.y.qq.com
 * [Script]
 * request if ${url} ~= /^https:\/\/u6\.y\.qq\.com\/cgi-bin\/musics\.fcg\?.*(EveryDaySignLvzScore|GetSignInSummary)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js") with tag="QQ音乐 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png", requires_body=true
 * cron "0 30 7 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js") with tag="QQ音乐每日任务", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png"
 * cron "0 * 9-10 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js") with tag="QQ音乐定时金币", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png"
 * cron "0 5 0,8,12,16,20,22 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js") with tag="QQ音乐红包雨", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = u6.y.qq.com
 * [Script]
 * QQ音乐 Cookie = type=http-request,pattern=^https:\/\/u6\.y\.qq\.com\/cgi-bin\/musics\.fcg\?.*(EveryDaySignLvzScore|GetSignInSummary),requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png
 * QQ音乐每日任务 = type=cron,cronexp=30 7 * * *,timeout=1200,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png
 * QQ音乐定时金币 = type=cron,cronexp=* 9-10 * * *,timeout=1200,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png
 * QQ音乐红包雨 = type=cron,cronexp=5 0,8,12,16,20,22 * * *,timeout=1200,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = u6.y.qq.com
 * [rewrite_local]
 * ^https:\/\/u6\.y\.qq\.com\/cgi-bin\/musics\.fcg\?.*(EveryDaySignLvzScore|GetSignInSummary) url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js
 * [task_local]
 * 30 7 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js, tag=QQ音乐每日任务, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png, enabled=true
 * * 9-10 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js, tag=QQ音乐定时金币, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png, enabled=true
 * 5 0,8,12,16,20,22 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js, tag=QQ音乐红包雨, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/qqmusic.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: QQ音乐每日任务
 *       cron: '30 7 * * *'
 *       timeout: 1200
 *     - name: QQ音乐定时金币
 *       cron: '* 9-10 * * *'
 *       timeout: 1200
 *     - name: QQ音乐红包雨
 *       cron: '5 0,8,12,16,20,22 * * *'
 *       timeout: 1200
 * http:
 *   mitm:
 *     - "u6.y.qq.com"
 *   script:
 *     - match: ^https:\/\/u6\.y\.qq\.com\/cgi-bin\/musics\.fcg\?.*(EveryDaySignLvzScore|GetSignInSummary)
 *       name: QQ音乐 Cookie
 *       type: request
 *       require-body: true
 * script-providers:
 *   QQ音乐每日任务:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js
 *     interval: 86400
 *   QQ音乐定时金币:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js
 *     interval: 86400
 *   QQ音乐红包雨:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/qqmusic/qqmusic.js
 *     interval: 86400
 */

const $ = new Env("QQ音乐");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 qqmusic_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("qqmusic_detail"), st = get("qqmusic_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "qqmusic_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = "qqmusic_data"; // { uin, authst, refresh_key, login_type, coin_act_id, coin_scene_id, ts }
const RUN_STATE_KEY = "qqmusic_run_state"; // 当日流程、定时任务批次和红包雨时段防重复
// 签到走小程序免签名通道:解包 wxada7aab80ba27074 发现所有 CGI 都用
// musicu.fcg + comm.authst(musickey) 鉴权,无私有 sign / 无 g_tk / 无 cookie。
// 实测 App 抓的 qm_keyst 直接当 authst 即可(跨通道通用)。
const API_URL = "https://u.y.qq.com/cgi-bin/musicu.fcg";
const APP_API_URL = "https://u6.y.qq.com/cgi-bin/musics.fcg";
const MINA_APPID = "wxada7aab80ba27074"; // QQ 音乐微信小程序 appid(comm.appid)
const COIN_SIGN_ACT_ID = "Z25hHGi"; // 金币签到活动,抓到新值时自动覆盖
const COIN_SIGN_SCENE_ID = "2";
const DAILY_TASK_ACT_ID = "Z1NRf2o";
const LOTTERY_SIGN_ACT_ID = "Z156KEu";
const COIN_LOTTERY_PLAY_ID = "PR-Lottery-20240408-33489273491";
const RED_PACKET_RAIN_KEY = "1joIuy";
const TIMER_TASK_MODULE_ID = "ZGp4ja";
const AUDIOBOOK_CATEGORY_ID = "42800344";
const AUDIOBOOK_CANDIDATES = [93654004];
const PLAYLIST_CANDIDATES = [9611383852];
const SINGER_CANDIDATES = ["0039zms40xSD5K"];
const UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) MicroMessenger/8.0 miniProgram";
$.is_debug = ($.isNode() ? process.env.IS_DEBUG : $.getdata("qqmusic_debug")) || "false";
$.messages = [];

// ============ 抓取 ============

// 会员签到页或金币签到页触发。Cookie 提取长期登录材料,金币页 body 额外提取动态活动 ID。
function getCookie() {
    try {
        const headers = lowerKeys($request.headers);
        // HTTP/2 下 QQ 音乐发多个独立 cookie: 头,代理合并时常残留 "cookie:" 脏前缀,要拼回标准串
        const cookie = normalizeCookie(headers["cookie"]);

        const authst = (/qm_keyst=([^;]+)/.exec(cookie) || [])[1] || "";
        const uin = (/\buin=o?(\d+)/.exec(cookie) || [])[1] || "";
        // refresh_key 是长期不变的续期凭据,cron 靠它换新 musickey(详见 refreshKey)
        const refresh_key = (/refresh_key=([^;]+)/.exec(cookie) || [])[1] || "";
        // tmeLoginType 区分登录方式(2=QQ / 1=微信),续期 comm 要带对
        const login_type = (/tmeLoginType=([^;]+)/.exec(cookie) || [])[1] || "1";
        if (!authst || !uin) {
            const miss = [!authst && "qm_keyst", !uin && "uin"].filter(Boolean).join("、");
            $.log(`[WARN] Cookie 缺 ${miss},跳过 (tmeLoginType=${login_type})`);
            $.msg($.name, "⚠️ QQ音乐 Cookie 未获取", `请求里缺 ${miss}(登录方式 tmeLoginType=${login_type}),确认 App 已登录后重进页面;仍不行请截图反馈`);
            return;
        }
        if (!refresh_key) {
            $.log("[WARN] Cookie 缺 refresh_key,将无法自动续期(只能撑 ~3 天)");
        }

        const old = $.getjson(CK_KEY, {}) || {};
        const coin = getCoinSignConfig($request.body);
        const saved = {
            ...old,
            uin,
            authst,
            refresh_key: refresh_key || old.refresh_key || "",
            login_type,
            coin_act_id: coin.actID || old.coin_act_id || "",
            coin_scene_id: coin.sceneID || old.coin_scene_id || "",
            ts: Date.now(),
        };
        const ckChanged = (old.refresh_key || old.authst) !== (refresh_key || authst);
        $.setjson(saved, CK_KEY);
        if (ckChanged) $.setdata(String(Date.now()), "qqmusic_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        $.setdata("", "qqmusic_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        $.msg($.name, "✅ QQ音乐 Cookie 获取成功", "可关闭抓包,主脚本会自动续期并签到");
        $.log(`[INFO] 已保存 (loginType=${login_type}, refresh_key=${saved.refresh_key ? "有" : "无"}, 金币活动${saved.coin_act_id ? "已识别" : "用默认值"})`);
    } catch (e) {
        $.log(`[ERROR] 抓取异常: ${e}`);
    }
}

// ============ 签到 ============

async function checkin() {
    const snap = $.getjson(CK_KEY, null);
    if (!snap || !snap.authst || !snap.uin) {
        saveStatus("none", "未抓取 Cookie");
        $.messages.push(
            "🚫 未抓到 Cookie\n" +
            "👉 打开 QQ 音乐 →「我的 / 会员 / 每日签到」或「金币中心 / 每日签到」一次"
        );
        return;
    }

    const uin = String(snap.uin).replace(/^0+/, "") || String(snap.uin);
    const now = new Date();
    const runState = getRunState(now);
    const activityEnabled = !taskOff("qqmusic_task_activity");
    const dailyPending = !runState.dailyAttempted && isDailyFlowDue(now);
    const timedSources = activityEnabled && isTimerWindow(now) ? getDueTimedSources(runState, now) : [];
    const timerPending = timedSources.length > 0;
    const redPacketSlot = getRedPacketSlot(now);
    const redPacketPending = activityEnabled && redPacketSlot && !runState.redPacketSlots.includes(redPacketSlot);

    if (!dailyPending && !timerPending && !redPacketPending) {
        $.log("[INFO] 当前批次已处理或无对应任务,跳过网络请求");
        return;
    }

    // 每日流程先落本地锁,避免重复 cron 或并发运行反复提交写请求。
    if (dailyPending) {
        runState.dailyAttempted = true;
        saveRunState(runState);
        await refreshKey(snap, uin);
        await checkLvzScore(snap, uin);
        await checkCoinSignIn(snap, uin);
        await claimDailyTaskRewards(snap, uin);
        if (activityEnabled) {
            await checkLotterySignIn(snap, uin);
            await drawCoinLottery(snap, uin);
        }
    }

    if (timerPending) {
        const lockUntil = Date.now() + 10 * 60 * 1000;
        for (const source of timedSources) runState.timerSources[source].nextAt = lockUntil;
        saveRunState(runState);
        const coinsBefore = $.coinGain || 0;
        await claimTimedTaskRewards(snap, uin, runState, timedSources);
        if (($.coinGain || 0) > coinsBefore) runState.gain.timed = (runState.gain.timed || 0) + 1;
        saveRunState(runState);
    }

    if (redPacketPending) {
        runState.redPacketSlots.push(redPacketSlot);
        saveRunState(runState);
        await runRedPacketRain(snap, uin);
        if ($.rainDone) runState.gain.rain = (runState.gain.rain || 0) + $.rainDone;
    }

    // 汇总里显示当天累计:绿钻 + 每日任务、定时金币、红包雨拿到的金币;每日流程没成功时不写
    if ($.lvzText) runState.gain.lvz = $.lvzText;
    runState.gain.coins = (runState.gain.coins || 0) + ($.coinGain || 0);
    saveRunState(runState);
    const g = runState.gain;
    const times = [g.timed && `定时 ${g.timed} 次`, g.rain && `红包雨 ${g.rain} 次`].filter(Boolean).join(" · ");
    if (g.lvz) saveStatus("ok", `${g.lvz}${g.coins ? ` · 金币 +${g.coins}` : ""}${times ? `(${times})` : ""}`);
}

async function checkLvzScore(snap, uin) {
    const body = {
        comm: makeComm(snap, uin),
        req_0: {
            module: "music.lvz.MuFest13TaskSvr",
            method: "EveryDaySignLvzScore",
            param: { Uin: uin, Cmd: "get" }, // Cmd:get 即领取(实测会真签)
        },
    };

    const res = await post(API_URL, JSON.stringify(body));
    debug(res, "EveryDaySignLvzScore");

    if (!res) {
        saveStatus("fail", "绿钻成长值签到无响应");
        $.messages.push("❌ 绿钻成长值签到无响应(详情见日志)");
        return;
    }
    const r0 = res.req_0 || {};
    const data = r0.data || {};

    // 外层鉴权失败(authst 失效)→ code!=0,需重抓
    if (res.code !== 0 || (r0.code !== 0 && r0.code !== undefined && data.Ret === undefined)) {
        saveStatus("cookie", `登录态失效 (code=${res.code}, req_0.code=${r0.code})`);
        $.messages.push(
            `❌ 绿钻成长值签到失败 (code=${res.code}, req_0.code=${r0.code})\n` +
            "续期可能也失败(refresh_key 失效或离线 >3 天),请重进「每日签到」页重抓"
        );
        $.log(`[DEBUG] 响应前300: ${$.toStr(res).slice(0, 300)}`);
        return;
    }

    // 每日流程以绿钻签到的鉴权结果代表 Cookie 状态;定时任务/红包雨不改写
    const lvzScore = data.Ret === 0 ? (data.Info && data.Info.Score) || 0 : 0;
    $.lvzText = lvzScore ? `绿钻 +${lvzScore}` : "绿钻已签";
    saveStatus("ok", $.lvzText);
    if (data.Ret === 0) {
        const score = lvzScore;
        $.messages.push(`✅ 绿钻成长值签到成功${score ? `: 今日 +${score}` : ""}`);
    } else if (data.Ret === 20019 || /已.*领取|已签|重复/.test(data.Msg || "")) {
        $.messages.push(`✨ 绿钻成长值今日已签到${data.Msg ? `(${data.Msg})` : ""}`);
    } else {
        $.messages.push(`⚠️ 绿钻成长值已处理 (Ret=${data.Ret})${data.Msg ? `: ${data.Msg}` : ""}`);
        $.log(`[DEBUG] 响应前300: ${$.toStr(res).slice(0, 300)}`);
    }
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === "fail" && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = "cookie";
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata("qqmusic_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("qqmusic_status", keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: "QQ音乐", author: "MaYIHEI", open: "https://apps.apple.com/app/id414603431" });
}

async function checkCoinSignIn(snap, uin) {
    const actID = snap.coin_act_id || COIN_SIGN_ACT_ID;
    const sceneID = snap.coin_scene_id || COIN_SIGN_SCENE_ID;
    let state = await getCoinSignState(snap, uin, actID, sceneID);
    if (!state) return;

    let signedNow = false;
    if (!state.info.IsSignIn) {
        const signRes = await post(API_URL, JSON.stringify({
            comm: makeComm(snap, uin),
            req_0: {
                module: "music.actCenter.ActCenterSignNewSvr",
                method: "SignIn",
                param: { ActID: actID, ScenesID: sceneID },
            },
        }));
        debug(signRes, "Coin SignIn");
        const signReq = signRes && signRes.req_0;
        const signData = signReq && signReq.data;
        if (!signRes || signRes.code !== 0 || !signReq || signReq.code !== 0 || !signData || signData.retCode !== 0 || !signData.Info || !signData.Info.IsSignIn) {
            const code = signReq ? signReq.code : "?";
            const ret = signData ? signData.retCode : "?";
            $.messages.push(`❌ 金币中心签到失败 (code=${code}, ret=${ret})`);
            $.log(`[DEBUG] 金币签到响应前300: ${$.toStr(signRes).slice(0, 300)}`);
            return;
        }
        signedNow = true;
        state = await getCoinSignState(snap, uin, actID, sceneID);
        if (!state) return;
    }

    const day = Number(state.info.ContinueSignInCount || 0);
    const taskMap = state.taskList || {};
    const task = Object.values(taskMap).find((item) => item && item.State === 2) || taskMap[String(day)];
    const reward = formatCoinReward(task);

    if (task && task.State === 2) {
        const awardRes = await post(API_URL, JSON.stringify({
            comm: makeComm(snap, uin),
            req_0: {
                module: "music.actCenter.ActCenterSignNewSvr",
                method: "AwardPrize",
                param: { ActID: actID, TaskID: task.ID },
            },
        }));
        debug(awardRes, "Coin AwardPrize");
        const awardReq = awardRes && awardRes.req_0;
        const awardData = awardReq && awardReq.data;
        if (awardRes && awardRes.code === 0 && awardReq && awardReq.code === 0 && awardData && (awardData.retCode === 0 || awardData.retCode === 100004)) {
            $.messages.push(`${signedNow ? "✅ 金币中心签到成功" : "✅ 金币中心奖励已领取"}${reward}`);
            const prize = Array.isArray(task.PrizeList) ? task.PrizeList[0] : null;
            if (prize && !prize.Name) $.coinGain = ($.coinGain || 0) + Number(prize.Value || 0);
        } else {
            const code = awardReq ? awardReq.code : "?";
            const ret = awardData ? awardData.retCode : "?";
            $.messages.push(`⚠️ 金币中心已签到,领奖失败 (code=${code}, ret=${ret})`);
            $.log(`[DEBUG] 金币领奖响应前300: ${$.toStr(awardRes).slice(0, 300)}`);
        }
    } else if (state.info.IsSignIn) {
        $.messages.push(`✨ 金币中心今日已签到${reward}`);
    } else {
        $.messages.push("⚠️ 金币中心签到状态未确认(详情见日志)");
    }
}

async function getCoinSignState(snap, uin, actID, sceneID) {
    const res = await post(API_URL, JSON.stringify({
        comm: makeComm(snap, uin),
        req_0: {
            module: "music.actCenter.ActCenterSignNewSvr",
            method: "GetSignInSummary",
            param: { ActID: actID },
        },
        req_1: {
            module: "music.actCenter.ActCenterSignNewSvr",
            method: "GetSignInTaskList",
            param: { ActID: actID, ScenesID: sceneID },
        },
    }));
    debug(res, "Coin Sign State");
    const summary = res && res.req_0;
    const tasks = res && res.req_1;
    const summaryData = summary && summary.data;
    const taskData = tasks && tasks.data;
    if (!res || res.code !== 0 || !summary || summary.code !== 0 || !tasks || tasks.code !== 0 || !summaryData || summaryData.retCode !== 0 || !taskData || taskData.retCode !== 0) {
        $.messages.push(`❌ 金币中心状态查询失败 (summary=${summary ? summary.code : "?"}, tasks=${tasks ? tasks.code : "?"})`);
        $.log(`[DEBUG] 金币状态响应前300: ${$.toStr(res).slice(0, 300)}`);
        return null;
    }
    return {
        info: taskData.Info || summaryData.Info || {},
        taskList: (((taskData.TaskListInfo || {}).TaskList || {}).ContinueTaskList) || {},
    };
}

function makeComm(snap, uin) {
    return {
        uin: Number(uin),
        authst: snap.authst,
        mina: 1,
        appid: MINA_APPID,
        ct: 29,
        cv: 0,
        format: "json",
    };
}

function formatCoinReward(task) {
    const prize = task && Array.isArray(task.PrizeList) ? task.PrizeList[0] : null;
    if (!prize) return "";
    if (prize.Name) return ` (${prize.Name})`;
    if (prize.Value) return ` (+${prize.Value} 金币)`;
    return "";
}

async function checkLotterySignIn(snap, uin) {
    let state = await getLotterySignState(snap, uin);
    if (!state) return;

    let signedNow = false;
    if (!state.info.IsSignIn) {
        const signRes = await appPost(snap, uin, "SignIn", {
            comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
            req_0: {
                module: "music.actCenter.ActCenterSignNewSvr",
                method: "SignIn",
                param: { ActID: LOTTERY_SIGN_ACT_ID },
            },
        });
        debug(signRes, "Lottery SignIn");
        if (!appRequestSucceeded(signRes)) {
            $.log("[WARN] 金币抽奖签到失败,跳过附属签到");
            return;
        }
        signedNow = true;
        state = await getLotterySignState(snap, uin);
        if (!state) return;
    }

    const task = Object.values(state.taskList || {}).find((item) => item && item.State === 2);
    if (task) {
        const awardRes = await appPost(snap, uin, "AwardPrize", {
            comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
            req_0: {
                module: "music.actCenter.ActCenterSignNewSvr",
                method: "AwardPrize",
                param: { ActID: LOTTERY_SIGN_ACT_ID, TaskID: task.ID },
            },
        });
        debug(awardRes, "Lottery Sign Award");
        if (appRequestSucceeded(awardRes)) {
            $.messages.push(`✅ 金币抽奖签到${formatCoinReward(task)}`);
        } else {
            $.log("[WARN] 金币抽奖签到已完成,领奖失败");
        }
    } else if (signedNow) {
        $.messages.push("✅ 金币抽奖签到已完成");
    }
}

async function getLotterySignState(snap, uin) {
    const res = await appPost(snap, uin, "GetSignInSummary", {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
        req_0: {
            module: "music.actCenter.ActCenterSignNewSvr",
            method: "GetSignInSummary",
            param: { ActID: LOTTERY_SIGN_ACT_ID },
        },
        req_1: {
            module: "music.actCenter.ActCenterSignNewSvr",
            method: "GetSignInTaskList",
            param: { ActID: LOTTERY_SIGN_ACT_ID },
        },
    });
    debug(res, "Lottery Sign State");
    if (!appRequestSucceeded(res, "req_0") || !appRequestSucceeded(res, "req_1")) return null;
    const summaryData = res.req_0.data || {};
    const taskData = res.req_1.data || {};
    return {
        info: taskData.Info || summaryData.Info || {},
        taskList: (((taskData.TaskListInfo || {}).TaskList || {}).ContinueTaskList) || {},
    };
}

async function drawCoinLottery(snap, uin) {
    const query = () => appPost(snap, uin, "GetCoinUserInfo", {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
        req_0: {
            module: "music.actCenter.CoinLotterySvr",
            method: "GetCoinUserInfo",
            param: { Param: 1, Playid: COIN_LOTTERY_PLAY_ID },
        },
    });
    const infoRes = await query();
    debug(infoRes, "Coin Lottery Info");
    if (!appRequestSucceeded(infoRes)) return;

    const remain = Number(findFirstValue(infoRes.req_0.data, ["lotteryRemain"]) || 0);
    if (remain <= 0) return;

    const gifts = [];
    for (let i = 0; i < Math.min(remain, 10); i++) {
        const drawRes = await appPost(snap, uin, "UserCoinLottery", {
            comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
            req_0: {
                module: "music.actCenter.CoinLotterySvr",
                method: "UserCoinLottery",
                param: { Param: 1, Playid: COIN_LOTTERY_PLAY_ID },
            },
        });
        debug(drawRes, `Coin Lottery ${i + 1}`);
        if (!appRequestSucceeded(drawRes)) break;
        gifts.push(formatLotteryGift(drawRes.req_0.data));
        await $.wait(350);
    }
    if (gifts.length) $.messages.push(`✅ 金币抽奖 ${gifts.length} 次: ${gifts.join("、")}`);
}

async function runRedPacketRain(snap, uin) {
    const stateRes = await appPost(snap, uin, "Raining", {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
        req_0: {
            module: "music.actCenter.RedPacketRainSvr",
            method: "Raining",
            param: { RainKey: RED_PACKET_RAIN_KEY },
        },
    });
    debug(stateRes, "Red Packet Rain State");
    if (!redPacketRequestSucceeded(stateRes)) return;
    const restChance = readRedPacketRestChance(stateRes.req_0.data);
    if (restChance <= 0) return;

    let completed = 0;
    let coins = 0;
    for (let i = 0; i < Math.min(restChance, 6); i++) {
        const chanceRes = await appPost(snap, uin, "IncrChance", {
            comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
            req_0: {
                module: "music.actCenter.RedPacketRainSvr",
                method: "IncrChance",
                param: { RainKey: RED_PACKET_RAIN_KEY, IncrType: 2 },
            },
        });
        debug(chanceRes, `Red Packet Chance ${i + 1}`);
        if (!redPacketRequestSucceeded(chanceRes)) break;
        await $.wait(800);

        const drawRes = await appPost(snap, uin, "DrawPrizes", {
            comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
            req_0: {
                module: "music.actCenter.RedPacketRainSvr",
                method: "DrawPrizes",
                param: { RainKey: RED_PACKET_RAIN_KEY, HitNum: 10, HitStreakNum: 0 },
            },
        });
        debug(drawRes, `Red Packet Draw ${i + 1}`);
        if (!redPacketRequestSucceeded(drawRes)) break;
        completed++;
        coins += Number(findFirstValue(drawRes.req_0.data, ["awardValue", "RewardGold", "rewardGold", "coinNum", "coin"]) || 0);
    }
    if (completed) $.messages.push(`✅ 红包雨 ${completed} 次${coins ? `: +${coins} 金币` : ""}`);
    $.coinGain = ($.coinGain || 0) + coins;
    $.rainDone = completed;
}

async function claimDailyTaskRewards(snap, uin) {
    let tasks = await getDailyTasks(snap, uin, true);
    if (!tasks) return;

    const cleanups = [];
    try {
        const quizTask = findDailyTask(tasks, (task) => task.ID === "Zff1WO" || /皇宫身份/.test(task.Name || ""));
        if (quizTask && quizTask.State === 1 && !taskOff("qqmusic_task_activity")) {
            if (await reportDailyTaskAction(snap, uin, quizTask)) {
                tasks = await refreshTasksAfterAction(tasks, quizTask, snap, uin);
            }
        }

        const moneyTreeTask = findDailyTask(tasks, (task) => task.ID === "5E9TC" || /摇钱树/.test(task.Name || ""));
        if (moneyTreeTask && moneyTreeTask.State === 1 && !taskOff("qqmusic_task_activity")) {
            if (await reportDailyTaskAction(snap, uin, moneyTreeTask)) {
                tasks = await refreshTasksAfterAction(tasks, moneyTreeTask, snap, uin);
            }
        }

        if (!taskOff("qqmusic_task_favorite")) {
            const favoriteSongTask = findDailyTask(tasks, (task) => task.ID === "Z1mKlEI" || task.TaskActTypID === "2tuNRp" || Number(task.Type) === 8);
            if (favoriteSongTask && favoriteSongTask.State === 1) {
                const song = await addTemporarySongFavorite(snap, uin);
                if (song) {
                    cleanups.push({
                        name: "临时收藏歌曲",
                        run: () => updateFavoriteSong(snap, uin, "DelSonglist", song),
                        warning: "请到“我喜欢”检查最新一首",
                    });
                    tasks = await refreshTasksAfterAction(tasks, favoriteSongTask, snap, uin);
                    if (!taskReachedReady(tasks, favoriteSongTask)) {
                        $.messages.push("⚠️ 收藏歌曲任务状态未更新;已恢复本次临时收藏");
                    }
                }
            }

            const favoritePlaylistTask = findDailyTask(tasks, (task) => task.ID === "ZBiJs9" || Number(task.Type) === 9);
            if (favoritePlaylistTask && favoritePlaylistTask.State === 1) {
                const playlist = await addTemporaryPlaylistFavorite(snap, uin);
                if (playlist) {
                    cleanups.push({
                        name: "临时收藏歌单",
                        run: () => updateFavoritePlaylist(snap, uin, false, playlist),
                        warning: "请到收藏歌单中检查",
                    });
                    tasks = await refreshTasksAfterAction(tasks, favoritePlaylistTask, snap, uin);
                    // App 原生收藏使用 JCE 通道。JSON 通道若只改变收藏状态而未记任务，
                    // 再走活动中心的正式进度上报接口，由服务端决定是否接受。
                    if (!taskReachedReady(tasks, favoritePlaylistTask) &&
                        await reportDailyTaskAction(snap, uin, favoritePlaylistTask)) {
                        tasks = await refreshTasksAfterAction(tasks, favoritePlaylistTask, snap, uin);
                    }
                    if (!taskReachedReady(tasks, favoritePlaylistTask)) {
                        $.messages.push("⚠️ 收藏歌单任务状态未更新;已恢复本次临时收藏");
                    }
                }
            }

            const favoriteAudiobookTask = findDailyTask(tasks, (task) => task.ID === "Z5bnvq" || task.TaskActTypID === "CeYSX" || Number(task.Type) === 36);
            if (favoriteAudiobookTask && favoriteAudiobookTask.State === 1) {
                const audiobook = await addTemporaryAudiobookFavorite(snap, uin);
                if (audiobook) {
                    cleanups.push({
                        name: "临时收藏有声书",
                        run: () => updateFavoriteAudiobook(snap, uin, false, audiobook),
                        warning: "请到收藏的有声书中检查",
                    });
                    tasks = await refreshTasksAfterAction(tasks, favoriteAudiobookTask, snap, uin);
                }
            }

            const followSingerTask = findDailyTask(tasks, (task) => task.ID === "2wgcMV" || Number(task.Type) === 13);
            if (followSingerTask && followSingerTask.State === 1) {
                const singer = await addTemporarySingerFollow(snap, uin);
                if (singer) {
                    cleanups.push({
                        name: "临时关注歌手",
                        run: () => updateSingerFollow(snap, uin, false, singer),
                        warning: "请到关注歌手中检查",
                    });
                    tasks = await refreshTasksAfterAction(tasks, followSingerTask, snap, uin);
                }
            }
        }

        await claimReadyTaskRewards(tasks.filter((task) => !isTimedFloorTask(task)), snap, uin);
    } finally {
        for (const cleanup of cleanups.reverse()) {
            const removed = await cleanup.run();
            if (!removed) $.messages.push(`⚠️ ${cleanup.name}清理失败,${cleanup.warning}`);
        }
    }
}

async function claimTimedTaskRewards(snap, uin, runState, sources) {
    for (const source of sources) {
        const queried = source === "floor"
            ? await queryDailyTasks(snap, uin, "18NtBy", [193], false)
            : await getTimerTasks(snap, uin);
        const timedTasks = uniqueTasks((queried || []).filter((task) => source !== "floor" || isTimedFloorTask(task)));
        const sourceState = runState.timerSources[source];
        if (!timedTasks.length) {
            sourceState.done = true;
            sourceState.nextAt = 0;
            $.log(`[INFO] ${timedSourceName(source)}未下发任务或查询失败,当天停止查询`);
            continue;
        }

        await claimReadyTaskRewards(timedTasks, snap, uin);
        sourceState.done = timedTasks.every(isTaskFinishedForDay);
        sourceState.nextAt = sourceState.done ? 0 : getNextTimedCheckAt(timedTasks);
    }
}

async function claimReadyTaskRewards(tasks, snap, uin) {
    const ready = tasks.filter((task) =>
        task &&
        task.State === 2 &&
        Array.isArray(task.PrizeList) &&
        task.PrizeList.some((prize) => prize && Number(prize.Type) === 12 && Number(prize.Value || 0) > 0)
    );
    const claimed = [];
    for (const task of ready) {
        const awardBody = {
            comm: makeAppComm(snap, uin, 23, 0, "DevopsBase"),
            req_0: {
                module: "music.activeCenter.ActTaskNewSvr",
                method: "AwardTaskPrize",
                param: { actID: task._actID, TaskID: task.ID },
            },
        };
        const awardRes = await appPost(snap, uin, "AwardTaskPrize", awardBody);
        debug(awardRes, `Award ${task.ID}`);
        const awardReq = awardRes && awardRes.req_0;
        const awardData = awardReq && awardReq.data;
        if (awardRes && awardRes.code === 0 && awardReq && awardReq.code === 0 && awardData && awardData.retCode === 0) {
            const value = Number(awardData.awardValue || 0);
            $.coinGain = ($.coinGain || 0) + value;
            claimed.push(`${task.Name || task.ID}${value ? ` +${value}` : ""}`);
            if (awardData.taskStatusInfo && typeof awardData.taskStatusInfo === "object") {
                Object.assign(task, awardData.taskStatusInfo);
            }
        } else {
            $.log(`[WARN] 每日任务领奖失败 (${task.Name || task.ID}, code=${awardReq ? awardReq.code : "?"}, ret=${awardData ? awardData.retCode : "?"})`);
        }
    }
    if (claimed.length) $.messages.push(`✅ 每日任务领奖: ${claimed.join("、")}`);
}

async function reportDailyTaskAction(snap, uin, task) {
    const body = {
        comm: makeAppComm(snap, uin, 23, 0, "DevopsBase"),
        req_0: {
            module: "music.activeCenter.ActTaskNewSvr",
            method: "TaskActDataReport",
            param: { actID: task._actID || DAILY_TASK_ACT_ID, taskID: task.ID, actData: 1 },
        },
    };
    const res = await appPost(snap, uin, "TaskActDataReport", body);
    debug(res, `Task Action ${task.ID}`);
    return appRequestSucceeded(res);
}

async function refreshTasksAfterAction(tasks, target, snap, uin) {
    let refreshed = tasks;
    for (let attempt = 0; attempt < 4; attempt++) {
        await $.wait(1500);
        refreshed = await getDailyTasks(snap, uin, false) || refreshed;
        if (taskReachedReady(refreshed, target)) break;
    }
    return refreshed;
}

async function getDailyTasks(snap, uin, notifyError) {
    let tasks = await queryDailyTasks(snap, uin, "18NtBy", [193], false);
    if (!tasks || !tasks.length) tasks = await queryDailyTasks(snap, uin, "songpopup", [85], notifyError);
    return tasks;
}

async function queryDailyTasks(snap, uin, pageID, floorIDs, notifyError) {
    const queryBody = {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsCoinCenter3"),
        req_0: {
            module: "music.activeCenter.FloorManagerSvr",
            method: "GetFloors",
            param: { Release: 1, PageID: pageID, PersonalityMode: 1, FloorIDs: floorIDs },
        },
    };
    const res = await appPost(snap, uin, "GetFloors", queryBody);
    debug(res, `Daily Tasks ${pageID}`);
    const req = res && res.req_0;
    const data = req && req.data;
    if (!res || res.code !== 0 || !req || req.code !== 0 || !data || data.RetCode !== 0) {
        if (notifyError) $.messages.push(`❌ 每日任务查询失败 (code=${req ? req.code : "?"})`);
        $.log(`[DEBUG] 每日任务响应前300: ${$.toStr(res).slice(0, 300)}`);
        return null;
    }

    const tasks = [];
    for (const floor of data.Floors || []) {
        for (const item of floor.ItemList || []) {
            try {
                const conf = typeof item.ResourceConf === "string" ? JSON.parse(item.ResourceConf) : item.ResourceConf;
                for (const task of ((((conf || {}).ActTaskModule || {}).TaskList) || [])) {
                    tasks.push({ ...task, _actID: (conf || {}).ActID || DAILY_TASK_ACT_ID });
                }
            } catch (e) {
                $.log(`[WARN] 每日任务配置解析失败: ${e.message || e}`);
            }
        }
    }

    return tasks;
}

async function getTimerTasks(snap, uin) {
    const body = {
        comm: makeAppComm(snap, uin, 23, 0, "DevopsBase"),
        req_0: {
            module: "music.activeCenter.ActTaskNewSvr",
            method: "GetTaskModules",
            param: { actID: DAILY_TASK_ACT_ID, taskModuleIDs: [TIMER_TASK_MODULE_ID] },
        },
    };
    const res = await appPost(snap, uin, "GetTaskModules", body);
    debug(res, "Timer Treasure Task");
    if (!appRequestSucceeded(res)) return null;
    const modules = (res.req_0.data && res.req_0.data.taskModules) || {};
    const tasks = [];
    for (const module of Object.values(modules)) {
        for (const task of (module && module.TaskList) || []) {
            tasks.push({ ...task, _actID: DAILY_TASK_ACT_ID });
        }
    }
    return tasks;
}

function isTimedFloorTask(task) {
    return Boolean(task && (
        task.ID === "26EIHk" ||
        Number(task.Type) === 600 ||
        /定时领金币/.test(task.Name || "")
    ));
}

function isTaskFinishedForDay(task) {
    if (!task) return false;
    if (Number(task.State) === 3) return true;
    const maxTimes = Number(task.TaskMaxTimes || 0);
    return maxTimes > 0 && Number(task.TaskFinishTime || 0) >= maxTimes;
}

function getNextTimedCheckAt(tasks, now = Date.now()) {
    const delays = tasks
        .filter((task) => !isTaskFinishedForDay(task))
        .map((task) => {
            const target = Math.max(0, Number(task.TargetNum || 0));
            const progress = Math.max(0, Number(task.Progress || 0));
            if (Number(task.State) === 2) return Math.max(300, target || 0);
            return Math.max(60, target > 0 ? target - progress : 300);
        });
    const seconds = delays.length ? Math.min(...delays) : 300;
    return now + (seconds + 15) * 1000;
}

function timedSourceName(source) {
    return source === "floor" ? "金币中心定时任务" : "独立宝箱任务";
}

function uniqueTasks(tasks) {
    const seen = new Set();
    return tasks.filter((task) => {
        const key = `${task && task._actID || ""}:${task && task.ID || ""}`;
        if (!task || !task.ID || seen.has(key)) return false;
        seen.add(key);
        return true;
    });
}

async function addTemporarySongFavorite(snap, uin) {
    const topRes = await post(API_URL, JSON.stringify({
        comm: makeComm(snap, uin),
        req_0: {
            module: "music.musicToplist.Toplist",
            method: "GetDetail",
            param: { topId: 26, offset: 0, num: 10, withTags: true },
        },
    }));
    debug(topRes, "Favorite Candidates");
    const songs = topRes && topRes.req_0 && topRes.req_0.data && topRes.req_0.data.data
        ? topRes.req_0.data.data.song || []
        : [];
    const shuffled = songs.slice().sort(() => Math.random() - 0.5);
    for (const song of shuffled) {
        const candidate = { songId: Number(song.songId), songType: Number(song.songType || 0) };
        if (!candidate.songId) continue;
        if (await addFavoriteSongIfNew(snap, uin, candidate)) return candidate;
    }
    $.log("[WARN] 未找到可临时收藏的榜单歌曲,跳过收藏任务");
    return null;
}

async function addFavoriteSongIfNew(snap, uin, song) {
    const res = await post(API_URL, JSON.stringify({
        comm: makeComm(snap, uin),
        req_0: {
            module: "music.musicasset.PlaylistDetailWrite",
            method: "AddSonglist",
            param: {
                dirId: 201,
                tid: 0,
                bFmtUtf8: true,
                v_songInfo: [{ songId: song.songId, songType: song.songType }],
            },
        },
    }));
    debug(res, "AddSonglist");
    const added = readSongAddStatus(res, song.songId);
    if (added === null) {
        $.log(`[WARN] 歌曲 ${song.songId} 新增状态未知,不登记临时收藏`);
        return false;
    }
    if (!added) {
        $.log(`[INFO] 歌曲 ${song.songId} 原本已收藏,换一个候选`);
        return false;
    }
    return true;
}

async function addTemporaryAudiobookFavorite(snap, uin) {
    const listBody = {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsBase"),
        req_0: {
            module: "music.longRadio.LongRadioContent",
            method: "GetChannelPageV2",
            param: { tabIndex: -1, abt: "39445_39445003", splashEndInterval: -1, categoryId: AUDIOBOOK_CATEGORY_ID, page: 1 },
        },
    };
    const listRes = await appPost(snap, uin, "GetChannelPageV2", listBody);
    debug(listRes, "Audiobook Candidates");
    const dynamicIDs = collectValuesByKeys(listRes, ["albumID", "albumId", "album_id", "radioID", "radioId", "radio_id"], (value) => /^\d{6,12}$/.test(String(value)), 20);
    const candidates = uniqueValues([...AUDIOBOOK_CANDIDATES, ...dynamicIDs]).map((id) => ({ bookID: String(id) }));
    for (const candidate of candidates) {
        const status = await queryFollowStatus(snap, uin, 400, candidate.bookID);
        if (status === true) continue;
        if (status !== false) {
            $.log(`[WARN] 有声书 ${candidate.bookID} 原收藏状态未知,跳过`);
            continue;
        }
        if (await updateFavoriteAudiobook(snap, uin, true, candidate)) return candidate;
    }

    $.log("[WARN] 未找到可临时收藏的有声书,跳过任务");
    return null;
}

async function updateFavoriteAudiobook(snap, uin, add, audiobook) {
    const body = {
        comm: makeAppComm(snap, uin, 23, 0, "DevopsBase"),
        req_0: {
            module: "music.favorSystemWrite.FavorSystem",
            method: "do_favor",
            param: {
                reqtype: add ? 1 : 2,
                fav_type: 1,
                vec_id: [String(audiobook.bookID)],
            },
        },
    };
    const res = await appPost(snap, uin, "do_favor", body);
    debug(res, add ? "Add Audiobook Favorite" : "Remove Audiobook Favorite");
    return appRequestSucceeded(res);
}

async function addTemporaryPlaylistFavorite(snap, uin) {
    const dynamicIDs = await searchContentCandidates(snap, uin, 4, ["dissid"]);
    const candidates = uniqueValues([...PLAYLIST_CANDIDATES, ...dynamicIDs]).map((id) => ({ playlistID: Number(id) })).filter((item) => item.playlistID > 0);
    for (const candidate of candidates) {
        const status = await queryFollowStatus(snap, uin, 500, String(candidate.playlistID));
        if (status === true) continue;
        if (status !== false) {
            $.log(`[WARN] 歌单 ${candidate.playlistID} 原收藏状态未知,跳过`);
            continue;
        }
        if (await updateFavoritePlaylist(snap, uin, true, candidate)) return candidate;
    }
    $.log("[WARN] 未找到可临时收藏的歌单,跳过任务");
    return null;
}

async function updateFavoritePlaylist(snap, uin, add, playlist) {
    const method = add ? "FavPlaylist" : "CancelFavPlaylist";
    const body = {
        // 客户端真实收藏链路使用 ct=1/cv=200605;ct=23 虽能改收藏状态,但不会记入每日任务。
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsBase"),
        req_0: {
            module: "music.musicasset.PlaylistFavWrite",
            method,
            param: { v_playlistId: [Number(playlist.playlistID)] },
        },
    };
    const res = await appPost(snap, uin, method, body);
    debug(res, add ? "Add Playlist Favorite" : "Remove Playlist Favorite");
    return appRequestSucceeded(res);
}

async function addTemporarySingerFollow(snap, uin) {
    const dynamicMIDs = await searchSingerCandidates(snap, uin);
    const candidates = uniqueValues([...SINGER_CANDIDATES, ...dynamicMIDs]).map((mid) => ({ mid: String(mid) })).filter((item) => /^[A-Za-z0-9]{10,20}$/.test(item.mid));
    for (const candidate of candidates) {
        const status = await querySingerFollowStatus(snap, uin, candidate.mid);
        if (status === true) continue;
        if (status !== false) {
            $.log(`[WARN] 歌手 ${candidate.mid} 原关注状态未知,跳过`);
            continue;
        }
        if (await updateSingerFollow(snap, uin, true, candidate)) return candidate;
    }
    $.log("[WARN] 未找到可临时关注的歌手,跳过任务");
    return null;
}

async function updateSingerFollow(snap, uin, add, singer) {
    const body = {
        comm: makeAppComm(snap, uin, 23, 0, "DevopsBase"),
        req_0: {
            module: "music.concern.ConcernSystem",
            method: "cgi_concern_user_v2",
            param: {
                bussinesstype: "",
                source: 137,
                opertype: add ? 0 : 1,
                bussinessid: "",
                userinfo: { userid: singer.mid, usertype: 1 },
            },
        },
    };
    const res = await appPost(snap, uin, "cgi_concern_user_v2", body);
    debug(res, add ? "Follow Singer" : "Unfollow Singer");
    return appRequestSucceeded(res);
}

async function queryFollowStatus(snap, uin, type, id) {
    const body = {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsBase"),
        req_0: {
            module: "music.follow.FollowStatus",
            method: "QueryFollowStatus",
            param: { type, id: String(id) },
        },
    };
    const res = await appPost(snap, uin, "QueryFollowStatus", body);
    debug(res, `Follow Status ${type}`);
    if (!appRequestSucceeded(res)) return null;
    const data = res.req_0 && res.req_0.data;
    const direct = readTargetStatus(data, String(id));
    return direct !== null
        ? direct
        : readSingleMappedStatus(data, ["m_user_status", "m_singer_status"]);
}

async function querySingerFollowStatus(snap, uin, mid) {
    const body = {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsBase"),
        req_0: {
            module: "music.concern.ConcernSystem",
            method: "cgi_qry_concern_status",
            param: { vec_userinfo: [{ usertype: 1, userid: mid }] },
        },
    };
    const res = await appPost(snap, uin, "cgi_qry_concern_status", body);
    debug(res, "Singer Follow Status");
    if (!appRequestSucceeded(res)) return null;
    const data = res.req_0 && res.req_0.data;
    const map = data && data.map_singer_status;
    if (map && Object.prototype.hasOwnProperty.call(map, mid)) return normalizeStatus(map[mid]);
    const direct = readTargetStatus(data, mid);
    return direct !== null
        ? direct
        : readSingleMappedStatus(data, ["map_singer_status"]);
}

async function searchSingerCandidates(snap, uin) {
    const data = await searchContent(snap, uin, 7);
    return collectSingerMIDs(data, 20);
}

async function searchContentCandidates(snap, uin, searchType, keys) {
    const data = await searchContent(snap, uin, searchType);
    return collectValuesByKeys(data, keys, (value) => value !== "" && value !== 0, 20);
}

async function searchContent(snap, uin, searchType) {
    const body = {
        comm: makeAppComm(snap, uin, 1, 200605, "DevopsBase"),
        req_0: {
            module: "music.search.SearchCgiService",
            method: "DoSearchForQQMusicMobile",
            param: {
                query: "音乐",
                highlight: 1,
                searchid: "",
                sub_searchid: 0,
                search_type: searchType,
                sin: 0,
                ein: 29,
                page_num: 1,
                num_per_page: 15,
                cat: 2,
                grp: 1,
                remoteplace: "txt.mqq.all",
                multi_zhida: 1,
            },
        },
    };
    const res = await appPost(snap, uin, "DoSearchForQQMusicMobile", body);
    debug(res, `Search Candidates ${searchType}`);
    if (!appRequestSucceeded(res)) return null;
    return res.req_0 && res.req_0.data;
}

async function updateFavoriteSong(snap, uin, method, song) {
    const res = await post(API_URL, JSON.stringify({
        comm: makeComm(snap, uin),
        req_0: {
            module: "music.musicasset.PlaylistDetailWrite",
            method,
            param: {
                dirId: 201,
                tid: 0,
                bFmtUtf8: true,
                v_songInfo: [{ songId: song.songId, songType: song.songType }],
            },
        },
    }));
    debug(res, method);
    return Boolean(res && res.code === 0 && res.req_0 && res.req_0.code === 0 && res.req_0.data && res.req_0.data.retCode === 0);
}

function makeAppComm(snap, uin, ct, cv, mesh) {
    return {
        g_tk: hash33(snap.authst),
        uin: Number(uin),
        format: "json",
        inCharset: "utf-8",
        outCharset: "utf-8",
        notice: 0,
        platform: "h5",
        needNewCode: 1,
        ct,
        cv,
        mesh_devops: mesh,
    };
}

function appPost(snap, uin, cgiKey, payload) {
    const body = JSON.stringify(payload);
    const sign = zzcSign(body);
    const url = `${APP_API_URL}?_webcgikey=${encodeURIComponent(cgiKey)}&_=${Date.now()}&sign=${sign}`;
    return post(url, body, {
        "content-type": "application/x-www-form-urlencoded",
        Cookie: `uin=o${uin}; qm_keyst=${snap.authst}`,
    });
}

// 用 refresh_key 换新 musickey。实测(2026-06-15):
//   - musickey(qm_keyst)keyExpiresIn=259200 秒 = 3 天,每次续期换全新值 → 必须滚动存
//   - refresh_key 长期不变(needRefreshKeyIn=0),是续期的根凭据
//   - comm.tmeLoginType 要带对(本号实测为 2);用抓取时存的 login_type
// 只要 cron 每 ≤3 天跑一次,musickey 永远在有效期内,无需再开 App。
async function refreshKey(snap, uin) {
    if (!snap.refresh_key) {
        $.log("[WARN] 无 refresh_key,跳过续期(authst 失效则需重抓)");
        return;
    }
    const body = {
        comm: { ct: 24, cv: 0, format: "json", tmeAppID: "qqmusic", tmeLoginType: snap.login_type || "1", uin: Number(uin), authst: snap.authst },
        req1: {
            module: "music.login.LoginServer",
            method: "Login",
            param: { str_musicid: uin, musicid: Number(uin), musickey: snap.authst, refresh_key: snap.refresh_key, loginMode: 2 },
        },
    };
    const res = await post(API_URL, JSON.stringify(body));
    debug(res, "refreshKey");

    const data = (res && res.req1 && res.req1.data) || {};
    if (res && res.code === 0 && res.req1 && res.req1.code === 0 && data.musickey) {
        snap.authst = data.musickey;
        if (data.refresh_key) snap.refresh_key = data.refresh_key; // 通常不变,变了也跟上
        snap.ts = Date.now();
        $.setjson(snap, CK_KEY);
        $.log(`[INFO] musickey 已续期 (${Math.round((data.keyExpiresIn || 0) / 86400)} 天有效)`);
    } else {
        // 续期失败:refresh_key 可能已失效,或 cron 停了 >3 天 musickey 也过期了
        $.log(`[WARN] 续期失败 (req1.code=${res && res.req1 ? res.req1.code : "?"}),用库存 authst 继续`);
    }
}

// ============ 请求 ============

function post(url, body, extraHeaders = {}, logRequest = true) {
    return new Promise((resolve) => {
        const opts = {
            url,
            headers: {
                "content-type": "application/json",
                accept: "application/json",
                "User-Agent": UA,
                ...extraHeaders,
            },
            body,
        };
        if (logRequest) debug(`${url}\n${body}`, "POST request");
        $.post(opts, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] POST 失败: ${$.toStr(err)}`);
                resolve(null);
                return;
            }
            try {
                resolve(typeof data === "string" ? JSON.parse(data) : data);
            } catch (e) {
                $.log(`[ERROR] 响应解析失败,前300: ${String(data || "").slice(0, 300)}`);
                resolve(null);
            }
        });
    });
}

// ============ 工具 ============

function lowerKeys(obj) {
    if (!obj) return {};
    return Object.fromEntries(Object.entries(obj).map(([k, v]) => [k.toLowerCase(), v]));
}

function findDailyTask(tasks, predicate) {
    return (tasks || []).find((task) => task && predicate(task));
}

function taskReachedReady(tasks, target) {
    const current = findDailyTask(tasks, (task) => task.ID === target.ID);
    return Boolean(current && Number(current.State) >= 2);
}

function appRequestSucceeded(res, reqKey = "req_0") {
    const req = res && res[reqKey];
    if (!res || res.code !== 0 || !req || req.code !== 0) return false;
    const data = req.data;
    if (!data || typeof data !== "object") return true;
    for (const key of ["retCode", "RetCode", "ret", "Ret", "code"]) {
        if (Object.prototype.hasOwnProperty.call(data, key) && Number(data[key]) !== 0) return false;
    }
    return true;
}

function musicRequestSucceeded(res, reqKey = "req_0") {
    const req = res && res[reqKey];
    const data = req && req.data;
    return Boolean(
        res &&
        res.code === 0 &&
        req &&
        req.code === 0 &&
        data &&
        Number(data.retCode) === 0
    );
}

function redPacketRequestSucceeded(res) {
    if (!appRequestSucceeded(res)) return false;
    const data = res.req_0 && res.req_0.data;
    if (!data || !Object.prototype.hasOwnProperty.call(data, "Code")) return true;
    return [0, 10000].includes(Number(data.Code));
}

function readRedPacketRestChance(data, now = Math.floor(Date.now() / 1000)) {
    if (!data || typeof data !== "object") return 0;
    let config = data.BaseConfig;
    if (typeof config === "string") {
        try {
            config = JSON.parse(config);
        } catch (_) {
            return 0;
        }
    }
    const session = config && config.session;
    const segments = session && Array.isArray(session.timeSegment) ? session.timeSegment : [];
    const active = segments.find((item) => item && Number(item.status) === 2)
        || segments.find((item) => {
            const range = item && item.timeRangeTs;
            return Array.isArray(range) &&
                Number(range[0]) <= now &&
                now <= Number(range[1]);
        });
    return active ? Math.max(0, Number(active.restChance) || 0) : 0;
}

function readSongAddStatus(res, songID) {
    if (!musicRequestSucceeded(res)) return null;
    const result = res.req_0.data && res.req_0.data.result;
    const entries = result && Array.isArray(result.songlist) ? result.songlist : [];
    const entry = entries.find((item) =>
        item &&
        Number(item.songId || item.backendSongId) === Number(songID)
    );
    if (!entry || !Object.prototype.hasOwnProperty.call(entry, "existed")) return null;
    if (Number(entry.existed) === 0) return true;
    if (Number(entry.existed) === 1) return false;
    return null;
}

function collectValuesByKeys(root, keys, predicate = () => true, limit = 50) {
    const wanted = new Set(keys.map(String));
    const result = [];
    const walk = (value) => {
        if (result.length >= limit || value === null || value === undefined) return;
        if (Array.isArray(value)) {
            for (const item of value) walk(item);
            return;
        }
        if (typeof value !== "object") return;
        for (const [key, item] of Object.entries(value)) {
            if (wanted.has(key) && predicate(item)) result.push(item);
            walk(item);
            if (result.length >= limit) return;
        }
    };
    walk(root);
    return uniqueValues(result);
}

function collectSingerMIDs(root, limit = 20) {
    const body = root && root.body ? root.body : root;
    if (!body || typeof body !== "object") return [];

    const singers = [];
    const addSinger = (singer) => {
        const mid = singer && (singer.mid || singer.singerMID || singer.singer_mid);
        if (mid && /^[A-Za-z0-9]{10,20}$/.test(String(mid))) singers.push(String(mid));
    };
    const addSong = (song) => {
        if (!song || !Array.isArray(song.singer)) return;
        for (const singer of song.singer) addSinger(singer);
    };

    for (const song of Array.isArray(body.item_song) ? body.item_song : []) addSong(song);
    for (const singer of Array.isArray(body.singer) ? body.singer : []) addSinger(singer);
    for (const singer of Array.isArray(body.item_singer) ? body.item_singer : []) addSinger(singer);
    return uniqueValues(singers).slice(0, limit);
}

function uniqueValues(values) {
    const seen = new Set();
    return (values || []).filter((value) => {
        const key = String(value);
        if (!key || seen.has(key)) return false;
        seen.add(key);
        return true;
    });
}

function findFirstValue(root, keys) {
    const wanted = new Set(keys.map(String));
    let found;
    const walk = (value) => {
        if (found !== undefined || value === null || value === undefined) return;
        if (Array.isArray(value)) {
            for (const item of value) walk(item);
            return;
        }
        if (typeof value !== "object") return;
        for (const [key, item] of Object.entries(value)) {
            if (wanted.has(key)) {
                found = item;
                return;
            }
            walk(item);
            if (found !== undefined) return;
        }
    };
    walk(root);
    return found;
}

function normalizeStatus(value) {
    if (value === true || value === 1 || value === "1" || value === "true") return true;
    if (value === false || value === 0 || value === "0" || value === "false") return false;
    return null;
}

function readSingleMappedStatus(root, mapKeys) {
    if (!root || typeof root !== "object") return null;
    const statuses = [];
    for (const key of mapKeys) {
        const map = root[key];
        if (!map || Array.isArray(map) || typeof map !== "object") continue;
        for (const value of Object.values(map)) {
            const status = normalizeStatus(value);
            if (status !== null) statuses.push(status);
        }
    }
    return statuses.length === 1 ? statuses[0] : null;
}

function readTargetStatus(root, target) {
    let found = null;
    const walk = (value) => {
        if (found !== null || value === null || value === undefined) return;
        if (Array.isArray(value)) {
            for (const item of value) walk(item);
            return;
        }
        if (typeof value !== "object") return;

        if (Object.prototype.hasOwnProperty.call(value, target)) {
            const direct = normalizeStatus(value[target]);
            if (direct !== null) {
                found = direct;
                return;
            }
        }

        const objectID = value.id || value.userid || value.userId || value.mid || value.singerMID;
        if (String(objectID || "") === target) {
            for (const key of ["status", "follow", "followed", "isFollow", "fav", "isFav", "operation", "oper"]) {
                if (!Object.prototype.hasOwnProperty.call(value, key)) continue;
                const status = normalizeStatus(value[key]);
                if (status !== null) {
                    found = status;
                    return;
                }
            }
        }

        for (const item of Object.values(value)) {
            walk(item);
            if (found !== null) return;
        }
    };
    walk(root);
    return found;
}

function formatLotteryGift(data) {
    let gift = findFirstValue(data, ["lotteryGift"]);
    if (typeof gift === "string") {
        try {
            gift = JSON.parse(gift);
        } catch (_) {
            if (gift.trim()) return gift.trim();
        }
    }
    const source = gift && typeof gift === "object" ? gift : data;
    const name = findFirstValue(source, ["giftName", "prizeName", "PrizeName", "name"]);
    const value = Number(findFirstValue(source, ["awardValue", "RewardGold", "rewardGold", "coinNum", "coin"]) || 0);
    if (name && value) return `${name} +${value}`;
    if (name) return String(name);
    if (value) return `金币 +${value}`;
    return "已领取";
}

function taskOff(key) {
    const value = $.getdata(key);
    return value === false || value === 0 || value === "false" || value === "0";
}

function getRunState(now = new Date()) {
    const day = localDayKey(now);
    const saved = $.getjson(RUN_STATE_KEY, {}) || {};
    if (saved.day !== day) {
        return {
            day,
            dailyAttempted: false,
            timerSources: makeTimerSources(),
            redPacketSlots: [],
            gain: {},
        };
    }
    const oldTimerDone = Boolean(saved.timerDone);
    return {
        day,
        dailyAttempted: Boolean(saved.dailyAttempted),
        timerSources: makeTimerSources(saved.timerSources, oldTimerDone),
        redPacketSlots: Array.isArray(saved.redPacketSlots) ? saved.redPacketSlots.map(String) : [],
        gain: saved.gain && typeof saved.gain === "object" ? saved.gain : {},
    };
}

function makeTimerSources(saved = {}, oldTimerDone = false) {
    const normalize = (source) => ({
        done: oldTimerDone || Boolean(source && source.done),
        nextAt: Math.max(0, Number(source && source.nextAt || 0)),
    });
    return {
        floor: normalize(saved.floor),
        treasure: normalize(saved.treasure),
    };
}

function saveRunState(state) {
    $.setjson(state, RUN_STATE_KEY);
}

function localDayKey(date) {
    const pad = (value) => String(value).padStart(2, "0");
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

function isTimerWindow(date) {
    const hour = date.getHours();
    return hour === 9 || hour === 10;
}

function isDailyFlowDue(date) {
    const hour = date.getHours();
    return hour > 7 || (hour === 7 && date.getMinutes() >= 30);
}

function getDueTimedSources(runState, date = new Date()) {
    const now = date.getTime();
    return Object.entries(runState.timerSources)
        .filter(([, state]) => !state.done && now >= Number(state.nextAt || 0))
        .map(([source]) => source);
}

function getRedPacketSlot(date) {
    const hour = date.getHours();
    return [0, 8, 12, 16, 20, 22].includes(hour) ? String(hour) : "";
}

function randomHex32() {
    let value = "";
    while (value.length < 32) value += Math.floor(Math.random() * 0x100000000).toString(16).padStart(8, "0");
    return value.slice(0, 32);
}

function hash33(text) {
    let hash = 5381;
    for (let i = 0; i < text.length; i++) hash += (hash << 5) + text.charCodeAt(i);
    return hash & 0x7fffffff;
}

function zzcSign(payload) {
    const hash = sha1Hex(payload).toUpperCase();
    const part1Indexes = [23, 14, 6, 36, 16, 7, 19];
    const part2Indexes = [16, 1, 32, 12, 19, 27, 8, 5];
    const scramble = [89, 39, 179, 150, 218, 82, 58, 252, 177, 52, 186, 123, 120, 64, 242, 133, 143, 161, 121, 179];
    const part1 = part1Indexes.map((i) => hash[i]).join("");
    const part2 = part2Indexes.map((i) => hash[i]).join("");
    const bytes = scramble.map((value, i) => value ^ parseInt(hash.slice(i * 2, i * 2 + 2), 16));
    const middle = bytesToBase64(bytes).replace(/[\\/+=]/g, "");
    return `zzc${part1}${middle}${part2}`.toLowerCase();
}

function sha1Hex(text) {
    const input = unescape(encodeURIComponent(text));
    const words = [];
    for (let i = 0; i < input.length; i++) {
        words[i >> 2] = (words[i >> 2] || 0) | input.charCodeAt(i) << (24 - (i % 4) * 8);
    }
    words[input.length >> 2] = (words[input.length >> 2] || 0) | 0x80 << (24 - (input.length % 4) * 8);
    words[(((input.length + 8) >> 6) + 1) * 16 - 1] = input.length * 8;

    let h0 = 0x67452301;
    let h1 = 0xefcdab89;
    let h2 = 0x98badcfe;
    let h3 = 0x10325476;
    let h4 = 0xc3d2e1f0;
    const w = new Array(80);
    for (let offset = 0; offset < words.length; offset += 16) {
        for (let i = 0; i < 80; i++) {
            w[i] = i < 16 ? (words[offset + i] || 0) : rotateLeft(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
        }
        let a = h0;
        let b = h1;
        let c = h2;
        let d = h3;
        let e = h4;
        for (let i = 0; i < 80; i++) {
            let f;
            let k;
            if (i < 20) {
                f = b & c | ~b & d;
                k = 0x5a827999;
            } else if (i < 40) {
                f = b ^ c ^ d;
                k = 0x6ed9eba1;
            } else if (i < 60) {
                f = b & c | b & d | c & d;
                k = 0x8f1bbcdc;
            } else {
                f = b ^ c ^ d;
                k = 0xca62c1d6;
            }
            const temp = (rotateLeft(a, 5) + f + e + k + w[i]) | 0;
            e = d;
            d = c;
            c = rotateLeft(b, 30);
            b = a;
            a = temp;
        }
        h0 = h0 + a | 0;
        h1 = h1 + b | 0;
        h2 = h2 + c | 0;
        h3 = h3 + d | 0;
        h4 = h4 + e | 0;
    }
    return [h0, h1, h2, h3, h4]
        .map((value) => (`00000000${(value >>> 0).toString(16)}`).slice(-8))
        .join("");
}

function rotateLeft(value, bits) {
    return value << bits | value >>> (32 - bits);
}

function bytesToBase64(bytes) {
    const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let out = "";
    for (let i = 0; i < bytes.length; i += 3) {
        const a = bytes[i];
        const b = i + 1 < bytes.length ? bytes[i + 1] : 0;
        const c = i + 2 < bytes.length ? bytes[i + 2] : 0;
        const value = a << 16 | b << 8 | c;
        out += chars[(value >>> 18) & 63];
        out += chars[(value >>> 12) & 63];
        out += i + 1 < bytes.length ? chars[(value >>> 6) & 63] : "=";
        out += i + 2 < bytes.length ? chars[value & 63] : "=";
    }
    return out;
}

function getCoinSignConfig(rawBody) {
    if (!rawBody) return {};
    try {
        const body = typeof rawBody === "string" ? JSON.parse(rawBody) : rawBody;
        const reqs = body && typeof body === "object" ? Object.values(body) : [];
        const matches = reqs.filter((item) =>
            item &&
            item.module === "music.actCenter.ActCenterSignNewSvr" &&
            item.param &&
            item.param.ActID
        );
        const req = matches[0];
        const sceneReq = matches.find((item) => item.param.ScenesID);
        return req ? {
            actID: String(req.param.ActID),
            sceneID: sceneReq ? String(sceneReq.param.ScenesID) : "",
        } : {};
    } catch (e) {
        $.log(`[WARN] 金币签到配置解析失败,继续使用默认值: ${e.message || e}`);
        return {};
    }
}

// 清理代理合并多 cookie 头时残留的 "cookie:" 脏前缀,拼回标准 "k=v; k=v"
function normalizeCookie(raw) {
    if (!raw) return "";
    const parts = Array.isArray(raw) ? raw : String(raw).split(/\r?\n/);
    return parts
        .map((p) => String(p).replace(/^cookie\s*:\s*/i, "").trim())
        .filter(Boolean)
        .join("; ");
}

function debug(content, title = "debug") {
    if ($.is_debug !== "true") return;
    $.log(`\n----- ${title} -----`);
    const text = typeof content === "string" ? content : $.toStr(content);
    $.log(redactSensitive(text));
    $.log(`----- end -----\n`);
}

function redactSensitive(text) {
    return String(text || "")
        .replace(/("(?:authst|musickey|refresh_key|session_key|uin|musicid|str_musicid|cookie|openid|unionid|encryptUin|userip|phoneNo|encryptedPhoneNo)"\s*:\s*")[^"]*/gi, "$1<redacted>")
        .replace(/("(?:uin|musicid)"\s*:\s*)\d+/gi, "$1<redacted>")
        .replace(/(qm_keyst=)[^;\s]+/gi, "$1<redacted>")
        .replace(/(refresh_key=)[^;\s]+/gi, "$1<redacted>")
        .replace(/(sign=)[^&\s]+/gi, "$1<redacted>");
}

async function sendMsg(message) {
    if (!message) return;
    if ($.isNode()) {
        try {
            const notify = require("./sendNotify");
            await notify.sendNotify($.name, message);
        } catch (e) {
            $.log(`\n${$.name}\n${message}`);
        }
    } else {
        const lines = message.split("\n");
        const n = (re) => lines.filter((l) => re.test(l)).length;
        $.msg($.name, n(/^🚫/) ? "🚫 需要重新抓取" : n(/^❌/) ? `❌ ${n(/^❌/)} 项失败` : n(/^⚠️/) ? `⚠️ ${n(/^⚠️/)} 项没完成` : "✅ 完成", message);
    }
}

// ============ 入口 ============

if (typeof $request !== "undefined") {
    getCookie();
    $.done();
} else if (JSON.parse($.getdata("qqmusic_clear") || "false")) {
    // BoxJS 一键清除 Cookie:清完自动复位开关
    $.setdata("", CK_KEY);
    $.setdata("", RUN_STATE_KEY);
    $.setdata("false", "qqmusic_clear");
    $.msg($.name, "", "✅ Cookie 已清除,请重新抓取");
    $.done();
} else {
    (async () => {
        await checkin();
    })()
        .catch((e) => {
            $.messages.push(e.message || String(e));
            $.logErr(e);
        })
        .finally(async () => {
            await sendMsg($.messages.join("\n"));
            $.done();
        });
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// prettier-ignore
function Env(t,e){class s{constructor(t){this.env=t}send(t,e="GET"){t="string"==typeof t?{url:t}:t;let s=this.get;return"POST"===e&&(s=this.post),new Promise((e,a)=>{s.call(this,t,(t,s,r)=>{t?a(t):e(s)})})}get(t){return this.send.call(this.env,t)}post(t){return this.send.call(this.env,t,"POST")}}return new class{constructor(t,e){this.name=t,this.http=new s(this),this.data=null,this.dataFile="box.dat",this.logs=[],this.isMute=!1,this.isNeedRewrite=!1,this.logSeparator="\n",this.encoding="utf-8",this.startTime=(new Date).getTime(),Object.assign(this,e),this.log("",`🔔${this.name}, 开始!`)}getEnv(){return"undefined"!=typeof $environment&&$environment["surge-version"]?"Surge":"undefined"!=typeof $environment&&$environment["stash-version"]?"Stash":"undefined"!=typeof module&&module.exports?"Node.js":"undefined"!=typeof $task?"Quantumult X":"undefined"!=typeof $loon?"Loon":"undefined"!=typeof $rocket?"Shadowrocket":void 0}isNode(){return"Node.js"===this.getEnv()}isQuanX(){return"Quantumult X"===this.getEnv()}isSurge(){return"Surge"===this.getEnv()}isLoon(){return"Loon"===this.getEnv()}isShadowrocket(){return"Shadowrocket"===this.getEnv()}isStash(){return"Stash"===this.getEnv()}toObj(t,e=null){try{return JSON.parse(t)}catch{return e}}toStr(t,e=null){try{return JSON.stringify(t)}catch{return e}}getjson(t,e){let s=e;const a=this.getdata(t);if(a)try{s=JSON.parse(this.getdata(t))}catch{}return s}setjson(t,e){try{return this.setdata(JSON.stringify(t),e)}catch{return!1}}getScript(t){return new Promise(e=>{this.get({url:t},(t,s,a)=>e(a))})}loaddata(){if(!this.isNode())return{};{this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e);if(!s&&!a)return{};{const a=s?t:e;try{return JSON.parse(this.fs.readFileSync(a))}catch(t){return{}}}}}writedata(){if(this.isNode()){this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e),r=JSON.stringify(this.data);s?this.fs.writeFileSync(t,r):a?this.fs.writeFileSync(e,r):this.fs.writeFileSync(t,r)}}getdata(t){return this.getval(t)}setdata(t,e){return this.setval(t,e)}getval(t){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.read(t);case"Quantumult X":return $prefs.valueForKey(t);case"Node.js":return this.data=this.loaddata(),this.data[t];default:return this.data&&this.data[t]||null}}setval(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.write(t,e);case"Quantumult X":return $prefs.setValueForKey(t,e);case"Node.js":return this.data=this.loaddata(),this.data[e]=t,this.writedata(),!0;default:return this.data&&this.data[e]||null}}initGotEnv(t){this.got=this.got?this.got:require("got"),this.cktough=this.cktough?this.cktough:require("tough-cookie"),this.ckjar=this.ckjar?this.ckjar:new this.cktough.CookieJar,t&&(t.headers=t.headers?t.headers:{},void 0===t.headers.Cookie&&void 0===t.cookieJar&&(t.cookieJar=this.ckjar))}get(t,e=(()=>{})){switch(t.headers&&(delete t.headers["Content-Type"],delete t.headers["Content-Length"],delete t.headers["content-type"],delete t.headers["content-length"]),t.params&&(t.url+="?"+this.queryStr(t.params)),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient.get(t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let s=require("iconv-lite");this.initGotEnv(t),this.got(t).on("redirect",(t,e)=>{try{if(t.headers["set-cookie"]){const s=t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString();s&&this.ckjar.setCookieSync(s,null),e.cookieJar=this.ckjar}}catch(t){this.logErr(t)}}).then(t=>{const{statusCode:a,statusCode:r,headers:i,rawBody:o}=t,n=s.decode(o,this.encoding);e(null,{status:a,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:a,response:r}=t;e(a,r,r&&s.decode(r.rawBody,this.encoding))})}}post(t,e=(()=>{})){const s=t.method?t.method.toLocaleLowerCase():"post";switch(t.body&&t.headers&&!t.headers["Content-Type"]&&!t.headers["content-type"]&&(t.headers["content-type"]="application/x-www-form-urlencoded"),t.headers&&(delete t.headers["Content-Length"],delete t.headers["content-length"]),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient[s](t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":t.method=s,this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let a=require("iconv-lite");this.initGotEnv(t);const{url:r,...i}=t;this.got[s](r,i).then(t=>{const{statusCode:s,statusCode:r,headers:i,rawBody:o}=t,n=a.decode(o,this.encoding);e(null,{status:s,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:s,response:r}=t;e(s,r,r&&a.decode(r.rawBody,this.encoding))})}}time(t,e=null){const s=e?new Date(e):new Date;let a={"M+":s.getMonth()+1,"d+":s.getDate(),"H+":s.getHours(),"m+":s.getMinutes(),"s+":s.getSeconds(),"q+":Math.floor((s.getMonth()+3)/3),S:s.getMilliseconds()};/(y+)/.test(t)&&(t=t.replace(RegExp.$1,(s.getFullYear()+"").substr(4-RegExp.$1.length)));for(let e in a)new RegExp("("+e+")").test(t)&&(t=t.replace(RegExp.$1,1==RegExp.$1.length?a[e]:("00"+a[e]).substr((""+a[e]).length)));return t}queryStr(t){let e="";for(const s in t){let a=t[s];null!=a&&""!==a&&("object"==typeof a&&(a=JSON.stringify(a)),e+=`${s}=${a}&`)}return e=e.substring(0,e.length-1),e}msg(e=t,s="",a="",r){const i=t=>{switch(typeof t){case void 0:return t;case"string":switch(this.getEnv()){case"Surge":case"Stash":default:return{url:t};case"Loon":case"Shadowrocket":return t;case"Quantumult X":return{"open-url":t};case"Node.js":return}case"object":switch(this.getEnv()){case"Surge":case"Stash":case"Shadowrocket":default:{let e=t.url||t.openUrl||t["open-url"];return{url:e}}case"Loon":{let e=t.openUrl||t.url||t["open-url"],s=t.mediaUrl||t["media-url"];return{openUrl:e,mediaUrl:s}}case"Quantumult X":{let e=t["open-url"]||t.url||t.openUrl,s=t["media-url"]||t.mediaUrl,a=t["update-pasteboard"]||t.updatePasteboard;return{"open-url":e,"media-url":s,"update-pasteboard":a}}case"Node.js":return}default:return}};if(!this.isMute)switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:$notification.post(e,s,a,i(r));break;case"Quantumult X":$notify(e,s,a,i(r));break;case"Node.js":}if(!this.isMuteLog){let t=["","==============📣系统通知📣=============="];t.push(e),s&&t.push(s),a&&t.push(a),console.log(t.join("\n")),this.logs=this.logs.concat(t)}}log(...t){t.length>0&&(this.logs=[...this.logs,...t]),console.log(t.join(this.logSeparator))}logErr(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:this.log("",`❗️${this.name}, 错误!`,t);break;case"Node.js":this.log("",`❗️${this.name}, 错误!`,t.stack)}}wait(t){return new Promise(e=>setTimeout(e,t))}done(t={}){const e=(new Date).getTime(),s=(e-this.startTime)/1e3;switch(this.log("",`🔔${this.name}, 结束! 🕛 ${s} 秒`),this.log(),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:$done(t);break;case"Node.js":process.exit(1)}}}(t,e)}
}

function script_tingtingfm_tingtingfm() {
/**
 * 听听FM · 听听FM APP「任务中心」每日签到，领成长值 + 金币
 *
 * 抓取:打开听听FM APP →「我的」→「任务中心」，停留 1 秒触发 /sns/app 抓 Cookie
 * 签到:cron 用抓到的 Cookie 自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = xunting.vbegin.com.cn
 * [Script]
 * request if ${url} ~= /^https:\/\/xunting\.vbegin\.com\.cn\/sns\/app/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js") with tag="听听FM Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tingtingfm.png"
 * cron "20 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js") with tag="听听FM签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tingtingfm.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = xunting.vbegin.com.cn
 * [Script]
 * 听听FM Cookie = type=http-request,pattern=^https:\/\/xunting\.vbegin\.com\.cn\/sns\/app,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tingtingfm.png
 * 听听FM签到 = type=cron,cronexp=20 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tingtingfm.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = xunting.vbegin.com.cn
 * [rewrite_local]
 * ^https:\/\/xunting\.vbegin\.com\.cn\/sns\/app url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js
 * [task_local]
 * 20 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js, tag=听听FM签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tingtingfm.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 听听FM签到
 *       cron: '20 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "xunting.vbegin.com.cn"
 *   script:
 *     - match: ^https:\/\/xunting\.vbegin\.com\.cn\/sns\/app
 *       name: 听听FM Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   听听FM签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/tingtingfm/tingtingfm.js
 *     interval: 86400
 */

const $ = new Env("听听FM");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 tingtingfm_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("tingtingfm_detail"), st = get("tingtingfm_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "tingtingfm_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/tingtingfm 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('tingtingfm_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = 'tingtingfm_data';        // 存的是含 s_k 会话密钥的完整 User-Agent
const BASE   = 'https://xunting.vbegin.com.cn';
const DEBUG  = JSON.parse($.getdata('tingtingfm_debug') || 'false');

// ─── 入口 ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("tingtingfm_clear") || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("false", "tingtingfm_clear");
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            return $.done();
        }
        try {
            await main();
        } catch (e) {
            saveStatus('fail', String(e && e.message || e));
            $.msg($.name, '❌ 运行异常', String(e && e.message || e));
        } finally {
            $.done();
        }
    })();
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
// 触发条件: 打开听听FM APP →「我的」→「任务中心」，停留 1 秒等 /sns/app 请求发出
// 凭证就是请求 User-Agent 里的 s_k 会话密钥(无 cookie / 无鉴权头)，存完整 UA 回放
function getCookie() {
    const ua = $request.headers['user-agent'] || $request.headers['User-Agent'] || '';
    const m = ua.match(/s_k:([^;)]+)/);
    if (!m) {
        $.msg($.name, '⚠️ 未提取到会话密钥',
            '请确认已开启 MITM 并进「我的 → 任务中心」页面');
        return;
    }
    const ckChanged = ((($.getdata(CK_KEY) || '').match(/s_k:([^;)]+)/) || [])[1]) !== m[1];
    $.setdata(ua, CK_KEY);
    if (ckChanged) $.setdata(String(Date.now()), 'tingtingfm_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.setdata('', 'tingtingfm_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
    $.msg($.name, '✅ 听听FM Cookie 获取成功', `s_k: ${maskToken(m[1])}`);
}

// ─── 签到主逻辑 ──────────────────────────────────────────────────────────────
async function main() {
    const ua = $.getdata(CK_KEY);
    if (!ua) {
        saveStatus('none', '未抓取 Cookie');
        $.msg($.name, '🚫 缺少 Cookie',
            '请先开启重写规则，打开听听FM APP 进「我的 → 任务中心」页面');
        return;
    }

    // 1. 用 s_k(在 UA 里)换取本次会话 token —— token 每次现生成、不可长期缓存
    const token = await login(ua);
    if (!token) {
        saveStatus(token === false ? 'fail' : 'cookie', token === false ? '网络错误' : '会话密钥已过期');
        $.msg($.name, '🚫 会话密钥失效',
            's_k 已过期，请重新打开听听FM「任务中心」重抓 Cookie');
        return;
    }
    if (DEBUG) $.log(`[login] token=${maskToken(token)}`);

    // 2. 执行每日签到(task=2)。task=1=听15分钟需真实收听、task=3=分享广播，均不在此处理
    const r = await sign(token, ua, 2);
    if (DEBUG) $.log(`[sign] resp=${JSON.stringify(r).slice(0, 400)}`);

    if (!r || r.status !== 200 || r.error) {
        saveStatus('fail', (r && r.error) ? String(r.error) : '无响应');
        $.msg($.name, '❌ 签到失败', (r && r.error) ? String(r.error) : '无响应');
        return;
    }

    const data = r.data || {};
    const log  = data.logs;             // 本次新签到产生流水(含 grow/coin)；今日已签为 null
    const point = await getPoint(token, ua);
    const pointStr = point != null ? ` · 金币 ${point}` : '';

    saveStatus('ok', log ? `签到成功 +${log.grow || 0} 成长值` : '今日已签到', point != null ? `金币 ${point}` : undefined);
    if (log) {
        $.msg($.name, '✅ 签到成功',
            `+${log.grow || 0} 成长值 · +${log.coin || 0} 金币${pointStr}`);
    } else {
        // logs 为 null 且无 error = 今日已签(服务端幂等，不重复发放)
        $.msg($.name, '✨ 今日已签到', `成长值/金币不再重复发放${pointStr}`);
    }
}

// ─── 接口封装 ────────────────────────────────────────────────────────────────

// POST /sns/app —— 凭 UA 里的 s_k 换取本次会话 token
function login(ua) {
    return new Promise((resolve) => {
        $.post({ url: `${BASE}/sns/app`, headers: buildHeaders(ua), body: '' },
            (err, _resp, body) => {
                if (err) { $.log(`[login] 错误: ${JSON.stringify(err)}`); return resolve(false); } // false = 网络错误,区别于密钥失效
                try {
                    const j = JSON.parse(body);
                    resolve(j && j.status === 200 ? j.data : null);
                } catch (e) {
                    $.log(`[login] 响应解析失败: ${String(body).slice(0, 200)}`);
                    resolve(null);
                }
            });
    });
}

// POST /api/sns/grow/daily/tasks?token=X  body: task=N
function sign(token, ua, task) {
    return new Promise((resolve) => {
        const headers = buildHeaders(ua);
        headers['content-type'] = 'application/x-www-form-urlencoded; charset=UTF-8';
        $.post({
            url: `${BASE}/api/sns/grow/daily/tasks?token=${encodeURIComponent(token)}`,
            headers,
            body: `task=${task}`,
        }, (err, _resp, body) => {
            if (err) { $.log(`[sign] 错误: ${JSON.stringify(err)}`); return resolve(null); }
            try {
                resolve(JSON.parse(body));
            } catch (e) {
                $.log(`[sign] 响应解析失败: ${String(body).slice(0, 200)}`);
                resolve(null);
            }
        });
    });
}

// GET /api/sns/app/point?token=X —— 当前金币数(仅用于通知展示，失败不影响签到)
function getPoint(token, ua) {
    return new Promise((resolve) => {
        $.get({
            url: `${BASE}/api/sns/app/point?token=${encodeURIComponent(token)}&_=${Date.now()}`,
            headers: buildHeaders(ua),
        }, (err, _resp, body) => {
            if (err) return resolve(null);
            try {
                const j = JSON.parse(body);
                resolve(j && j.status === 200 ? j.data : null);
            } catch (e) { resolve(null); }
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === 'fail' && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = 'cookie';
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === 'ok' && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata('tingtingfm_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('tingtingfm_status', keep ? keepReward(keep, { s, msg, asset }) : { s, msg, asset }, { name: '听听FM', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/tingtingfm', open: 'https://apps.apple.com/app/id885422779' });
}

function buildHeaders(ua) {
    return {
        'accept':          'application/json, text/javascript, */*; q=0.01',
        'accept-language': 'zh-CN,zh-Hans;q=0.9',
        'origin':          'https://tingtingfm.vbegin.com.cn',
        'referer':         'https://tingtingfm.vbegin.com.cn/',
        'user-agent':      ua,
    };
}

function maskToken(s) {
    if (!s || s.length < 12) return '***';
    return s.slice(0, 6) + '...' + s.slice(-4);
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== 's' && k !== 'msg') out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== 'undefined' ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== 'undefined' ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read('checkin_registry') || '{}') || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), 'checkin_registry');
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// ─── Env（轻量版，兼容 Loon / Surge / QX / Stash）────────────────────────────
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon  = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.get  = (req, cb) => this.send(req, 'GET',  cb);
    this.post = (req, cb) => this.send(req, 'POST', cb);
    this.send = (req, method, cb) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === 'POST' ? $httpClient.post : $httpClient.get;
            fn(req, (err, resp, data) => {
                if (resp) { resp.body = data; resp.statusCode = resp.status || resp.statusCode; }
                cb(err, resp, data);
            });
        } else if (this.isQuanX()) {
            req.method = method;
            $task.fetch(req).then(
                (r) => { r.status = r.statusCode; cb(null, r, r.body); },
                (e) => cb(e.error || e, null, null)
            );
        }
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_wps_wps_cookie() {
/**
 * WPS · Cookie 抓取
 *
 * 抓取:打开「WPS」APP → 进任意活动页(任务中心/福利中心,如「天天领福利」)→ 自动触发 page_info,抓 wps_sid;多个账号切换登录后各抓一次
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 */

const $ = new Env("WPS [Cookie]");

const CK_KEY = "wps_sid"; // 旧版单账号存法,签到脚本运行时会并入列表
const LIST_KEY = "wps_accounts"; // 账号列表 [{uid, sid}],按 uid 去重:同号重抓覆盖,新号追加

(async function main() {
    if (typeof $request === "undefined") {
        $.log("[ERROR] 该脚本仅作为 http-request 重写脚本运行");
        return;
    }
    if ($request.method === "OPTIONS") return;

    // page_info 请求头里带整套 cookie,从中只取 wps_sid(域 wps.cn 的持久登录态,不轮换、无需刷新)
    const cookie = ($request.headers["Cookie"] || $request.headers["cookie"] || "");
    const m = cookie.match(/(?:^|;\s*)wps_sids?=([^;]+)/);
    if (!m) {
        $.log("[WARN] 请求头里没找到 wps_sid,可能该请求未带登录态,换个活动页重试");
        return;
    }
    const sid = m[1];

    let list = [];
    try { list = JSON.parse($.getdata(LIST_KEY) || "[]"); } catch (e) {}
    if (!Array.isArray(list)) list = [];
    if ($.getdata(CK_KEY) === sid) $.setdata("", CK_KEY); // 旧存法里就是这个号,放进列表后不再重复跑
    if (list.some((a) => a && a.sid === sid)) {
        $.log("[INFO] wps_sid 未变,跳过更新");
        return;
    }

    // 用这个 wps_sid 查账号 ID,按 ID 判断是新号还是同号重新登录
    let uid = "";
    try {
        const ua = $request.headers["User-Agent"] || $request.headers["user-agent"] || "";
        const j = JSON.parse(await get("https://account.wps.cn/api/v3/islogin", sid, ua));
        if (j.result !== "ok" || !j.userid) {
            $.log(`[WARN] 抓到的 wps_sid 未登录或已失效: ${JSON.stringify(j).slice(0, 200)}`);
            return;
        }
        uid = String(j.userid);
    } catch (e) {
        $.log(`[WARN] 查账号失败,本次未保存,稍后再进活动页: ${e}`);
        return;
    }

    const i = list.findIndex((a) => a && a.uid === uid);
    const changed = i < 0 || list[i].sid !== sid;
    if (i >= 0) list[i] = { uid, sid };
    else list.push({ uid, sid });
    $.setdata(JSON.stringify(list), LIST_KEY);
    $.log(`[INFO] 已保存 ${maskUid(uid)} (${maskSid(sid)}),共 ${list.length} 个账号`);
    $.setdata("", "wps_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
    if (changed) $.setdata(String(Date.now()), "wps_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.msg("WPS", "✅ WPS Cookie 获取成功", `ℹ️ 账号:${maskUid(uid)}${i >= 0 ? "(已更新)" : "(新增)"}\nℹ️ 已保存:${list.length} 个账号`);
})().catch((e) => $.log("[ERROR] cookie 抓取失败: " + e)).finally(() => $.done());

function get(url, sid, ua) {
    const req = { url, headers: { "Cookie": `wps_sid=${sid}; wps_sids=${sid}`, "User-Agent": ua } };
    return new Promise((resolve, reject) => {
        if (typeof $task !== "undefined") {
            req.method = "GET";
            $task.fetch(req).then((r) => resolve(r.body), (e) => reject(e.error || e));
        } else {
            $httpClient.get(req, (err, resp, data) => (err ? reject(err) : resolve(data)));
        }
    });
}

function maskUid(uid) {
    return uid.length > 5 ? uid.slice(0, 3) + "***" + uid.slice(-2) : uid.slice(0, 1) + "***";
}

function maskSid(s) {
    if (!s || s.length < 12) return "已获取";
    return s.slice(0, 6) + "***" + s.slice(-4);
}

function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== "undefined";
    this.isQuanX = () => typeof $task !== "undefined";
    this.isLoon = () => typeof $loon !== "undefined";
    this.log = (...a) => console.log(a.join("\n"));
    this.msg = (t = this.name, s = "", b = "") => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(["", "====📣" + t + "====", s, b].filter(Boolean).join("\n"));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.done = (v = {}) => { if (typeof $done !== "undefined") $done(v); };
}
}

function script_dreame_dreame() {
/**
 * 追觅 · 追觅商城每日签到,得积分 / 成长值,支持连签奖励
 *
 * 抓取:打开「追觅」APP → 进入「商城」或「我的」页,抓 Cookie
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = cn-wxmall.dreame.tech
 * [Script]
 * request if ${url} ~= /^https:\/\/cn-wxmall\.dreame\.tech\/main\/my\/info/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js") with tag="追觅 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/dreame.png", requires_body=true
 * cron "33 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js") with tag="追觅签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/dreame.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = cn-wxmall.dreame.tech
 * [Script]
 * 追觅 Cookie = type=http-request,pattern=^https:\/\/cn-wxmall\.dreame\.tech\/main\/my\/info,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/dreame.png
 * 追觅签到 = type=cron,cronexp=33 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/dreame.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = cn-wxmall.dreame.tech
 * [rewrite_local]
 * ^https:\/\/cn-wxmall\.dreame\.tech\/main\/my\/info url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js
 * [task_local]
 * 33 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js, tag=追觅签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/dreame.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 追觅签到
 *       cron: '33 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "cn-wxmall.dreame.tech"
 *   script:
 *     - match: ^https:\/\/cn-wxmall\.dreame\.tech\/main\/my\/info
 *       name: 追觅 Cookie
 *       type: request
 *       require-body: true
 * script-providers:
 *   追觅签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/dreame/dreame.js
 *     interval: 86400
 */

const $ = new Env("追觅");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 dreame_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("dreame_detail"), st = get("dreame_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "dreame_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/dreame 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('dreame_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = 'dreame_data';
const BASE   = 'https://cn-wxmall.dreame.tech/main/member-center';

// 签名盐:body 字段排序后作为 security_key 字段参与 md5(详见本地 project.md)
const SALT = 'b_m3h^jWfA9jp';
// 客户端固定标识(所有用户一致,非隐私;随 app 版本走,失效就重抓一次包对照)
const CLIENT = {
    'client-id':      'dreame_appv1',
    'store-id':       'dreame_appv1',
    'dreame-api':     'i_1666147923',
    'dreame-version': '2.1.6',
};
const SDK_VERSION  = '20';
const VERSION_CODE = '1220';

// ─── 入口 ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("dreame_clear") || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("false", "dreame_clear");
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            return $.done();
        }
        try {
            await main();
        } catch (e) {
            saveStatus('fail', String(e));
            $.msg($.name, '❌ 运行异常', String(e));
        } finally {
            $.done();
        }
    })();
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
// 触发条件: 打开追觅 APP →「商城」或「我的」, my/info 请求 body 里带 sessid + user_id
function getCookie() {
    let raw = $request.body || '';

    // 实际传输是 url-encoded form;个别抓包/平台可能给 base64,做兜底
    let params = parseForm(raw);
    if (!params.sessid) {
        try { params = parseForm(b64decode(raw)); } catch (e) { /* ignore */ }
    }

    const sessid = params.sessid;
    if (!sessid) {
        $.msg($.name, '⚠️ 未提取到 sessid',
            '请确认已开启 MITM 并打开追觅「商城 / 我的」页面');
        return;
    }

    // user_id 优先取 body,兜底从 sessid(JWT)的 sub 里解
    const userId = params.user_id || userIdFromJwt(sessid) || '';
    if (!userId) {
        $.msg($.name, '⚠️ 未提取到 user_id', '请重新打开页面再试');
        return;
    }

    let ckChanged = true;
    try { ckChanged = JSON.parse($.getdata(CK_KEY) || '{}').sessid !== sessid; } catch (e) {}
    $.setdata(JSON.stringify({ sessid, user_id: userId }), CK_KEY);
    if (ckChanged) $.setdata(String(Date.now()), 'dreame_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.setdata('', 'dreame_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
    $.msg($.name, '✅ 追觅 Cookie 获取成功',
        `user_id: ${userId}\nsessid: ${maskToken(sessid)}`);
}

// ─── 签到主逻辑 ──────────────────────────────────────────────────────────────
async function main() {
    const raw = $.getdata(CK_KEY);
    if (!raw) {
        saveStatus('none', '未抓取 Cookie');
        $.msg($.name, '🚫 缺少 Cookie',
            '请先开启重写规则,打开追觅 APP「商城 / 我的」页面');
        return;
    }

    let ck;
    try {
        ck = JSON.parse(raw);
    } catch (e) {
        saveStatus('cookie', 'Cookie 解析失败');
        $.msg($.name, '🚫 Cookie 解析失败', '请清空后重新触发抓取');
        return;
    }
    if (!ck.sessid || !ck.user_id) {
        saveStatus('cookie', 'Cookie 不完整');
        $.msg($.name, '🚫 Cookie 不完整', '请重新打开页面抓取');
        return;
    }

    // 1. 查签到状态
    const status = await call('sign-in-status', ck);
    if (!status || status.iRet !== 1) {
        const m = (status && status.sMsg) || '无响应';
        // sessid 过期 / 失效在这一步暴露(返回鉴权类错误)
        saveStatus('fail', `状态查询失败:${m}`);
        $.msg($.name, '❌ 状态查询失败', `${m}\n(若提示登录失效,请重新抓 Cookie)`);
        return;
    }
    if (status.data && status.data.todaySignedIn === true) {
        saveStatus('ok', '今日已签到', await pointAsset(ck));
        $.msg($.name, '✨ 今日已签到',
            `连签 ${status.data.continueSignDays || 0} 天`);
        return;
    }

    // 2. 执行签到
    const r = await call('sign-in', ck);
    if (!r || r.iRet !== 1) {
        const m = (r && r.sMsg) || JSON.stringify(r).slice(0, 200);
        saveStatus(/已签|签过/.test(m) ? 'ok' : 'fail', m);
        if (/已签|签过/.test(m)) {
            $.msg($.name, '✨ 今日已签到', m);
        } else {
            $.msg($.name, '❌ 签到失败', m);
        }
        return;
    }

    // 3. 拼通知:连签天数 / 今日积分 / 总积分(失败不影响签到主结果)
    let continueDays = '', todayPoint = '', total = '', asset;
    try {
        const info = await call('continue-sign-info', ck);
        if (info && info.iRet === 1 && info.data) {
            todayPoint = info.data.todaySignInPoint != null ? `+${info.data.todaySignInPoint} 积分` : '';
        }
        const score = await call('score-get', ck);
        if (score && score.iRet === 1 && score.data) {
            total = score.data.totalPoints != null ? `总积分 ${score.data.totalPoints}` : '';
            if (score.data.totalPoints != null) asset = `积分 ${score.data.totalPoints}`;
        }
        // 签到响应或再查一次 status 拿连签天数
        const st2 = await call('sign-in-status', ck);
        if (st2 && st2.iRet === 1 && st2.data) {
            continueDays = st2.data.continueSignDays != null ? `连签 ${st2.data.continueSignDays} 天` : '';
        }
    } catch (e) {
        debug('拼通知阶段异常,忽略: ' + e);
    }

    const body = [todayPoint, continueDays, total].filter(Boolean).join(' · ') || '签到成功';
    saveStatus('ok', body, asset);
    $.msg($.name, '✅ 追觅签到成功', body);
}

// ─── 调一次 member-center 接口 ───────────────────────────────────────────────
function call(endpoint, ck, extra = {}) {
    return new Promise((resolve) => {
        const params = {
            user_id:     ck.user_id,
            sessid:      ck.sessid,
            sdkVersion:  SDK_VERSION,
            versionCode: VERSION_CODE,
            sign_time:   String(Math.floor(Date.now() / 1000)),
            ...extra,
        };
        const sign = buildSign(params);          // dreame-sign(放 header)
        const body = buildBody(params);          // form body(不含 security_key / sign)

        const opts = {
            url: `${BASE}/${endpoint}`,
            headers: {
                'content-type':    'application/x-www-form-urlencoded',
                'accept':          '*/*',
                'accept-language': 'zh-CN,zh-Hans;q=0.9',
                'dreame-sign':     sign,
                'user-agent':      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) ' +
                                   'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148_DreameHome',
                ...CLIENT,
            },
            body,
            timeout: 10000,
        };

        debug(`[${endpoint}] sign=${sign.slice(0, 8)}... sign_time=${params.sign_time}`);
        $.post(opts, (err, _resp, data) => {
            if (err) {
                debug(`[${endpoint}] 错误: ${JSON.stringify(err)}`);
                resolve(null);
                return;
            }
            try {
                resolve(JSON.parse(data));
            } catch (e) {
                debug(`[${endpoint}] 响应解析失败: ${String(data).slice(0, 300)}`);
                resolve(null);
            }
        });
    });
}

// 签名: 把盐塞进 security_key 字段, 所有 key 排序后拼 "k=v&k=v..." 再 md5
// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === 'fail' && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = 'cookie';
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === 'ok' && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata('dreame_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('dreame_status', keep ? keepReward(keep, { s, msg, asset, exp: cookieExp() }) : { s, msg, asset, exp: cookieExp() }, { name: '追觅', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/dreame', open: 'https://apps.apple.com/app/id1564419343' });
}

function buildSign(params) {
    const p = { ...params, security_key: SALT };
    const s = Object.keys(p).sort().map(k => `${k}=${p[k]}`).join('&');
    return md5(s);
}

// 发送 body: 普通 url-encoded form(不含 security_key, 不含 sign)
function buildBody(params) {
    return Object.keys(params)
        .map(k => `${k}=${encodeURIComponent(params[k])}`)
        .join('&');
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
function parseForm(str) {
    const out = {};
    if (!str) return out;
    for (const seg of String(str).split('&')) {
        const i = seg.indexOf('=');
        if (i < 0) continue;
        const k = seg.slice(0, i);
        const v = seg.slice(i + 1);
        try { out[k] = decodeURIComponent(v); } catch (e) { out[k] = v; }
    }
    return out;
}

// 积分总数(和追觅同一套 member-center 的 score-get);查不到就不写
async function pointAsset(ck) {
    const score = await call('score-get', ck);
    return score && score.iRet === 1 && score.data && score.data.totalPoints != null ? `积分 ${score.data.totalPoints}` : undefined;
}

// 从 sessid(JWT)的 payload.sub 里取 user_id(body 没带时的兜底)
function userIdFromJwt(jwt) {
    try {
        const parts = String(jwt).split('.');
        if (parts.length < 2) return '';
        const b64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
        // atob on iOS requires length to be a multiple of 4
        const padded = b64 + '='.repeat((4 - b64.length % 4) % 4);
        const payload = JSON.parse(b64decode(padded));
        const sub = payload.sub || {};
        return sub.user_id || sub.uid || '';
    } catch (e) {
        return '';
    }
}

function b64decode(s) {
    if (typeof Buffer !== 'undefined') return Buffer.from(s, 'base64').toString('utf-8');
    if (typeof atob !== 'undefined') return decodeURIComponent(escape(atob(s)));
    return '';
}

function maskToken(s) {
    if (!s || s.length < 12) return '***';
    return s.slice(0, 6) + '...' + s.slice(-4);
}

// 调试日志:BoxJS 设 dreame_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata("dreame_debug") || "false") !== "true") return;
    $.log(`[DEBUG] ${typeof content === "string" ? content : JSON.stringify(content)}`);
}

/**
 * 轻量 MD5 实现 (基于 Joseph Myers 公版实现 v2.2,~3KB)
 * 输入 utf-8 字符串,输出 32 位小写 hex
 */
function md5(str) {
    function rotateLeft(lValue, iShiftBits) {
        return (lValue << iShiftBits) | (lValue >>> (32 - iShiftBits));
    }
    function addUnsigned(lX, lY) {
        const lX8 = (lX & 0x80000000), lY8 = (lY & 0x80000000);
        const lX4 = (lX & 0x40000000), lY4 = (lY & 0x40000000);
        const lResult = (lX & 0x3FFFFFFF) + (lY & 0x3FFFFFFF);
        if (lX4 & lY4) return (lResult ^ 0x80000000 ^ lX8 ^ lY8);
        if (lX4 | lY4) {
            if (lResult & 0x40000000) return (lResult ^ 0xC0000000 ^ lX8 ^ lY8);
            else return (lResult ^ 0x40000000 ^ lX8 ^ lY8);
        }
        return (lResult ^ lX8 ^ lY8);
    }
    function F(x, y, z) { return (x & y) | ((~x) & z); }
    function G(x, y, z) { return (x & z) | (y & (~z)); }
    function H(x, y, z) { return (x ^ y ^ z); }
    function I(x, y, z) { return (y ^ (x | (~z))); }
    function FF(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(F(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function GG(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(G(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function HH(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(H(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function II(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(I(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function convertToWordArray(str) {
        let lWordCount;
        const lMessageLength = str.length;
        const lNumberOfWords_temp1 = lMessageLength + 8;
        const lNumberOfWords_temp2 = (lNumberOfWords_temp1 - (lNumberOfWords_temp1 % 64)) / 64;
        const lNumberOfWords = (lNumberOfWords_temp2 + 1) * 16;
        const lWordArray = Array(lNumberOfWords - 1);
        let lBytePosition = 0;
        let lByteCount = 0;
        while (lByteCount < lMessageLength) {
            lWordCount = (lByteCount - (lByteCount % 4)) / 4;
            lBytePosition = (lByteCount % 4) * 8;
            lWordArray[lWordCount] = (lWordArray[lWordCount] | (str.charCodeAt(lByteCount) << lBytePosition));
            lByteCount++;
        }
        lWordCount = (lByteCount - (lByteCount % 4)) / 4;
        lBytePosition = (lByteCount % 4) * 8;
        lWordArray[lWordCount] = lWordArray[lWordCount] | (0x80 << lBytePosition);
        lWordArray[lNumberOfWords - 2] = lMessageLength << 3;
        lWordArray[lNumberOfWords - 1] = lMessageLength >>> 29;
        return lWordArray;
    }
    function wordToHex(lValue) {
        let WordToHexValue = "", WordToHexValue_temp = "", lByte, lCount;
        for (lCount = 0; lCount <= 3; lCount++) {
            lByte = (lValue >>> (lCount * 8)) & 255;
            WordToHexValue_temp = "0" + lByte.toString(16);
            WordToHexValue = WordToHexValue + WordToHexValue_temp.substr(WordToHexValue_temp.length - 2, 2);
        }
        return WordToHexValue;
    }
    function utf8Encode(string) {
        string = string.replace(/\r\n/g, "\n");
        let utftext = "";
        for (let n = 0; n < string.length; n++) {
            const c = string.charCodeAt(n);
            if (c < 128) utftext += String.fromCharCode(c);
            else if ((c > 127) && (c < 2048)) {
                utftext += String.fromCharCode((c >> 6) | 192);
                utftext += String.fromCharCode((c & 63) | 128);
            } else {
                utftext += String.fromCharCode((c >> 12) | 224);
                utftext += String.fromCharCode(((c >> 6) & 63) | 128);
                utftext += String.fromCharCode((c & 63) | 128);
            }
        }
        return utftext;
    }
    let x = [], k, AA, BB, CC, DD, a, b, c, d;
    const S11 = 7, S12 = 12, S13 = 17, S14 = 22;
    const S21 = 5, S22 = 9, S23 = 14, S24 = 20;
    const S31 = 4, S32 = 11, S33 = 16, S34 = 23;
    const S41 = 6, S42 = 10, S43 = 15, S44 = 21;
    str = utf8Encode(str);
    x = convertToWordArray(str);
    a = 0x67452301; b = 0xEFCDAB89; c = 0x98BADCFE; d = 0x10325476;
    for (k = 0; k < x.length; k += 16) {
        AA = a; BB = b; CC = c; DD = d;
        a = FF(a, b, c, d, x[k + 0], S11, 0xD76AA478);
        d = FF(d, a, b, c, x[k + 1], S12, 0xE8C7B756);
        c = FF(c, d, a, b, x[k + 2], S13, 0x242070DB);
        b = FF(b, c, d, a, x[k + 3], S14, 0xC1BDCEEE);
        a = FF(a, b, c, d, x[k + 4], S11, 0xF57C0FAF);
        d = FF(d, a, b, c, x[k + 5], S12, 0x4787C62A);
        c = FF(c, d, a, b, x[k + 6], S13, 0xA8304613);
        b = FF(b, c, d, a, x[k + 7], S14, 0xFD469501);
        a = FF(a, b, c, d, x[k + 8], S11, 0x698098D8);
        d = FF(d, a, b, c, x[k + 9], S12, 0x8B44F7AF);
        c = FF(c, d, a, b, x[k + 10], S13, 0xFFFF5BB1);
        b = FF(b, c, d, a, x[k + 11], S14, 0x895CD7BE);
        a = FF(a, b, c, d, x[k + 12], S11, 0x6B901122);
        d = FF(d, a, b, c, x[k + 13], S12, 0xFD987193);
        c = FF(c, d, a, b, x[k + 14], S13, 0xA679438E);
        b = FF(b, c, d, a, x[k + 15], S14, 0x49B40821);
        a = GG(a, b, c, d, x[k + 1], S21, 0xF61E2562);
        d = GG(d, a, b, c, x[k + 6], S22, 0xC040B340);
        c = GG(c, d, a, b, x[k + 11], S23, 0x265E5A51);
        b = GG(b, c, d, a, x[k + 0], S24, 0xE9B6C7AA);
        a = GG(a, b, c, d, x[k + 5], S21, 0xD62F105D);
        d = GG(d, a, b, c, x[k + 10], S22, 0x2441453);
        c = GG(c, d, a, b, x[k + 15], S23, 0xD8A1E681);
        b = GG(b, c, d, a, x[k + 4], S24, 0xE7D3FBC8);
        a = GG(a, b, c, d, x[k + 9], S21, 0x21E1CDE6);
        d = GG(d, a, b, c, x[k + 14], S22, 0xC33707D6);
        c = GG(c, d, a, b, x[k + 3], S23, 0xF4D50D87);
        b = GG(b, c, d, a, x[k + 8], S24, 0x455A14ED);
        a = GG(a, b, c, d, x[k + 13], S21, 0xA9E3E905);
        d = GG(d, a, b, c, x[k + 2], S22, 0xFCEFA3F8);
        c = GG(c, d, a, b, x[k + 7], S23, 0x676F02D9);
        b = GG(b, c, d, a, x[k + 12], S24, 0x8D2A4C8A);
        a = HH(a, b, c, d, x[k + 5], S31, 0xFFFA3942);
        d = HH(d, a, b, c, x[k + 8], S32, 0x8771F681);
        c = HH(c, d, a, b, x[k + 11], S33, 0x6D9D6122);
        b = HH(b, c, d, a, x[k + 14], S34, 0xFDE5380C);
        a = HH(a, b, c, d, x[k + 1], S31, 0xA4BEEA44);
        d = HH(d, a, b, c, x[k + 4], S32, 0x4BDECFA9);
        c = HH(c, d, a, b, x[k + 7], S33, 0xF6BB4B60);
        b = HH(b, c, d, a, x[k + 10], S34, 0xBEBFBC70);
        a = HH(a, b, c, d, x[k + 13], S31, 0x289B7EC6);
        d = HH(d, a, b, c, x[k + 0], S32, 0xEAA127FA);
        c = HH(c, d, a, b, x[k + 3], S33, 0xD4EF3085);
        b = HH(b, c, d, a, x[k + 6], S34, 0x4881D05);
        a = HH(a, b, c, d, x[k + 9], S31, 0xD9D4D039);
        d = HH(d, a, b, c, x[k + 12], S32, 0xE6DB99E5);
        c = HH(c, d, a, b, x[k + 15], S33, 0x1FA27CF8);
        b = HH(b, c, d, a, x[k + 2], S34, 0xC4AC5665);
        a = II(a, b, c, d, x[k + 0], S41, 0xF4292244);
        d = II(d, a, b, c, x[k + 7], S42, 0x432AFF97);
        c = II(c, d, a, b, x[k + 14], S43, 0xAB9423A7);
        b = II(b, c, d, a, x[k + 5], S44, 0xFC93A039);
        a = II(a, b, c, d, x[k + 12], S41, 0x655B59C3);
        d = II(d, a, b, c, x[k + 3], S42, 0x8F0CCC92);
        c = II(c, d, a, b, x[k + 10], S43, 0xFFEFF47D);
        b = II(b, c, d, a, x[k + 1], S44, 0x85845DD1);
        a = II(a, b, c, d, x[k + 8], S41, 0x6FA87E4F);
        d = II(d, a, b, c, x[k + 15], S42, 0xFE2CE6E0);
        c = II(c, d, a, b, x[k + 6], S43, 0xA3014314);
        b = II(b, c, d, a, x[k + 13], S44, 0x4E0811A1);
        a = II(a, b, c, d, x[k + 4], S41, 0xF7537E82);
        d = II(d, a, b, c, x[k + 11], S42, 0xBD3AF235);
        c = II(c, d, a, b, x[k + 2], S43, 0x2AD7D2BB);
        b = II(b, c, d, a, x[k + 9], S44, 0xEB86D391);
        a = addUnsigned(a, AA); b = addUnsigned(b, BB);
        c = addUnsigned(c, CC); d = addUnsigned(d, DD);
    }
    return (wordToHex(a) + wordToHex(b) + wordToHex(c) + wordToHex(d)).toLowerCase();
}

// Cookie(sessid 是 JWT)的过期时间,毫秒;JWT 里没有 exp 就不写
function cookieExp() {
    try {
        const b64 = String(JSON.parse($.getdata(CK_KEY) || '{}').sessid).split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
        const exp = JSON.parse(b64decode(b64 + '='.repeat((4 - b64.length % 4) % 4))).exp;
        return typeof exp === 'number' ? exp * 1000 : undefined;
    } catch (e) {
        return undefined;
    }
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== 's' && k !== 'msg') out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== 'undefined' ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== 'undefined' ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read('checkin_registry') || '{}') || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), 'checkin_registry');
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// @Chavy Env
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon  = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.get  = (req, cb) => this.send(req, 'GET',  cb);
    this.post = (req, cb) => this.send(req, 'POST', cb);
    this.send = (req, method, cb) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === 'POST' ? $httpClient.post : $httpClient.get;
            fn(req, (err, resp, data) => {
                if (resp) { resp.body = data; resp.statusCode = resp.status || resp.statusCode; }
                cb(err, resp, data);
            });
        } else if (this.isQuanX()) {
            req.method = method;
            $task.fetch(req).then(
                (r) => { r.status = r.statusCode; cb(null, r, r.body); },
                (e) => cb(e.error || e, null, null)
            );
        }
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_baidunetdisk_baidunetdisk() {
/**
 * 百度网盘 · 会员成长值每日签到 + 每日答题,助力 SVIP 升级
 *
 * 抓取:打开百度网盘 APP →「我的」→「签到 / 会员」页面停留 1 秒,抓 Cookie
 * 签到:cron 定时自动签到 + 答题(都加会员成长值)
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = pan.baidu.com
 * [Script]
 * request if ${url} ~= /^https:\/\/pan\.baidu\.com\/coins\/taskcenter\/signinlist/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js") with tag="百度网盘 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/baidunetdisk.png"
 * cron "15 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js") with tag="百度网盘签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/baidunetdisk.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = pan.baidu.com
 * [Script]
 * 百度网盘 Cookie = type=http-request,pattern=^https:\/\/pan\.baidu\.com\/coins\/taskcenter\/signinlist,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/baidunetdisk.png
 * 百度网盘签到 = type=cron,cronexp=15 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/baidunetdisk.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = pan.baidu.com
 * [rewrite_local]
 * ^https:\/\/pan\.baidu\.com\/coins\/taskcenter\/signinlist url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js
 * [task_local]
 * 15 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js, tag=百度网盘签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/baidunetdisk.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 百度网盘签到
 *       cron: '15 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "pan.baidu.com"
 *   script:
 *     - match: ^https:\/\/pan\.baidu\.com\/coins\/taskcenter\/signinlist
 *       name: 百度网盘 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   百度网盘签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/baidunetdisk/baidunetdisk.js
 *     interval: 86400
 */

const $ = new Env("百度网盘");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 baidunetdisk_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("baidunetdisk_detail"), st = get("baidunetdisk_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "baidunetdisk_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/baidunetdisk 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('baidunetdisk_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY    = 'baidunetdisk_data';
const TRACK_KEY = 'baidunetdisk_track';   // 成长值基线 {value,ts},用真实变化算"约 N 天"
const API       = 'https://pan.baidu.com';
const COMMON  = 'app_id=250528&web=5';                       // 会员成长值(WAP)系统通用参数
const REFERER = 'https://pan.baidu.com/wap/svip/growth/task';
// 通用浏览器 UA(所有用户一致、无任何个人/设备痕迹;成长值是 WAP 系统,按浏览器身份请求)
const UA = 'Mozilla/5.0 (Linux; Android 11; Pixel 5) AppleWebKit/537.36 ' +
           '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

// 会员成长值 → SVIP 等级阈值(升级到 SVIPn 所需成长值,平台稳定配置;SVIP10 满级)
const LEVEL_THRESHOLDS = {
    2: 1000, 3: 3000, 4: 7000, 5: 15000, 6: 27000,
    7: 43000, 8: 56000, 9: 68000, 10: 100000,
};
// 每日会员成长值(按购买的产品类型给,与等级无关;有效期内不衰减)→ 估算到 SVIP10 还要几天
const DAILY_GROWTH = {
    vip2_1m: 20, vip2_1m_auto: 20, vip2_1y: 30, vip2_1y_auto: 30,
    vip2_3m: 20, vip2_3m_auto: 20, vip2_7d_1m_auto: 20, vip2_vipv2_upgrade_svip: 20,
    vip1_1m: 5, vip1_1y: 12, vip1_3m: 10,
};

// ─── 入口 ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("baidunetdisk_clear") || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("", TRACK_KEY);
            $.setdata("false", "baidunetdisk_clear");
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            return $.done();
        }
        try {
            await main();
        } catch (e) {
            saveStatus('fail', String(e));
            $.msg($.name, '❌ 运行异常', String(e));
        } finally {
            $.done();
        }
    })();
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
// 触发条件: 打开网盘「我的 → 签到 / 会员」页,signinlist 请求带完整 Cookie(BDUSS/STOKEN)
function getCookie() {
    const cookie = normalizeCookie(headerVal('cookie'));
    if (!cookie || !/BDUSS=/.test(cookie)) {
        $.msg($.name, '⚠️ 未抓到有效 Cookie',
            '请确认已开启 MITM 并打开网盘「我的 → 签到 / 会员」页');
        return;
    }
    const ckChanged = ((($.getdata(CK_KEY) || '').match(/BDUSS=([^;]+)/) || [])[1]) !== (cookie.match(/BDUSS=([^;]+)/) || [])[1];
    $.setdata(cookie, CK_KEY);
    if (ckChanged) $.setdata(String(Date.now()), 'baidunetdisk_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.setdata('', 'baidunetdisk_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
    const uid = (cookie.match(/BDUSS=([^;]{0,8})/) || [])[1] || '';
    $.msg($.name, '✅ 百度网盘 Cookie 获取成功', `BDUSS: ${uid}…`);
}

// ─── 签到主逻辑 ──────────────────────────────────────────────────────────────
async function main() {
    const cookie = $.getdata(CK_KEY);
    if (!cookie) {
        saveStatus('none', '未抓取 Cookie');
        $.msg($.name, '🚫 缺少 Cookie',
            '请先开启重写规则,打开网盘「我的 → 签到 / 会员」页面');
        return;
    }

    // 1. 成长值签到
    const signRes = await api(`/rest/2.0/membership/level?${COMMON}&method=signin`, cookie);
    debug('[signin] ' + signRes.slice(0, 200));
    if (!signRes) {
        saveStatus('fail', '签到无响应');
        $.msg($.name, '❌ 签到失败', '无响应\n(若 Cookie 失效,请重新打开网盘签到页抓取)');
        return;
    }
    if (/("errno"|"error_code")\s*:\s*-?(6|2|110)\b/.test(signRes) || /not login|登录/.test(signRes)) {
        saveStatus('cookie', '登录失效');
        $.msg($.name, '🚫 登录失效', '请重新打开网盘「我的 → 签到 / 会员」页抓 Cookie');
        return;
    }
    const signPts = num(signRes, /"points"\s*:\s*(\d+)/);     // 签到加的成长值
    const signTip = signPts ? `签到 +${signPts}` : '签到已完成';

    // 2. 每日答题(答案在取题响应里直接给,回填即可,额外加成长值)
    let answerTip = '';
    let answerPts = 0;
    try {
        const q = await api(`/act/v2/membergrowv2/getdailyquestion?${COMMON}`, cookie);
        const askId  = num(q, /"ask_id"\s*:\s*(\d+)/);
        const answer = num(q, /"answer"\s*:\s*(\d+)/);
        if (askId && answer != null) {
            const a = await api(`/act/v2/membergrowv2/answerquestion?${COMMON}&ask_id=${askId}&answer=${answer}`, cookie);
            debug('[answer] ' + a.slice(0, 200));
            answerPts = num(a, /"score"\s*:\s*(\d+)/) || 0;
            answerTip = answerPts ? ` · 答题 +${answerPts}` : ' · 答题已完成';
        } else {
            answerTip = ' · 答题已完成';   // 今日无题 / 已答
        }
    } catch (e) {
        debug('答题阶段异常,忽略: ' + e);
    }

    // 3. 查会员成长值 / 等级 → 距 SVIP10 进度
    const tail = await growthTail(cookie, (signPts || 0) + answerPts);

    saveStatus('ok', `${signTip}${answerTip}`, $.growth != null ? `成长值 ${$.growth}` : undefined);
    $.msg($.name, '✅ 百度网盘成长值签到', `${signTip}${answerTip}${tail}`);
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === 'fail' && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = 'cookie';
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === 'ok' && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata('baidunetdisk_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('baidunetdisk_status', keep ? keepReward(keep, { s, msg, asset }) : { s, msg, asset }, { name: '百度网盘', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/baidunetdisk', open: 'https://apps.apple.com/app/id547166701' });
}

// 拼「会员成长值 / 等级 / 距下一级 + 估算天数」尾巴(失败不影响主结果)
async function growthTail(cookie, todayGain) {
    try {
        const u = await api(`/rest/2.0/membership/user?${COMMON}&method=query`, cookie);
        const L = num(u, /"current_level"\s*:\s*(\d+)/);
        const V = num(u, /"current_value"\s*:\s*(\d+)/);
        if (L == null || V == null) return '';
        $.growth = V;
        let t = ` · SVIP${L} 成长值 ${V}`;
        const next = LEVEL_THRESHOLDS[L + 1];
        if (next != null) {
            const gap = next - V;
            t += ` · 距 SVIP${L + 1} 还差 ${gap}`;
            const perDay = dailyRate(V, str(u, /"product_type"\s*:\s*"(.*?)"/), todayGain);
            if (perDay > 0 && gap > 0) t += `(约 ${Math.ceil(gap / perDay)} 天)`;
        } else {
            t += ' · 已满级';
        }
        return t;
    } catch (e) {
        debug('查成长值异常,忽略: ' + e);
        return '';
    }
}

// 每日成长速率:优先用「成长值真实变化 ÷ 经过天数」(涵盖 app+web+答题+会员所有来源);
// 首次跑没基线、或同日重跑(不足 ~1 天)时,退回「会员每日 + 今日所得」估算
function dailyRate(V, ptype, todayGain) {
    const now = Date.now();
    try {
        const tk = JSON.parse($.getdata(TRACK_KEY) || 'null');
        if (tk && tk.value != null && tk.ts) {
            const days = (now - tk.ts) / 86400000;
            if (days >= 0.8 && V > tk.value) return (V - tk.value) / days;   // 实测日均
        } else {
            $.setdata(JSON.stringify({ value: V, ts: now }), TRACK_KEY);     // 建立基线
        }
    } catch (e) {
        debug('成长值基线读写异常: ' + e);
    }
    return (DAILY_GROWTH[ptype] || 0) + (todayGain || 0);                    // 兜底估算
}

// ─── 调一次 pan.baidu.com 接口(GET,鉴权靠 Cookie),返回原始文本 ─────────────
function api(path, cookie) {
    return new Promise((resolve) => {
        const opts = {
            url: `${API}${path}`,
            headers: {
                'Host':             'pan.baidu.com',
                'Accept':           'application/json, text/plain, */*',
                'Accept-Language':  'zh-CN,zh-Hans;q=0.9',
                'X-Requested-With': 'XMLHttpRequest',
                'Referer':          REFERER,
                'User-Agent':       UA,
                'Cookie':           cookie,
            },
            timeout: 10000,
        };
        $.get(opts, (err, _resp, data) => {
            if (err) { debug(`[api ${path}] 错误: ${JSON.stringify(err)}`); resolve(''); return; }
            resolve(String(data || ''));
        });
    });
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
function num(s, re) { const m = re.exec(s); return m ? parseInt(m[1], 10) : null; }
function str(s, re) { const m = re.exec(s); return m ? m[1] : ''; }

// 取请求头(大小写不敏感)
function headerVal(name) {
    const h = $request.headers || {};
    const low = name.toLowerCase();
    for (const k in h) if (k.toLowerCase() === low) return h[k];
    return '';
}

// HTTP/2 下多 cookie 头被合并时可能残留换行 + 重复 "cookie:" 前缀,清掉
function normalizeCookie(s) {
    return String(s || '')
        .replace(/\r?\n\s*cookie:\s*/gi, '; ')
        .replace(/\s+/g, ' ')
        .trim();
}

// 调试日志:BoxJS 设 baidunetdisk_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata("baidunetdisk_debug") || "false") !== "true") return;
    $.log(`[DEBUG] ${typeof content === "string" ? content : JSON.stringify(content)}`);
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== 's' && k !== 'msg') out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== 'undefined' ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== 'undefined' ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read('checkin_registry') || '{}') || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), 'checkin_registry');
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// @Chavy Env
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon  = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.get  = (req, cb) => this.send(req, 'GET',  cb);
    this.post = (req, cb) => this.send(req, 'POST', cb);
    this.send = (req, method, cb) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === 'POST' ? $httpClient.post : $httpClient.get;
            fn(req, (err, resp, data) => {
                if (resp) { resp.body = data; resp.statusCode = resp.status || resp.statusCode; }
                cb(err, resp, data);
            });
        } else if (this.isQuanX()) {
            req.method = method;
            $task.fetch(req).then(
                (r) => { r.status = r.statusCode; cb(null, r, r.body); },
                (e) => cb(e.error || e, null, null)
            );
        }
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_laifen_laifen() {
/**
 * 徕芬 · 徕芬 App「会员签到」每日签到领积分
 *
 * 抓取:打开徕芬 App →「我的」页,自动抓登录 Cookie
 * 签到:cron 定时自动签到(Cookie 每次签到自动续期)
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = app-gw.shuye.com
 * [Script]
 * request if ${url} ~= /^https:\/\/app-gw\.shuye\.com\/member\/user\/profile/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js") with tag="徕芬 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/laifen.png"
 * cron "40 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js") with tag="徕芬签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/laifen.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% app-gw.shuye.com
 * [Script]
 * 徕芬 Cookie = type=http-request,pattern=^https:\/\/app-gw\.shuye\.com\/member\/user\/profile,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/laifen.png
 * 徕芬签到 = type=cron,cronexp=40 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/laifen.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = app-gw.shuye.com
 * [rewrite_local]
 * ^https:\/\/app-gw\.shuye\.com\/member\/user\/profile url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js
 * [task_local]
 * 40 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js, tag=徕芬签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/laifen.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 徕芬签到
 *       cron: '40 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "app-gw.shuye.com"
 *   script:
 *     - match: ^https:\/\/app-gw\.shuye\.com\/member\/user\/profile
 *       name: 徕芬 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   徕芬签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/laifen/laifen.js
 *     interval: 86400
 */

const $ = new Env("徕芬");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 laifen_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("laifen_detail"), st = get("laifen_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "laifen_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/laifen 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("laifen_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = "laifen_data";
const CLEAR_KEY = "laifen_clear";
const DEBUG_KEY = "laifen_debug";
const STATUS_KEY = "laifen_status";
const APP_GW = "https://app-gw.shuye.com";
const MALL_GW = "https://mall-gw.laifen.net";
// App 请求头里需要原样带上的字段
const APP_HEADERS = ["authorization", "client-code", "device-id", "app-version", "app-code",
    "device-type", "device-name", "device-os-version", "device-model", "user-agent"];
const WEB_UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 laifenapp";

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("false", CLEAR_KEY);
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            return;
        }
        try {
            await main();
        } catch (e) {
            saveStatus("fail", String(e));
            $.msg($.name, "❌ 运行异常", String(e));
        }
    })().finally(() => $.done());
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
function getCookie() {
    const src = {};
    for (const k of Object.keys($request.headers || {})) src[k.toLowerCase()] = $request.headers[k];
    $.log(`[INFO] 抓取钩子触发 ${$request.url}`);
    if (!/^Bearer\s+\S+/i.test(src.authorization || "")) {
        $.log("[WARN] 请求头没有 Bearer 登录凭据,跳过");
        return;
    }
    const ck = {};
    for (const k of APP_HEADERS) if (src[k]) ck[k] = src[k];

    // 打开 App 会连发几次同一请求,凭据没变就不重复通知
    const old = parseJSON($.getdata(CK_KEY));
    $.setdata(JSON.stringify(ck), CK_KEY);
    if (old && old.authorization === ck.authorization) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    $.msg($.name, "✅ 徕芬 Cookie 获取成功", `token: ${mask(ck.authorization.replace(/^Bearer\s+/i, ""))}`);
    $.setdata(String(Date.now()), "laifen_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
}

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const ck = parseJSON($.getdata(CK_KEY));
    if (!ck || !ck.authorization) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "请先开启重写规则，打开徕芬 App 进「我的」页");
        return;
    }

    // 1. 续期 App 登录,同时拿到商城凭据
    const r = await request("POST", `${APP_GW}/member/refreshToken`, { ...ck, "content-type": "application/json" }, "");
    if (!r) {
        saveStatus("fail", "续期请求无响应");
        $.msg($.name, "❌ 网络无响应", "续期请求失败，稍后手动运行一次");
        return;
    }
    const d = r.data || {};
    if (r.code !== 200 || !d.access_token || !d.refresh_mall_token) {
        const m = r.msg || JSON.stringify(r).slice(0, 200);
        saveStatus("cookie", `登录失效 ${m}`);
        $.msg($.name, "🚫 Cookie 已失效", `${m}\n请打开徕芬 App 进「我的」页重新抓取`);
        return;
    }
    ck.authorization = `Bearer ${d.access_token}`;
    $.setdata(JSON.stringify(ck), CK_KEY);

    const mall = {
        "authorization": d.refresh_mall_token,
        "accept": "*/*",
        "content-type": "application/json",
        "locale": "zh_CN",
        "origin": "https://mall.laifen.net",
        "referer": "https://mall.laifen.net/",
        "accept-language": "zh-CN,zh-Hans;q=0.9",
        "user-agent": WEB_UA,
    };

    // 2. 查当前签到活动与今日状态
    const cur = await request("GET", `${MALL_GW}/mall_marketing/sc/activity/sign/current`, mall);
    if (!cur) {
        saveStatus("fail", "活动查询无响应");
        $.msg($.name, "❌ 网络无响应", "活动查询失败，稍后手动运行一次");
        return;
    }
    if (cur.code !== "00000" || !cur.data || !cur.data.activityId) {
        const m = cur.msg || JSON.stringify(cur).slice(0, 200);
        saveStatus("fail", `活动查询失败 ${m}`);
        $.msg($.name, "❌ 活动查询失败", m);
        return;
    }
    const act = cur.data;
    const today = (act.calendarList || []).find((x) => x.date === day(Date.now()));
    if (today && today.status === 1) {
        saveStatus("ok", "今日已签到");
        $.msg($.name, "✨ 今日已签到", `本月已签 ${act.monthlySignDays} 天，连签 ${act.continuousDays} 天`);
        return;
    }

    // 3. 签到
    const res = await request("POST", `${MALL_GW}/mall_marketing/sc/activity/sign/do`, mall,
        JSON.stringify({ activityId: act.activityId }));
    if (!res) {
        saveStatus("fail", "签到请求无响应");
        $.msg($.name, "❌ 网络无响应", "签到请求失败，稍后手动运行一次");
        return;
    }
    if (res.code !== "00000" || !res.success) {
        const m = res.msg || JSON.stringify(res).slice(0, 200);
        saveStatus("fail", m);
        $.msg($.name, "❌ 签到失败", m);
        return;
    }
    const data = res.data || {};
    const reward = data.rewardType === 1 ? `+${data.rewardValue} 积分` : `奖励 ${data.rewardValue}`;
    saveStatus("ok", `签到成功 ${reward}`);
    $.msg($.name, "✅ 签到成功", `${reward}，连签 ${data.continuousDays} 天`);
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
function request(method, url, headers, body) {
    return new Promise((resolve) => {
        const req = { url, headers };
        if (body !== undefined) req.body = body;
        (method === "POST" ? $.post : $.get)(req, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${url} ${err}`);
                return resolve(null);
            }
            debug(`${url} → ${String(data).slice(0, 500)}`);
            const j = parseJSON(data);
            if (!j) $.log(`[ERROR] ${url} 响应不是 JSON: ${String(data).slice(0, 300)}`);
            resolve(j || { msg: `HTTP ${resp && resp.statusCode} ${String(data).slice(0, 100)}` });
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === "fail" && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = "cookie";
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const old = parseJSON($.getdata(STATUS_KEY));
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport(STATUS_KEY, keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: "徕芬", author: "MaYIHEI", run: "http://1.1.1.1/checkin/laifen", open: "https://apps.apple.com/app/id6463205325" });
}

// 北京时间 YYYY-MM-DD
function day(t) {
    return new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

function mask(s) {
    if (!s || s.length < 12) return "***";
    return s.slice(0, 6) + "..." + s.slice(-4);
}

// 调试日志:BoxJS 设 laifen_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata(DEBUG_KEY) || "false") !== "true") return;
    $.log(`[DEBUG] ${content}`);
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// ─── Env（轻量版，兼容 Loon / Surge / QX / Stash）────────────────────────────
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon  = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.get  = (req, cb) => this.send(req, 'GET',  cb);
    this.post = (req, cb) => this.send(req, 'POST', cb);
    this.send = (req, method, cb) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === 'POST' ? $httpClient.post : $httpClient.get;
            fn(req, (err, resp, data) => {
                if (resp) { resp.body = data; resp.statusCode = resp.status || resp.statusCode; }
                cb(err, resp, data);
            });
        } else if (this.isQuanX()) {
            req.method = method;
            $task.fetch(req).then(
                (r) => { r.status = r.statusCode; cb(null, r, r.body); },
                (e) => cb(e.error || e, null, null)
            );
        }
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_sfexpress_sfexpress() {
/**
 * 顺丰速运 · 顺丰速运 App 会员每日签到 + 积分任务
 *
 * 抓取:打开顺丰速运 App →「我的」→ 点会员/积分入口,自动抓登录凭据
 * 签到:cron 每日签到,完成可自动完成的积分任务并领取积分
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = ccsp-egmas.sf-express.com
 * [Script]
 * request if ${url} ~= /^https:\/\/ccsp-egmas\.sf-express\.com\/cx-app-member\/member\/app\/user\/universalSign/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js") with tag="顺丰速运 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/sfexpress.png", requires_body=true
 * cron "45 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js") with tag="顺丰速运签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/sfexpress.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% ccsp-egmas.sf-express.com
 * [Script]
 * 顺丰速运 Cookie = type=http-request,pattern=^https:\/\/ccsp-egmas\.sf-express\.com\/cx-app-member\/member\/app\/user\/universalSign,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/sfexpress.png
 * 顺丰速运签到 = type=cron,cronexp=45 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/sfexpress.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = ccsp-egmas.sf-express.com
 * [rewrite_local]
 * ^https:\/\/ccsp-egmas\.sf-express\.com\/cx-app-member\/member\/app\/user\/universalSign url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js
 * [task_local]
 * 45 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js, tag=顺丰速运签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/sfexpress.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 顺丰速运签到
 *       cron: '45 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "ccsp-egmas.sf-express.com"
 *   script:
 *     - match: ^https:\/\/ccsp-egmas\.sf-express\.com\/cx-app-member\/member\/app\/user\/universalSign
 *       name: 顺丰速运 Cookie
 *       type: request
 *       require-body: true
 * script-providers:
 *   顺丰速运签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/sfexpress/sfexpress.js
 *     interval: 86400
 */

const $ = new Env("顺丰速运");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 sfexpress_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("sfexpress_detail"), st = get("sfexpress_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "sfexpress_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/sfexpress 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("sfexpress_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = "sfexpress_data";
const CLEAR_KEY = "sfexpress_clear";
const DEBUG_KEY = "sfexpress_debug";
const STATUS_KEY = "sfexpress_status";
const WEB = "https://mcs-mimp-web.sf-express.com";
const API = `${WEB}/mcs-mimp/commonPost/~memberNonactivity~`;
const SIGN_TOKEN = "wwesldfs29aniversaryvdld29";
const WEB_UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 mediaCode=SFEXPRESSAPP-iOS-ML";

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("false", CLEAR_KEY);
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            return;
        }
        try {
            await main();
        } catch (e) {
            saveStatus("fail", String(e));
            $.msg($.name, "❌ 运行异常", String(e));
        }
    })().finally(() => $.done());
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
// 保存 App 换取会员页登录态的整条请求,签到时原样重放,换出当天的网页登录态
function getCookie() {
    $.log(`[INFO] 抓取钩子触发 ${$request.url}`);
    const body = parseJSON($request.body);
    // App 也会为其他网页换登录态,只要会员页这条
    if (!body || body.name !== "mcs-mimp-web.sf-express.com") {
        $.log(`[INFO] 不是会员页的登录请求(${body && body.name}),跳过`);
        return;
    }
    const headers = {};
    for (const k of Object.keys($request.headers || {})) {
        const lk = k.toLowerCase();
        if (["cookie", "content-length", "host", "connection", "accept-encoding"].includes(lk)) continue;
        headers[lk] = $request.headers[k];
    }
    if (!headers.token) {
        $.log("[WARN] 请求头没有 token,跳过");
        return;
    }
    const ck = { url: $request.url, headers, body: $request.body };

    // 打开会员页会连发几次,登录 token 没变就不重复通知
    const old = parseJSON($.getdata(CK_KEY));
    $.setdata(JSON.stringify(ck), CK_KEY);
    if (old && old.headers && old.headers.token === headers.token) {
        $.log("[INFO] Cookie 未变化,已更新为最新请求");
        return;
    }
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    $.msg($.name, "✅ 顺丰速运 Cookie 获取成功", `token: ${mask(headers.token)}`);
    $.setdata(String(Date.now()), "sfexpress_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
}

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const ck = parseJSON($.getdata(CK_KEY));
    if (!ck || !ck.url || !ck.headers) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "请先开启重写规则，打开顺丰速运 App →「我的」→ 点会员/积分入口");
        return;
    }

    // 1. 重放 App 请求,换会员页登录态
    const cookie = await login(ck);
    if (!cookie) return;

    // 2. 签到
    const lines = [];
    const today = await call("integralSignV2Service~getTodaySign", {}, cookie);
    if (!today) return fail("查询签到状态无响应", "❌ 网络无响应");
    if (!today.success) return fail(`查询签到状态失败 ${errMsg(today)}`, "❌ 查询签到状态失败");
    let signText, days, prizes = [];
    if (today.obj && today.obj.signed) {
        days = today.obj.dayCount;
        signText = `今日已签到，连签 ${days} 天`;
    } else {
        const s = await call("integralSignV2Service~sign", { tab: 2 }, cookie);
        if (!s) return fail("签到请求无响应", "❌ 网络无响应");
        if (!s.success || !s.obj) return fail(`签到失败 ${errMsg(s)}`, "❌ 签到失败");
        prizes = ((s.obj.award && s.obj.award.productDTOList) || []).map((p) => p.productName).filter(Boolean);
        days = s.obj.dayCount;
        signText = `成功，连签 ${days} 天` + (prizes.length ? `，获得 ${prizes.join("、")}` : "");
    }
    lines.push(`✅ 签到:${signText}`);

    // 3. 积分任务:未完成的逐个完成(要寄件等真实操作的会失败,跳过),再一次领取全部奖励
    const list = await call("integralTaskStrategyService~queryPointTaskAndSignFromES", { channelType: "1" }, cookie);
    const tasks = (list && list.success && list.obj && list.obj.taskTitleLevels) || [];
    if (!list || !list.success) $.log(`[WARN] 任务列表获取失败 ${list ? errMsg(list) : "无响应"}`);
    let done = 0;
    for (const t of tasks) {
        if (t.status !== 2) continue;
        const r = await post(`${WEB}/mcs-mimp/commonRoutePost/memberEs/taskRecord/finishTask`, { taskCode: t.taskCode }, cookie);
        const ok = r && r.success && r.obj === true;
        $.log(`[INFO] 任务「${t.title}」${ok ? "已完成" : "跳过," + (!r ? "无响应" : r.success ? "需要在 App 里实际操作" : errMsg(r))}`);
        if (ok) done++;
    }
    const reward = await post(`${WEB}/mcs-mimp/commonNoLoginPost/~memberNonactivity~integralTaskStrategyService~fetchTasksReward`, { channelType: "1" }, cookie);
    const got = ((reward && reward.success && reward.obj) || []).reduce((n, x) => n + (Number(x.point) || 0), 0);
    if (!reward || !reward.success) $.log(`[WARN] 领取任务积分失败 ${reward ? errMsg(reward) : "无响应"}`);
    lines.push(`${reward && reward.success ? "✅" : "⚠️"} 积分任务:完成 ${done} 个，领取 +${got} 积分`);

    // 4. 查积分余额
    const after = await call("integralTaskStrategyService~queryPointTaskAndSignFromES", { channelType: "1" }, cookie);
    const total = after && after.success && after.obj ? after.obj.totalPoint : undefined;
    if (total !== undefined) lines.push(`ℹ️ 当前积分:${total}`);

    const signed = !/^今日已签到/.test(signText);
    // 摘要:奖励在前、连签在后,40 字内;有领到任务积分时不用「今日已」开头,免得同一天再跑时被「今日已签到」的旧记录规则当成无奖励
    const parts = [prizes.length && `获得 ${prizes.join("、")}`, got && `任务 +${got} 积分`, days != null && `连签 ${days} 天`].filter(Boolean);
    const msg = (signed || got ? parts.join(" · ") : `今日已签到${days != null ? ` · 连签 ${days} 天` : ""}`).slice(0, 40) || "签到完成";
    saveStatus("ok", msg, total !== undefined ? `积分 ${total}` : undefined);
    $.msg($.name, signed ? "✅ 签到成功" : "✨ 今日已签到", lines.join("\n"));
}

// 重放 App 请求拿 sign,再用 sign 换会员页登录 Cookie;失败时写状态、通知,返回空
async function login(ck) {
    const r = await request("POST", ck.url, ck.headers, ck.body);
    if (!r) {
        fail("登录请求无响应", "❌ 网络无响应");
        return "";
    }
    const sign = r.json && r.json.success && r.json.obj && r.json.obj.sign;
    if (!sign) {
        const m = r.json ? errMsg(r.json) : `HTTP ${r.status}`;
        saveStatus("cookie", `登录失效 ${m}`);
        $.msg($.name, "🚫 Cookie 已失效", `${m}\n请打开顺丰速运 App →「我的」→ 点会员/积分入口重新抓取`);
        return "";
    }
    const biz = JSON.stringify({ path: "/up-member/newHome", supportShare: "YES", from: "autoappmy" });
    const url = `${WEB}/mcs-mimp/share/app/activityRedirect?sign=${encodeURIComponent(sign)}&source=SFAPP&bizCode=${encodeURIComponent(biz)}`;
    const jump = await request("GET", url, { "user-agent": WEB_UA }, undefined, true);
    const cookie = pickCookies(jump && jump.headers, ["sessionId", "JSESSIONID", "_login_user_id_", "_login_mobile_"]);
    if (!/sessionId=/.test(cookie)) {
        fail(`换取会员页登录态失败 HTTP ${jump ? jump.status : "无响应"}`, "❌ 登录会员页失败");
        return "";
    }
    return cookie;
}

function fail(msg, title) {
    // 会员页提示用户信息失效时,按需要重新抓取处理
    saveStatus(/用户信息失效|重新进入/.test(msg) ? "cookie" : "fail", msg);
    $.msg($.name, title, msg);
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
function call(path, body, cookie) {
    return post(API + path, body, cookie);
}

// 会员页接口:带 signature 请求头的 JSON POST
async function post(url, body, cookie) {
    const ts = String(Date.now());
    const headers = {
        "content-type": "application/json",
        "accept": "application/json, text/plain, */*",
        "cookie": cookie,
        "timestamp": ts,
        "signature": md5(`token=${SIGN_TOKEN}&timestamp=${ts}&sysCode=MCS-MIMP-CORE`),
        "syscode": "MCS-MIMP-CORE",
        "platform": "SFAPP",
        "channel": "autoappmy",
        "origin": WEB,
        "user-agent": WEB_UA,
    };
    const r = await request("POST", url, headers, JSON.stringify(body));
    if (!r) return null;
    return r.json || { success: false, errorMessage: `HTTP ${r.status} ${String(r.body).slice(0, 100)}` };
}

// 返回 { status, headers, body, json };网络错误返回 null
function request(method, url, headers, body, noRedirect) {
    return new Promise((resolve) => {
        const req = { url, headers };
        if (body !== undefined) req.body = body;
        if (noRedirect) {
            req["auto-redirect"] = false; // Loon / Surge
            req.opts = { redirection: false }; // Quantumult X
        }
        (method === "POST" ? $.post : $.get)(req, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${url.split("?")[0]} ${err}`);
                return resolve(null);
            }
            const status = resp && (resp.status || resp.statusCode);
            debug(`${url.split("?")[0]} → HTTP ${status} ${String(data).slice(0, 500)}`);
            const json = parseJSON(data);
            if (!json && !noRedirect) $.log(`[ERROR] ${url.split("?")[0]} 响应不是 JSON: ${String(data).slice(0, 300)}`);
            resolve({ status, headers: (resp && resp.headers) || {}, body: data, json });
        });
    });
}

// 从响应头的 Set-Cookie 里取指定名字的 Cookie(各平台可能合并成一个字符串)
function pickCookies(headers, names) {
    const key = Object.keys(headers || {}).find((k) => k.toLowerCase() === "set-cookie");
    const raw = key ? [].concat(headers[key]).join("\n") : "";
    const out = [];
    for (const n of names) {
        const m = raw.match(new RegExp(`(?:^|[\\n,]\\s*)${n}=([^;\\s,]+)`));
        if (m) out.push(`${n}=${m[1]}`);
    }
    return out.join("; ");
}

function errMsg(j) {
    return j.errorMessage || j.message || JSON.stringify(j).slice(0, 200);
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const old = parseJSON($.getdata(STATUS_KEY));
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    const rec = { s, msg, asset };
    checkinReport(STATUS_KEY, keep ? keepReward(keep, rec) : rec, { name: "顺丰速运", author: "MaYIHEI", run: "http://1.1.1.1/checkin/sfexpress", open: "https://apps.apple.com/app/id899529698" });
}

// 北京时间 YYYY-MM-DD
function day(t) {
    return new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

function mask(s) {
    if (!s || s.length < 12) return "***";
    return s.slice(0, 6) + "..." + s.slice(-4);
}

// 调试日志:BoxJS 设 sfexpress_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata(DEBUG_KEY) || "false") !== "true") return;
    $.log(`[DEBUG] ${content}`);
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

/**
 * 轻量 MD5 实现 (基于 Joseph Myers 公版实现 v2.2,~3KB)
 * 输入 utf-8 字符串,输出 32 位小写 hex
 */
function md5(str) {
    function rotateLeft(lValue, iShiftBits) {
        return (lValue << iShiftBits) | (lValue >>> (32 - iShiftBits));
    }
    function addUnsigned(lX, lY) {
        const lX8 = (lX & 0x80000000), lY8 = (lY & 0x80000000);
        const lX4 = (lX & 0x40000000), lY4 = (lY & 0x40000000);
        const lResult = (lX & 0x3FFFFFFF) + (lY & 0x3FFFFFFF);
        if (lX4 & lY4) return (lResult ^ 0x80000000 ^ lX8 ^ lY8);
        if (lX4 | lY4) {
            if (lResult & 0x40000000) return (lResult ^ 0xC0000000 ^ lX8 ^ lY8);
            else return (lResult ^ 0x40000000 ^ lX8 ^ lY8);
        }
        return (lResult ^ lX8 ^ lY8);
    }
    function F(x, y, z) { return (x & y) | ((~x) & z); }
    function G(x, y, z) { return (x & z) | (y & (~z)); }
    function H(x, y, z) { return (x ^ y ^ z); }
    function I(x, y, z) { return (y ^ (x | (~z))); }
    function FF(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(F(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function GG(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(G(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function HH(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(H(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function II(a, b, c, d, x, s, ac) {
        a = addUnsigned(a, addUnsigned(addUnsigned(I(b, c, d), x), ac));
        return addUnsigned(rotateLeft(a, s), b);
    }
    function convertToWordArray(str) {
        let lWordCount;
        const lMessageLength = str.length;
        const lNumberOfWords_temp1 = lMessageLength + 8;
        const lNumberOfWords_temp2 = (lNumberOfWords_temp1 - (lNumberOfWords_temp1 % 64)) / 64;
        const lNumberOfWords = (lNumberOfWords_temp2 + 1) * 16;
        const lWordArray = Array(lNumberOfWords - 1);
        let lBytePosition = 0;
        let lByteCount = 0;
        while (lByteCount < lMessageLength) {
            lWordCount = (lByteCount - (lByteCount % 4)) / 4;
            lBytePosition = (lByteCount % 4) * 8;
            lWordArray[lWordCount] = (lWordArray[lWordCount] | (str.charCodeAt(lByteCount) << lBytePosition));
            lByteCount++;
        }
        lWordCount = (lByteCount - (lByteCount % 4)) / 4;
        lBytePosition = (lByteCount % 4) * 8;
        lWordArray[lWordCount] = lWordArray[lWordCount] | (0x80 << lBytePosition);
        lWordArray[lNumberOfWords - 2] = lMessageLength << 3;
        lWordArray[lNumberOfWords - 1] = lMessageLength >>> 29;
        return lWordArray;
    }
    function wordToHex(lValue) {
        let WordToHexValue = "", WordToHexValue_temp = "", lByte, lCount;
        for (lCount = 0; lCount <= 3; lCount++) {
            lByte = (lValue >>> (lCount * 8)) & 255;
            WordToHexValue_temp = "0" + lByte.toString(16);
            WordToHexValue = WordToHexValue + WordToHexValue_temp.substr(WordToHexValue_temp.length - 2, 2);
        }
        return WordToHexValue;
    }
    function utf8Encode(string) {
        string = string.replace(/\r\n/g, "\n");
        let utftext = "";
        for (let n = 0; n < string.length; n++) {
            const c = string.charCodeAt(n);
            if (c < 128) utftext += String.fromCharCode(c);
            else if ((c > 127) && (c < 2048)) {
                utftext += String.fromCharCode((c >> 6) | 192);
                utftext += String.fromCharCode((c & 63) | 128);
            } else {
                utftext += String.fromCharCode((c >> 12) | 224);
                utftext += String.fromCharCode(((c >> 6) & 63) | 128);
                utftext += String.fromCharCode((c & 63) | 128);
            }
        }
        return utftext;
    }
    let x = [], k, AA, BB, CC, DD, a, b, c, d;
    const S11 = 7, S12 = 12, S13 = 17, S14 = 22;
    const S21 = 5, S22 = 9, S23 = 14, S24 = 20;
    const S31 = 4, S32 = 11, S33 = 16, S34 = 23;
    const S41 = 6, S42 = 10, S43 = 15, S44 = 21;
    str = utf8Encode(str);
    x = convertToWordArray(str);
    a = 0x67452301; b = 0xEFCDAB89; c = 0x98BADCFE; d = 0x10325476;
    for (k = 0; k < x.length; k += 16) {
        AA = a; BB = b; CC = c; DD = d;
        a = FF(a, b, c, d, x[k + 0], S11, 0xD76AA478);
        d = FF(d, a, b, c, x[k + 1], S12, 0xE8C7B756);
        c = FF(c, d, a, b, x[k + 2], S13, 0x242070DB);
        b = FF(b, c, d, a, x[k + 3], S14, 0xC1BDCEEE);
        a = FF(a, b, c, d, x[k + 4], S11, 0xF57C0FAF);
        d = FF(d, a, b, c, x[k + 5], S12, 0x4787C62A);
        c = FF(c, d, a, b, x[k + 6], S13, 0xA8304613);
        b = FF(b, c, d, a, x[k + 7], S14, 0xFD469501);
        a = FF(a, b, c, d, x[k + 8], S11, 0x698098D8);
        d = FF(d, a, b, c, x[k + 9], S12, 0x8B44F7AF);
        c = FF(c, d, a, b, x[k + 10], S13, 0xFFFF5BB1);
        b = FF(b, c, d, a, x[k + 11], S14, 0x895CD7BE);
        a = FF(a, b, c, d, x[k + 12], S11, 0x6B901122);
        d = FF(d, a, b, c, x[k + 13], S12, 0xFD987193);
        c = FF(c, d, a, b, x[k + 14], S13, 0xA679438E);
        b = FF(b, c, d, a, x[k + 15], S14, 0x49B40821);
        a = GG(a, b, c, d, x[k + 1], S21, 0xF61E2562);
        d = GG(d, a, b, c, x[k + 6], S22, 0xC040B340);
        c = GG(c, d, a, b, x[k + 11], S23, 0x265E5A51);
        b = GG(b, c, d, a, x[k + 0], S24, 0xE9B6C7AA);
        a = GG(a, b, c, d, x[k + 5], S21, 0xD62F105D);
        d = GG(d, a, b, c, x[k + 10], S22, 0x2441453);
        c = GG(c, d, a, b, x[k + 15], S23, 0xD8A1E681);
        b = GG(b, c, d, a, x[k + 4], S24, 0xE7D3FBC8);
        a = GG(a, b, c, d, x[k + 9], S21, 0x21E1CDE6);
        d = GG(d, a, b, c, x[k + 14], S22, 0xC33707D6);
        c = GG(c, d, a, b, x[k + 3], S23, 0xF4D50D87);
        b = GG(b, c, d, a, x[k + 8], S24, 0x455A14ED);
        a = GG(a, b, c, d, x[k + 13], S21, 0xA9E3E905);
        d = GG(d, a, b, c, x[k + 2], S22, 0xFCEFA3F8);
        c = GG(c, d, a, b, x[k + 7], S23, 0x676F02D9);
        b = GG(b, c, d, a, x[k + 12], S24, 0x8D2A4C8A);
        a = HH(a, b, c, d, x[k + 5], S31, 0xFFFA3942);
        d = HH(d, a, b, c, x[k + 8], S32, 0x8771F681);
        c = HH(c, d, a, b, x[k + 11], S33, 0x6D9D6122);
        b = HH(b, c, d, a, x[k + 14], S34, 0xFDE5380C);
        a = HH(a, b, c, d, x[k + 1], S31, 0xA4BEEA44);
        d = HH(d, a, b, c, x[k + 4], S32, 0x4BDECFA9);
        c = HH(c, d, a, b, x[k + 7], S33, 0xF6BB4B60);
        b = HH(b, c, d, a, x[k + 10], S34, 0xBEBFBC70);
        a = HH(a, b, c, d, x[k + 13], S31, 0x289B7EC6);
        d = HH(d, a, b, c, x[k + 0], S32, 0xEAA127FA);
        c = HH(c, d, a, b, x[k + 3], S33, 0xD4EF3085);
        b = HH(b, c, d, a, x[k + 6], S34, 0x4881D05);
        a = HH(a, b, c, d, x[k + 9], S31, 0xD9D4D039);
        d = HH(d, a, b, c, x[k + 12], S32, 0xE6DB99E5);
        c = HH(c, d, a, b, x[k + 15], S33, 0x1FA27CF8);
        b = HH(b, c, d, a, x[k + 2], S34, 0xC4AC5665);
        a = II(a, b, c, d, x[k + 0], S41, 0xF4292244);
        d = II(d, a, b, c, x[k + 7], S42, 0x432AFF97);
        c = II(c, d, a, b, x[k + 14], S43, 0xAB9423A7);
        b = II(b, c, d, a, x[k + 5], S44, 0xFC93A039);
        a = II(a, b, c, d, x[k + 12], S41, 0x655B59C3);
        d = II(d, a, b, c, x[k + 3], S42, 0x8F0CCC92);
        c = II(c, d, a, b, x[k + 10], S43, 0xFFEFF47D);
        b = II(b, c, d, a, x[k + 1], S44, 0x85845DD1);
        a = II(a, b, c, d, x[k + 8], S41, 0x6FA87E4F);
        d = II(d, a, b, c, x[k + 15], S42, 0xFE2CE6E0);
        c = II(c, d, a, b, x[k + 6], S43, 0xA3014314);
        b = II(b, c, d, a, x[k + 13], S44, 0x4E0811A1);
        a = II(a, b, c, d, x[k + 4], S41, 0xF7537E82);
        d = II(d, a, b, c, x[k + 11], S42, 0xBD3AF235);
        c = II(c, d, a, b, x[k + 2], S43, 0x2AD7D2BB);
        b = II(b, c, d, a, x[k + 9], S44, 0xEB86D391);
        a = addUnsigned(a, AA); b = addUnsigned(b, BB);
        c = addUnsigned(c, CC); d = addUnsigned(d, DD);
    }
    return (wordToHex(a) + wordToHex(b) + wordToHex(c) + wordToHex(d)).toLowerCase();
}

// ─── Env（轻量版，兼容 Loon / Surge / QX / Stash）────────────────────────────
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon  = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.get  = (req, cb) => this.send(req, 'GET',  cb);
    this.post = (req, cb) => this.send(req, 'POST', cb);
    this.send = (req, method, cb) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === 'POST' ? $httpClient.post : $httpClient.get;
            fn(req, (err, resp, data) => {
                if (resp) { resp.body = data; resp.statusCode = resp.status || resp.statusCode; }
                cb(err, resp, data);
            });
        } else if (this.isQuanX()) {
            req.method = method;
            $task.fetch(req).then(
                (r) => { r.status = r.statusCode; cb(null, r, r.body); },
                (e) => cb(e.error || e, null, null)
            );
        }
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_hellobike_hellobike() {
/**
 * 哈啰 · 哈啰 App 福利中心每日签到 + 定时开宝箱、领限时礼物(奖励金)
 *
 * 抓取:打开哈啰 App →「福利中心」页,自动抓登录 Cookie
 * 签到:cron 每 5 分钟运行:当天第一次签到并通知,之后宝箱、限时礼物到点就领(不通知,结果在签到汇总里看)
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = api.hellobike.com
 * [Script]
 * request if ${url} ~= /^https:\/\/api\.hellobike\.com\/api\?common\.welfare\./i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js") with tag="哈啰 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/hellobike.png"
 * cron "0-59/5 * * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js") with tag="哈啰签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/hellobike.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% api.hellobike.com
 * [Script]
 * 哈啰 Cookie = type=http-request,pattern=^https:\/\/api\.hellobike\.com\/api\?common\.welfare\.,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/hellobike.png
 * 哈啰签到 = type=cron,cronexp=0-59/5 * * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/hellobike.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = api.hellobike.com
 * [rewrite_local]
 * ^https:\/\/api\.hellobike\.com\/api\?common\.welfare\. url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js
 * [task_local]
 * 0-59/5 * * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js, tag=哈啰签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/hellobike.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 哈啰签到
 *       cron: '0-59/5 * * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "api.hellobike.com"
 *   script:
 *     - match: ^https:\/\/api\.hellobike\.com\/api\?common\.welfare\.
 *       name: 哈啰 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   哈啰签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/hellobike/hellobike.js
 *     interval: 86400
 */

const $ = new Env("哈啰");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 hellobike_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("hellobike_detail"), st = get("hellobike_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "hellobike_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/hellobike 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("hellobike_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r3"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const KEY_TOKEN = "hellobike_token";
const STATE_KEY = "hellobike_state"; // 当天进度:签到、宝箱/礼物次数与下次可领时间
const CLEAR_KEY = "hellobike_clear";
const DEBUG_KEY = "hellobike_debug";
const STATUS_KEY = "hellobike_status";
const API = "https://api.hellobike.com/api";
const HEADERS = {
    "accept": "application/json, text/plain, */*",
    "content-type": "application/json",
    "origin": "https://m.hellobike.com",
    "referer": "https://m.hellobike.com/",
    "accept-language": "zh-CN,zh-Hans;q=0.9",
    "user-agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Ariver/1.0.15  NebulaSDK; app=easybike; version=7.0.95 WK RVKType(1) NebulaX/1.0.0",
};
const RECAPTURE = "ℹ️ 重新抓取:打开哈啰 App →「福利中心」页";

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", KEY_TOKEN);
            $.setdata("", STATE_KEY);
            $.setdata("false", CLEAR_KEY);
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            return;
        }
        try {
            await main();
        } catch (e) {
            saveStatus("fail", String(e).slice(0, 40));
            $.msg($.name, "❌ 运行异常", `❌ ${String(e).slice(0, 200)}`);
        }
    })().finally(() => $.done());
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
function getCookie() {
    $.log(`[INFO] 抓取钩子触发 ${$request.url}`);
    const h = $request.headers || {};
    const token = Object.keys(h).filter((k) => k.toLowerCase() === "token").map((k) => h[k])[0];
    if (!token) {
        $.log("[WARN] 请求头里没有 token,跳过");
        return;
    }
    // 福利中心一进页面会连发十几个请求,凭据没变就不重复通知
    if ($.getdata(KEY_TOKEN) === token) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    $.setdata(token, KEY_TOKEN);
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    const st = loadState();
    $.setdata(String(Date.now()), "hellobike_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    st.warned = false;
    $.setdata(JSON.stringify(st), STATE_KEY);
    $.msg($.name, "✅ 哈啰 Cookie 获取成功", `token: ${mask(token)}`);
}

// ─── 签到 / 宝箱 / 限时礼物 ──────────────────────────────────────────────────
async function main() {
    const token = $.getdata(KEY_TOKEN);
    if (!token) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则，打开哈啰 App →「福利中心」页");
        return;
    }
    const st = loadState();
    const now = Date.now();
    const lines = [];
    let signedNow = false;

    // 1. 每日签到:当天还没签过才请求
    if (!st.signed) {
        const r = await call(token, "common.welfare.sign", { newWelfare: true });
        if (authFailed(r, st)) return;
        const d = (r && r.code === 0 && r.data) || null;
        if (!d) {
            $.log(`[ERROR] 签到失败: ${JSON.stringify(r).slice(0, 300)}`);
            const m = (r ? `签到失败 ${r.msg || `code=${r.code}`}` : "签到请求无响应").slice(0, 40);
            saveStatus("fail", m);
            $.msg($.name, "❌ 签到失败", `❌ 每日签到:${m}`);
            return;
        }
        st.signed = true;
        st.streak = (String(d.title || "").match(/连签(\d+)天/) || [])[1] || "";
        if (d.doSignThisTime) {
            st.sign = Number(d.bountyCountToday) || 0;
            signedNow = true;
            lines.push(`✅ 每日签到:+${st.sign} 奖励金${st.streak ? `(已连签 ${st.streak} 天)` : ""}`);
        } else {
            lines.push("✅ 每日签到:今日已签");
        }
    }

    // 2. 宝箱:到下次可开时间才查,能开就开(只开普通宝箱,不看视频)
    if (now >= st.boxNext && !st.boxDone) {
        const q = await call(token, "common.welfare.query.treasure.box", {});
        if (authFailed(q, st)) return;
        const b = (q && q.code === 0 && q.data) || null;
        if (!b) {
            $.log(`[ERROR] 宝箱查询失败: ${JSON.stringify(q).slice(0, 300)}`);
            lines.push("⚠️ 宝箱:查询失败");
        } else if (!b.show || b.todayOpenCount >= b.maxDailyCount) {
            st.boxDone = true;
            lines.push(`ℹ️ 宝箱:今天已开满 ${b.todayOpenCount} 次`);
        } else if (b.status === "AVAILABLE") {
            const o = await call(token, "common.welfare.open.treasure.box", { boxType: 1 });
            if (authFailed(o, st)) return;
            const od = (o && o.data) || {};
            if (o && o.code === 0 && od.success) {
                st.boxN += 1;
                st.box += Number(od.rewardAmount) || 0;
                st.boxNext = Number(od.nextAvailableTime) || now + 5 * 60 * 1000;
                lines.push(`✅ 宝箱:+${od.rewardAmount} 奖励金(今天第 ${od.todayOpenCount} 次)`);
            } else {
                $.log(`[WARN] 宝箱没开成: ${JSON.stringify(o).slice(0, 300)}`);
                st.boxNext = now + 5 * 60 * 1000;
                lines.push("⚠️ 宝箱:没开成，稍后再试");
            }
        } else {
            st.boxNext = Number(b.nextAvailableTime) || now + 5 * 60 * 1000;
            lines.push(`ℹ️ 宝箱:冷却中，${clock(st.boxNext)} 可开`);
        }
    }

    // 3. 限时礼物:每轮可领一次,领到时返回下一轮开始时间;冷却中只回 code 0、没有 data
    if (now >= st.giftNext) {
        const g = await call(token, "common.welfare.banner.gift", {});
        if (authFailed(g, st)) return;
        if (g && g.code === 0 && g.data && g.data.nextCycleStartTime) {
            st.giftN += 1;
            st.giftNext = Number(g.data.nextCycleStartTime);
            lines.push(`✅ 限时礼物:已领取，下一轮 ${clock(st.giftNext)}`);
        } else if (g && g.code === 0) {
            st.giftNext = now + 5 * 60 * 1000;
            lines.push("ℹ️ 限时礼物:还没到下一轮");
        } else {
            $.log(`[WARN] 限时礼物失败: ${JSON.stringify(g).slice(0, 300)}`);
            st.giftNext = now + 5 * 60 * 1000;
            lines.push("⚠️ 限时礼物:领取失败");
        }
    }
    $.setdata(JSON.stringify(st), STATE_KEY);

    if (!lines.length) {
        if (!CHECKIN_RUN) {
            $.log("[INFO] 宝箱和限时礼物都还没到时间,本次不请求");
            return;
        }
        lines.push(`ℹ️ 宝箱、限时礼物:还没到时间(宝箱 ${st.boxDone ? "今天已开满" : `${clock(st.boxNext)} 可开`})`);
    }

    // 4. 奖励金余额
    const p = await call(token, "user.taurus.pointInfo", { pointType: 1 });
    const pd = (p && p.code === 0 && p.data) || null;
    const asset = pd ? `奖励金 ${pd.points}(¥${pd.amount})` : undefined;
    saveStatus("ok", summary(st), asset);

    // 当天第一次签到、或手动「立即签到」才弹通知(通知内容会进日志);其余定时运行只更新签到汇总,结果打进日志
    if (!(signedNow || CHECKIN_RUN)) $.log(lines.join("\n"));
    else {
        if (st.boxN || st.giftN) lines.push(`ℹ️ 今天累计:${[st.boxN ? `宝箱 ${st.boxN} 次 +${st.box}` : "", st.giftN ? `限时礼物 ${st.giftN} 次` : ""].filter(Boolean).join(" · ")}`);
        if (asset) lines.push(asset);
        $.msg($.name, signedNow ? "✅ 签到成功" : "✨ 今日已签到", lines.join("\n"));
    }
}

// 摘要:今天拿到了什么
function summary(st) {
    const parts = [];
    if (st.sign) parts.push(`签到 +${st.sign} 奖励金`);
    if (st.boxN) parts.push(`宝箱 ${st.boxN} 次 +${st.box}`);
    if (st.giftN) parts.push(`限时礼物 ${st.giftN} 次`);
    if (!st.sign) parts.unshift("今日已签到");
    if (st.streak) parts.push(`连签 ${st.streak} 天`);
    return parts.join(" · ");
}

// 登录失效:服务端回 code 103「登录信息已失效」;每 5 分钟都会运行,同一个 Cookie 只提醒一次
function authFailed(r, st) {
    if (!r || String(r.code) !== "103") return false;
    saveStatus("cookie", "登录已失效");
    if (!st.warned) {
        st.warned = true;
        $.setdata(JSON.stringify(st), STATE_KEY);
        $.msg($.name, "🚫 Cookie 已失效", `❌ 登录:已失效\n${RECAPTURE}`);
    }
    return true;
}

// 当天进度,过了北京时间零点自动重置
function loadState() {
    const today = day(Date.now());
    const old = parseJSON($.getdata(STATE_KEY)) || {};
    const fresh = { day: today, signed: false, sign: 0, streak: "", boxN: 0, box: 0, boxNext: 0, boxDone: false, giftN: 0, giftNext: 0, warned: !!old.warned };
    return old.day === today ? Object.assign(fresh, old) : fresh;
}

// ─── 工具函数 ────────────────────────────────────────────────────────────────
function call(token, action, extra) {
    const body = JSON.stringify(Object.assign({ from: "h5", systemCode: 61, platform: 4, version: "7.0.95", action, token }, extra));
    const url = `${API}?${action}`;
    return new Promise((resolve) => {
        $.post({ url, headers: Object.assign({ token }, HEADERS), body }, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${action} ${err}`);
                return resolve(null);
            }
            debug(`${action} → ${String(data).slice(0, 500)}`);
            const j = parseJSON(data);
            if (!j) $.log(`[ERROR] ${action} 响应不是 JSON: ${String(data).slice(0, 300)}`);
            resolve(j || { msg: `HTTP ${resp && resp.statusCode} ${String(data).slice(0, 100)}` });
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    const rec = { s, msg: String(msg).slice(0, 100) };
    if (asset) rec.asset = asset;
    checkinReport(STATUS_KEY, rec, { name: "哈啰", author: "MaYIHEI", run: "http://1.1.1.1/checkin/hellobike", open: "https://apps.apple.com/app/id1165227346" });
}

// 北京时间 YYYY-MM-DD
function day(t) {
    return new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

// 北京时间 HH:MM
function clock(t) {
    return new Date(t + 8 * 3600 * 1000).toISOString().slice(11, 16);
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

function mask(s) {
    if (!s || s.length < 12) return "***";
    return s.slice(0, 6) + "..." + s.slice(-4);
}

// 调试日志:BoxJS 设 hellobike_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata(DEBUG_KEY) || "false") !== "true") return;
    $.log(`[DEBUG] ${content}`);
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// ─── Env（轻量版，兼容 Loon / Surge / QX / Stash）────────────────────────────
function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== 'undefined';
    this.isQuanX = () => typeof $task !== 'undefined';
    this.isLoon  = () => typeof $loon !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (this.isSurge() || this.isLoon()) $notification.post(t, s, b);
        else if (this.isQuanX()) $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.get  = (req, cb) => this.send(req, 'GET',  cb);
    this.post = (req, cb) => this.send(req, 'POST', cb);
    this.send = (req, method, cb) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === 'POST' ? $httpClient.post : $httpClient.get;
            fn(req, (err, resp, data) => {
                if (resp) { resp.body = data; resp.statusCode = resp.status || resp.statusCode; }
                cb(err, resp, data);
            });
        } else if (this.isQuanX()) {
            req.method = method;
            $task.fetch(req).then(
                (r) => { r.status = r.statusCode; cb(null, r, r.body); },
                (e) => cb(e.error || e, null, null)
            );
        }
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_tuhu_tuhu() {
/**
 * 途虎养车 · 微信小程序「途虎养车」每日签到自动获取积分(每日 +5 积分,可抵现)
 *
 * 抓取:打开「途虎养车」小程序 → 进「我的」/「积分中心」,触发接口自动抓 token
 * 签到:cron 定时自动签到
 *
 * @Author: @FoKit
 * @Modifier: @Sliverkiss(修复 blackBox 参数)
 * @Modifier: MaYIHEI <https://github.com/MaYIHEI/paperclip>(适配新接口)
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = api.tuhu.cn
 * [Script]
 * request if ${url} ~= /https:\/\/api\.tuhu\.cn\/User\/(GetMemberSignInInfoAsync|GetRightsList)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js") with tag="途虎养车 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tuhu.png"
 * cron "17 7 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js") with tag="途虎养车签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tuhu.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = api.tuhu.cn
 * [Script]
 * 途虎养车 Cookie = type=http-request,pattern=https:\/\/api\.tuhu\.cn\/User\/(GetMemberSignInInfoAsync|GetRightsList),requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tuhu.png
 * 途虎养车签到 = type=cron,cronexp=17 7 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tuhu.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = api.tuhu.cn
 * [rewrite_local]
 * https:\/\/api\.tuhu\.cn\/User\/(GetMemberSignInInfoAsync|GetRightsList) url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js
 * [task_local]
 * 17 7 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js, tag=途虎养车签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/tuhu.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 途虎养车签到
 *       cron: '17 7 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "api.tuhu.cn"
 *   script:
 *     - match: https:\/\/api\.tuhu\.cn\/User\/(GetMemberSignInInfoAsync|GetRightsList)
 *       name: 途虎养车 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   途虎养车签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/tuhu/tuhu.js
 *     interval: 86400
 */

const $ = new Env('途虎养车');

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 tuhu_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("tuhu_detail"), st = get("tuhu_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "tuhu_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/tuhu 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('tuhu_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);
$.is_debug = ($.isNode() ? process.env['IS_DEDUG'] : $.getdata('is_debug')) || 'false';  // 调试模式
$.token = ($.isNode() ? process.env['TUHU_TOKEN'] : $.getdata('tuhu_token')) || '';  // Token
$.blackbox = ($.isNode() ? process.env['TUHU_BLACKBOX'] : $.getdata('tuhu_blackbox')) || 'kMPSQ1710898198mf9JVT5oKB5';  // blackbox
$.tokenArr = $.toObj($.token) || [];
$.appid = 'wx27d20205249c56a3';  // 小程序 appId
$.messages = [];


// 主函数
async function main() {
    // 获取微信 Code
    await getWxCode();
    for (let i = 0; i < $.codeList.length; i++) {
        // 初始化
        $.token = '';
        $.wx_code = $.codeList[i];

        // 获取 Token
        await getToken();
        // 把新的 Token 添加到 $.tokenArr
        $.token && $.tokenArr.push($.token);
    }

    if ($.tokenArr.length) {
        $.log(`找到 ${$.tokenArr.length} 个 Token 变量 ✅`);
        for (let i = 0; i < $.tokenArr.length; i++) {
            $.log(`----- 账号 [${i + 1}] 开始执行 -----`);
            // 初始化
            $.mobile = '';
            $.nickname = '';
            $.is_login = true;
            $.token = $.tokenArr[i].startsWith('Bearer ') ? $.tokenArr[i] : 'Bearer ' + $.tokenArr[i];  // 补充 Bearer

            // 用户信息
            await whoami();

            if (!$.is_login) continue;  // 无效 token 跳出

            // 每日签到
            const taskMap = [
                { "name": "软件", "type": "app" },
                { "name": "微信", "type": "wxapp" }
            ]
            for (item of taskMap) {
                //生成blackBox参数
                await getBlackBox();
                await checkin(item['type'], item['name']);
            }

            // 用户积分
            await getIntegral();
        }
        $.log(`----- 所有账号执行完成 -----`);
        if ($.expired) saveStatus('cookie', `${$.expired} 个账号 Token 无效`);
        else saveStatus($.signOk ? 'ok' : 'fail', $.signOk ? ($.rewardSum ? `+${$.rewardSum} 积分` : '今日已签') : $.lastFail || '签到失败', $.tokenArr.length === 1 && $.integral != null ? `积分 ${$.integral}` : undefined); // 多账号不合并积分
    } else {
        saveStatus('none', '未抓取 Cookie');
        throw new Error('未找到 Token 变量 ❌');
    }
}

// 获取 Token
async function getToken() {
    // 构造请求
    const options = {
        url: `https://cl-gateway.tuhu.cn/cl-user-auth-login/login/authSilentSign`,
        headers: {
            'Content-Type': 'application/json',
            'channel': `wechat-miniprogram`
        },
        body: $.toStr({
            channel: "WXAPP",
            code: $.wx_code
        })
    }

    // 发起请求
    const result = await Request(options)
    if (result?.code == "10000") {
        const { mobile, userSession, userId, userName, nickName } = result.data;
        $.token = userSession;
        $.log(`✅ 成功获取 Token`);
    } else {
        $.log(`❌ 获取 Token 失败: ${$.toStr(result)}`);
    }
}


// 获取用户信息
async function whoami() {
    let msg = ''
    // 构造请求
    const options = {
        url: `https://cl-gateway.tuhu.cn/cl-user-info-site/userAccount/getCurrentUserInfo`,
        headers: {
            'Authorization': $.token,
            'authType': 'oauth',
            'Content-Type': 'application/json'
        },
        body: `{}`
    }

    // 发起请求
    const result = await Request(options);
    if (result?.code == 10000 && result?.data) {
        const { nickName, mobile } = result.data;
        msg += `\n当前用户: ${nickName}`;
    } else if (/token无效/.test($.toStr(result))) {
        $.is_login = false;
        $.expired = ($.expired || 0) + 1;
        msg += `${$.toStr(result)} ❌`;
    } else {
        $.log($.toStr(result));
    }
    $.messages.push(msg), $.log(msg);
}


// 每日签到
async function checkin(type, name) {
    let msg = '';
    // 构造请求
    let opt = {
        url: `https://cl-gateway.tuhu.cn/cl-common-api/api/dailyCheckIn/userCheckIn`,
        "_method": "post",
        headers: {
            'Authorization': $.token,
            'Content-Type': 'application/json',
            "authType": "oauth",
            'blackbox': $.blackbox,
            'Host': `cl-gateway.tuhu.cn`,
            'api_level': `2`,
            'channel': `iOS`,
            'version': `7.40.0`,
            'needErrorCode': `true`,
        },
        body: $.toStr({
            "channel": type
        })
    };

    var result = await Request(opt);
    if (result?.data?.rewardIntegral || /已签/.test(result?.message || '')) $.signOk = true;
    if (result?.data?.rewardIntegral) $.rewardSum = ($.rewardSum || 0) + Number(result.data.rewardIntegral);
    else $.lastFail = `${name}签到失败: ${result?.message || $.toStr(result)}`;
    if (result?.data?.rewardIntegral) {
        msg += `${name}任务: 签到成功, 积分 +${result?.data?.rewardIntegral}, 连续签到: ${result?.data?.continuousDays}/7天 ✅`;
    } else {
        msg += `${name}任务: 签到失败, ${result?.message || $.toStr(result)}`;
    }

    $.messages.push(msg), $.log(msg);
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === 'fail' && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = 'cookie';
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === 'ok' && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata('tuhu_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('tuhu_status', keep ? keepReward(keep, { s, msg, asset }) : { s, msg, asset }, { name: '途虎养车', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/tuhu', open: 'weixin://' });
}

// 获取用户积分
async function getIntegral() {
    let msg = ''
    // 构造请求
    const options = {
        url: `https://api.tuhu.cn/User/GetPersonalCenterQuantity`,
        headers: {
            'Authorization': $.token,
            'Content-Type': 'application/json'
        }
    }

    // 发起请求
    const result = await Request(options);
    if (result?.Code == 1) {
        $.integral = result.IntegralNumber;
        msg += `查询积分: ${result.IntegralNumber} 分, 可抵现: ${result.IntegralNumber / 100} 元`;
    } else {
        msg += `❌ 积分查询失败`;
    }
    $.messages.push(msg), $.log(msg);
}

// 脚本执行入口
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    GetCookie();
    $.done();
} else {
    !(async () => {
        if (JSON.parse($.getdata('tuhu_clear') || 'false')) {
            ['tuhu_token', 'tuhu_blackbox'].forEach(k => $.setdata('', k));
            $.setdata('false', 'tuhu_clear');
            $.messages.push('✅ Cookie 已清除，请重新抓取');
            return;
        }
        await main();  // 主函数
    })()
        .catch((e) => $.messages.push(e.message || e) && $.logErr(e))
        .finally(async () => {
            await sendMsg($.messages.join('\n').trimStart().trimEnd());  // 推送通知
            $.done();
        })
}


// 获取签到数据
function GetCookie() {
    try {
        debug($request.headers);
        const headers = ObjectKeys2LowerCase($request.headers);
        $.newToken = headers['authorization'];
        // blackbox 头如果存在则更新(部分接口可能不再带,所以不强制依赖)
        if (headers['blackbox']) {
            $.setdata(headers['blackbox'], 'tuhu_blackbox');
            $.log(`blackbox: ${headers['blackbox']}`);
        }
        // 适配新接口: GetMemberSignInInfoAsync 或 GetRightsList
        if (/User\/(GetMemberSignInInfoAsync|GetRightsList|GetUserCurrentAndNextGradeInfo)/.test($request.url) && $.newToken && !new RegExp($.newToken.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).test($.token)) {
            $.tokenArr.push($.newToken);
            $.log(`开始新增用户数据 ${$.newToken}`);
            $.setdata($.toStr($.tokenArr), 'tuhu_token');
            $.setdata('', 'tuhu_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
            $.setdata(String(Date.now()), 'tuhu_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
            $.msg($.name, `✅ 途虎养车 Cookie 获取成功`, ``);
        } else {
            $.log(`无需更新 Token: ${$.newToken}`);
        }
    } catch (e) {
        $.log("❌ 签到数据获取失败"), $.log(e);
    }
}

async function getBlackBox() {
    try {
        const options = {
            url: `https://tuhu.xn--ug8h.eu.org/blackbox`,
        }
        // 发起请求
        const result = await Request(options);
        $.blackbox = result?.blackBox;
    } catch (e) {
        $.log("❌ blackBox获取失败"), $.log(e);
    }
}


// 获取微信 Code
async function getWxCode() {
    try {
        $.codeList = [];
        $.codeServer = ($.isNode() ? process.env["CODESERVER_ADDRESS"] : $.getdata("@codeServer.address")) || '';
        $.codeFuc = ($.isNode() ? process.env["CODESERVER_FUN"] : $.getdata("@codeServer.fun")) || '';
        if (!$.codeServer) return $.log(`⚠️ 未配置微信 Code Server。`);

        $.codeList = ($.codeFuc
            ? (eval($.codeFuc), await WxCode($.appid))
            : (await Request(`${$.codeServer}/?wxappid=${$.appid}`))?.split("|"))
            .filter(item => item.length === 32);
        $.log(`♻️ 获取到 ${$.codeList.length} 个微信 Code:\n${$.codeList}`);
    } catch (e) {
        $.logErr(`❌ 获取微信 Code 失败！`);
    }
}


/**
 * 数据脱敏
 * @param {string} string - 传入字符串
 * @param {number} head_length - 前缀展示字符数,默认为 2
 * @param {number} foot_length - 后缀展示字符数,默认为 2
 * @returns {string} - 返回字符串
 */
function hideSensitiveData(string, head_length = 2, foot_length = 2) {
    try {
        let star = '';
        for (var i = 0; i < string.length - head_length - foot_length; i++) {
            star += '*';
        }
        return string.substring(0, head_length) + star + string.substring(string.length - foot_length);
    } catch (e) {
        return string;
    }
}


/**
 * 对象属性转小写
 * @param {object} obj - 传入 $request.headers
 * @returns {object} 返回转换后的对象
 */
function ObjectKeys2LowerCase(obj) {
    const _lower = Object.fromEntries(Object.entries(obj).map(([k, v]) => [k.toLowerCase(), v]))
    return new Proxy(_lower, {
        get: function (target, propKey, receiver) {
            return Reflect.get(target, propKey.toLowerCase(), receiver)
        },
        set: function (target, propKey, value, receiver) {
            return Reflect.set(target, propKey.toLowerCase(), value, receiver)
        }
    })
}


/**
 * 请求函数二次封装
 */
async function Request(options) {
    try {
        options = options.url ? options : { url: options };
        const _method = options?._method || ('body' in options ? 'post' : 'get');
        const _respType = options?._respType || 'body';
        const _timeout = options?._timeout || 15e3;
        const _http = [
            new Promise((_, reject) => setTimeout(() => reject(`❌ 请求超时： ${options['url']}`), _timeout)),
            new Promise((resolve, reject) => {
                debug(options, '[Request]');
                $[_method.toLowerCase()](options, (error, response, data) => {
                    debug(response, '[response]');
                    error && $.log($.toStr(error));
                    if (_respType !== 'all') {
                        resolve($.toObj(response?.[_respType], response?.[_respType]));
                    } else {
                        resolve(response);
                    }
                })
            })
        ];
        return await Promise.race(_http);
    } catch (err) {
        $.logErr(err);
    }
}


// 发送消息
async function sendMsg(message) {
    if (!message) return;
    try {
        if ($.isNode()) {
            try {
                var notify = require('./sendNotify');
            } catch (e) {
                var notify = require('./utils/sendNotify');
            }
            await notify.sendNotify($.name, message);
        } else {
            $.msg($.name, '', message);
        }
    } catch (e) {
        $.log(`\n\n----- ${$.name} -----\n${message}`);
    }
}


/**
 * DEBUG
 */
function debug(content, title = "debug") {
    let start = `\n----- ${title} -----\n`;
    let end = `\n----- ${$.time('HH:mm:ss')} -----\n`;
    if ($.is_debug === 'true') {
        if (typeof content == "string") {
            $.log(start + content + end);
        } else if (typeof content == "object") {
            $.log(start + $.toStr(content) + end);
        }
    }
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== 's' && k !== 'msg') out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== 'undefined' ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== 'undefined' ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read('checkin_registry') || '{}') || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), 'checkin_registry');
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// prettier-ignore
function Env(t, e) { class s { constructor(t) { this.env = t } send(t, e = "GET") { t = "string" == typeof t ? { url: t } : t; let s = this.get; return "POST" === e && (s = this.post), new Promise((e, a) => { s.call(this, t, (t, s, r) => { t ? a(t) : e(s) }) }) } get(t) { return this.send.call(this.env, t) } post(t) { return this.send.call(this.env, t, "POST") } } return new class { constructor(t, e) { this.name = t, this.http = new s(this), this.data = null, this.dataFile = "box.dat", this.logs = [], this.isMute = !1, this.isNeedRewrite = !1, this.logSeparator = "\n", this.encoding = "utf-8", this.startTime = (new Date).getTime(), Object.assign(this, e), this.log("", `🔔${this.name}, 开始!`) } getEnv() { return "undefined" != typeof $environment && $environment["surge-version"] ? "Surge" : "undefined" != typeof $environment && $environment["stash-version"] ? "Stash" : "undefined" != typeof module && module.exports ? "Node.js" : "undefined" != typeof $task ? "Quantumult X" : "undefined" != typeof $loon ? "Loon" : "undefined" != typeof $rocket ? "Shadowrocket" : void 0 } isNode() { return "Node.js" === this.getEnv() } isQuanX() { return "Quantumult X" === this.getEnv() } isSurge() { return "Surge" === this.getEnv() } isLoon() { return "Loon" === this.getEnv() } isShadowrocket() { return "Shadowrocket" === this.getEnv() } isStash() { return "Stash" === this.getEnv() } toObj(t, e = null) { try { return JSON.parse(t) } catch { return e } } toStr(t, e = null) { try { return JSON.stringify(t) } catch { return e } } getjson(t, e) { let s = e; const a = this.getdata(t); if (a) try { s = JSON.parse(this.getdata(t)) } catch { } return s } setjson(t, e) { try { return this.setdata(JSON.stringify(t), e) } catch { return !1 } } getScript(t) { return new Promise(e => { this.get({ url: t }, (t, s, a) => e(a)) }) } runScript(t, e) { return new Promise(s => { let a = this.getdata("@chavy_boxjs_userCfgs.httpapi"); a = a ? a.replace(/\n/g, "").trim() : a; let r = this.getdata("@chavy_boxjs_userCfgs.httpapi_timeout"); r = r ? 1 * r : 20, r = e && e.timeout ? e.timeout : r; const [i, o] = a.split("@"), n = { url: `http://${o}/v1/scripting/evaluate`, body: { script_text: t, mock_type: "cron", timeout: r }, headers: { "X-Key": i, Accept: "*/*" }, timeout: r }; this.post(n, (t, e, a) => s(a)) }).catch(t => this.logErr(t)) } loaddata() { if (!this.isNode()) return {}; { this.fs = this.fs ? this.fs : require("fs"), this.path = this.path ? this.path : require("path"); const t = this.path.resolve(this.dataFile), e = this.path.resolve(process.cwd(), this.dataFile), s = this.fs.existsSync(t), a = !s && this.fs.existsSync(e); if (!s && !a) return {}; { const a = s ? t : e; try { return JSON.parse(this.fs.readFileSync(a)) } catch (t) { return {} } } } } writedata() { if (this.isNode()) { this.fs = this.fs ? this.fs : require("fs"), this.path = this.path ? this.path : require("path"); const t = this.path.resolve(this.dataFile), e = this.path.resolve(process.cwd(), this.dataFile), s = this.fs.existsSync(t), a = !s && this.fs.existsSync(e), r = JSON.stringify(this.data); s ? this.fs.writeFileSync(t, r) : a ? this.fs.writeFileSync(e, r) : this.fs.writeFileSync(t, r) } } lodash_get(t, e, s) { const a = e.replace(/\[(\d+)\]/g, ".$1").split("."); let r = t; for (const t of a) if (r = Object(r)[t], void 0 === r) return s; return r } lodash_set(t, e, s) { return Object(t) !== t ? t : (Array.isArray(e) || (e = e.toString().match(/[^.[\]]+/g) || []), e.slice(0, -1).reduce((t, s, a) => Object(t[s]) === t[s] ? t[s] : t[s] = Math.abs(e[a + 1]) >> 0 == +e[a + 1] ? [] : {}, t)[e[e.length - 1]] = s, t) } getdata(t) { let e = this.getval(t); if (/^@/.test(t)) { const [, s, a] = /^@(.*?)\.(.*?)$/.exec(t), r = s ? this.getval(s) : ""; if (r) try { const t = JSON.parse(r); e = t ? this.lodash_get(t, a, "") : e } catch (t) { e = "" } } return e } setdata(t, e) { let s = !1; if (/^@/.test(e)) { const [, a, r] = /^@(.*?)\.(.*?)$/.exec(e), i = this.getval(a), o = a ? "null" === i ? null : i || "{}" : "{}"; try { const e = JSON.parse(o); this.lodash_set(e, r, t), s = this.setval(JSON.stringify(e), a) } catch (e) { const i = {}; this.lodash_set(i, r, t), s = this.setval(JSON.stringify(i), a) } } else s = this.setval(t, e); return s } getval(t) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": return $persistentStore.read(t); case "Quantumult X": return $prefs.valueForKey(t); case "Node.js": return this.data = this.loaddata(), this.data[t]; default: return this.data && this.data[t] || null } } setval(t, e) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": return $persistentStore.write(t, e); case "Quantumult X": return $prefs.setValueForKey(t, e); case "Node.js": return this.data = this.loaddata(), this.data[e] = t, this.writedata(), !0; default: return this.data && this.data[e] || null } } initGotEnv(t) { this.got = this.got ? this.got : require("got"), this.cktough = this.cktough ? this.cktough : require("tough-cookie"), this.ckjar = this.ckjar ? this.ckjar : new this.cktough.CookieJar, t && (t.headers = t.headers ? t.headers : {}, void 0 === t.headers.Cookie && void 0 === t.cookieJar && (t.cookieJar = this.ckjar)) } get(t, e = (() => { })) { switch (t.headers && (delete t.headers["Content-Type"], delete t.headers["Content-Length"], delete t.headers["content-type"], delete t.headers["content-length"]), t.params && (t.url += "?" + this.queryStr(t.params)), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: this.isSurge() && this.isNeedRewrite && (t.headers = t.headers || {}, Object.assign(t.headers, { "X-Surge-Skip-Scripting": !1 })), $httpClient.get(t, (t, s, a) => { !t && s && (s.body = a, s.statusCode = s.status ? s.status : s.statusCode, s.status = s.statusCode), e(t, s, a) }); break; case "Quantumult X": this.isNeedRewrite && (t.opts = t.opts || {}, Object.assign(t.opts, { hints: !1 })), $task.fetch(t).then(t => { const { statusCode: s, statusCode: a, headers: r, body: i, bodyBytes: o } = t; e(null, { status: s, statusCode: a, headers: r, body: i, bodyBytes: o }, i, o) }, t => e(t && t.error || "UndefinedError")); break; case "Node.js": let s = require("iconv-lite"); this.initGotEnv(t), this.got(t).on("redirect", (t, e) => { try { if (t.headers["set-cookie"]) { const s = t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString(); s && this.ckjar.setCookieSync(s, null), e.cookieJar = this.ckjar } } catch (t) { this.logErr(t) } }).then(t => { const { statusCode: a, statusCode: r, headers: i, rawBody: o } = t, n = s.decode(o, this.encoding); e(null, { status: a, statusCode: r, headers: i, rawBody: o, body: n }, n) }, t => { const { message: a, response: r } = t; e(a, r, r && s.decode(r.rawBody, this.encoding)) }) } } post(t, e = (() => { })) { const s = t.method ? t.method.toLocaleLowerCase() : "post"; switch (t.body && t.headers && !t.headers["Content-Type"] && !t.headers["content-type"] && (t.headers["content-type"] = "application/x-www-form-urlencoded"), t.headers && (delete t.headers["Content-Length"], delete t.headers["content-length"]), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: this.isSurge() && this.isNeedRewrite && (t.headers = t.headers || {}, Object.assign(t.headers, { "X-Surge-Skip-Scripting": !1 })), $httpClient[s](t, (t, s, a) => { !t && s && (s.body = a, s.statusCode = s.status ? s.status : s.statusCode, s.status = s.statusCode), e(t, s, a) }); break; case "Quantumult X": t.method = s, this.isNeedRewrite && (t.opts = t.opts || {}, Object.assign(t.opts, { hints: !1 })), $task.fetch(t).then(t => { const { statusCode: s, statusCode: a, headers: r, body: i, bodyBytes: o } = t; e(null, { status: s, statusCode: a, headers: r, body: i, bodyBytes: o }, i, o) }, t => e(t && t.error || "UndefinedError")); break; case "Node.js": let a = require("iconv-lite"); this.initGotEnv(t); const { url: r, ...i } = t; this.got[s](r, i).then(t => { const { statusCode: s, statusCode: r, headers: i, rawBody: o } = t, n = a.decode(o, this.encoding); e(null, { status: s, statusCode: r, headers: i, rawBody: o, body: n }, n) }, t => { const { message: s, response: r } = t; e(s, r, r && a.decode(r.rawBody, this.encoding)) }) } } time(t, e = null) { const s = e ? new Date(e) : new Date; let a = { "M+": s.getMonth() + 1, "d+": s.getDate(), "H+": s.getHours(), "m+": s.getMinutes(), "s+": s.getSeconds(), "q+": Math.floor((s.getMonth() + 3) / 3), S: s.getMilliseconds() }; /(y+)/.test(t) && (t = t.replace(RegExp.$1, (s.getFullYear() + "").substr(4 - RegExp.$1.length))); for (let e in a) new RegExp("(" + e + ")").test(t) && (t = t.replace(RegExp.$1, 1 == RegExp.$1.length ? a[e] : ("00" + a[e]).substr(("" + a[e]).length))); return t } queryStr(t) { let e = ""; for (const s in t) { let a = t[s]; null != a && "" !== a && ("object" == typeof a && (a = JSON.stringify(a)), e += `${s}=${a}&`) } return e = e.substring(0, e.length - 1), e } msg(e = t, s = "", a = "", r) { const i = t => { switch (typeof t) { case void 0: return t; case "string": switch (this.getEnv()) { case "Surge": case "Stash": default: return { url: t }; case "Loon": case "Shadowrocket": return t; case "Quantumult X": return { "open-url": t }; case "Node.js": return }case "object": switch (this.getEnv()) { case "Surge": case "Stash": case "Shadowrocket": default: { let e = t.url || t.openUrl || t["open-url"]; return { url: e } } case "Loon": { let e = t.openUrl || t.url || t["open-url"], s = t.mediaUrl || t["media-url"]; return { openUrl: e, mediaUrl: s } } case "Quantumult X": { let e = t["open-url"] || t.url || t.openUrl, s = t["media-url"] || t.mediaUrl, a = t["update-pasteboard"] || t.updatePasteboard; return { "open-url": e, "media-url": s, "update-pasteboard": a } } case "Node.js": return }default: return } }; if (!this.isMute) switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: $notification.post(e, s, a, i(r)); break; case "Quantumult X": $notify(e, s, a, i(r)); break; case "Node.js": }if (!this.isMuteLog) { let t = ["", "==============📣系统通知📣=============="]; t.push(e), s && t.push(s), a && t.push(a), console.log(t.join("\n")), this.logs = this.logs.concat(t) } } log(...t) { t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(t.join(this.logSeparator)) } logErr(t, e) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": case "Quantumult X": default: this.log("", `❗️${this.name}, 错误!`, t); break; case "Node.js": this.log("", `❗️${this.name}, 错误!`, t.stack) } } wait(t) { return new Promise(e => setTimeout(e, t)) } done(t = {}) { const e = (new Date).getTime(), s = (e - this.startTime) / 1e3; switch (this.log("", `🔔${this.name}, 结束! 🕛 ${s} 秒`), this.log(), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": case "Quantumult X": default: $done(t); break; case "Node.js": process.exit(1) } } }(t, e) }
}

function script_haidilao_haidilao() {
/**
 * 海底捞 · 微信小程序「海底捞」每日签到,签到获得菜品碎片🧩
 *
 * 抓取:打开「海底捞」小程序 → 进「我的」签到入口,触发接口自动抓 token
 * 签到:cron 定时自动签到
 *
 * @Author: @Sliverkiss
 * @Modifier: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = superapp-public.kiwa-tech.com
 * [Script]
 * request if ${url} ~= /^https:\/\/superapp-public\.kiwa-tech\.com\/activity\/wxapp\/signin\/(query|querySite|querySwitch|queryFragment|signin)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js") with tag="海底捞 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/haidilao.png"
 * cron "23 7 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js") with tag="海底捞签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/haidilao.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = superapp-public.kiwa-tech.com
 * [Script]
 * 海底捞 Cookie = type=http-request,pattern=^https:\/\/superapp-public\.kiwa-tech\.com\/activity\/wxapp\/signin\/(query|querySite|querySwitch|queryFragment|signin),requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/haidilao.png
 * 海底捞签到 = type=cron,cronexp=23 7 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/haidilao.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = superapp-public.kiwa-tech.com
 * [rewrite_local]
 * ^https:\/\/superapp-public\.kiwa-tech\.com\/activity\/wxapp\/signin\/(query|querySite|querySwitch|queryFragment|signin) url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js
 * [task_local]
 * 23 7 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js, tag=海底捞签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/haidilao.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 海底捞签到
 *       cron: '23 7 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "superapp-public.kiwa-tech.com"
 *   script:
 *     - match: ^https:\/\/superapp-public\.kiwa-tech\.com\/activity\/wxapp\/signin\/(query|querySite|querySwitch|queryFragment|signin)
 *       name: 海底捞 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   海底捞签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/haidilao/haidilao.js
 *     interval: 86400
 */
const $ = new Env("海底捞");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 haidilao_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("haidilao_detail"), st = get("haidilao_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "haidilao_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/haidilao 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('haidilao_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);
const ckName = "hdl_data";
const Notify = 1;
const notify = $.isNode() ? require('./sendNotify') : '';
let envSplitor = ["@"];
let userCookie = ($.isNode() ? process.env[ckName] : $.getdata(ckName)) || '';
let userList = [];
let userIdx = 0;
let userCount = 0;
$.is_debug = ($.isNode() ? process.env.IS_DEDUG : $.getdata('is_debug')) || 'false';
$.notifyMsg = [];
$.barkKey = ($.isNode() ? process.env["bark_key"] : $.getdata("bark_key")) || '';

async function main() {
    console.log('\n================== 任务 ==================\n');
    const taskall = [];
    for (let user of userList) {
        if (user.ckStatus) {
            DoubleLog(`🔷账号${user.index} >> Start work`);
            console.log(`随机延迟${user.getRandomTime()}ms`);
            // signin: 触发签到接口
            taskall.push(await user.signin());
            await $.wait(user.getRandomTime());
            // queryFragment: 查碎片总数
            taskall.push(await user.queryFragment());
            await $.wait(user.getRandomTime());
        } else {
            $.notifyMsg.push(`❌账号${user.index} >> Check ck error!`);
        }
    }
    await Promise.all(taskall);
    const expired = userList.filter(u => !u.ckStatus).length;
    const signed = userList.some(u => /^[✅✨]/.test(u.signMsg));
    const fragment = userList.length === 1 ? userList[0].fragment : null; // 多账号不合并碎片
    if (expired) saveStatus('cookie', `${expired} 个账号 token 失效`);
    else saveStatus(signed ? 'ok' : 'fail', signed ? userList.filter(u => /^[✅✨]/.test(u.signMsg)).map(u => u.signMsg.replace(/^[✅✨]/, '')).join(' · ') : (userList[0] && userList[0].signMsg) || '签到失败', fragment != null ? `碎片 ${fragment}` : undefined);
}

class UserInfo {
    constructor(str) {
        this.index = ++userIdx;
        this.token = str; // TOKEN_APP_xxx-xxx
        this.ckStatus = true;
        this.signMsg = '';
    }

    getRandomTime() {
        return randomInt(1000, 3000);
    }

    // 通用请求头
    buildHeaders() {
        return {
            'Host': 'superapp-public.kiwa-tech.com',
            'deviceid': 'null',
            'accept': 'application/json, text/plain, */*',
            'Content-Type': 'application/json',
            'user-agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.73(0x18004926) NetType/WIFI Language/zh_CN miniProgram/wx1ddeb67115f30d1a',
            'reqtype': 'APPH5',
            '_haidilao_app_token': this.token,
            'origin': 'https://superapp-public.kiwa-tech.com',
            'sec-fetch-site': 'same-origin',
            'sec-fetch-mode': 'cors',
            'sec-fetch-dest': 'empty',
            'referer': `https://superapp-public.kiwa-tech.com/app-sign-in/?SignInToken=${this.token}&source=MiniApp`,
        };
    }

    // 真正签到
    async signin() {
        try {
            const options = {
                url: `https://superapp-public.kiwa-tech.com/activity/wxapp/signin/signin`,
                headers: this.buildHeaders(),
                body: JSON.stringify({ "signinSource": "MiniApp" })
            };
            const result = await httpRequest(options);
            debug(result);

            if (!result) {
                this.signMsg = `❌签到无响应`;
                $.log(`[账号${this.index}] 签到无响应`);
                return;
            }
            // token 失效
            if (result?.code === 'unauthorized' || /token|登录|未授权/i.test(result?.msg || '')) {
                this.ckStatus = false;
                this.signMsg = `❌${result?.msg || 'token 失效'}`;
                return;
            }
            if (result.success === true) {
                // 解析签到详情：找今天的记录
                const list = result?.data?.signinQueryDetailList || [];
                const today = list.find(x => x.currentOr === 1);
                if (today) {
                    // dailySigninStatus: 1=已签, 2=今日刚签, 3=未签到
                    if (today.dailySigninStatus === 1) {
                        this.signMsg = `✨今日已签`;
                    } else {
                        this.signMsg = `✅签到成功,+${today.fragment || 0}🧩,连签${today.daysSeries || 0}天`;
                    }
                } else {
                    this.signMsg = `✅签到成功`;
                }
            } else {
                this.signMsg = `❌${result?.msg || '签到失败'}`;
                $.log(`[账号${this.index}] raw: ${JSON.stringify(result).substring(0, 300)}`);
            }
        } catch (e) {
            this.signMsg = `❌签到异常`;
            $.log(`[账号${this.index}] ${e}`);
        }
    }

    // 查碎片总数
    async queryFragment() {
        try {
            const options = {
                url: `https://superapp-public.kiwa-tech.com/activity/wxapp/signin/queryFragment`,
                headers: this.buildHeaders(),
                body: '' // POST 空 body，与抓包一致
            };
            const result = await httpRequest(options);
            debug(result);

            if (result?.success === true) {
                DoubleLog(`${this.signMsg},当前共${result.data.total}碎片🧩`);
                this.fragment = result.data.total;
                this.ckStatus = true;
            } else if (result?.code === 'unauthorized' || /token|登录|未授权/i.test(result?.msg || '')) {
                this.ckStatus = false;
                DoubleLog(`${this.signMsg} (碎片查询失败:token 失效)`);
            } else {
                DoubleLog(`${this.signMsg} (碎片查询失败)`);
                $.log(`[账号${this.index}] queryFragment raw: ${JSON.stringify(result || {}).substring(0, 300)}`);
            }
        } catch (e) {
            DoubleLog(`${this.signMsg}`);
            $.log(`[账号${this.index}] queryFragment 异常 ${e}`);
        }
    }
}

// 抓 token: 从 /activity/wxapp/signin/* 的请求头里取 _haidilao_app_token
async function getCookie() {
    try {
        if (!$request || $request.method === 'OPTIONS') return;
        const headers = ObjectKeys2LowerCase($request.headers);
        const token = headers['_haidilao_app_token'];

        if (!token) {
            $.log(`[ERROR] 未在请求头里找到 _haidilao_app_token`);
            $.log(`[DEBUG] headers keys: ${Object.keys(headers).join(',')}`);
            return;
        }
        if (!/^TOKEN_APP_/i.test(token)) {
            $.log(`[WARN] token 格式异常: ${token.substring(0, 20)}...`);
        }

        // 多账号兼容：已有则替换，没有则追加
        const existing = (userCookie || '').split('@').filter(Boolean);
        const idx = existing.findIndex(t => t === token);
        if (idx === -1) {
            existing.push(token);
            const newVal = existing.join('@');
            $.setdata(newVal, ckName);
            $.setdata('', 'haidilao_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
            $.setdata(String(Date.now()), 'haidilao_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
            $.msg($.name, '✅ 海底捞 Cookie 获取成功', `共 ${existing.length} 个账号`);
            $.log(`[INFO] 新增 token: ${token}`);
        } else {
            $.log(`[INFO] token 已存在,无需更新`);
        }
    } catch (e) {
        $.log(`[ERROR] getCookie: ${e}`);
        $.msg($.name, '', `❌ 获取 Token 失败: ${e.message || e}`);
    }
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === 'fail' && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = 'cookie';
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === 'ok' && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata('haidilao_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('haidilao_status', keep ? keepReward(keep, { s, msg, asset }) : { s, msg, asset }, { name: '海底捞', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/haidilao', open: 'weixin://' });
}

function ObjectKeys2LowerCase(obj) {
    return !obj ? {} : Object.fromEntries(Object.entries(obj).map(([k, v]) => [k.toLowerCase(), v]));
}

!(async () => {
    if (typeof $request !== "undefined" && !CHECKIN_RUN) {
        await getCookie();
        return;
    }
    if (JSON.parse($.getdata("hdl_clear") || "false")) {
        $.setdata("", ckName);
        $.setdata("false", "hdl_clear");
        $.notifyMsg.push("✅ Cookie 已清除，请重新抓取");
        return;
    }
    if (!(await checkEnv())) { saveStatus('none', '未抓取 Cookie'); throw new Error(`❌未检测到ck，请添加环境变量`); }
    if (userList.length > 0) {
        await main();
    }
})()
    .catch((e) => $.notifyMsg.push(e.message || e))
    .finally(async () => {
        if ($.barkKey && !$.merge) {
            await BarkNotify($, $.barkKey, $.name, $.notifyMsg.join('\n'));
        }
        await SendMsg($.notifyMsg.join('\n'));
        $.done();
    });

/** --------------------------------辅助函数区域------------------------------------------- */

function DoubleLog(data) {
    if (data) {
        console.log(`${data}`);
        $.notifyMsg.push(`${data}`);
    }
}

async function checkEnv() {
    if (userCookie) {
        let e = envSplitor[0];
        for (let o of envSplitor)
            if (userCookie.indexOf(o) > -1) { e = o; break; }
        for (let n of userCookie.split(e)) n && userList.push(new UserInfo(n));
        userCount = userList.length;
    } else {
        console.log("未找到CK");
        return;
    }
    return console.log(`共找到${userCount}个账号`), true;
}

function randomInt(min, max) {
    return Math.round(Math.random() * (max - min) + min);
}

async function SendMsg(message) {
    if (!message) return;
    if (Notify > 0) {
        if ($.isNode()) {
            await notify.sendNotify($.name, message);
        } else {
            $.msg($.name, '', message);
        }
    } else {
        console.log(message);
    }
}

function debug(text) {
    if ($.is_debug === 'true') {
        if (typeof text === "string") console.log(text);
        else if (typeof text === "object") console.log($.toStr(text));
    }
}

/** ---------------------------------固定不动区域----------------------------------------- */

function httpRequest(options, method) { typeof (method) === 'undefined' ? ('body' in options ? method = 'post' : method = 'get') : method = method; return new Promise((resolve) => { $[method](options, (err, resp, data) => { try { if (err) { console.log(`${method}请求失败`); $.logErr(err) } else { if (data) { typeof JSON.parse(data) == 'object' ? data = JSON.parse(data) : data = data; resolve(data) } else { console.log(`请求api返回数据为空，请检查自身原因`) } } } catch (e) { $.logErr(e, resp) } finally { resolve() } }) }) }
async function BarkNotify(c, k, t, b) { for (let i = 0; i < 3; i++) { console.log(`🔷Bark notify >> Start push (${i + 1})`); const s = await new Promise((n) => { c.post({ url: 'https://api.day.app/push', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ title: t, body: b, device_key: k, ext_params: { group: t } }) }, (e, r, d) => r && r.status == 200 ? n(1) : n(d || e)) }); if (s === 1) { console.log('✅Push success!'); break } else { console.log(`❌Push failed! >> ${s.message || s}`) } } };
// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== 's' && k !== 'msg') out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== 'undefined' ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== 'undefined' ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read('checkin_registry') || '{}') || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), 'checkin_registry');
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

function Env(t, e) { class s { constructor(t) { this.env = t } send(t, e = "GET") { t = "string" == typeof t ? { url: t } : t; let s = this.get; return "POST" === e && (s = this.post), new Promise((e, a) => { s.call(this, t, (t, s, r) => { t ? a(t) : e(s) }) }) } get(t) { return this.send.call(this.env, t) } post(t) { return this.send.call(this.env, t, "POST") } } return new class { constructor(t, e) { this.name = t, this.http = new s(this), this.data = null, this.dataFile = "box.dat", this.logs = [], this.isMute = !1, this.isNeedRewrite = !1, this.logSeparator = "\n", this.encoding = "utf-8", this.startTime = (new Date).getTime(), Object.assign(this, e), this.log("", `🔔${this.name}, 开始!`) } getEnv() { return "undefined" != typeof $environment && $environment["surge-version"] ? "Surge" : "undefined" != typeof $environment && $environment["stash-version"] ? "Stash" : "undefined" != typeof module && module.exports ? "Node.js" : "undefined" != typeof $task ? "Quantumult X" : "undefined" != typeof $loon ? "Loon" : "undefined" != typeof $rocket ? "Shadowrocket" : void 0 } isNode() { return "Node.js" === this.getEnv() } isQuanX() { return "Quantumult X" === this.getEnv() } isSurge() { return "Surge" === this.getEnv() } isLoon() { return "Loon" === this.getEnv() } isShadowrocket() { return "Shadowrocket" === this.getEnv() } isStash() { return "Stash" === this.getEnv() } toObj(t, e = null) { try { return JSON.parse(t) } catch { return e } } toStr(t, e = null) { try { return JSON.stringify(t) } catch { return e } } getjson(t, e) { let s = e; const a = this.getdata(t); if (a) try { s = JSON.parse(this.getdata(t)) } catch { } return s } setjson(t, e) { try { return this.setdata(JSON.stringify(t), e) } catch { return !1 } } getScript(t) { return new Promise(e => { this.get({ url: t }, (t, s, a) => e(a)) }) } runScript(t, e) { return new Promise(s => { let a = this.getdata("@chavy_boxjs_userCfgs.httpapi"); a = a ? a.replace(/\n/g, "").trim() : a; let r = this.getdata("@chavy_boxjs_userCfgs.httpapi_timeout"); r = r ? 1 * r : 20, r = e && e.timeout ? e.timeout : r; const [i, o] = a.split("@"), n = { url: `http://${o}/v1/scripting/evaluate`, body: { script_text: t, mock_type: "cron", timeout: r }, headers: { "X-Key": i, Accept: "*/*" }, timeout: r }; this.post(n, (t, e, a) => s(a)) }).catch(t => this.logErr(t)) } loaddata() { if (!this.isNode()) return {}; { this.fs = this.fs ? this.fs : require("fs"), this.path = this.path ? this.path : require("path"); const t = this.path.resolve(this.dataFile), e = this.path.resolve(process.cwd(), this.dataFile), s = this.fs.existsSync(t), a = !s && this.fs.existsSync(e); if (!s && !a) return {}; { const a = s ? t : e; try { return JSON.parse(this.fs.readFileSync(a)) } catch (t) { return {} } } } } writedata() { if (this.isNode()) { this.fs = this.fs ? this.fs : require("fs"), this.path = this.path ? this.path : require("path"); const t = this.path.resolve(this.dataFile), e = this.path.resolve(process.cwd(), this.dataFile), s = this.fs.existsSync(t), a = !s && this.fs.existsSync(e), r = JSON.stringify(this.data); s ? this.fs.writeFileSync(t, r) : a ? this.fs.writeFileSync(e, r) : this.fs.writeFileSync(t, r) } } lodash_get(t, e, s) { const a = e.replace(/\[(\d+)\]/g, ".$1").split("."); let r = t; for (const t of a) if (r = Object(r)[t], void 0 === r) return s; return r } lodash_set(t, e, s) { return Object(t) !== t ? t : (Array.isArray(e) || (e = e.toString().match(/[^.[\]]+/g) || []), e.slice(0, -1).reduce((t, s, a) => Object(t[s]) === t[s] ? t[s] : t[s] = Math.abs(e[a + 1]) >> 0 == +e[a + 1] ? [] : {}, t)[e[e.length - 1]] = s, t) } getdata(t) { let e = this.getval(t); if (/^@/.test(t)) { const [, s, a] = /^@(.*?)\.(.*?)$/.exec(t), r = s ? this.getval(s) : ""; if (r) try { const t = JSON.parse(r); e = t ? this.lodash_get(t, a, "") : e } catch (t) { e = "" } } return e } setdata(t, e) { let s = !1; if (/^@/.test(e)) { const [, a, r] = /^@(.*?)\.(.*?)$/.exec(e), i = this.getval(a), o = a ? "null" === i ? null : i || "{}" : "{}"; try { const e = JSON.parse(o); this.lodash_set(e, r, t), s = this.setval(JSON.stringify(e), a) } catch (e) { const i = {}; this.lodash_set(i, r, t), s = this.setval(JSON.stringify(i), a) } } else s = this.setval(t, e); return s } getval(t) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": return $persistentStore.read(t); case "Quantumult X": return $prefs.valueForKey(t); case "Node.js": return this.data = this.loaddata(), this.data[t]; default: return this.data && this.data[t] || null } } setval(t, e) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": return $persistentStore.write(t, e); case "Quantumult X": return $prefs.setValueForKey(t, e); case "Node.js": return this.data = this.loaddata(), this.data[e] = t, this.writedata(), !0; default: return this.data && this.data[e] || null } } initGotEnv(t) { this.got = this.got ? this.got : require("got"), this.cktough = this.cktough ? this.cktough : require("tough-cookie"), this.ckjar = this.ckjar ? this.ckjar : new this.cktough.CookieJar, t && (t.headers = t.headers ? t.headers : {}, void 0 === t.headers.Cookie && void 0 === t.cookieJar && (t.cookieJar = this.ckjar)) } get(t, e = (() => { })) { switch (t.headers && (delete t.headers["Content-Type"], delete t.headers["Content-Length"], delete t.headers["content-type"], delete t.headers["content-length"]), t.params && (t.url += "?" + this.queryStr(t.params)), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: this.isSurge() && this.isNeedRewrite && (t.headers = t.headers || {}, Object.assign(t.headers, { "X-Surge-Skip-Scripting": !1 })), $httpClient.get(t, (t, s, a) => { !t && s && (s.body = a, s.statusCode = s.status ? s.status : s.statusCode, s.status = s.statusCode), e(t, s, a) }); break; case "Quantumult X": this.isNeedRewrite && (t.opts = t.opts || {}, Object.assign(t.opts, { hints: !1 })), $task.fetch(t).then(t => { const { statusCode: s, statusCode: a, headers: r, body: i, bodyBytes: o } = t; e(null, { status: s, statusCode: a, headers: r, body: i, bodyBytes: o }, i, o) }, t => e(t && t.error || "UndefinedError")); break; case "Node.js": let s = require("iconv-lite"); this.initGotEnv(t), this.got(t).on("redirect", (t, e) => { try { if (t.headers["set-cookie"]) { const s = t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString(); s && this.ckjar.setCookieSync(s, null), e.cookieJar = this.ckjar } } catch (t) { this.logErr(t) } }).then(t => { const { statusCode: a, statusCode: r, headers: i, rawBody: o } = t, n = s.decode(o, this.encoding); e(null, { status: a, statusCode: r, headers: i, rawBody: o, body: n }, n) }, t => { const { message: a, response: r } = t; e(a, r, r && s.decode(r.rawBody, this.encoding)) }) } } post(t, e = (() => { })) { const s = t.method ? t.method.toLocaleLowerCase() : "post"; switch (t.body && t.headers && !t.headers["Content-Type"] && !t.headers["content-type"] && (t.headers["content-type"] = "application/x-www-form-urlencoded"), t.headers && (delete t.headers["Content-Length"], delete t.headers["content-length"]), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: this.isSurge() && this.isNeedRewrite && (t.headers = t.headers || {}, Object.assign(t.headers, { "X-Surge-Skip-Scripting": !1 })), $httpClient[s](t, (t, s, a) => { !t && s && (s.body = a, s.statusCode = s.status ? s.status : s.statusCode, s.status = s.statusCode), e(t, s, a) }); break; case "Quantumult X": t.method = s, this.isNeedRewrite && (t.opts = t.opts || {}, Object.assign(t.opts, { hints: !1 })), $task.fetch(t).then(t => { const { statusCode: s, statusCode: a, headers: r, body: i, bodyBytes: o } = t; e(null, { status: s, statusCode: a, headers: r, body: i, bodyBytes: o }, i, o) }, t => e(t && t.error || "UndefinedError")); break; case "Node.js": let a = require("iconv-lite"); this.initGotEnv(t); const { url: r, ...i } = t; this.got[s](r, i).then(t => { const { statusCode: s, statusCode: r, headers: i, rawBody: o } = t, n = a.decode(o, this.encoding); e(null, { status: s, statusCode: r, headers: i, rawBody: o, body: n }, n) }, t => { const { message: s, response: r } = t; e(s, r, r && a.decode(r.rawBody, this.encoding)) }) } } time(t, e = null) { const s = e ? new Date(e) : new Date; let a = { "M+": s.getMonth() + 1, "d+": s.getDate(), "H+": s.getHours(), "m+": s.getMinutes(), "s+": s.getSeconds(), "q+": Math.floor((s.getMonth() + 3) / 3), S: s.getMilliseconds() }; /(y+)/.test(t) && (t = t.replace(RegExp.$1, (s.getFullYear() + "").substr(4 - RegExp.$1.length))); for (let e in a) new RegExp("(" + e + ")").test(t) && (t = t.replace(RegExp.$1, 1 == RegExp.$1.length ? a[e] : ("00" + a[e]).substr(("" + a[e]).length))); return t } queryStr(t) { let e = ""; for (const s in t) { let a = t[s]; null != a && "" !== a && ("object" == typeof a && (a = JSON.stringify(a)), e += `${s}=${a}&`) } return e = e.substring(0, e.length - 1), e } msg(e = t, s = "", a = "", r) { const i = t => { switch (typeof t) { case void 0: return t; case "string": switch (this.getEnv()) { case "Surge": case "Stash": default: return { url: t }; case "Loon": case "Shadowrocket": return t; case "Quantumult X": return { "open-url": t }; case "Node.js": return }case "object": switch (this.getEnv()) { case "Surge": case "Stash": case "Shadowrocket": default: { let e = t.url || t.openUrl || t["open-url"]; return { url: e } } case "Loon": { let e = t.openUrl || t.url || t["open-url"], s = t.mediaUrl || t["media-url"]; return { openUrl: e, mediaUrl: s } } case "Quantumult X": { let e = t["open-url"] || t.url || t.openUrl, s = t["media-url"] || t.mediaUrl, a = t["update-pasteboard"] || t.updatePasteboard; return { "open-url": e, "media-url": s, "update-pasteboard": a } } case "Node.js": return }default: return } }; if (!this.isMute) switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: $notification.post(e, s, a, i(r)); break; case "Quantumult X": $notify(e, s, a, i(r)); break; case "Node.js": }if (!this.isMuteLog) { let t = ["", "==============📣系统通知📣=============="]; t.push(e), s && t.push(s), a && t.push(a), console.log(t.join("\n")), this.logs = this.logs.concat(t) } } log(...t) { t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(t.join(this.logSeparator)) } logErr(t, e) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": case "Quantumult X": default: this.log("", `❗️${this.name}, 错误!`, t); break; case "Node.js": this.log("", `❗️${this.name}, 错误!`, t.stack) } } wait(t) { return new Promise(e => setTimeout(e, t)) } done(t = {}) { const e = (new Date).getTime(), s = (e - this.startTime) / 1e3; switch (this.log("", `🔔${this.name}, 结束! 🕛 ${s} 秒`), this.log(), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": case "Quantumult X": default: $done(t); break; case "Node.js": process.exit(1) } } }(t, e) }
}

function script_bhg_bhg() {
/**
 * 北京华联 · 每日签到(BHG Mall 会员签到送积分)
 *
 * 抓取:打开「BHG Mall」小程序 → 进会员「签到」页,自动抓 token(JWT)+ 当前门店 mall_id
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = a.china-smartech.com
 * [Script]
 * request if ${url} ~= /https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm/i && ${request.header['referer']} ~= /wx1b1dda695dff82c8/ then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js") with tag="北京华联 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/bhg.png"
 * cron "8 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js") with tag="北京华联签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/bhg.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = a.china-smartech.com
 * [Script]
 * 北京华联 Cookie = type=http-request,pattern=https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/bhg.png
 * 北京华联签到 = type=cron,cronexp=8 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/bhg.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = a.china-smartech.com
 * [rewrite_local]
 * https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js
 * [task_local]
 * 8 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js, tag=北京华联签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/bhg.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 北京华联签到
 *       cron: '8 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "a.china-smartech.com"
 *   script:
 *     - match: https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm
 *       name: 北京华联 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   北京华联签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/bhg/bhg.js
 *     interval: 86400
 */

const $ = new Env("北京华联");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 bhg_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("bhg_detail"), st = get("bhg_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "bhg_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/bhg 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("bhg_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);
const CK_NAME = "bhg_token";
const MALL_KEY = "bhg_mallid"; // 华联是连锁,mall_id 不在 JWT 里,从抓取 URL 提取后存这里
$.token = ($.isNode() ? process.env.BHG_TOKEN : $.getdata(CK_NAME)) || "";
$.mallId = ($.isNode() ? process.env.BHG_MALLID : $.getdata(MALL_KEY)) || "";
$.is_debug = ($.isNode() ? process.env.IS_DEBUG : $.getdata("bhg_debug")) || "false";
$.messages = [];

const HOST = "https://a.china-smartech.com";
const VERSION = "v2.7.24t4livepoint";
// BHG Mall 小程序 wxappid(签名不含 Referer,仅作请求头补全)
const WX_APPID = "wx1b1dda695dff82c8";

// ============ 签名 (HmacSHA256, key = JWT) ============

function genNonce(len = 10) {
    const charset = "ABCDEFGHJKMNPQRSTWXYZabcdefhijkmnprstwxyz0123456789";
    let s = "";
    for (let i = 0; i < len; i++) s += charset.charAt(Math.floor(Math.random() * charset.length));
    return s;
}

// 来自小程序 utils/signature.js 的 hashResult:
//   payload = url(未编码) + JSON.stringify(body)("{}" if 无 body) + timestamp + nonce
//   key     = wx.getStorageSync("access_token") (= 完整 JWT)
//   sig     = HmacSHA256(payload, key)
function sign(path, body, token) {
    let a;
    try {
        a = body === undefined || body === null ? "{}" : JSON.stringify(body);
    } catch (e) {
        a = "{}";
    }
    if (a === undefined) a = "{}";
    const c = Math.floor(Date.now() / 1000).toString();
    const s = genNonce(10);
    const u = path + a + c + s;
    const i = hmacSHA256Hex(u, token);
    return {
        "X-ZHIMA-VERSION": VERSION,
        "X-ZHIMA-TIMESTAMP": c,
        "X-ZHIMA-NONCE": s,
        "X-ZHIMA-SIGNATURE": i,
        "X-ZHIMA-URL": encodeURIComponent(path),
    };
}

// ============ JWT ============

function parseJWT(token) {
    try {
        const parts = token.split(".");
        if (parts.length !== 3) return null;
        let p = parts[1].replace(/-/g, "+").replace(/_/g, "/");
        while (p.length % 4) p += "=";
        let decoded;
        if (typeof Buffer !== "undefined") {
            decoded = Buffer.from(p, "base64").toString("utf-8");
        } else {
            decoded = decodeURIComponent(escape(atob(p)));
        }
        return JSON.parse(decoded);
    } catch (e) {
        return null;
    }
}

// ============ 业务 ============

async function checkin() {
    const payload = parseJWT($.token);
    if (!payload) {
        saveStatus("cookie", "Cookie 解析失败");
        throw new Error("JWT 解析失败,请重新抓取 token");
    }
    // 华联 JWT 不含 mall_id,从抓取时存下的门店 id 读取
    if (!$.mallId) {
        saveStatus("cookie", "缺少门店 mall_id");
        throw new Error("缺少门店 mall_id,请重新进签到页抓取");
    }
    const mallId = $.mallId;
    $.log(`[INFO] mall_id=${mallId} user_id=${payload.sub}`);

    // 查签到状态:用于 401 判定 + 已签时展示连签/累计/本月(数据全在这接口里)
    const formPath = `restful/mall/${mallId}/checkInForm?with_records=1`;
    const formRes = await request("GET", formPath, null);
    debug(formRes, "checkInForm");

    if (formRes && formRes.code === 401) {
        saveStatus("cookie", `token 已失效: ${formRes.msg || ""}`);
        throw new Error(`token 已失效: ${formRes.msg || ""}`);
    }

    // 签到
    const checkinPath = `restful/mall/${mallId}/checkInRecord`;
    const checkinBody = { latitude: 0, longitude: 0 };
    const res = await request("POST", checkinPath, checkinBody);
    debug(res, "checkInRecord");

    if (!res) {
        saveStatus("fail", "签到无响应");
        $.messages.push("❌ 签到失败: 无响应");
        return;
    }

    // 真实积分余额签到接口里没有,单独拉会员信息(member.info)取 —— 此时已签完,余额是最新的
    const { line: balLine, point } = await balanceLine(mallId, payload.sub);
    const asset = point != null ? `积分 ${point}` : undefined;

    // 成功:checkInRecord 的 data 字段含义混乱(extra 是逐日累加器、total_point 不是余额),
    // 改从 checkInForm 取准确数字 —— 签到后再拉一次拿到更新后的连签/累计/本月
    if (res.code === 200) {
        let sum = summarizeForm(formRes);
        const form2 = await request("GET", formPath, null);
        debug(form2, "checkInForm(签到后)");
        const s2 = summarizeForm(form2);
        if (s2) sum = s2;
        const earned =
            (res.data && (res.data.point_total || res.data.point)) ||
            (sum && sum.todayEarned) ||
            0;
        saveStatus("ok", `签到成功 +${earned} 分`, asset);
        $.messages.push(`✅ 签到成功: +${earned} 分${statLine(sum)}${balLine}`);
        return;
    }

    // 已签(华联返回 code=400 "今日已签到");此时 formRes 已是最新状态
    if (res.code === 400 || res.code === 422 || /已签|已经签到/.test(res.msg || "")) {
        const sum = summarizeForm(formRes);
        const earned = sum && sum.todayEarned ? ` (+${sum.todayEarned} 分)` : "";
        saveStatus("ok", "今日已签到", asset);
        $.messages.push(`✨ 今日已签到${earned}${statLine(sum)}${balLine}`);
        return;
    }

    // 401 / token 问题
    if (res.code === 401) {
        saveStatus("cookie", `token 失效: ${res.msg || ""}`);
        $.messages.push(`❌ token 失效: ${res.msg || ""}`);
        return;
    }

    saveStatus("fail", `code=${res.code} ${res.msg || $.toStr(res)}`);
    $.messages.push(`❌ 签到失败: code=${res.code} msg=${res.msg || $.toStr(res)}`);
}

// 从 checkInForm 响应提取可信字段:
//   stat.continuous_count = 当前连签天数,stat.count = 累计签到总天数
//   days[] 正好是当月 1 号~月底,point_total>0 即当天已签 → 数出本月已签
//   today===1 那条的 point_total = 今日入账积分
function summarizeForm(formRes) {
    const d = formRes && formRes.data;
    if (!d || typeof d !== "object") return null;
    const stat = d.stat || {};
    const days = Array.isArray(d.days) ? d.days : [];
    const monthDays = days.filter((x) => x && x.point_total > 0).length;
    const todayItem = days.find((x) => x && x.today === 1);
    return {
        streak: typeof stat.continuous_count === "number" ? stat.continuous_count : null,
        totalDays: typeof stat.count === "number" ? stat.count : null,
        monthDays,
        todayEarned: todayItem ? todayItem.point_total || 0 : 0,
    };
}

// 拉会员信息取真实积分余额:member.info = restful/mall/{mall}/member/{member}
//   member_id = JWT 的 sub;余额字段优先 data.balance,否则 data.point;data.level_name = 会员等级
async function balanceLine(mallId, memberId) {
    if (!memberId) return { line: "", point: null };
    const res = await request("GET", `restful/mall/${mallId}/member/${memberId}`, null);
    debug(res, "member.info");
    const d = res && res.data;
    if (!d || typeof d !== "object") return { line: "", point: null };
    const point =
        typeof d.balance === "number" ? d.balance : typeof d.point === "number" ? d.point : null;
    if (point == null) return { line: "", point: null };
    return { line: `\n💰 当前积分: ${point}${d.level_name ? ` · ${d.level_name}` : ""}`, point };
}

// 拼装连签/累计/本月附加行,字段缺失时自动省略
function statLine(sum) {
    if (!sum) return "";
    const out = [];
    const a = [];
    if (sum.streak != null) a.push(`已连签 ${sum.streak} 天`);
    if (sum.totalDays != null) a.push(`累计签到 ${sum.totalDays} 天`);
    if (a.length) out.push(`\n🔥 ${a.join(" · ")}`);
    if (sum.monthDays) out.push(`\n📅 本月已签 ${sum.monthDays} 天`);
    return out.join("");
}

// ============ 请求 ============

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === "fail" && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = "cookie";
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata("bhg_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("bhg_status", keep ? keepReward(keep, { s, msg, asset, exp: cookieExp() }) : { s, msg, asset, exp: cookieExp() }, { name: "北京华联", author: "MaYIHEI", run: "http://1.1.1.1/checkin/bhg", open: "weixin://" });
}

function request(method, path, body) {
    return new Promise((resolve) => {
        const headers = {
            "Accept": "application/json",
            "content-type": "application/json",
            "Authorization": `Bearer ${$.token}`,
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.75(0x18004b22) NetType/WIFI Language/zh_CN",
            "Referer": `https://servicewechat.com/${WX_APPID}/337/page-frame.html`,
        };
        Object.assign(headers, sign(path, body, $.token));

        const opts = { url: `${HOST}/${path}`, headers };
        if (method === "POST" && body) opts.body = JSON.stringify(body);

        debug({ url: opts.url, headers, body: opts.body }, `${method} request`);

        const fn = method === "POST" ? $.post : $.get;
        fn.call($, opts, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${method} ${path}: ${$.toStr(err)}`);
                resolve(null);
                return;
            }
            try {
                resolve(typeof data === "string" ? JSON.parse(data) : data);
            } catch (e) {
                $.log(`[ERROR] 响应解析失败: ${(data || "").substring(0, 300)}`);
                resolve(null);
            }
        });
    });
}

// ============ Cookie 抓取 ============

function getCookie() {
    try {
        const headers = ObjectKeys2LowerCase($request.headers);
        const auth = headers["authorization"] || "";
        const newToken = auth.replace(/^Bearer\s+/i, "").trim();
        if (!newToken) {
            $.log("[WARN] 未抓到 Authorization 头");
            return;
        }
        const payload = parseJWT(newToken);
        if (!payload || !payload.sub) {
            $.log("[WARN] JWT 解析失败,放弃保存");
            return;
        }
        // 华联是连锁,mall_id 不在 JWT 里 —— 从请求 URL 路径提取用户当前所选门店
        const url = $request.url || "";
        const m = url.match(/restful\/mall\/(\d+)\//);
        if (!m) {
            $.log(`[WARN] URL 未匹配到 mall_id: ${url.substring(0, 120)}`);
            return;
        }
        const mallId = m[1];

        if (newToken === $.token && mallId === $.mallId) {
            $.log("[INFO] token 与门店均未变化");
            return;
        }
        $.setdata(newToken, CK_NAME);
        $.setdata(mallId, MALL_KEY);
        $.setdata("", "bhg_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        $.setdata(String(Date.now()), "bhg_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        const expDate = payload.exp ? new Date(payload.exp * 1000).toLocaleDateString() : "?";
        $.msg($.name, "✅ 北京华联 Cookie 获取成功", `门店 mall_id: ${mallId}\n有效至: ${expDate}`);
    } catch (e) {
        $.log(`[ERROR] cookie 抓取异常: ${e}`);
    }
}

// ============ 工具 ============

function ObjectKeys2LowerCase(obj) {
    if (!obj) return {};
    return Object.fromEntries(Object.entries(obj).map(([k, v]) => [k.toLowerCase(), v]));
}

function debug(content, title = "debug") {
    if ($.is_debug !== "true") return;
    $.log(`\n----- ${title} -----`);
    $.log(typeof content === "string" ? content : $.toStr(content));
    $.log(`----- end -----\n`);
}

async function sendMsg(message) {
    if (!message) return;
    if ($.isNode()) {
        try {
            const notify = require("./sendNotify");
            await notify.sendNotify($.name, message);
        } catch (e) {
            $.log(`\n${$.name}\n${message}`);
        }
    } else {
        $.msg($.name, "", message);
    }
}

// ============ HmacSHA256 (纯 JS, 无依赖) ============
//
// SHA256 实现基于 https://github.com/jbt/js-crypto (公共领域 / WTFPL),
// 紧凑实测正确。HMAC 按 RFC 2104 包装。已通过对比 Node crypto 验证。

function _sha256_latin1(ascii) {
    function rightRotate(value, amount) {
        return (value >>> amount) | (value << (32 - amount));
    }
    const mathPow = Math.pow;
    const maxWord = mathPow(2, 32);
    let result = "";
    const words = [];
    const asciiBitLength = ascii.length * 8;
    let hash = _sha256_latin1.h = _sha256_latin1.h || [];
    const k = _sha256_latin1.k = _sha256_latin1.k || [];
    let primeCounter = k.length;
    const isComposite = {};
    for (let candidate = 2; primeCounter < 64; candidate++) {
        if (!isComposite[candidate]) {
            for (let i = 0; i < 313; i += candidate) isComposite[i] = candidate;
            hash[primeCounter] = (mathPow(candidate, 0.5) * maxWord) | 0;
            k[primeCounter++] = (mathPow(candidate, 1 / 3) * maxWord) | 0;
        }
    }
    hash = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
    ];
    ascii += "\x80";
    while (ascii.length % 64 - 56) ascii += "\x00";
    for (let i = 0; i < ascii.length; i++) {
        const j = ascii.charCodeAt(i);
        if (j >> 8) return; // 调用方必须先做 utf-8 编码
        words[i >> 2] |= j << ((3 - i) % 4) * 8;
    }
    words[words.length] = ((asciiBitLength / maxWord) | 0);
    words[words.length] = asciiBitLength;
    for (let j = 0; j < words.length;) {
        const w = words.slice(j, j += 16);
        const oldHash = hash.slice(0);
        for (let i = 0; i < 64; i++) {
            const w15 = w[i - 15], w2 = w[i - 2];
            const a = hash[0], e = hash[4];
            const temp1 = hash[7]
                + (rightRotate(e, 6) ^ rightRotate(e, 11) ^ rightRotate(e, 25))
                + ((e & hash[5]) ^ ((~e) & hash[6]))
                + k[i]
                + (w[i] = (i < 16) ? w[i] : (
                    w[i - 16]
                    + (rightRotate(w15, 7) ^ rightRotate(w15, 18) ^ (w15 >>> 3))
                    + w[i - 7]
                    + (rightRotate(w2, 17) ^ rightRotate(w2, 19) ^ (w2 >>> 10))
                  ) | 0);
            const temp2 = (rightRotate(a, 2) ^ rightRotate(a, 13) ^ rightRotate(a, 22))
                + ((a & hash[1]) ^ (a & hash[2]) ^ (hash[1] & hash[2]));
            hash = [(temp1 + temp2) | 0].concat(hash);
            hash[4] = (hash[4] + temp1) | 0;
        }
        for (let i = 0; i < 8; i++) hash[i] = (hash[i] + oldHash[i]) | 0;
    }
    for (let i = 0; i < 8; i++) {
        for (let j = 3; j + 1; j--) {
            const b = (hash[i] >> (j * 8)) & 255;
            result += ((b < 16) ? "0" : "") + b.toString(16);
        }
    }
    return result;
}

function _utf8ToLatin1(s) {
    // 把 utf-8 字符串编码为 latin1 字节流字符串
    return unescape(encodeURIComponent(s));
}

function _sha256BinFromLatin1(latin1) {
    const hex = _sha256_latin1(latin1);
    let s = "";
    for (let i = 0; i < hex.length; i += 2) {
        s += String.fromCharCode(parseInt(hex.substr(i, 2), 16));
    }
    return s;
}

function hmacSHA256Hex(message, key) {
    const blockSize = 64;
    let kBin = _utf8ToLatin1(key);
    if (kBin.length > blockSize) kBin = _sha256BinFromLatin1(kBin);
    while (kBin.length < blockSize) kBin += "\x00";
    let opad = "", ipad = "";
    for (let i = 0; i < blockSize; i++) {
        opad += String.fromCharCode(kBin.charCodeAt(i) ^ 0x5c);
        ipad += String.fromCharCode(kBin.charCodeAt(i) ^ 0x36);
    }
    const inner = _sha256BinFromLatin1(ipad + _utf8ToLatin1(message));
    return _sha256_latin1(opad + inner);
}

// ============ 入口 ============

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("bhg_clear") || "false")) {
            $.setdata("", CK_NAME);
            $.setdata("", MALL_KEY);
            $.setdata("false", "bhg_clear");
            $.messages.push("✅ Cookie 已清除，请重新抓取");
            return;
        }
        if (!$.token) {
            saveStatus("none", "未抓取 Cookie");
            throw new Error("未配置 token,请先进小程序'签到'页抓取");
        }
        const payload = parseJWT($.token);
        if (payload && payload.exp && payload.exp * 1000 < Date.now()) {
            saveStatus("cookie", "token 已过期");
            throw new Error("token 已过期,请重新抓取");
        }
        await checkin();
    })()
        .catch((e) => {
            $.messages.push(e.message || String(e));
            $.logErr(e);
        })
        .finally(async () => {
            await sendMsg($.messages.join("\n"));
            $.done();
        });
}

// Cookie(token 是 JWT)的过期时间,毫秒;JWT 里没有 exp 就不写
function cookieExp() {
    const p = parseJWT($.token || "");
    return p && typeof p.exp === "number" ? p.exp * 1000 : undefined;
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// prettier-ignore
function Env(t,e){class s{constructor(t){this.env=t}send(t,e="GET"){t="string"==typeof t?{url:t}:t;let s=this.get;return"POST"===e&&(s=this.post),new Promise((e,a)=>{s.call(this,t,(t,s,r)=>{t?a(t):e(s)})})}get(t){return this.send.call(this.env,t)}post(t){return this.send.call(this.env,t,"POST")}}return new class{constructor(t,e){this.name=t,this.http=new s(this),this.data=null,this.dataFile="box.dat",this.logs=[],this.isMute=!1,this.isNeedRewrite=!1,this.logSeparator="\n",this.encoding="utf-8",this.startTime=(new Date).getTime(),Object.assign(this,e),this.log("",`🔔${this.name}, 开始!`)}getEnv(){return"undefined"!=typeof $environment&&$environment["surge-version"]?"Surge":"undefined"!=typeof $environment&&$environment["stash-version"]?"Stash":"undefined"!=typeof module&&module.exports?"Node.js":"undefined"!=typeof $task?"Quantumult X":"undefined"!=typeof $loon?"Loon":"undefined"!=typeof $rocket?"Shadowrocket":void 0}isNode(){return"Node.js"===this.getEnv()}isQuanX(){return"Quantumult X"===this.getEnv()}isSurge(){return"Surge"===this.getEnv()}isLoon(){return"Loon"===this.getEnv()}isShadowrocket(){return"Shadowrocket"===this.getEnv()}isStash(){return"Stash"===this.getEnv()}toObj(t,e=null){try{return JSON.parse(t)}catch{return e}}toStr(t,e=null){try{return JSON.stringify(t)}catch{return e}}getjson(t,e){let s=e;const a=this.getdata(t);if(a)try{s=JSON.parse(this.getdata(t))}catch{}return s}setjson(t,e){try{return this.setdata(JSON.stringify(t),e)}catch{return!1}}getScript(t){return new Promise(e=>{this.get({url:t},(t,s,a)=>e(a))})}loaddata(){if(!this.isNode())return{};{this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e);if(!s&&!a)return{};{const a=s?t:e;try{return JSON.parse(this.fs.readFileSync(a))}catch(t){return{}}}}}writedata(){if(this.isNode()){this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e),r=JSON.stringify(this.data);s?this.fs.writeFileSync(t,r):a?this.fs.writeFileSync(e,r):this.fs.writeFileSync(t,r)}}getdata(t){return this.getval(t)}setdata(t,e){return this.setval(t,e)}getval(t){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.read(t);case"Quantumult X":return $prefs.valueForKey(t);case"Node.js":return this.data=this.loaddata(),this.data[t];default:return this.data&&this.data[t]||null}}setval(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.write(t,e);case"Quantumult X":return $prefs.setValueForKey(t,e);case"Node.js":return this.data=this.loaddata(),this.data[e]=t,this.writedata(),!0;default:return this.data&&this.data[e]||null}}initGotEnv(t){this.got=this.got?this.got:require("got"),this.cktough=this.cktough?this.cktough:require("tough-cookie"),this.ckjar=this.ckjar?this.ckjar:new this.cktough.CookieJar,t&&(t.headers=t.headers?t.headers:{},void 0===t.headers.Cookie&&void 0===t.cookieJar&&(t.cookieJar=this.ckjar))}get(t,e=(()=>{})){switch(t.headers&&(delete t.headers["Content-Type"],delete t.headers["Content-Length"],delete t.headers["content-type"],delete t.headers["content-length"]),t.params&&(t.url+="?"+this.queryStr(t.params)),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient.get(t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let s=require("iconv-lite");this.initGotEnv(t),this.got(t).on("redirect",(t,e)=>{try{if(t.headers["set-cookie"]){const s=t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString();s&&this.ckjar.setCookieSync(s,null),e.cookieJar=this.ckjar}}catch(t){this.logErr(t)}}).then(t=>{const{statusCode:a,statusCode:r,headers:i,rawBody:o}=t,n=s.decode(o,this.encoding);e(null,{status:a,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:a,response:r}=t;e(a,r,r&&s.decode(r.rawBody,this.encoding))})}}post(t,e=(()=>{})){const s=t.method?t.method.toLocaleLowerCase():"post";switch(t.body&&t.headers&&!t.headers["Content-Type"]&&!t.headers["content-type"]&&(t.headers["content-type"]="application/x-www-form-urlencoded"),t.headers&&(delete t.headers["Content-Length"],delete t.headers["content-length"]),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient[s](t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":t.method=s,this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let a=require("iconv-lite");this.initGotEnv(t);const{url:r,...i}=t;this.got[s](r,i).then(t=>{const{statusCode:s,statusCode:r,headers:i,rawBody:o}=t,n=a.decode(o,this.encoding);e(null,{status:s,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:s,response:r}=t;e(s,r,r&&a.decode(r.rawBody,this.encoding))})}}time(t,e=null){const s=e?new Date(e):new Date;let a={"M+":s.getMonth()+1,"d+":s.getDate(),"H+":s.getHours(),"m+":s.getMinutes(),"s+":s.getSeconds(),"q+":Math.floor((s.getMonth()+3)/3),S:s.getMilliseconds()};/(y+)/.test(t)&&(t=t.replace(RegExp.$1,(s.getFullYear()+"").substr(4-RegExp.$1.length)));for(let e in a)new RegExp("("+e+")").test(t)&&(t=t.replace(RegExp.$1,1==RegExp.$1.length?a[e]:("00"+a[e]).substr((""+a[e]).length)));return t}queryStr(t){let e="";for(const s in t){let a=t[s];null!=a&&""!==a&&("object"==typeof a&&(a=JSON.stringify(a)),e+=`${s}=${a}&`)}return e=e.substring(0,e.length-1),e}msg(e=t,s="",a="",r){const i=t=>{switch(typeof t){case void 0:return t;case"string":switch(this.getEnv()){case"Surge":case"Stash":default:return{url:t};case"Loon":case"Shadowrocket":return t;case"Quantumult X":return{"open-url":t};case"Node.js":return}case"object":switch(this.getEnv()){case"Surge":case"Stash":case"Shadowrocket":default:{let e=t.url||t.openUrl||t["open-url"];return{url:e}}case"Loon":{let e=t.openUrl||t.url||t["open-url"],s=t.mediaUrl||t["media-url"];return{openUrl:e,mediaUrl:s}}case"Quantumult X":{let e=t["open-url"]||t.url||t.openUrl,s=t["media-url"]||t.mediaUrl,a=t["update-pasteboard"]||t.updatePasteboard;return{"open-url":e,"media-url":s,"update-pasteboard":a}}case"Node.js":return}default:return}};if(!this.isMute)switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:$notification.post(e,s,a,i(r));break;case"Quantumult X":$notify(e,s,a,i(r));break;case"Node.js":}if(!this.isMuteLog){let t=["","==============📣系统通知📣=============="];t.push(e),s&&t.push(s),a&&t.push(a),console.log(t.join("\n")),this.logs=this.logs.concat(t)}}log(...t){t.length>0&&(this.logs=[...this.logs,...t]),console.log(t.join(this.logSeparator))}logErr(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:this.log("",`❗️${this.name}, 错误!`,t);break;case"Node.js":this.log("",`❗️${this.name}, 错误!`,t.stack)}}wait(t){return new Promise(e=>setTimeout(e,t))}done(t={}){const e=(new Date).getTime(),s=(e-this.startTime)/1e3;switch(this.log("",`🔔${this.name}, 结束! 🕛 ${s} 秒`),this.log(),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:$done(t);break;case"Node.js":process.exit(1)}}}(t,e)}
}

function script_lhtj_lhtj() {
/**
 * 龙湖天街 · 微信小程序「龙湖天街」每日签到「日日签 日日赚」,签到得成长值 + 珑珠
 *
 * 抓取:打开「龙湖天街」小程序 →「会员」→「日日签」点签到一次,抓鉴权 headers
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = gw2c-hw-open.longfor.com
 * [Script]
 * request if ${url} ~= /^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$/i && ${request.header['x-lf-channel']} == "C2" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js") with tag="龙湖天街 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png"
 * cron "0 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js") with tag="龙湖天街签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = gw2c-hw-open.longfor.com
 * [Script]
 * 龙湖天街 Cookie = type=http-request,pattern=^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png
 * 龙湖天街签到 = type=cron,cronexp=0 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = gw2c-hw-open.longfor.com
 * [rewrite_local]
 * ^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$ url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js
 * [task_local]
 * 0 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js, tag=龙湖天街签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 龙湖天街签到
 *       cron: '0 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "gw2c-hw-open.longfor.com"
 *   script:
 *     - match: ^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$
 *       name: 龙湖天街 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   龙湖天街签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/lhtj/lhtj.js
 *     interval: 86400
 */

const $ = new Env('龙湖天街');

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 lhtj_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("lhtj_detail"), st = get("lhtj_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "lhtj_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/lhtj 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('lhtj_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);
const CK_KEY = 'lhtj_headers';
const ACTIVITY_NO = '11111111111686241863606037740000';
const SIGN_URL = 'https://gw2c-hw-open.longfor.com/lmarketing-task-api-mvc-prod/openapi/task/v1/signature/clock';

// ────────────────────────────────────────────────────────────────────
// 重写脚本分支:抓 headers
// ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN && $request.url && $request.url.includes('/signature/clock')) {
  getCookie();
} else {
  // ──────────────────────────────────────────────────────────────────
  // Cron 分支:执行签到
  // ──────────────────────────────────────────────────────────────────
  (async () => {
    if (JSON.parse($.getdata("lhtj_clear") || "false")) {
      $.setdata("", CK_KEY);
      $.setdata("false", "lhtj_clear");
      $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
      return $.done();
    }
    const raw = $.getdata(CK_KEY);
    if (!raw) {
      saveStatus('none', '未抓取 Cookie');
      $.msg($.name, '', '❌ 未抓取到 token,请按 README 重写规则抓取');
      return $.done();
    }
    let headers;
    try {
      headers = JSON.parse(raw);
    } catch (e) {
      saveStatus('cookie', 'Cookie 解析失败');
      $.msg($.name, '', '❌ token 数据格式异常,请重新抓取');
      return $.done();
    }
    if (!headers['x-lf-usertoken']) {
      saveStatus('cookie', 'Cookie 缺失 x-lf-usertoken');
      $.msg($.name, '', '❌ token 缺失 x-lf-usertoken,请重新抓取');
      return $.done();
    }
    await sign(headers);
    $.done();
  })();
}

function getCookie() {
  const h = $request.headers;
  // 取关键鉴权头(大小写不敏感)
  const pick = (k) => {
    const key = Object.keys(h).find(x => x.toLowerCase() === k.toLowerCase());
    return key ? h[key] : '';
  };
  const usertoken = pick('x-lf-usertoken');
  if (!usertoken) {
    return $done({});
  }
  const data = {
    'x-lf-usertoken': usertoken,
    'token': pick('token') || usertoken,
    'x-gaia-api-key': pick('x-gaia-api-key'),
    'x-lf-bu-code': pick('x-lf-bu-code'),
    'x-lf-channel': pick('x-lf-channel'),
    'x-lf-dxrisk-source': pick('x-lf-dxrisk-source'),
    'x-lf-dxrisk-token': pick('x-lf-dxrisk-token'),
    'x-lf-dxrisk-captcha-token': pick('x-lf-dxrisk-captcha-token') || 'undefined',
    'user-agent': pick('user-agent'),
    'referer': pick('referer') || 'https://longzhu.longfor.com/',
    'origin': pick('origin') || 'https://longzhu.longfor.com',
  };
  // 校验通道是不是小程序通道,APP 通道直接拒绝避免误抓
  if (data['x-lf-channel'] !== 'C2') {
    $.msg($.name, '⚠️ 通道不匹配', `当前为 ${data['x-lf-channel']} 通道,本脚本仅支持小程序(C2)`);
    return $done({});
  }
  const ckChanged = (($.getjson(CK_KEY, {}) || {})['x-lf-usertoken']) !== usertoken;
  $.setdata(JSON.stringify(data), CK_KEY);
  if (ckChanged) $.setdata(String(Date.now()), 'lhtj_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
  $.setdata('', 'lhtj_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
  $.msg($.name, '✅ 龙湖天街 Cookie 获取成功', '可关闭重写规则');
  $done({});
}

function sign(headers) {
  return new Promise((resolve) => {
    const opts = {
      url: SIGN_URL,
      headers: {
        ...headers,
        'accept': 'application/json, text/plain, */*',
        'content-type': 'application/json;charset=UTF-8',
        'accept-language': 'zh-CN,zh-Hans;q=0.9',
        'sec-fetch-dest': 'empty',
        'sec-fetch-mode': 'cors',
        'sec-fetch-site': 'same-site',
      },
      body: JSON.stringify({ activity_no: ACTIVITY_NO }),
    };
    $.post(opts, (err, resp, body) => {
      try {
        if (err) {
          saveStatus('fail', `网络错误: ${err}`);
          $.msg($.name, '签到失败', `网络错误: ${err}`);
          return resolve();
        }
        const data = typeof body === 'string' ? JSON.parse(body) : body;
        // 0000 = 成功;签过的有专门错误码,实际抓包未覆盖,按 code 非 0000 走失败分支
        if (data.code === '0000') {
          const reward = (data.data && data.data.reward_info) || [];
          const desc = reward.map(r => {
            const type = r.reward_type === 20 ? '成长值' : (r.reward_type === 30 ? '珑珠' : `类型${r.reward_type}`);
            const tag = r.sign_type === 20 ? '(连签)' : '';
            return `+${r.reward_num}${type}${tag}`;
          }).join(' / ') || '已签到';
          saveStatus('ok', `签到成功 ${desc}`);
          $.msg($.name, '✅ 签到成功', desc);
        } else if (data.code === '8040012' || data.code === '8040013') {
          // 风控被拒(目前小程序通道未观察到,APP 通道才会)
          saveStatus('fail', `风控拦截 [${data.code}]`);
          $.msg($.name, '❌ 风控拦截', `[${data.code}] ${data.message || '请重新抓取 token'} | 响应: ${truncate(body, 200)}`);
        } else if (data.message && /已签|不能重复|今日已/.test(data.message)) {
          saveStatus('ok', '今日已签');
          $.msg($.name, '✅ 今日已签', data.message);
        } else {
          saveStatus('fail', `[${data.code}] ${data.message || ''}`);
          $.msg($.name, '❌ 签到失败', `[${data.code}] ${data.message || ''} | 响应: ${truncate(body, 200)}`);
        }
      } catch (e) {
        saveStatus('fail', `解析异常 ${e.message}`);
        $.msg($.name, '❌ 解析异常', `${e.message} | 响应: ${truncate(body, 300)}`);
      } finally {
        resolve();
      }
    });
  });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg) {
  msg = String(msg).slice(0, 100);
  // 服务器明确提示登录过期的失败,按需要重新抓取处理
  if (s === 'fail' && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = 'cookie';
  // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
  let keep = null;
  if (s === 'ok' && /^今日已/.test(msg)) {
    const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
    let old = null;
    try { old = JSON.parse($.getdata('lhtj_status') || 'null'); } catch (e) {}
    if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
  }
  checkinReport('lhtj_status', keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: '龙湖天街', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/lhtj', open: 'weixin://' });
}

function truncate(s, n) {
  if (!s) return '';
  const str = typeof s === 'string' ? s : JSON.stringify(s);
  return str.length > n ? str.slice(0, n) + '…' : str;
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
  const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
  for (const k in rec) if (rec[k] !== undefined && k !== 's' && k !== 'msg') out[k] = rec[k];
  return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
  const read = (k) => (typeof $prefs !== 'undefined' ? $prefs.valueForKey(k) : $persistentStore.read(k));
  const write = (v, k) => (typeof $prefs !== 'undefined' ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
  const registry = () => { try { return JSON.parse(read('checkin_registry') || '{}') || {}; } catch (e) { return {}; } };
  write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
  const reg = registry();
  if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
  reg[key] = info;
  write(JSON.stringify(reg), 'checkin_registry');
  if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// prettier-ignore
function Env(t,e){class s{constructor(t){this.env=t}send(t,e="GET"){t="string"==typeof t?{url:t}:t;let s=this.get;return"POST"===e&&(s=this.post),new Promise((e,i)=>{s.call(this,t,(t,s,o)=>{t?i(t):e(s)})})}get(t){return this.send.call(this.env,t)}post(t){return this.send.call(this.env,t,"POST")}}return new class{constructor(t,e){this.logLevels={debug:0,info:1,warn:2,error:3},this.logLevelPrefixs={debug:"[DEBUG] ",info:"[INFO] ",warn:"[WARN] ",error:"[ERROR] "},this.logLevel="info",this.name=t,this.http=new s(this),this.data=null,this.dataFile="box.dat",this.logs=[],this.isMute=!1,this.isNeedRewrite=!1,this.logSeparator="\n",this.encoding="utf-8",this.startTime=(new Date).getTime(),Object.assign(this,e),this.log("",`🔔${this.name}, 开始!`)}getEnv(){return"undefined"!=typeof $environment&&$environment["surge-version"]?"Surge":"undefined"!=typeof $environment&&$environment["stash-version"]?"Stash":"undefined"!=typeof module&&module.exports?"Node.js":"undefined"!=typeof $task?"Quantumult X":"undefined"!=typeof $loon?"Loon":"undefined"!=typeof $rocket?"Shadowrocket":void 0}isNode(){return"Node.js"===this.getEnv()}isQuanX(){return"Quantumult X"===this.getEnv()}isSurge(){return"Surge"===this.getEnv()}isLoon(){return"Loon"===this.getEnv()}isShadowrocket(){return"Shadowrocket"===this.getEnv()}isStash(){return"Stash"===this.getEnv()}toObj(t,e=null){try{return JSON.parse(t)}catch{return e}}toStr(t,e=null){try{return JSON.stringify(t)}catch{return e}}getjson(t,e){let s=e;const i=this.getdata(t);if(i)try{s=JSON.parse(this.getdata(t))}catch{}return s}setjson(t,e){try{return this.setdata(JSON.stringify(t),e)}catch{return!1}}getScript(t){return new Promise(e=>{this.get({url:t},(t,s,i)=>e(i))})}runScript(t,e){return new Promise(s=>{let i=this.getdata("@chavy_boxjs_userCfgs.httpapi");i=i?i.replace(/\n/g,"").trim():i;let o=this.getdata("@chavy_boxjs_userCfgs.httpapi_timeout");o=o?1*o:20,o=e&&e.timeout?e.timeout:o;const[r,a]=i.split("@"),h={url:`http://${a}/v1/scripting/evaluate`,body:{script_text:t,mock_type:"cron",timeout:o},headers:{"X-Key":r,Accept:"*/*"},timeout:o};this.post(h,(t,e,i)=>s(i))}).catch(t=>this.logErr(t))}loaddata(){if(!this.isNode())return{};{this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),i=!s&&this.fs.existsSync(e);if(!s&&!i)return{};{const i=s?t:e;try{return JSON.parse(this.fs.readFileSync(i))}catch(t){return{}}}}}writedata(){if(this.isNode()){this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),i=!s&&this.fs.existsSync(e),o=JSON.stringify(this.data);s?this.fs.writeFileSync(t,o):i?this.fs.writeFileSync(e,o):this.fs.writeFileSync(t,o)}}lodash_get(t,e,s){const i=e.replace(/\[(\d+)\]/g,".$1").split(".");let o=t;for(const t of i)if(o=Object(o)[t],void 0===o)return s;return o}lodash_set(t,e,s){return Object(t)!==t?t:(Array.isArray(e)||(e=e.toString().match(/[^.[\]]+/g)||[]),e.slice(0,-1).reduce((t,s,i)=>Object(t[s])===t[s]?t[s]:t[s]=Math.abs(e[i+1])>>0==+e[i+1]?[]:{},t)[e[e.length-1]]=s,t)}getdata(t){let e=this.getval(t);if(/^@/.test(t)){const[,s,i]=/^@(.*?)\.(.*?)$/.exec(t),o=s?this.getval(s):"";if(o)try{const t=JSON.parse(o);e=t?this.lodash_get(t,i,""):e}catch(t){e=""}}return e}setdata(t,e){let s=!1;if(/^@/.test(e)){const[,i,o]=/^@(.*?)\.(.*?)$/.exec(e),r=this.getval(i),a=i?"null"===r?null:r||"{}":"{}";try{const e=JSON.parse(a);this.lodash_set(e,o,t),s=this.setval(JSON.stringify(e),i)}catch(e){const r={};this.lodash_set(r,o,t),s=this.setval(JSON.stringify(r),i)}}else s=this.setval(t,e);return s}getval(t){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.read(t);case"Quantumult X":return $prefs.valueForKey(t);case"Node.js":return this.data=this.loaddata(),this.data[t];default:return this.data&&this.data[t]||null}}setval(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.write(t,e);case"Quantumult X":return $prefs.setValueForKey(t,e);case"Node.js":return this.data=this.loaddata(),this.data[e]=t,this.writedata(),!0;default:return this.data&&this.data[e]||null}}initGotEnv(t){this.got=this.got?this.got:require("got"),this.cktough=this.cktough?this.cktough:require("tough-cookie"),this.ckjar=this.ckjar?this.ckjar:new this.cktough.CookieJar,t&&(t.headers=t.headers?t.headers:{},t&&(t.headers=t.headers?t.headers:{},void 0===t.headers.Cookie&&void 0===t.cookieJar&&(t.cookieJar=this.ckjar)))}get(t,e=(()=>{})){switch(t.headers&&(delete t.headers["Content-Type"],delete t.headers["Content-Length"],delete t.headers["content-type"],delete t.headers["content-length"]),t.params&&(t.url+="?"+this.queryStr(t.params)),void 0===t.followRedirect||t.followRedirect||((this.isSurge()||this.isLoon())&&(t["auto-redirect"]=!1),this.isQuanX()&&(t.opts?t.opts.redirection=!1:t.opts={redirection:!1})),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient.get(t,(t,s,i)=>{!t&&s&&(s.body=i,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,i)});break;case"Quantumult X":this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:i,headers:o,body:r,bodyBytes:a}=t;e(null,{status:s,statusCode:i,headers:o,body:r,bodyBytes:a},r,a)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let s=require("iconv-lite");this.initGotEnv(t),this.got(t).on("redirect",(t,e)=>{try{if(t.headers["set-cookie"]){const s=t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString();s&&this.ckjar.setCookieSync(s,null),e.cookieJar=this.ckjar}}catch(t){this.logErr(t)}}).then(t=>{const{statusCode:i,statusCode:o,headers:r,rawBody:a}=t,h=s.decode(a,this.encoding);e(null,{status:i,statusCode:o,headers:r,rawBody:a,body:h},h)},t=>{const{message:i,response:o}=t;e(i,o,o&&s.decode(o.rawBody,this.encoding))})}}post(t,e=(()=>{})){const s=t.method?t.method.toLocaleLowerCase():"post";switch(t.body&&t.headers&&!t.headers["Content-Type"]&&!t.headers["content-type"]&&(t.headers["content-type"]="application/x-www-form-urlencoded"),t.headers&&(delete t.headers["Content-Length"],delete t.headers["content-length"]),void 0===t.followRedirect||t.followRedirect||((this.isSurge()||this.isLoon())&&(t["auto-redirect"]=!1),this.isQuanX()&&(t.opts?t.opts.redirection=!1:t.opts={redirection:!1})),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient[s](t,(t,s,i)=>{!t&&s&&(s.body=i,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,i)});break;case"Quantumult X":t.method=s,this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:i,headers:o,body:r,bodyBytes:a}=t;e(null,{status:s,statusCode:i,headers:o,body:r,bodyBytes:a},r,a)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let i=require("iconv-lite");this.initGotEnv(t);const{url:o,...r}=t;this.got[s](o,r).then(t=>{const{statusCode:s,statusCode:o,headers:r,rawBody:a}=t,h=i.decode(a,this.encoding);e(null,{status:s,statusCode:o,headers:r,rawBody:a,body:h},h)},t=>{const{message:s,response:o}=t;e(s,o,o&&i.decode(o.rawBody,this.encoding))})}}time(t,e=null){const s=e?new Date(e):new Date;let i={"M+":s.getMonth()+1,"d+":s.getDate(),"H+":s.getHours(),"m+":s.getMinutes(),"s+":s.getSeconds(),"q+":Math.floor((s.getMonth()+3)/3),S:s.getMilliseconds()};/(y+)/.test(t)&&(t=t.replace(RegExp.$1,(s.getFullYear()+"").substr(4-RegExp.$1.length)));for(let e in i)new RegExp("("+e+")").test(t)&&(t=t.replace(RegExp.$1,1==RegExp.$1.length?i[e]:("00"+i[e]).substr((""+i[e]).length)));return t}msg(e=t,s="",i="",o){const r=t=>{if(!t)return t;if("string"==typeof t)return this.isLoon()?t:this.isQuanX()?{"open-url":t}:this.isSurge()?{url:t}:void 0;if("object"==typeof t){if(this.isLoon()){let e=t.openUrl||t.url||t["open-url"],s=t.mediaUrl||t["media-url"];return{openUrl:e,mediaUrl:s}}if(this.isQuanX()){let e=t["open-url"]||t.url||t.openUrl,s=t["media-url"]||t.mediaUrl,i=t["update-pasteboard"]||t.updatePasteboard;return{"open-url":e,"media-url":s,"update-pasteboard":i}}if(this.isSurge()){let e=t.url||t.openUrl||t["open-url"];return{url:e}}}};if(this.isMute||(this.isSurge()||this.isLoon()||this.isStash()||this.isShadowrocket()?$notification.post(e,s,i,r(o)):this.isQuanX()&&$notify(e,s,i,r(o))),!this.isMuteLog){let t=["","==============📣系统通知📣=============="];t.push(e),s&&t.push(s),i&&t.push(i),console.log(t.join("\n")),this.logs=this.logs.concat(t)}}log(...t){t.length>0&&(this.logs=[...this.logs,...t]),console.log(t.map(t=>"object"==typeof t?JSON.stringify(t):t).join(this.logSeparator))}logErr(t,e){const s=!this.isSurge()&&!this.isQuanX()&&!this.isLoon()&&!this.isStash()&&!this.isShadowrocket();s?this.log("",`❗️${this.name}, 错误!`,t.stack):this.log("",`❗️${this.name}, 错误!`,t)}wait(t){return new Promise(e=>setTimeout(e,t))}done(t={}){const e=(new Date).getTime(),s=(e-this.startTime)/1e3;this.log("",`🔔${this.name}, 结束! 🕛 ${s} 秒`),this.log(),(this.isSurge()||this.isQuanX()||this.isLoon()||this.isStash()||this.isShadowrocket())&&$done(t)}queryStr(t){let e="";for(const s in t){let i=t[s];null!=i&&""!==i&&("object"==typeof i&&(i=JSON.stringify(i)),e+=`${s}=${i}&`)}return e=e.substring(0,e.length-1),e}}(t,e)}
}

function script_wedome_wedome() {
/**
 * 味多美 · 每日签到(每日签到领积分,每日 +2 分)
 *
 * 抓取:打开「味多美」小程序 → 进「我的/签到」页(member/find 或 minaLogin),自动抓公众号 openid(无需删小程序重登)
 * 签到:cron 用 openid 换 token(loginByOpenid)→ 取 activityId → 签到(openid 永久固定,免续期)
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = scrm-b.zjian.net
 * [Script]
 * response if ${url} ~= /^https:\/\/scrm-b\.zjian\.net\/api\/member\/(minaLogin|find)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js") with tag="味多美 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/wedome.png", requires_body=true
 * cron "10 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js") with tag="味多美签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/wedome.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = scrm-b.zjian.net
 * [Script]
 * 味多美 Cookie = type=http-response,pattern=^https:\/\/scrm-b\.zjian\.net\/api\/member\/(minaLogin|find),requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/wedome.png
 * 味多美签到 = type=cron,cronexp=10 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/wedome.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = scrm-b.zjian.net
 * [rewrite_local]
 * ^https:\/\/scrm-b\.zjian\.net\/api\/member\/(minaLogin|find) url script-response-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js
 * [task_local]
 * 10 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js, tag=味多美签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/wedome.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 味多美签到
 *       cron: '10 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "scrm-b.zjian.net"
 *   script:
 *     - match: ^https:\/\/scrm-b\.zjian\.net\/api\/member\/(minaLogin|find)
 *       name: 味多美 Cookie
 *       type: response
 *       require-body: true
 * script-providers:
 *   味多美签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/wedome/wedome.js
 *     interval: 86400
 */

const $ = new Env("味多美");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 wedome_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("wedome_detail"), st = get("wedome_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "wedome_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/wedome 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("wedome_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_OPENID = "wedome_openid";      // 公众号 openid(永久固定)
const CK_NAME = "wedome_membername";    // 会员昵称,signIn body 必填
const CK_CLEAR = "wedome_clear";        // BoxJS「清除 Cookie」开关
const CK_ACTID = "wedome_activityid";   // 上次成功签到时的 activityId(用于监测接口是否变动)

const BASE = "https://scrm-b.zjian.net";
const BRAND_ID = "2039";
const REFERER = "https://servicewechat.com/wxbf56db97c9390bb0/25/page-frame.html";
const UA =
    "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.74(0x18004a27) NetType/WIFI Language/zh_CN";

$.is_debug = ($.isNode() ? process.env.IS_DEBUG : $.getdata("wedome_debug")) || "false";
$.messages = [];

// ============ openid 抓取(http-response minaLogin)============

// minaLogin / member/find 响应里 data.member.openid 就是「公众号 openid」(loginByOpenid 用它,不是小程序 openid)
// 两接口结构一致;member/find 在「我的/会员」页正常浏览即触发,不必删小程序重登
function captureOpenid() {
    try {
        const raw = typeof $response !== "undefined" && $response.body ? $response.body : "";
        if (!raw) {
            $.log("[capture] 无响应体(确认挂 http-response 且 requires-body=true)");
            return;
        }
        const j = JSON.parse(raw);
        const openid = j && j.data && j.data.member && j.data.member.openid;
        $.log(`[capture] 命中登录/会员接口  openid=${openid ? "有" : "无"}`);
        if (!openid) {
            $.log("[capture] 响应里没 member.openid,换「我的」页或重进小程序再试");
            return;
        }
        if (openid === $.getdata(CK_OPENID)) {
            $.log("[capture] openid 未变化");
            return;
        }
        $.setdata(openid, CK_OPENID);
        $.setdata("", "wedome_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        $.setdata(String(Date.now()), "wedome_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        // member/find 响应同时带 name,signIn body 需要
        const mname = j.data.member.name || "";
        if (mname) $.setdata(mname, CK_NAME);
        $.msg($.name, "✅ 味多美 Cookie 获取成功", "openid 永久有效,无需再抓,cron 自动签到");
    } catch (e) {
        $.log(`[ERROR] openid 抓取异常: ${e}`);
    }
}

// ============ 清除 openid(BoxJS 开关,跑一次后自动复位)============

// 切账号 / openid 失效时用:BoxJS 把「清除 Cookie」设为开启 → 手动跑一次签到脚本(或等 cron)
// 即清空 openid 并把开关复位,之后重进小程序「我的」页重新抓即可
function maybeClear() {
    if (($.getdata(CK_CLEAR) || "false") !== "true") return false;
    $.setdata("", CK_OPENID); // 清空 openid
    $.setdata("false", CK_CLEAR); // 复位开关,避免下次又清
    $.log("[clear] 已清空 openid 并复位开关");
    $.msg($.name, "🗑 已清除 openid", "重进味多美小程序「我的」页重新抓取");
    return true;
}

// ============ 签到(openid 换 token → 取活动 → 签到)============

async function checkin() {
    const openid = ($.isNode() ? process.env.WEDOME_OPENID : $.getdata(CK_OPENID)) || "";
    $.log(`[检测] 版本=${SCRIPT_VERSION}  openid=${openid ? openid.slice(0, 4) + "…" + openid.slice(-4) : "空"}`);
    if (!openid) {
        saveStatus("none", "未抓取 Cookie");
        throw new Error(`[${SCRIPT_VERSION}] 未配置 openid,请先进味多美小程序签到页抓取(或 BoxJS 填 wedome_openid)`);
    }

    // 1) 公众号 openid 换 buyer-token(绕开 wx.login,免续期)+ 拿 memberId
    const login = await api("GET", `/api/member/h5/loginByOpenid?openid=${encodeURIComponent(openid)}&brandId=${BRAND_ID}`, null);
    debug(login, "loginByOpenid");
    const token = login && login.data && login.data.token;
    const memberId = login && login.data && login.data.memberId;
    if (!token || !memberId) {
        saveStatus(login ? "cookie" : "fail", login ? "openid 失效" : "请求异常");
        throw new Error(`[${SCRIPT_VERSION}] loginByOpenid 失败(openid 失效?重进小程序重抓): ${$.toStr(login).slice(0, 160)}`);
    }
    $.log(`[登录] token 末6=${token.slice(-6)}  memberId=${memberId}`);

    // 2) 取当前签到活动 → activityId
    const act = await api("POST", "/api/marketing/pointSignInActivitySet/get", token);
    debug(act, "get");
    const activityId = act && act.data && act.data.id;
    if (!activityId) {
        saveStatus("fail", "取签到活动失败");
        throw new Error(`[${SCRIPT_VERSION}] 取 activityId 失败: ${$.toStr(act).slice(0, 160)}`);
    }
    const lastActId = $.getdata(CK_ACTID) || "";
    const actChanged = lastActId && lastActId !== activityId;
    $.log(`[活动] activityId=${activityId}${actChanged ? "  ⚠️ 已变更(上次=" + lastActId + ")" : lastActId ? "  (与上次相同)" : "  (首次记录)"}`);

    // memberName(signIn body 需要):优先 BoxJS,兜底取 loginByOpenid 的 member.name
    let memberName = $.isNode()
        ? (process.env.WEDOME_MEMBERNAME || "")
        : ($.getdata(CK_NAME) || "");
    if (!memberName && login.data && login.data.member && login.data.member.name) {
        memberName = login.data.member.name;
        $.setdata(memberName, CK_NAME);
        $.log(`[兜底] 从 loginByOpenid 取到 memberName=${memberName}`);
    }

    // ⚠️ 成功判据:只认「积分有没有涨」。实测所有接口都回 result:0 / ok:false
    //    (连 loginByOpenid、查积分这种明显成功的也是),ok/result 无法区分成败 —— 旧版误信 ok 导致天天误报。
    //    唯一可靠信号 = 签到前后的积分差。
    const p0 = await getPoint(token);

    // 3) signInLog:本 SaaS 里它既返回签到状态、调用本身也会完成当日签到(实测 cron 调它的同刻积分 +2)
    let check = await api("POST", `/api/marketing/pointSignInActivitySet/signInLog?activityId=${activityId}&memberId=${memberId}`, token);
    debug(check, "signInLog");
    $.log(`[查询] ${$.toStr(check).slice(0, 200)}`);
    let signedToday = !!(check && check.data && check.data.createTime && check.data.createTime.slice(0, 10) === today());

    // signInLog 没把今天签上,再显式调 signIn 兜底,然后复查记录
    if (!signedToday) {
        const sign = await api("POST", "/api/marketing/pointSignInActivitySet/signIn", token, {
            activityId, memberId, memberName, index: 1,
        });
        debug(sign, "signIn");
        $.log(`[签到] ${$.toStr(sign).slice(0, 300)}`);
        check = await api("POST", `/api/marketing/pointSignInActivitySet/signInLog?activityId=${activityId}&memberId=${memberId}`, token);
        debug(check, "signInLog(recheck)");
        signedToday = !!(check && check.data && check.data.createTime && check.data.createTime.slice(0, 10) === today());
    }

    const p1 = await getPoint(token);
    const delta = (p0 != null && p1 != null) ? p1 - p0 : null;
    $.log(`[积分] 签到前=${p0} 签到后=${p1} 差值=${delta}`);

    const asset = p1 != null ? `积分 ${p1}` : undefined;
    const tag = `[${SCRIPT_VERSION}]`;
    const changedNote = actChanged ? " ⚠️ activityId 已变更" : "";
    if (delta != null && delta > 0) {
        $.setdata(activityId, CK_ACTID);
        saveStatus("ok", `签到成功 +${delta} 积分`, asset);
        $.messages.push(`✅ 签到成功 (+${delta} 积分)${changedNote}`);
    } else if (signedToday) {
        // 积分没动但今天确有签到记录 → 多为当天 cron 已签过,正常
        $.setdata(activityId, CK_ACTID);
        saveStatus("ok", "今日已签到", asset);
        $.messages.push(`✨ 今日已签到${check.data.index ? `,第 ${check.data.index} 天` : ""}`);
    } else {
        saveStatus("fail", "签到失败,积分未变");
        $.messages.push(`${tag} ❌ 签到失败,积分未变${memberName ? "" : "(memberName 为空)"}`);
    }
    if (p1 != null) $.messages.push(`💰 当前积分: ${p1}`);
}

// 读取当前积分;失败返回 null
async function getPoint(token) {
    const r = await api("GET", "/api/member/memberPoint/getMyPointInfo", token);
    debug(r, "getMyPointInfo");
    return r && r.data && typeof r.data.point === "number" ? r.data.point : null;
}

// ============ 请求 ============

function api(method, path, token, body) {
    return new Promise((resolve) => {
        const headers = {
            brandId: BRAND_ID,
            "tentacle-content": "",
            "tentacle-content-m-info": "",
            "content-type": "application/json",
            "User-Agent": UA,
            Referer: REFERER,
        };
        if (token) headers["buyer-token"] = token;
        const opts = { url: BASE + path, headers };
        if (method === "POST") opts.body = body ? JSON.stringify(body) : "";

        const fn = method === "POST" ? $.post : $.get;
        fn.call($, opts, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${method} ${path.split("?")[0]}: ${$.toStr(err)}`);
                return resolve(null);
            }
            try {
                resolve(typeof data === "string" ? JSON.parse(data) : data);
            } catch (e) {
                $.log(`[ERROR] 响应解析失败: ${(data || "").slice(0, 300)}`);
                resolve(null);
            }
        });
    });
}

// ============ 工具 ============

function today() {
    const d = new Date(Date.now() + 8 * 3600 * 1000); // 东八区
    return d.toISOString().slice(0, 10);
}

function debug(content, title = "debug") {
    if ($.is_debug !== "true") return;
    $.log(`\n----- ${title} -----`);
    $.log(typeof content === "string" ? content : $.toStr(content));
    $.log(`----- end -----\n`);
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    msg = String(msg).slice(0, 100);
    // 服务器明确提示登录过期的失败,按需要重新抓取处理
    if (s === "fail" && /过期|重新登录|未登录|请登录|登录失效|登录已失效|token\s*(失效|过期|无效)|not\s*login/i.test(msg)) s = "cookie";
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const day = (t) => new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
        let old = null;
        try { old = JSON.parse($.getdata("wedome_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("wedome_status", keep ? keepReward(keep, { s, msg, asset }) : { s, msg, asset }, { name: "味多美", author: "MaYIHEI", run: "http://1.1.1.1/checkin/wedome", open: "weixin://" });
}

async function sendMsg(message) {
    if (!message) return;
    $.msg($.name, "", message);
}

// ============ 入口 ============

if (typeof $response !== "undefined") {
    captureOpenid();
    $.done();
} else {
    (async () => {
        if (maybeClear()) return; // 清除模式:清完即止,不签到
        await checkin();
    })()
        .catch((e) => {
            $.messages.push(e.message || String(e));
            $.logErr(e);
        })
        .finally(async () => {
            await sendMsg($.messages.join("\n"));
            $.done();
        });
}

// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次拿到的资产、过期时间等;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
}

// 签到状态协议 v1:写本次结果,并把自己登记进公共索引 checkin_registry(Loon/Surge/QX/Stash 通用,不依赖 Env)
function checkinReport(key, rec, info) {
    const read = (k) => (typeof $prefs !== "undefined" ? $prefs.valueForKey(k) : $persistentStore.read(k));
    const write = (v, k) => (typeof $prefs !== "undefined" ? $prefs.setValueForKey(v, k) : $persistentStore.write(v, k));
    const registry = () => { try { return JSON.parse(read("checkin_registry") || "{}") || {}; } catch (e) { return {}; } };
    write(JSON.stringify(Object.assign({ v: 1, t: Date.now(), name: info.name, author: info.author }, rec)), key);
    const reg = registry();
    if (JSON.stringify(reg[key]) === JSON.stringify(info)) return;
    reg[key] = info;
    write(JSON.stringify(reg), "checkin_registry");
    if (!registry()[key]) console.log(`[checkin] ${key} 登记没写上,下次运行再补`);
}

// prettier-ignore
function Env(t,e){class s{constructor(t){this.env=t}send(t,e="GET"){t="string"==typeof t?{url:t}:t;let s=this.get;return"POST"===e&&(s=this.post),new Promise((e,a)=>{s.call(this,t,(t,s,r)=>{t?a(t):e(s)})})}get(t){return this.send.call(this.env,t)}post(t){return this.send.call(this.env,t,"POST")}}return new class{constructor(t,e){this.name=t,this.http=new s(this),this.data=null,this.dataFile="box.dat",this.logs=[],this.isMute=!1,this.isNeedRewrite=!1,this.logSeparator="\n",this.encoding="utf-8",this.startTime=(new Date).getTime(),Object.assign(this,e),this.log("",`🔔${this.name}, 开始!`)}getEnv(){return"undefined"!=typeof $environment&&$environment["surge-version"]?"Surge":"undefined"!=typeof $environment&&$environment["stash-version"]?"Stash":"undefined"!=typeof module&&module.exports?"Node.js":"undefined"!=typeof $task?"Quantumult X":"undefined"!=typeof $loon?"Loon":"undefined"!=typeof $rocket?"Shadowrocket":void 0}isNode(){return"Node.js"===this.getEnv()}isQuanX(){return"Quantumult X"===this.getEnv()}isSurge(){return"Surge"===this.getEnv()}isLoon(){return"Loon"===this.getEnv()}isShadowrocket(){return"Shadowrocket"===this.getEnv()}isStash(){return"Stash"===this.getEnv()}toObj(t,e=null){try{return JSON.parse(t)}catch{return e}}toStr(t,e=null){try{return JSON.stringify(t)}catch{return e}}getjson(t,e){let s=e;const a=this.getdata(t);if(a)try{s=JSON.parse(this.getdata(t))}catch{}return s}setjson(t,e){try{return this.setdata(JSON.stringify(t),e)}catch{return!1}}getScript(t){return new Promise(e=>{this.get({url:t},(t,s,a)=>e(a))})}loaddata(){if(!this.isNode())return{};{this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e);if(!s&&!a)return{};{const a=s?t:e;try{return JSON.parse(this.fs.readFileSync(a))}catch(t){return{}}}}}writedata(){if(this.isNode()){this.fs=this.fs?this.fs:require("fs"),this.path=this.path?this.path:require("path");const t=this.path.resolve(this.dataFile),e=this.path.resolve(process.cwd(),this.dataFile),s=this.fs.existsSync(t),a=!s&&this.fs.existsSync(e),r=JSON.stringify(this.data);s?this.fs.writeFileSync(t,r):a?this.fs.writeFileSync(e,r):this.fs.writeFileSync(t,r)}}getdata(t){return this.getval(t)}setdata(t,e){return this.setval(t,e)}getval(t){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.read(t);case"Quantumult X":return $prefs.valueForKey(t);case"Node.js":return this.data=this.loaddata(),this.data[t];default:return this.data&&this.data[t]||null}}setval(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":return $persistentStore.write(t,e);case"Quantumult X":return $prefs.setValueForKey(t,e);case"Node.js":return this.data=this.loaddata(),this.data[e]=t,this.writedata(),!0;default:return this.data&&this.data[e]||null}}initGotEnv(t){this.got=this.got?this.got:require("got"),this.cktough=this.cktough?this.cktough:require("tough-cookie"),this.ckjar=this.ckjar?this.ckjar:new this.cktough.CookieJar,t&&(t.headers=t.headers?t.headers:{},void 0===t.headers.Cookie&&void 0===t.cookieJar&&(t.cookieJar=this.ckjar))}get(t,e=(()=>{})){switch(t.headers&&(delete t.headers["Content-Type"],delete t.headers["Content-Length"],delete t.headers["content-type"],delete t.headers["content-length"]),t.params&&(t.url+="?"+this.queryStr(t.params)),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient.get(t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let s=require("iconv-lite");this.initGotEnv(t),this.got(t).on("redirect",(t,e)=>{try{if(t.headers["set-cookie"]){const s=t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString();s&&this.ckjar.setCookieSync(s,null),e.cookieJar=this.ckjar}}catch(t){this.logErr(t)}}).then(t=>{const{statusCode:a,statusCode:r,headers:i,rawBody:o}=t,n=s.decode(o,this.encoding);e(null,{status:a,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:a,response:r}=t;e(a,r,r&&s.decode(r.rawBody,this.encoding))})}}post(t,e=(()=>{})){const s=t.method?t.method.toLocaleLowerCase():"post";switch(t.body&&t.headers&&!t.headers["Content-Type"]&&!t.headers["content-type"]&&(t.headers["content-type"]="application/x-www-form-urlencoded"),t.headers&&(delete t.headers["Content-Length"],delete t.headers["content-length"]),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:this.isSurge()&&this.isNeedRewrite&&(t.headers=t.headers||{},Object.assign(t.headers,{"X-Surge-Skip-Scripting":!1})),$httpClient[s](t,(t,s,a)=>{!t&&s&&(s.body=a,s.statusCode=s.status?s.status:s.statusCode,s.status=s.statusCode),e(t,s,a)});break;case"Quantumult X":t.method=s,this.isNeedRewrite&&(t.opts=t.opts||{},Object.assign(t.opts,{hints:!1})),$task.fetch(t).then(t=>{const{statusCode:s,statusCode:a,headers:r,body:i,bodyBytes:o}=t;e(null,{status:s,statusCode:a,headers:r,body:i,bodyBytes:o},i,o)},t=>e(t&&t.error||"UndefinedError"));break;case"Node.js":let a=require("iconv-lite");this.initGotEnv(t);const{url:r,...i}=t;this.got[s](r,i).then(t=>{const{statusCode:s,statusCode:r,headers:i,rawBody:o}=t,n=a.decode(o,this.encoding);e(null,{status:s,statusCode:r,headers:i,rawBody:o,body:n},n)},t=>{const{message:s,response:r}=t;e(s,r,r&&a.decode(r.rawBody,this.encoding))})}}time(t,e=null){const s=e?new Date(e):new Date;let a={"M+":s.getMonth()+1,"d+":s.getDate(),"H+":s.getHours(),"m+":s.getMinutes(),"s+":s.getSeconds(),"q+":Math.floor((s.getMonth()+3)/3),S:s.getMilliseconds()};/(y+)/.test(t)&&(t=t.replace(RegExp.$1,(s.getFullYear()+"").substr(4-RegExp.$1.length)));for(let e in a)new RegExp("("+e+")").test(t)&&(t=t.replace(RegExp.$1,1==RegExp.$1.length?a[e]:("00"+a[e]).substr((""+a[e]).length)));return t}queryStr(t){let e="";for(const s in t){let a=t[s];null!=a&&""!==a&&("object"==typeof a&&(a=JSON.stringify(a)),e+=`${s}=${a}&`)}return e=e.substring(0,e.length-1),e}msg(e=t,s="",a="",r){const i=t=>{switch(typeof t){case void 0:return t;case"string":switch(this.getEnv()){case"Surge":case"Stash":default:return{url:t};case"Loon":case"Shadowrocket":return t;case"Quantumult X":return{"open-url":t};case"Node.js":return}case"object":switch(this.getEnv()){case"Surge":case"Stash":case"Shadowrocket":default:{let e=t.url||t.openUrl||t["open-url"];return{url:e}}case"Loon":{let e=t.openUrl||t.url||t["open-url"],s=t.mediaUrl||t["media-url"];return{openUrl:e,mediaUrl:s}}case"Quantumult X":{let e=t["open-url"]||t.url||t.openUrl,s=t["media-url"]||t.mediaUrl,a=t["update-pasteboard"]||t.updatePasteboard;return{"open-url":e,"media-url":s,"update-pasteboard":a}}case"Node.js":return}default:return}};if(!this.isMute)switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":default:$notification.post(e,s,a,i(r));break;case"Quantumult X":$notify(e,s,a,i(r));break;case"Node.js":}if(!this.isMuteLog){let t=["","==============📣系统通知📣=============="];t.push(e),s&&t.push(s),a&&t.push(a),console.log(t.join("\n")),this.logs=this.logs.concat(t)}}log(...t){t.length>0&&(this.logs=[...this.logs,...t]),console.log(t.join(this.logSeparator))}logErr(t,e){switch(this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:this.log("",`❗️${this.name}, 错误!`,t);break;case"Node.js":this.log("",`❗️${this.name}, 错误!`,t.stack)}}wait(t){return new Promise(e=>setTimeout(e,t))}done(t={}){const e=(new Date).getTime(),s=(e-this.startTime)/1e3;switch(this.log("",`🔔${this.name}, 结束! 🕛 ${s} 秒`),this.log(),this.getEnv()){case"Surge":case"Loon":case"Stash":case"Shadowrocket":case"Quantumult X":default:$done(t);break;case"Node.js":process.exit(1)}}}(t,e)}
}
