// @pipe-pmod 1 module
// Paperclip · Cookie 抓取合集 4/4（Pipe .pmod 版）
// 上游作者: MaYIHEI
// 上游更新时间: 2026-12-11（lpx 最后提交；cmcc.js 2026-12-23.r15、amap.js 2026-12-25 为本次同步的新版）
// 拦截数量: 0；脚本数量: 20（本件；全集 44 条分 4 件）
// 来源: https://github.com/MaYIHEI/paperclip/tree/main/loon/paperclip-cookie
// 同步上游: 44 条 pattern 与仓库版相同；JS 仅 cmcc、amap 两件更新，其余 37 件与仓库版逐字相同；
//   上游 3 条 header 条件（龙湖 x-lf-channel L0/C2、北京华联 referer）仓库 Surge 版丢失，本版在 handler 内补回。
// 脚本总量 390948 字节，经官方 shim 内嵌上游原文；每应用一个开关，抓到后关掉对应开关或整个子模块。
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
    name: "Paperclip Cookie 抓取 4/4",
    desc: "抓取签到脚本 Cookie（第 4 件，共 4 件需全装）。进 App 页面收到获取成功后关掉对应开关。",
    author: "MaYIHEI",
    version: "0.2",
    homepage: "https://github.com/MaYIHEI/paperclip/tree/main/loon/paperclip-cookie",
    platforms: ["ios"],
  },
  settings: {
    weibotalk: { type: "switch", title: "微博超话 Cookie", default: true },
    newmixc: { type: "switch", title: "一点万象 Cookie", default: true },
    mishop: { type: "switch", title: "小米商城 Cookie", default: true },
    milottery: { type: "switch", title: "小米抽奖 Cookie", default: true },
    youpin: { type: "switch", title: "有品 Cookie", default: true },
    lhtj_app: { type: "switch", title: "龙湖App Cookie", default: true },
    linghu: { type: "switch", title: "灵狐灵购 Cookie", default: true },
    netease: { type: "switch", title: "网易云 Cookie", default: true },
    amap: { type: "switch", title: "高德地图 Cookie", default: true },
    ikang: { type: "switch", title: "爱康 Cookie", default: true },
    smzdm: { type: "switch", title: "什么值得买 Cookie", default: true },
    unicom: { type: "switch", title: "中国联通 Cookie", default: true },
    ppmt: { type: "switch", title: "泡泡玛特 Cookie", default: true },
    miniso: { type: "switch", title: "名创优品 Cookie", default: true },
    longde: { type: "switch", title: "龙德广场 Cookie", default: true },
    linli: { type: "switch", title: "林里 Cookie", default: true },
    youzan: { type: "switch", title: "影视飓风 Cookie", default: true }
  },
  connects: ["a.china-smartech.com", "act-api.retail.mi.com", "act.10010.com", "activity.10010.com", "api-saas.miniso.com", "api.multibrands.miniso.com", "cn-yx-wxmall.dreame.tech", "dache.amap.com", "gw2c-hw-open.longfor.com", "h5.youzan.com", "ikapp.health.ikang.com", "img.client.10010.com", "interface3.music.163.com", "llt.longfor.com", "longzhu.longfor.com", "m.client.10010.com", "m.xiaomiyoupin.com", "m5.amap.com", "popvip.paquapp.com", "servicewechat.com", "shop-api.retail.mi.com", "user-api.smzdm.com", "vipmember.ikang.com", "webapi.qmai.cn"],
  configure(ctx) {
    ctx.http({ decrypt: { hosts: ["a.china-smartech.com", "api.weibo.cn", "app.mixcapp.com", "cn-yx-wxmall.dreame.tech", "gw2c-hw-open.longfor.com", "h5.youzan.com", "ikapp.health.ikang.com", "interface3.music.163.com", "loginxhm.10010.com", "loginxx.10010.com", "m.client.10010.com", "m.xiaomiyoupin.com", "m5-zb.amap.com", "m5.amap.com", "member-center.miniso.com", "popvip.paquapp.com", "shop-api.retail.mi.com", "user-api.smzdm.com", "webapi.qmai.cn"] } });
    if (ctx.settings.weibotalk) ctx.handler("weibotalk", { type: "request", url: ["https://api.weibo.cn/*"], timeout: "30s" });
    if (ctx.settings.newmixc) ctx.handler("newmixc", { type: "request", url: ["https://app.mixcapp.com/*"], timeout: "30s" });
    if (ctx.settings.mishop) ctx.handler("mishop", { type: "request", url: ["https://shop-api.retail.mi.com/*"], timeout: "30s" });
    if (ctx.settings.milottery) ctx.handler("milottery", { type: "request", url: ["https://shop-api.retail.mi.com/*"], timeout: "30s" });
    if (ctx.settings.youpin) ctx.handler("youpin", { type: "request", url: ["https://m.xiaomiyoupin.com/*"], timeout: "30s" });
    if (ctx.settings.lhtj_app) ctx.handler("lhtj_app", { type: "request", url: ["https://gw2c-hw-open.longfor.com/*"], timeout: "30s" });
    if (ctx.settings.linghu) ctx.handler("linghu", { type: "request", url: ["https://cn-yx-wxmall.dreame.tech/*"], timeout: "30s" });
    if (ctx.settings.netease) ctx.handler("netease", { type: "request", url: ["https://interface3.music.163.com/*"], timeout: "30s" });
    if (ctx.settings.amap) ctx.handler("amap", { type: "response", url: ["https://m5.amap.com/*", "https://m5-zb.amap.com/*"], timeout: "30s" });
    if (ctx.settings.amap) ctx.handler("amap2", { type: "request", url: ["https://m5.amap.com/*", "https://m5-zb.amap.com/*"], timeout: "30s" });
    if (ctx.settings.ikang) ctx.handler("ikang", { type: "request", url: ["https://ikapp.health.ikang.com/*"], timeout: "30s" });
    if (ctx.settings.smzdm) ctx.handler("smzdm", { type: "request", url: ["https://user-api.smzdm.com/*"], timeout: "30s" });
    if (ctx.settings.unicom) ctx.handler("unicom", { type: "request", url: ["https://m.client.10010.com/*", "https://loginxhm.10010.com/*", "https://loginxx.10010.com/*"], timeout: "30s" });
    if (ctx.settings.unicom) ctx.handler("unicom2", { type: "response", url: ["https://m.client.10010.com/*", "https://loginxhm.10010.com/*", "https://loginxx.10010.com/*"], timeout: "30s" });
    if (ctx.settings.unicom) ctx.handler("unicom3", { type: "request", url: ["https://m.client.10010.com/*", "https://loginxhm.10010.com/*", "https://loginxx.10010.com/*"], timeout: "30s" });
    if (ctx.settings.ppmt) ctx.handler("ppmt", { type: "response", url: ["https://popvip.paquapp.com/*"], timeout: "30s" });
    if (ctx.settings.miniso) ctx.handler("miniso", { type: "request", url: ["https://member-center.miniso.com/*"], timeout: "30s" });
    if (ctx.settings.longde) ctx.handler("longde", { type: "request", url: ["https://a.china-smartech.com/*"], timeout: "30s" });
    if (ctx.settings.linli) ctx.handler("linli", { type: "request", url: ["https://webapi.qmai.cn/*"], timeout: "30s" });
    if (ctx.settings.youzan) ctx.handler("youzan", { type: "request", url: ["https://h5.youzan.com/*"], timeout: "30s" });
  },
  handlers: {
    weibotalk: {
      request(request, pipe) {
        if (!/^https:\/\/api\.weibo\.cn\/2\/(statuses\/container_timeline_topicsub|page\/button)/i.test(request.url)) return;
        return exchange(script_weibotalk_weibotalk_cookie, pipe, { request, read: undefined });
      },
    },
    newmixc: {
      request(request, pipe) {
        if (!/^https:\/\/app\.mixcapp\.com\/mixc\/api\/v4\/member\/getPersonalData/i.test(request.url)) return;
        return exchange(script_newmixc_newmixc_cookie, pipe, { request, read: undefined });
      },
    },
    mishop: {
      request(request, pipe) {
        if (!/^https:\/\/shop-api\.retail\.mi\.com\/mtop\/mf\/act\/infinite\/(do|done)/i.test(request.url)) return;
        return exchange(script_mishop_mishop_cookie, pipe, { request, read: undefined });
      },
    },
    milottery: {
      request(request, pipe) {
        if (!/^https:\/\/shop-api\.retail\.mi\.com\/mtop\/navi\/venue\/batch/i.test(request.url)) return;
        return exchange(script_milottery_milottery, pipe, { request, read: undefined });
      },
    },
    youpin: {
      request(request, pipe) {
        if (!/^https:\/\/m\.xiaomiyoupin\.com\/mtop\/act\/redPacketSign\/getActInfo/i.test(request.url)) return;
        return exchange(script_youpin_youpin, pipe, { request, read: undefined });
      },
    },
    lhtj_app: {
      request(request, pipe) {
        if (!/^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$/i.test(request.url)) return;
        if (request.headers.get("x-lf-channel") !== "L0") return;
        return exchange(script_lhtj_lhtj, pipe, { request, read: undefined });
      },
    },
    linghu: {
      request(request, pipe) {
        if (!/^https:\/\/cn-yx-wxmall\.dreame\.tech\/main\/my\/info/i.test(request.url)) return;
        return exchange(script_linghu_linghu, pipe, { request, read: undefined });
      },
    },
    netease: {
      request(request, pipe) {
        if (!/^https:\/\/interface3\.music\.163\.com\/x?eapi\/new\/yunbei\/task\/list\/all/i.test(request.url)) return;
        return exchange(script_netease_netease, pipe, { request, read: undefined });
      },
    },
    amap: {
      response(request, response, pipe) {
        if (!/^https:\/\/m5(-zb)?\.amap\.com\/ws\/yuece\/openapi\/activity\/current\/query/i.test(request.url)) return;
        return exchange(script_amap_amap, pipe, { request, response, read: undefined });
      },
    },
    amap2: {
      request(request, pipe) {
        if (!/^https:\/\/m5(-zb)?\.amap\.com\/ws\/(vip\/marketing-center\/member-card|user\/mileage\/signin\/calendar|member\/growth-value\/auto\/receive)/i.test(request.url)) return;
        return exchange(script_amap_amap, pipe, { request, read: undefined });
      },
    },
    ikang: {
      request(request, pipe) {
        if (!/^https:\/\/ikapp\.health\.ikang\.com\/api\/app\/member\//i.test(request.url)) return;
        return exchange(script_ikang_ikang, pipe, { request, read: undefined });
      },
    },
    smzdm: {
      request(request, pipe) {
        if (!/^https:\/\/user-api\.smzdm\.com\/(info\/core|checkin)/i.test(request.url)) return;
        return exchange(script_smzdm_smzdm, pipe, { request, read: undefined });
      },
    },
    unicom: {
      request(request, pipe) {
        if (!/^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm/i.test(request.url)) return;
        return exchange(script_unicom_unicom, pipe, { request, read: undefined });
      },
    },
    unicom2: {
      response(request, response, pipe) {
        if (!/^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm/i.test(request.url)) return;
        return exchange(script_unicom_unicom, pipe, { request, response, read: undefined });
      },
    },
    unicom3: {
      request(request, pipe) {
        if (!/^https:\/\/m\.client\.10010\.com\/mobileserviceimportant\/home\/queryUserInfoSeven/i.test(request.url)) return;
        return exchange(script_unicom_unicom, pipe, { request, read: undefined });
      },
    },
    ppmt: {
      response(request, response, pipe) {
        if (!/^https:\/\/popvip\.paquapp\.com\/miniapp\/v2\/(svip_lite\/user_info|wechat_message\/template_info)/i.test(request.url)) return;
        return exchange(script_ppmt_ppmt, pipe, { request, response, read: undefined });
      },
    },
    miniso: {
      request(request, pipe) {
        if (!/^https:\/\/member-center\.miniso\.com\/userinfo\/userinfo\/GetUserInfoV3/i.test(request.url)) return;
        return exchange(script_miniso_miniso, pipe, { request, read: undefined });
      },
    },
    longde: {
      request(request, pipe) {
        if (!/https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm/i.test(request.url)) return;
        return exchange(script_longde_longde, pipe, { request, read: undefined });
      },
    },
    linli: {
      request(request, pipe) {
        if (!/^https:\/\/webapi\.qmai\.cn\/web\/(cmk-center\/sign\/(activityInfo|userSignStatistics|userSignRecordCalendar)|catering\/common\/common-info|mall-apiserver\/integral\/(home\/index|item\/goods(\/detail)?))/i.test(request.url)) return;
        return exchange(script_linli_linli, pipe, { request, read: undefined });
      },
    },
    youzan: {
      request(request, pipe) {
        if (!/^https:\/\/h5\.youzan\.com\/wscump\/checkin\/get_activity_by_yzuid_v2\.json\?.*app_id=wx92782ef90ebc836d/i.test(request.url)) return;
        return exchange(script_youzan_youzan, pipe, { request, read: undefined });
      },
    },
  },
};

function script_weibotalk_weibotalk_cookie() {
/**
 * 微博超话 · Cookie 抓取
 *
 * 抓取①:打开微博 APP → 我的 → 超话社区 → 我的 → 关注,抓关注列表请求(container_timeline_topicsub)
 * 抓取②:在超话页手动签到一次,抓签到请求(page/button · X-Validator 与路径绑定,必须分开抓)
 *
 * @Author: @Evilbutcher / @toulanboy
 * @Modifier: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 */

const $ = new Env("微博超话 [Cookie]");

const KEY_LIST_URL = 'evil_tokenurl';
const KEY_LIST_HEADERS = 'evil_tokenheaders';
const KEY_LIST_BODY = 'evil_tokenbody';
const KEY_CHECKIN_URL = 'evil_tokencheckinurl';
const KEY_CHECKIN_HEADERS = 'evil_tokencheckinheaders';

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

    // 抓取 1: 关注超话列表
    if (/\/2\/statuses\/container_timeline_topicsub/.test(url)) {
        try {
            const headers = $request.headers;
            let body = $request.body || '';
            if (!body || body.length < 10) {
                body = 'filterGroupStyle=1&flowId=232478_-_mine_topic&flowVersion=0.0.1&lfid=profile_me&luicode=10000011&mix_media_enable=1&moduleID=pagecard&orifid=profile_me&oriuicode=10000011&pageDataType=flow&sg_tab_config=2&source_code=10000011_profile_me&taskType=refresh&uicode=10001387';
                $.log('[INFO] 未抓到 body,使用兜底默认值');
            }
            const gsid = (u) => ((u || '').match(/[?&]gsid=([^&]+)/) || [])[1];
            const ckChanged = !!gsid(url) && gsid(url) !== gsid($.getdata(KEY_LIST_URL));
            $.setdata(url, KEY_LIST_URL);
            $.setdata(JSON.stringify(headers), KEY_LIST_HEADERS);
            $.setdata(body, KEY_LIST_BODY);
            $.setdata('', 'weibotalk_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
            if (ckChanged) $.setdata(String(Date.now()), 'weibotalk_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
            $.log(`[INFO] 列表 cookie: url=${url.length}字符 headers=${Object.keys(headers).length}个 body=${body.length}字符`);

            const checkinExists = !!$.getdata(KEY_CHECKIN_URL);
            const subtitle = '✅ 已获取关注列表 Cookie';
            const body_msg = checkinExists
                ? '✨ 列表 + 签到 cookie 都已就绪,可关闭本脚本'
                : '🔍 接下来请进一个超话手动签到一次,以获取签到 cookie';
            $.msg('微博超话', subtitle, body_msg);
        } catch (e) {
            $.log('[ERROR] 列表 cookie 抓取失败: ' + e);
        }
        $.done();
        return;
    }

    // 抓取 2: 签到接口 (放宽: 只要 page/button 路径就尝试存,签到/已签都能命中)
    // 这样 active_checkin / 已签状态查询 等任何 button 接口都能用
    if (/\/2\/page\/button/.test(url)) {
        try {
            const headers = $request.headers;
            $.setdata(url, KEY_CHECKIN_URL);
            $.setdata(JSON.stringify(headers), KEY_CHECKIN_HEADERS);
            $.setdata('', 'weibotalk_status');
            $.log(`[INFO] 签到 cookie: url=${url.length}字符 headers=${Object.keys(headers).length}个`);
            $.log(`[INFO] 签到 url 含 active_checkin: ${/active_checkin/.test(url)}`);

            const listExists = !!$.getdata(KEY_LIST_URL);
            const subtitle = '🎉 已获取签到 Cookie';
            const body_msg = listExists
                ? '✨ 列表 + 签到 cookie 都已就绪,请关闭本脚本'
                : '⚠️ 还需要进关注列表页抓取列表 cookie';
            $.msg('微博超话', subtitle, body_msg);
        } catch (e) {
            $.log('[ERROR] 签到 cookie 抓取失败: ' + e);
        }
        $.done();
        return;
    }

    $.done();
})();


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

function script_newmixc_newmixc_cookie() {
/**
 * 一点万象 · Cookie 抓取
 *
 * 抓取:打开「一点万象」APP → 任意页停留 1 秒(触发 getPersonalData),抓 token + 设备参数;多个账号切换登录后各抓一次
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 */

const $ = new Env("一点万象 [Cookie]");

const CK_KEY = 'newmixc_data';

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

    try {
        const url = $request.url;
        // 从 URL query 抠所有需要的字段
        const need = ['token', 'mallNo', 'imei', 'deviceParams', 'appVersion', 'osVersion'];
        const got = {};
        for (const k of need) {
            const m = url.match(new RegExp('[?&]' + k + '=([^&]+)'));
            if (m) got[k] = decodeURIComponent(m[1]);
        }

        const missing = need.filter(k => !got[k]);
        if (missing.length) {
            $.log(`[WARN] 缺字段: ${missing.join(',')}`);
            $.done();
            return;
        }

        // 解 deviceParams 拿手机号(显示用)
        let phone = '';
        try {
            const dpJson = JSON.parse(decodeBase64(got.deviceParams));
            phone = dpJson.phone || '';
        } catch (e) {
            $.log('[WARN] deviceParams 解析失败: ' + e);
        }

        const data = {
            token: got.token,
            mallNo: got.mallNo,
            imei: got.imei,
            deviceParams: got.deviceParams,
            appVersion: got.appVersion,
            osVersion: got.osVersion,
            phone: phone,
        };

        // 按账号(手机号)存成列表:同一账号重抓覆盖,新账号追加;旧版单账号对象自动并入
        let list = [];
        try {
            const v = JSON.parse($.getdata(CK_KEY) || '[]');
            list = Array.isArray(v) ? v : [v];
        } catch (e) {}
        const id = (it) => (it && (it.phone || it.token)) || '';
        const idx = list.findIndex((it) => id(it) === id(data));
        if (idx >= 0 && list[idx].token === data.token && list[idx].mallNo === data.mallNo) {
            $.log('[INFO] Token 未变,跳过更新');
            $.done();
            return;
        }
        const oldToken = idx >= 0 ? list[idx].token : '';
        if (idx >= 0) list[idx] = data;
        else list.push(data);

        $.setdata(JSON.stringify(list), CK_KEY);
        $.log(`[INFO] 已更新 token, phone=${maskPhone(phone)}, mallNo=${data.mallNo}, 共 ${list.length} 个账号`);
        $.setdata('', 'newmixc_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        if (oldToken !== data.token) $.setdata(String(Date.now()), 'newmixc_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        $.msg('一点万象', '✅ 一点万象 Cookie 获取成功', `账号 ${maskPhone(phone)} · 商场 ${data.mallNo}${list.length > 1 ? ` · 共 ${list.length} 个账号` : ''}`);
    } catch (e) {
        $.log('[ERROR] cookie 抓取失败: ' + e);
    }

    $.done();
})();

function maskPhone(p) {
    if (!p || p.length !== 11) return p || '未知';
    return p.slice(0, 3) + '****' + p.slice(7);
}

function decodeBase64(s) {
    s = String(s).replace(/-/g, '+').replace(/_/g, '/');
    while (s.length % 4) s += '=';
    if (typeof Buffer !== 'undefined') {
        return Buffer.from(s, 'base64').toString('utf-8');
    }
    // 浏览器/QX 环境 atob
    return decodeURIComponent(escape(atob(s)));
}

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

function script_mishop_mishop_cookie() {
/**
 * 小米商城 · Cookie 抓取
 *
 * 抓取:打开小米商城 APP → 首页「米金商城」→ 点签到,触发 do/done 抓 cookie + userId + headers
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 */

const $ = new Env('小米商城 [Cookie]');

const CK_KEY = 'mishop_data';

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

    try {
        const headers = lowerHeaders($request.headers);

        // 小米商城 APP 用 HTTP/2 多个 cookie 头分别发送:
        //   cookie: serviceToken=...
        //   cookie: userId=...
        //   cookie: xmUuid=...
        // Loon/QX 合并方式不固定(可能是数组/换行/逗号/分号),统一规范成 "k1=v1; k2=v2; k3=v3"
        const cookie = normalizeCookie(headers['cookie']);
        if (!cookie || !/serviceToken=/.test(cookie)) {
            $.log('[WARN] cookie 里没有 serviceToken,跳过');
            $.done();
            return;
        }

        const userId = pickCookie(cookie, 'userId') || '';
        const ua = headers['user-agent'] || '';
        const dId = headers['d-id'] || '';
        const dModel = headers['d-model'] || '';

        const data = {
            cookie: cookie,
            userId: userId,
            ua: ua,
            dId: dId,
            dModel: dModel,
        };

        const old = $.getdata(CK_KEY) || '';
        if (old) {
            try {
                const oldObj = JSON.parse(old);
                if (oldObj.cookie === data.cookie) {
                    $.log('[INFO] Cookie 未变,跳过更新');
                    $.done();
                    return;
                }
            } catch (e) {}
        }

        const ok = $.setdata(JSON.stringify(data), CK_KEY);
        // 写后读回校验 (huisheng 经验: setdata 在重写环境可能静默失败)
        const verify = ($.getdata(CK_KEY) || '').length;

        if (verify > 0) {
            $.log(`[INFO] Cookie 已更新, userId=${userId}, cookie ${cookie.length}字符, 读回 ${verify}字符`);
            $.setdata('', 'mishop_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
            $.setdata(String(Date.now()), 'mishop_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
            $.msg('小米商城', '✅ 小米商城 Cookie 获取成功', `账号 ${userId} · 请关闭本脚本`);
        } else {
            $.log(`[ERROR] setdata 写入失败 (ok=${ok} verify=${verify})`);
            $.msg('小米商城', '⚠️ Cookie 写入失败', '存储读回为空,检查代理工具持久化权限');
        }
    } catch (e) {
        $.log('[ERROR] cookie 抓取失败: ' + e);
    }

    $.done();
})();

function pickCookie(cookie, key) {
    const m = cookie.match(new RegExp('(?:^|;\\s*)' + key + '=([^;]+)'));
    return m ? m[1] : '';
}

// 把 Loon/QX 拿到的 cookie 值统一规范成 "k1=v1; k2=v2; ..." 形式
// 输入可能是:
//   - string("a=1; b=2")                             分号合并
//   - string("a=1\ncookie: b=2\ncookie: c=3")        Loon HTTP/2 多头换行合并(残留 "cookie:" 前缀)
//   - string("a=1\nb=2")                             换行合并无前缀
//   - Array(["a=1","b=2","c=3"])                     数组
function normalizeCookie(raw) {
    if (!raw) return '';
    let parts = [];
    if (Array.isArray(raw)) {
        parts = raw;
    } else {
        parts = String(raw).split(/\r?\n/);
    }
    const flat = [];
    for (const p of parts) {
        let s = String(p).trim();
        if (!s) continue;
        // 清掉 Loon 合并多 header 时可能残留的 "cookie:" / "Cookie:" 前缀
        s = s.replace(/^cookie\s*:\s*/i, '').trim();
        if (!s) continue;
        flat.push(s);
    }
    return flat.join('; ');
}

function lowerHeaders(h) {
    const out = {};
    Object.keys(h || {}).forEach((k) => { out[k.toLowerCase()] = h[k]; });
    return out;
}

function Env(s) {
    this.name = s;
    // 注意:Loon http-request 重写脚本里 $httpClient / $loon 都可能 undefined,
    // 用 $persistentStore 判存储能力更稳。huisheng 第一版栽过这个坑。
    this.hasStore = () => typeof $persistentStore !== 'undefined';
    this.isQuanX = () => typeof $prefs !== 'undefined';
    this.log = (...a) => console.log(a.join('\n'));
    this.msg = (t = this.name, s = '', b = '') => {
        if (typeof $notification !== 'undefined') $notification.post(t, s, b);
        else if (typeof $notify !== 'undefined') $notify(t, s, b);
        console.log(['', '====📣' + t + '====', s, b].filter(Boolean).join('\n'));
    };
    this.getdata = (k) => {
        if (this.hasStore()) return $persistentStore.read(k);
        if (this.isQuanX()) return $prefs.valueForKey(k);
        return null;
    };
    this.setdata = (v, k) => {
        if (this.hasStore()) return $persistentStore.write(v, k);
        if (this.isQuanX()) return $prefs.setValueForKey(v, k);
        return false;
    };
    this.done = (v = {}) => { if (typeof $done !== 'undefined') $done(v); };
}
}

function script_milottery_milottery() {
/**
 * 小米抽奖 · 自动完成签到、活动任务并抽奖
 *
 * 抓取:打开小米商城 APP → 狂欢礼 → 进入抽奖活动页,抓 Cookie 与活动配置
 * 签到:cron 自动完成签到/分享/浏览任务并用完抽奖次数
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = shop-api.retail.mi.com
 *
 * [Script]
 * request if ${url} ~= /^https:\/\/shop-api\.retail\.mi\.com\/mtop\/navi\/venue\/batch/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js") with tag="小米抽奖 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/mishop.png", requires_body=true
 *
 * cron "30 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js") with tag="小米抽奖签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/mishop.png", timeout=360
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% shop-api.retail.mi.com
 *
 * [Script]
 * 小米抽奖 Cookie = type=http-request,pattern=^https:\/\/shop-api\.retail\.mi\.com\/mtop\/navi\/venue\/batch,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/mishop.png
 *
 * 小米抽奖签到 = type=cron,cronexp=30 8 * * *,timeout=360,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/mishop.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = shop-api.retail.mi.com
 *
 * [rewrite_local]
 * ^https:\/\/shop-api\.retail\.mi\.com\/mtop\/navi\/venue\/batch url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js
 *
 * [task_local]
 * 30 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js, tag=小米抽奖签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/mishop.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 小米抽奖签到
 *       cron: '30 8 * * *'
 *       timeout: 360
 *
 * http:
 *   mitm:
 *     - "shop-api.retail.mi.com"
 *   script:
 *     - match: ^https:\/\/shop-api\.retail\.mi\.com\/mtop\/navi\/venue\/batch
 *       name: 小米抽奖 Cookie
 *       type: request
 *       require-body: true
 *
 * script-providers:
 *   小米抽奖签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/milottery/milottery.js
 *     interval: 86400
 */

const $ = new Env("小米抽奖");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 milottery_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("milottery_detail"), st = get("milottery_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "milottery_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = "milottery_data";
const API = "https://shop-api.retail.mi.com";
const ACT_API = "https://act-api.retail.mi.com";
const BATCH_PATH = "/mtop/navi/venue/batch";
const SUPPORTED_TASK_TYPES = [101, 110, 200];
const MAX_DETAIL_QUERIES = 8;

if (typeof $request !== "undefined") {
    capture();
} else if (JSON.parse($.getdata("milottery_clear") || "false")) {
    $.setdata("", CK_KEY);
    $.setdata("false", "milottery_clear");
    $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
    $.done();
} else {
    run().finally(() => $.done());
}

function capture() {
    $.log(`[INFO] 抓取钩子命中 ${$request.url}`);
    const body = $request.body || "";
    const query = taskQuery(body);
    if (!query) {
        $.done();
        return;
    }

    const headers = cleanHeaders($request.headers || {});
    const cookie = normalizeCookie(header(headers, "cookie"));
    if (!cookie) {
        $.msg($.name, "❌ Cookie 获取失败", "活动请求中没有 Cookie，请确认已登录小米商城");
        $.done();
        return;
    }

    setHeader(headers, "cookie", cookie);
    const capturedAt = Date.now();
    const url = ($request.url || API + BATCH_PATH).replace(/\?.*$/, "");
    let saved = null;
    try {
        saved = JSON.parse($.getdata(CK_KEY) || "null");
    } catch (e) {
        debug(`saved data parse error: ${e.message || e}`);
    }

    if (!query.isMain) {
        if (!saved || !saved.body || query.actId === saved.actId) {
            $.done();
            return;
        }
        if (header(headers, "mishop-client-id") || !saved.headers) saved.headers = headers;
        else setHeader(saved.headers, "cookie", cookie);
        saved.url = url;
        saved.capturedAt = capturedAt;
        saved.detailQueries = upsertDetailQuery(saved.detailQueries, query, body, capturedAt);
        $.setdata(JSON.stringify(saved), CK_KEY);
        $.done();
        return;
    }

    const current = {
        url,
        headers,
        body,
        actId: query.actId,
        capturedAt,
        detailQueries: saved && saved.actId === query.actId ? saved.detailQueries || [] : [],
    };

    let data = current;
    let notify = true;
    const sameActivity = saved && saved.actId === current.actId;
    const currentNative = !!header(current.headers, "mishop-client-id");
    if (sameActivity && !currentNative) {
        data = saved;
        setHeader(data.headers, "cookie", cookie);
        data.capturedAt = current.capturedAt;
        notify = false;
    } else if (sameActivity && currentNative) {
        notify = false;
    }

    const ok = $.setdata(JSON.stringify(data), CK_KEY);
    const persisted = $.getdata(CK_KEY);
    if (ok && persisted && notify) {
        $.setdata("", "milottery_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        $.setdata(String(Date.now()), "milottery_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        $.msg($.name, "", "✅ 小米抽奖 Cookie 获取成功");
    } else if (!ok || !persisted) {
        $.msg($.name, "❌ Cookie 保存失败", "请查看脚本日志后重试");
    }
    $.done();
}

async function run() {
    const raw = $.getdata(CK_KEY);
    if (!raw) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "请先进入小米商城 APP → 狂欢礼 → 抽奖活动页抓取");
        return;
    }

    let auth;
    try {
        auth = JSON.parse(raw);
    } catch (e) {
        saveStatus("cookie", "Cookie 解析失败");
        $.msg($.name, "🚫 Cookie 解析失败", "请清除后重新抓取");
        return;
    }
    if (!auth.body || !header(auth.headers || {}, "cookie")) {
        saveStatus("cookie", "Cookie 不完整");
        $.msg($.name, "🚫 Cookie 不完整", "请重新进入抽奖活动页抓取");
        return;
    }

    const first = await queryTasks(auth);
    if (!first) return;
    const detailResults = await queryDetailTasks(auth);
    let tasks = mergeTasks([extractTasks(first), ...detailResults.map(extractTasks)]);
    const lottery = tasks.find((task) => Number(task.taskType) === 128);
    if (!lottery) {
        saveStatus("cookie", "未找到抽奖活动,需重进活动页抓取");
        $.msg($.name, "⚠️ 未找到抽奖活动", "活动配置可能已更新，请重进活动页抓取");
        debug(`task query raw: ${JSON.stringify(first).slice(0, 500)}`);
        return;
    }

    const now = Number(lottery.serverTime || Date.now());
    if ((lottery.startTime && now < lottery.startTime) || (lottery.endTime && now > lottery.endTime)) {
        saveStatus("cookie", "活动不在有效期,需重进活动页抓取");
        $.msg($.name, "⚠️ 活动不在有效期", "请进入当前抽奖活动页重新抓取配置");
        return;
    }

    const taskResult = { done: 0, skipped: 0, failed: [] };
    let actionCount = 0;
    const actionable = tasks
        .filter((item) => SUPPORTED_TASK_TYPES.includes(Number(item.taskType)))
        .sort((a, b) => taskPriority(a) - taskPriority(b));
    for (const task of actionable) {
        if (!isTaskActive(task)) {
            taskResult.skipped++;
            continue;
        }
        const remaining = Math.max(0, Number(task.totalNumber || 0) - Number(task.finishedNumber || 0));
        if (!remaining) {
            taskResult.skipped++;
            continue;
        }
        const count = Math.min(remaining, Number(task.upperLimit || remaining), 10);
        for (let i = 0; i < count; i++) {
            if (actionCount > 0) {
                const gap = randomInt(1200, 3500);
                debug(`task gap ${gap}ms`);
                await sleep(gap);
            }
            const result = await completeTask(auth, task);
            actionCount++;
            if (result.ok) taskResult.done++;
            else {
                taskResult.failed.push(`${task.taskName || task.taskId}: ${result.message}`);
                break;
            }
        }
    }

    const refreshed = await queryTasks(auth);
    if (!refreshed) return;
    tasks = extractTasks(refreshed);
    const drawTask = tasks.find((task) => Number(task.taskType) === 128);
    if (!drawTask) {
        saveStatus("fail", "重新查询后未找到抽奖任务");
        $.msg($.name, "⚠️ 任务已处理", "重新查询后未找到抽奖任务");
        return;
    }

    const singleCost = Math.max(1, Number(drawTask.singleCostScores || 1));
    const available = Math.floor(Number(drawTask.scores || 0) / singleCost);
    const drawLimit = Math.max(0, Number(drawTask.totalNumber || 0) - Number(drawTask.finishedNumber || 0));
    const drawCount = Math.min(available, drawLimit, 30);
    const drawResult = { count: 0, empty: 0, prizes: [], failed: "" };

    for (let i = 0; i < drawCount; i++) {
        const result = await draw(auth, drawTask);
        if (!result.ok) {
            drawResult.failed = result.message;
            break;
        }
        drawResult.count++;
        const awards = result.awards.filter((award) => Number(award.awardType) !== 0);
        if (!awards.length) drawResult.empty++;
        for (const award of awards) {
            const name = award.customAwardName || award.awardName || "奖励";
            const value = award.awardValue && award.awardValue !== "1" ? ` +${award.awardValue}` : "";
            drawResult.prizes.push(`${name}${value}`);
        }
        if (i + 1 < drawCount) await sleep(2800);
    }

    const lines = [
        `任务完成 ${taskResult.done} 次${taskResult.skipped ? ` · 已完成 ${taskResult.skipped} 项` : ""}`,
        `抽奖 ${drawResult.count}/${drawCount} 次${drawResult.empty ? ` · 未中奖 ${drawResult.empty} 次` : ""}`,
    ];
    if (drawResult.prizes.length) lines.push(`🎁 ${drawResult.prizes.join("、")}`);
    if (taskResult.failed.length) lines.push(`⚠️ ${taskResult.failed[0]}`);
    if (drawResult.failed) lines.push(`⚠️ 抽奖中止: ${drawResult.failed}`);

    const ok = !taskResult.failed.length && !drawResult.failed;
    saveStatus("ok", lines.join(" · ")); // 部分任务失败不代表 Cookie 有问题,详情见当次通知
    $.msg($.name, ok ? "✅ 执行完成" : "⚠️ 部分完成", lines.join("\n"));
}

async function queryTasks(auth, body = auth.body, quiet = false) {
    const result = await request(auth.url || API + BATCH_PATH, auth.headers, body);
    if (!result) {
        if (!quiet) {
            saveStatus("fail", "查询任务失败:网络无响应");
            $.msg($.name, "❌ 查询任务失败", "网络无响应，请稍后重试");
        }
        return null;
    }
    if (Number(result.code) !== 0) {
        const message = result.message || result.msg || "未知错误";
        if (!quiet) {
            saveStatus("fail", `查询任务失败:${message}`);
            $.msg($.name, "❌ 查询任务失败", `${message}；若提示未登录，请重进活动页抓取`);
        }
        debug(`query raw: ${JSON.stringify(result).slice(0, 500)}`);
        return null;
    }
    return result;
}

async function queryDetailTasks(auth) {
    const results = [];
    for (const item of auth.detailQueries || []) {
        if (!item || !item.body) continue;
        const result = await queryTasks(auth, item.body, true);
        if (result) results.push(result);
    }
    return results;
}

async function completeTask(auth, task) {
    const start = await post(auth, "/mtop/mf/act/infinite/do", [
        {},
        { actId: task.actId, taskId: task.taskId },
    ]);
    if (!start || Number(start.code) !== 0 || !start.data || !start.data.taskToken) {
        return { ok: false, message: messageOf(start) };
    }

    if (Number(task.taskType) === 200) {
        const minSeconds = Math.max(5, Math.ceil(Number(task.duration || 5)));
        const wait = randomInt(minSeconds * 1000, (minSeconds + 3) * 1000);
        debug(`browse wait ${wait}ms: ${task.taskName || task.taskId}`);
        await sleep(wait);
        const taskApi = Number(task.subType) === 2 ? ACT_API : API;
        const extraHeaders = taskApi === ACT_API ? { needlogin: "true" } : {};
        const done = await post(auth, "/mtop/act/lego/task/done/v2", [
            {},
            { taskToken: start.data.taskToken, taskType: String(task.taskType) },
        ], taskApi, extraHeaders);
        return { ok: !!done && Number(done.code) === 0, message: messageOf(done) };
    }

    await sleep(1200);
    const done = await post(auth, "/mtop/mf/act/infinite/done", [
        {},
        { taskToken: start.data.taskToken, actId: task.actId, taskType: task.taskType },
    ]);
    return { ok: !!done && Number(done.code) === 0, message: messageOf(done) };
}

async function draw(auth, task) {
    const start = await post(auth, "/mtop/mf/act/infinite/do", [
        {},
        { actId: task.actId, taskId: task.taskId },
    ]);
    if (!start || Number(start.code) !== 0 || !start.data || !start.data.taskToken) {
        return { ok: false, message: messageOf(start), awards: [] };
    }
    const done = await post(auth, "/mtop/mf/act/infinite/done", [
        {},
        {
            actId: task.actId,
            taskToken: start.data.taskToken,
            taskType: task.taskType,
            extra: { privacyAuth: true },
        },
    ]);
    return {
        ok: !!done && Number(done.code) === 0,
        message: messageOf(done),
        awards: (done && done.data && done.data.awardList) || [],
    };
}

function post(auth, path, body, baseUrl = API, extraHeaders = {}) {
    return request(baseUrl + path, auth.headers, JSON.stringify(body), extraHeaders);
}

function request(url, sourceHeaders, body, extraHeaders = {}) {
    return new Promise((resolve) => {
        const headers = cleanHeaders(sourceHeaders || {});
        setHeader(headers, "content-type", "application/json");
        Object.keys(extraHeaders).forEach((key) => setHeader(headers, key, extraHeaders[key]));
        const opts = { url, headers, body };
        $.post(opts, (err, resp, data) => {
            if (err) {
                debug(`[${url}] request error: ${JSON.stringify(err)}`);
                resolve(null);
                return;
            }
            try {
                resolve(JSON.parse(data));
            } catch (e) {
                debug(`[${url}] parse error status=${resp && resp.statusCode}: ${(data || "").slice(0, 300)}`);
                resolve(null);
            }
        });
    });
}

function extractTasks(root) {
    const tasks = new Map();
    const walk = (value) => {
        if (!value || typeof value !== "object") return;
        if (Array.isArray(value)) {
            value.forEach(walk);
            return;
        }
        if (value.taskId && value.actId && value.taskType !== undefined) {
            const previous = tasks.get(value.taskId);
            if (!previous || Number(value.serverTime || 0) >= Number(previous.serverTime || 0)) {
                tasks.set(value.taskId, value);
            }
        }
        Object.keys(value).forEach((key) => walk(value[key]));
    };
    walk(root);
    return Array.from(tasks.values());
}

function mergeTasks(groups) {
    const tasks = new Map();
    groups.forEach((group) => (group || []).forEach((task) => {
        if (!task || !task.taskId) return;
        const previous = tasks.get(task.taskId);
        if (!previous || Number(task.serverTime || 0) >= Number(previous.serverTime || 0)) {
            tasks.set(task.taskId, task);
        }
    }));
    return Array.from(tasks.values());
}

function taskQuery(body) {
    if (!body || !/infinite-task/.test(body)) return null;
    try {
        const parsed = JSON.parse(body);
        const list = parsed.query_list || (Array.isArray(parsed) && parsed[1] && parsed[1].query_list) || [];
        for (const item of list) {
            if (!item || item.resolver !== "infinite-task") continue;
            const parameter = typeof item.parameter === "string" ? JSON.parse(item.parameter) : item.parameter;
            if (!parameter || !parameter.actId) continue;
            const taskIds = Array.isArray(parameter.taskIdList) ? parameter.taskIdList.map(String) : [];
            const types = (parameter.taskTypeList || []).map(Number);
            const isMain = !taskIds.length && [128, 200].every((type) => types.includes(type));
            if (isMain || taskIds.length) return { actId: String(parameter.actId), taskIds, isMain };
        }
        return null;
    } catch (e) {
        return null;
    }
}

function upsertDetailQuery(items, query, body, capturedAt) {
    const key = `${query.actId}:${query.taskIds.join(",")}`;
    const result = (items || []).filter((item) => item && item.key !== key);
    result.push({ key, body, capturedAt });
    return result.slice(-MAX_DETAIL_QUERIES);
}

function taskPriority(task) {
    const priority = { 110: 0, 101: 1, 200: 2 }[Number(task.taskType)];
    return priority === undefined ? 9 : priority;
}

function isTaskActive(task) {
    const now = Number(task.serverTime || Date.now());
    return !(task.startTime && now < Number(task.startTime)) && !(task.endTime && now > Number(task.endTime));
}

function cleanHeaders(source) {
    const result = {};
    Object.keys(source || {}).forEach((key) => {
        if (/^(content-length|host|connection|accept-encoding)$/i.test(key) || key.startsWith(":")) return;
        result[key] = source[key];
    });
    return result;
}

function header(headers, name) {
    const key = Object.keys(headers || {}).find((item) => item.toLowerCase() === name.toLowerCase());
    return key ? headers[key] : "";
}

function setHeader(headers, name, value) {
    const key = Object.keys(headers || {}).find((item) => item.toLowerCase() === name.toLowerCase());
    headers[key || name] = value;
}

function normalizeCookie(raw) {
    const values = Array.isArray(raw) ? raw : [raw || ""];
    return values
        .join("\n")
        .split(/\r?\n/)
        .map((line) => line.replace(/^cookie:\s*/i, "").trim())
        .filter(Boolean)
        .join("; ")
        .replace(/;\s*;/g, ";");
}

function messageOf(result) {
    if (!result) return "网络无响应";
    return result.message || result.msg || `code=${result.code}`;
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
        try { old = JSON.parse($.getdata("milottery_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("milottery_status", keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: "小米抽奖", author: "MaYIHEI", open: "https://apps.apple.com/app/id1024958046" });
}

function sleep(ms) {
    return new Promise((resolve) => setTimeout(resolve, ms));
}

function randomInt(min, max) {
    return Math.floor(Math.random() * (max - min + 1)) + min;
}

function debug(content) {
    if (($.getdata("milottery_debug") || "false") !== "true") return;
    $.log(`[DEBUG] ${typeof content === "string" ? content : JSON.stringify(content)}`);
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

function Env(s) {
    this.name = s;
    this.isSurge = () => typeof $httpClient !== "undefined";
    this.isQuanX = () => typeof $task !== "undefined";
    this.isLoon = () => typeof $loon !== "undefined";
    this.log = (...args) => console.log(args.join("\n"));
    this.msg = (title = this.name, subtitle = "", body = "") => {
        if (this.isSurge() || this.isLoon()) $notification.post(title, subtitle, body);
        else if (this.isQuanX()) $notify(title, subtitle, body);
        console.log(["", `====📣${title}====`, subtitle, body].filter(Boolean).join("\n"));
    };
    this.getdata = (key) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.read(key);
        if (this.isQuanX()) return $prefs.valueForKey(key);
        return null;
    };
    this.setdata = (value, key) => {
        if (this.isSurge() || this.isLoon()) return $persistentStore.write(value, key);
        if (this.isQuanX()) return $prefs.setValueForKey(value, key);
        return false;
    };
    this.post = (request, callback) => this.send(request, "POST", callback);
    this.send = (request, method, callback) => {
        if (this.isSurge() || this.isLoon()) {
            const fn = method === "POST" ? $httpClient.post : $httpClient.get;
            fn(request, (error, response, data) => {
                if (response) {
                    response.body = data;
                    response.statusCode = response.status || response.statusCode;
                }
                callback(error, response, data);
            });
        } else if (this.isQuanX()) {
            request.method = method;
            $task.fetch(request).then(
                (response) => callback(null, response, response.body),
                (error) => callback(error.error || error, null, null)
            );
        }
    };
    this.done = (value = {}) => {
        if (typeof $done !== "undefined") $done(value);
    };
}
}

function script_youpin_youpin() {
/**
 * 小米有品 · 小米有品 APP「每日签到」红包活动，每日签到随机领取现金红包
 *
 * 抓取:打开小米有品 APP →「我的」→「红包」页,停留 1 秒抓 Cookie
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = m.xiaomiyoupin.com
 * [Script]
 * request if ${url} ~= /^https:\/\/m\.xiaomiyoupin\.com\/mtop\/act\/redPacketSign\/getActInfo/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js") with tag="有品 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youpin.png"
 * cron "5 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js") with tag="有品签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youpin.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = m.xiaomiyoupin.com
 * [Script]
 * 有品 Cookie = type=http-request,pattern=^https:\/\/m\.xiaomiyoupin\.com\/mtop\/act\/redPacketSign\/getActInfo,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youpin.png
 * 有品签到 = type=cron,cronexp=5 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youpin.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = m.xiaomiyoupin.com
 * [rewrite_local]
 * ^https:\/\/m\.xiaomiyoupin\.com\/mtop\/act\/redPacketSign\/getActInfo url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js
 * [task_local]
 * 5 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js, tag=有品签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youpin.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 有品签到
 *       cron: '5 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "m.xiaomiyoupin.com"
 *   script:
 *     - match: ^https:\/\/m\.xiaomiyoupin\.com\/mtop\/act\/redPacketSign\/getActInfo
 *       name: 有品 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   有品签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/youpin/youpin.js
 *     interval: 86400
 */

const $ = new Env("小米有品");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 youpin_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("youpin_detail"), st = get("youpin_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "youpin_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/youpin 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('youpin_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY  = 'youpin_data';
const BASE    = 'https://m.xiaomiyoupin.com';
// 每日签到活动 ID（channelId，固定值，Xiaomi 更新活动后可能变）
const ACT_ID  = '686b76a6ac546f0001b930c5';

// ─── 入口 ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("youpin_clear") || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("false", "youpin_clear");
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
// 触发条件: 打开有品 APP → 「我的」→「签到有礼」，停留 1 秒等 getActInfo 请求发出
function getCookie() {
    // Loon 在 HTTP/2 多 cookie 头时会将多个 "cookie: xxx" 合并成换行分隔字符串
    // 需要先 normalize，去掉每行残留的 "cookie: " 前缀后再按分号解析
    const raw = normalizeCookie(
        $request.headers['cookie'] || $request.headers['Cookie'] || ''
    );

    const serviceToken  = parseCookieField(raw, 'serviceToken');
    const youpinSession = parseCookieField(raw, 'youpin_sessionid');
    // youpindistinct_id: 神策数据生成的设备 distinct_id，随 cookie 一起传
    const distinctId    = parseCookieField(raw, 'youpindistinct_id');

    if (!serviceToken) {
        $.msg($.name, '⚠️ 未提取到 serviceToken',
            '请确认已开启 MITM 并进「我的 → 签到有礼」页面');
        return;
    }

    const ua = $request.headers['user-agent'] || $request.headers['User-Agent'] || '';

    const ck = { serviceToken, youpinSession, distinctId, userAgent: ua };
    let ckChanged = true;
    try { ckChanged = JSON.parse($.getdata(CK_KEY) || '{}').serviceToken !== serviceToken; } catch (e) {}
    $.setdata(JSON.stringify(ck), CK_KEY);
    if (ckChanged) $.setdata(String(Date.now()), 'youpin_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.setdata('', 'youpin_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果

    $.msg(
        $.name,
        '✅ 小米有品 Cookie 获取成功',
        `serviceToken: ${maskToken(serviceToken)}\n` +
        `session: ${maskToken(youpinSession || '-')}`
    );
}

// ─── 签到主逻辑 ──────────────────────────────────────────────────────────────
async function main() {
    const raw = $.getdata(CK_KEY);
    if (!raw) {
        saveStatus('none', '未抓取 Cookie');
        $.msg($.name, '🚫 缺少 Cookie',
            '请先开启重写规则，打开有品 APP 进「我的 → 签到有礼」页面');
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

    if (!ck.serviceToken) {
        saveStatus('cookie', 'serviceToken 为空');
        $.msg($.name, '🚫 serviceToken 为空', '请重新进「签到有礼」页面');
        return;
    }

    const headers = buildHeaders(ck);

    // 1. 查询签到状态
    let actData;
    try {
        const r = await post(`${BASE}/mtop/act/redPacketSign/getActInfo`, headers,
            [{}, { actId: ACT_ID }]);
        if (!r || r.code !== 0) {
            saveStatus('fail', `状态查询失败 code=${r && r.code} ${r && (r.msg || r.message)}`);
            $.msg($.name, '❌ 状态查询失败',
                `code=${r && r.code} msg=${r && (r.msg || r.message)}`);
            return;
        }
        actData = r.data;
    } catch (e) {
        saveStatus('fail', `状态请求异常 ${e}`);
        $.msg($.name, '❌ 状态请求异常', String(e));
        return;
    }

    const signInfo = actData && actData.signUserInfo;
    const alreadySigned = signInfo && signInfo.sign === true;

    if (alreadySigned) {
        saveStatus('ok', '今日已签到');
        $.msg($.name, '✨ 今日已签到', `连签第 ${(signInfo.dayIndex || 0) + 1} 天`);
        return;
    }

    // 2. 执行签到（接口已通过抓包验证: 2026-05-27）
    let signResult;
    try {
        signResult = await post(`${BASE}/mtop/act/redPacketSign/clickSign`, headers,
            [{}, { actId: ACT_ID }]);
    } catch (e) {
        saveStatus('fail', `签到请求异常 ${e}`);
        $.msg($.name, '❌ 签到请求异常', String(e));
        return;
    }

    if (!signResult || signResult.code !== 0) {
        const errMsg = (signResult && (signResult.msg || signResult.message)) || JSON.stringify(signResult).slice(0, 200);
        saveStatus('fail', errMsg);
        $.msg($.name, '❌ 签到失败', errMsg);
        return;
    }

    // 解析奖励（红包金额随机，响应示例: {"amount":"0.15","msg":"签到成功！"}）
    const data = signResult.data || {};
    const amount = data.amount || '?';
    const tip    = data.msg || '';

    let body = `💰 获得红包 ¥${amount}`;
    if (tip && tip !== '签到成功！') body += `\n${tip}`;

    saveStatus('ok', `签到成功 红包 ¥${amount}`);
    $.msg($.name, '✅ 签到成功', body);
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────

/**
 * Loon HTTP/2 多 cookie 头 normalize
 * 多个独立 cookie: 头被合并后形如:
 *   "mijiasn=YPQD_YPMRQD\ncookie: mjclient=YouPin\ncookie: serviceToken=..."
 * 需要去掉每行的 "cookie: " 前缀，再按 "; " 拼回标准格式
 */
function normalizeCookie(raw) {
    if (!raw) return '';
    const parts = raw.split('\n').flatMap(line =>
        line.replace(/^cookie:\s*/i, '').split(';')
    );
    return parts.map(s => s.trim()).filter(Boolean).join('; ');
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
        try { old = JSON.parse($.getdata('youpin_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('youpin_status', keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: '小米有品', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/youpin', open: 'https://apps.apple.com/app/id1212182562' });
}

function parseCookieField(cookieStr, field) {
    if (!cookieStr) return undefined;
    const seg = cookieStr.split(';').find(s => s.trim().startsWith(field + '='));
    return seg ? seg.trim().slice(field.length + 1) : undefined;
}

/**
 * 构建 m.xiaomiyoupin.com 的请求头
 * 关键: sec-fetch-site=same-origin + origin + referer 缺一会被后端识别为非浏览器调用
 */
function buildHeaders(ck) {
    const cookieParts = [
        // mijiasn / mjclient 是活动页面固定注入的值，不随用户变化
        'mijiasn=YPQD_YPMRQD',
        'mjclient=YouPin',
        `serviceToken=${ck.serviceToken}`,
    ];
    if (ck.youpinSession) cookieParts.push(`youpin_sessionid=${ck.youpinSession}`);
    if (ck.distinctId)    cookieParts.push(`youpindistinct_id=${ck.distinctId}`);

    return {
        'content-type':    'application/json',
        'accept':          '*/*',
        'accept-language': 'zh-CN,zh-Hans;q=0.9',
        'accept-encoding': 'gzip, deflate, br',
        'origin':          'https://m.xiaomiyoupin.com',
        'referer':         `https://m.xiaomiyoupin.com/hd/checkInsignIn/index.html?hideNavBar=true&channelId=${ACT_ID}&source=YPQD_YPMRQD`,
        'sec-fetch-site':  'same-origin',
        'sec-fetch-mode':  'cors',
        'sec-fetch-dest':  'empty',
        'priority':        'u=3, i',
        'user-agent':      ck.userAgent ||
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) ' +
            'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 ' +
            'MIOTStore/20191212 (YouPin;5.32.0;;;;I;;;)',
        'cookie': cookieParts.join('; '),
    };
}

function post(url, headers, body) {
    return new Promise((resolve, reject) => {
        $.post({ url, headers, body: JSON.stringify(body), timeout: 10000 },
            (err, _resp, data) => {
                if (err) { reject(err); return; }
                try {
                    resolve(JSON.parse(data));
                } catch (e) {
                    debug(`JSON 解析失败，原始响应: ${String(data).slice(0, 300)}`);
                    reject(new Error('JSON parse error'));
                }
            });
    });
}

function maskToken(s) {
    if (!s || s.length < 12) return '***';
    return s.slice(0, 6) + '...' + s.slice(-4);
}

// ─── Env（轻量版，兼容 Loon / Surge / QX / Stash）────────────────────────────
// 调试日志:BoxJS 设 youpin_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata("youpin_debug") || "false") !== "true") return;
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

function script_lhtj_lhtj() {
/**
 * 龙湖天街 App · 龙珠 H5「日日签」每日签到 + 幸运抽奖,签到得成长值/珑珠,抽奖随机珑珠(含大奖)
 *
 * 抓取:龙湖天街 App →「会员 / 日日签」点签到一次,抓 Cookie
 * 签到:cron 定时自动签到,并自动抽奖到次数耗尽;支持随机时间(细节见 README)
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = gw2c-hw-open.longfor.com
 * [Script]
 * request if ${url} ~= /^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$/i && ${request.header['x-lf-channel']} == "L0" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js") with tag="龙湖App Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png"
 * cron "0-59/19 8-10 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js") with tag="龙湖App签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = gw2c-hw-open.longfor.com
 * [Script]
 * 龙湖App Cookie = type=http-request,pattern=^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png
 * 龙湖App签到 = type=cron,cronexp=0-59/19 8-10 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = gw2c-hw-open.longfor.com
 * [rewrite_local]
 * ^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$ url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js
 * [task_local]
 * 0-59/19 8-10 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js, tag=龙湖App签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/lhtj.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 龙湖App签到
 *       cron: '0-59/19 8-10 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "gw2c-hw-open.longfor.com"
 *   script:
 *     - match: ^https:\/\/gw2c-hw-open\.longfor\.com\/lmarketing-task-api-mvc-prod\/openapi\/task\/v1\/signature\/clock$
 *       name: 龙湖App Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   龙湖App签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/lhtj/lhtj.js
 *     interval: 86400
 */

const $ = new Env('龙湖天街 App');

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 lhtj_app_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("lhtj_app_detail"), st = get("lhtj_app_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "lhtj_app_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

// ── 持久化 key ──
const CK_KEY = 'lhtj_app_data';          // 抓取的鉴权对象
const CLEAR_KEY = 'lhtj_app_clear';      // BoxJS 清除开关
const DONE_KEY = 'lhtj_app_done';        // 今日已完成日期(yyyy-MM-dd),幂等
const TARGET_KEY = 'lhtj_app_target';    // 今日随机目标({date, minute})
const RANDOM_KEY = 'lhtj_app_random';    // 随机时间开关(默认 true)
const WINDOW_KEY = 'lhtj_app_window';    // 随机时段(小时),默认 "8-10"
const LOTTERY_KEY = 'lhtj_app_lottery';  // 抽奖开关(默认 true)
const DEBUG_KEY = 'lhtj_app_debug';      // 调试开关

// ── 业务常量(APP 公开常量,非隐私) ──
const HOST = 'https://gw2c-hw-open.longfor.com';
const CLOCK_URL = `${HOST}/lmarketing-task-api-mvc-prod/openapi/task/v1/signature/clock`;
const LOTTERY_BASE = `${HOST}/llt-gateway-prod/api/v1/activity`;
const SIGN_ACTIVITY_NO = '11111111111736501868255956070000'; // APP 通道签到活动号(与小程序版不同)
const LOTTERY_ACTIVITY_NO = 'AP26A052Q8CDQZMJ';
const LOTTERY_COMPONENT_NO = 'C311908N01I94VR9';
const SIGN_GAIA = 'c06753f1-3e68-437d-b592-b94656ea5517';     // 签到网关 key(固定)
const LOTTERY_GAIA = '2f9e3889-91d9-4684-8ff5-24d881438eaf';  // 抽奖网关 key(固定)
const UA_FALLBACK = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148';
const MAX_DRAW = 10; // 抽奖循环上限,防御性
const REQ_TIMEOUT = 10000; // 请求超时(ms),避免 cron 卡死占用代理

const DEBUG = ($.getdata(DEBUG_KEY) || 'false') === 'true';
function dlog(...a) { if (DEBUG) $.log('[DEBUG]', ...a); }

// ────────────────────────────────────────────────────────────────────
// 入口:$request 存在 = 抓取钩子;否则 cron 签到 + 抽奖
// ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && $request.url && $request.url.includes('/signature/clock')) {
  getCookie();
} else {
  (async () => {
    // BoxJS 一键清除
    if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
      $.setdata("", CK_KEY);
      $.setdata("", DONE_KEY);
      $.setdata("", TARGET_KEY);
      $.setdata("false", CLEAR_KEY);
      $.msg($.name, "", "✅ Cookie 已清除,请重新抓取");
      return $.done();
    }

    const raw = $.getdata(CK_KEY);
    if (!raw) {
      saveStatus('none', '未抓取 Cookie');
      $.msg($.name, '', '❌ 未抓取到鉴权,请按 README 重写规则在 App 内点一次签到');
      return $.done();
    }
    let auth;
    try {
      auth = JSON.parse(raw);
    } catch (e) {
      saveStatus('cookie', 'Cookie 解析失败');
      $.msg($.name, '', '❌ 鉴权数据格式异常,请重新抓取');
      return $.done();
    }
    if (!auth.usertoken) {
      saveStatus('cookie', 'Cookie 缺失 usertoken');
      $.msg($.name, '', '❌ 鉴权缺失 usertoken,请重新抓取');
      return $.done();
    }

    // 随机时间窗口:开启时需配密集 cron(见 README);未到目标时间静默退出
    if (!shouldRunNow()) {
      return $.done();
    }

    await sign(auth);

    if (($.getdata(LOTTERY_KEY) || 'true') === 'true') {
      await lottery(auth);
    }

    $.done();
  })();
}

// ────────────────────────────────────────────────────────────────────
// 抓取钩子:从 clock 请求头提取 L0 通道鉴权
// ────────────────────────────────────────────────────────────────────
function getCookie() {
  const h = $request.headers;
  const pick = (k) => {
    const key = Object.keys(h).find(x => x.toLowerCase() === k.toLowerCase());
    return key ? h[key] : '';
  };
  const usertoken = pick('x-lf-usertoken');
  const channel = pick('x-lf-channel');
  $.log(`[抓取] channel=${channel} usertoken=${usertoken ? usertoken.slice(0, 8) + '…' : '(空)'}`);

  if (!usertoken) {
    $.msg($.name, '⚠️ 抓取失败', '没拿到 x-lf-usertoken,请在 App 内重新点一次签到');
    return $done({});
  }
  // 本脚本是 APP 通道(L0);小程序通道(C2)请用 miniprogram/lhtj
  if (channel !== 'L0') {
    $.msg($.name, '⚠️ 通道不匹配', `当前为 ${channel || '未知'} 通道,本脚本仅支持 App(L0);小程序(C2)请用小程序版`);
    return $done({});
  }

  const data = {
    usertoken,
    dxrisk_token: pick('x-lf-dxrisk-token'),
    dxrisk_source: pick('x-lf-dxrisk-source') || '2',
    dxrisk_captcha_token: pick('x-lf-dxrisk-captcha-token') || 'undefined',
    user_agent: pick('user-agent') || UA_FALLBACK,
  };
  const ckChanged = (($.getjson(CK_KEY, {}) || {}).usertoken) !== usertoken;
  $.setdata(JSON.stringify(data), CK_KEY);
  if (ckChanged) $.setdata(String(Date.now()), 'lhtj_app_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
  $.setdata("", DONE_KEY); // 重新抓取 → 清今日完成标记,允许当天再签
  $.setdata('', 'lhtj_app_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
  $.msg($.name, '', '✅ 龙湖天街 App Cookie 获取成功');
  $done({});
}

// ────────────────────────────────────────────────────────────────────
// 随机时间窗口:摇当天目标分钟,未到点静默退出(依赖密集 cron)
// ────────────────────────────────────────────────────────────────────
function shouldRunNow() {
  const today = $.time('yyyy-MM-dd');

  // 今日已完成 → 静默跳过(避免密集 cron 重复弹通知)
  if ($.getdata(DONE_KEY) === today) {
    dlog('今日已完成,跳过');
    return false;
  }

  // 随机开关关闭 → cron 命中即执行(配单点 cron)
  if (($.getdata(RANDOM_KEY) || 'true') !== 'true') {
    return true;
  }

  // 取/生成今日随机目标分钟
  let target = $.getjson(TARGET_KEY, null);
  if (!target || target.date !== today) {
    const win = ($.getdata(WINDOW_KEY) || '8-10').split('-').map(n => parseInt(n, 10));
    const startH = isNaN(win[0]) ? 8 : win[0];
    const endH = isNaN(win[1]) ? 10 : win[1];
    const startMin = startH * 60;
    const endMin = Math.max(endH * 60, startMin + 1);
    const minute = startMin + Math.floor(Math.random() * (endMin - startMin));
    target = { date: today, minute };
    $.setjson(target, TARGET_KEY);
    $.log(`[随机] 今日目标签到时间 ${String(Math.floor(minute / 60)).padStart(2, '0')}:${String(minute % 60).padStart(2, '0')}`);
  }

  const now = new Date();
  const nowMin = now.getHours() * 60 + now.getMinutes();
  if (nowMin < target.minute) {
    dlog(`未到目标时间(now ${nowMin} < target ${target.minute}),等待下次 cron`);
    return false;
  }
  return true;
}

// ────────────────────────────────────────────────────────────────────
// 签到(lmarketing clock)
// ────────────────────────────────────────────────────────────────────
function signHeaders(auth) {
  return {
    'x-lf-usertoken': auth.usertoken,
    'token': auth.usertoken,
    'x-gaia-api-key': SIGN_GAIA,
    'x-lf-channel': 'L0',
    'x-lf-bu-code': 'L00602',
    'x-lf-dxrisk-source': auth.dxrisk_source || '2',
    'x-lf-dxrisk-token': auth.dxrisk_token || '',
    'x-lf-dxrisk-captcha-token': auth.dxrisk_captcha_token || 'undefined',
    'content-type': 'application/json;charset=UTF-8',
    'accept': 'application/json, text/plain, */*',
    'accept-language': 'zh-CN,zh-Hans;q=0.9',
    'origin': 'https://longzhu.longfor.com',
    'referer': 'https://longzhu.longfor.com/',
    'user-agent': auth.user_agent || UA_FALLBACK,
  };
}

function sign(auth) {
  return new Promise((resolve) => {
    const opts = {
      url: CLOCK_URL,
      headers: signHeaders(auth),
      body: JSON.stringify({ activity_no: SIGN_ACTIVITY_NO }),
      timeout: REQ_TIMEOUT,
    };
    $.post(opts, (err, resp, body) => {
      try {
        if (err) {
          saveStatus('fail', `网络错误: ${err}`);
          $.msg($.name, '签到失败', `网络错误: ${err}`);
          return resolve();
        }
        dlog('clock 响应', truncate(body, 300));
        const data = typeof body === 'string' ? JSON.parse(body) : body;
        if (data.code === '0000') {
          const reward = (data.data && data.data.reward_info) || [];
          const desc = reward.map(r => {
            const type = r.reward_type === 20 ? '成长值' : (r.reward_type === 30 ? '珑珠' : `类型${r.reward_type}`);
            const tag = r.sign_type === 20 ? '(连签)' : '';
            return `+${r.reward_num}${type}${tag}`;
          }).join(' / ') || '已签到';
          saveStatus('ok', `签到成功 ${desc}`);
          $.msg($.name, '✅ 签到成功', desc);
          markDone();
        } else if (data.code === '8040012' || data.code === '8040013') {
          // 顶象风控拦截:账号已被标记,只能停脚本手动养号
          saveStatus('fail', `账号已被风控 [${data.code}]`);
          $.msg($.name, '⚠️ 账号已被风控', `建议暂停脚本、改用 App 手动签到养号一段时间再恢复 [${data.code}] ${truncate(body, 120)}`);
        } else if (data.message && /已签|不能重复|今日已/.test(data.message)) {
          saveStatus('ok', '今日已签');
          $.msg($.name, '✅ 今日已签', data.message);
          markDone();
        } else {
          saveStatus('fail', `[${data.code}] ${data.message || ''}`);
          $.msg($.name, '❌ 签到失败', `[${data.code}] ${data.message || ''} | ${truncate(body, 200)}`);
        }
      } catch (e) {
        saveStatus('fail', `签到解析异常 ${e.message}`);
        $.msg($.name, '❌ 签到解析异常', `${e.message} | ${truncate(body, 300)}`);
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
    try { old = JSON.parse($.getdata('lhtj_app_status') || 'null'); } catch (e) {}
    if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
  }
  checkinReport('lhtj_app_status', keep ? keepReward(keep, { s, msg }) : { s, msg }, { name: '龙湖天街 App', author: 'MaYIHEI', open: 'https://apps.apple.com/app/id6636468806' });
}

function markDone() {
  $.setdata($.time('yyyy-MM-dd'), DONE_KEY);
}

// ────────────────────────────────────────────────────────────────────
// 抽奖(llt-gateway):领次数(sign) → 查 chance → 循环 click
// ────────────────────────────────────────────────────────────────────
function lotteryHeaders(auth, withRisk) {
  const h = {
    'authtoken': auth.usertoken,
    'x-gaia-api-key': LOTTERY_GAIA,
    'channel': 'L0',
    'bucode': 'L00602',
    'content-type': 'application/json',
    'accept': 'application/json, text/plain, */*',
    'accept-language': 'zh-CN,zh-Hans;q=0.9',
    'origin': 'https://llt.longfor.com',
    'referer': 'https://llt.longfor.com/',
    'user-agent': auth.user_agent || UA_FALLBACK,
  };
  if (withRisk) {
    h['x-lf-dxrisk-source'] = auth.dxrisk_source || '2';
    h['x-lf-dxrisk-token'] = auth.dxrisk_token || '';
  }
  return h;
}

function lotteryPost(auth, path, payload) {
  return new Promise((resolve) => {
    $.post({
      url: `${LOTTERY_BASE}${path}`,
      headers: lotteryHeaders(auth, true),
      body: JSON.stringify(payload),
      timeout: REQ_TIMEOUT,
    }, (err, resp, body) => {
      if (err) return resolve({ err });
      try { resolve({ data: typeof body === 'string' ? JSON.parse(body) : body, raw: body }); }
      catch (e) { resolve({ err: e.message, raw: body }); }
    });
  });
}

function getChance(auth) {
  return new Promise((resolve) => {
    const q = `?component_no=${LOTTERY_COMPONENT_NO}&activity_no=${LOTTERY_ACTIVITY_NO}`;
    $.get({
      url: `${LOTTERY_BASE}/auth/lottery/chance${q}`,
      headers: lotteryHeaders(auth, false),
      timeout: REQ_TIMEOUT,
    }, (err, resp, body) => {
      if (err) return resolve(0);
      try {
        const d = typeof body === 'string' ? JSON.parse(body) : body;
        resolve((d && d.data && Number(d.data.chance)) || 0);
      } catch (e) { resolve(0); }
    });
  });
}

async function lottery(auth) {
  const payload = { component_no: LOTTERY_COMPONENT_NO, activity_no: LOTTERY_ACTIVITY_NO };

  // 1. 领取当日抽奖次数(完成签到任务换次数)
  const signRes = await lotteryPost(auth, '/auth/lottery/sign', payload);
  if (signRes.err) {
    $.msg($.name, '🎰 抽奖跳过', `领次数网络错误: ${signRes.err}`);
    return;
  }
  dlog('lottery/sign 响应', truncate(signRes.raw, 200));
  if (signRes.data && signRes.data.code !== '0000') {
    // 已领过 / 风控,签到已成功就不打扰,debug 才提示
    dlog('lottery/sign 非 0000', signRes.data.code, signRes.data.message);
  }

  // 2. 查剩余次数
  let chance = await getChance(auth);
  $.log(`[抽奖] 剩余次数 ${chance}`);
  if (chance <= 0) {
    dlog('无抽奖次数,结束');
    return;
  }

  // 3. 循环抽奖到次数耗尽
  const prizes = [];
  let loop = 0;
  while (chance > 0 && loop < MAX_DRAW) {
    loop++;
    const clickRes = await lotteryPost(auth, '/auth/lottery/click', { ...payload, batch_no: '' });
    if (clickRes.err) {
      $.log(`[抽奖] click 网络错误: ${clickRes.err}`);
      break;
    }
    dlog('lottery/click 响应', truncate(clickRes.raw, 200));
    const d = clickRes.data;
    if (d && d.code === '0000' && d.data) {
      const name = d.data.prize_name || '未知奖品';
      const num = d.data.reward_num != null ? d.data.reward_num : '';
      const type = d.data.reward_type === 30 ? '珑珠' : '';
      prizes.push(num !== '' ? `${name} +${num}${type}` : name);
    } else if (d && (d.code === '8040012' || d.code === '8040013')) {
      $.msg($.name, '⚠️ 账号已被风控', `抽奖触发风控,建议暂停脚本、改用 App 手动操作养号一段时间再恢复 [${d.code}]`);
      break;
    } else {
      $.log(`[抽奖] click 非预期: ${truncate(clickRes.raw, 200)}`);
      break;
    }
    await $.wait(1200); // 间隔,避免过快触发风控
    chance = await getChance(auth);
  }

  if (prizes.length) {
    $.msg($.name, `🎁 抽奖 ${prizes.length} 次`, prizes.join('\n'));
  }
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

function script_linghu_linghu() {
/**
 * 灵狐灵购 · 每日签到领红包,支持连签奖励
 *
 * 抓取:打开「灵狐灵购」APP →「商城」或「我的」页停留 1 秒(自动触发 my/info),抓 Cookie
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = cn-yx-wxmall.dreame.tech
 * [Script]
 * request if ${url} ~= /^https:\/\/cn-yx-wxmall\.dreame\.tech\/main\/my\/info/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js") with tag="灵狐灵购 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linghu.png", requires_body=true
 * cron "33 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js") with tag="灵狐灵购签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linghu.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = cn-yx-wxmall.dreame.tech
 * [Script]
 * 灵狐灵购 Cookie = type=http-request,pattern=^https:\/\/cn-yx-wxmall\.dreame\.tech\/main\/my\/info,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linghu.png
 * 灵狐灵购签到 = type=cron,cronexp=33 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linghu.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = cn-yx-wxmall.dreame.tech
 * [rewrite_local]
 * ^https:\/\/cn-yx-wxmall\.dreame\.tech\/main\/my\/info url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js
 * [task_local]
 * 33 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js, tag=灵狐灵购签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linghu.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 灵狐灵购签到
 *       cron: '33 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "cn-yx-wxmall.dreame.tech"
 *   script:
 *     - match: ^https:\/\/cn-yx-wxmall\.dreame\.tech\/main\/my\/info
 *       name: 灵狐灵购 Cookie
 *       type: request
 *       require-body: true
 * script-providers:
 *   灵狐灵购签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/linghu/linghu.js
 *     interval: 86400
 */

const $ = new Env("灵狐灵购");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 linghu_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("linghu_detail"), st = get("linghu_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "linghu_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/linghu 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('linghu_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = 'linghu_data';
const BASE   = 'https://cn-yx-wxmall.dreame.tech/main/member-center';

// 签名盐:body 字段排序后作为 security_key 字段参与 md5(详见本地 project.md)
const SALT = 'm_r4x!fY9dG5kp';
// 客户端固定标识(所有用户一致,非隐私;随 app 版本走,失效就重抓一次包对照)
const CLIENT = {
    'client-id':      'dreame_app_yx',
    'store-id':       'dreame_app_yx',
    'dreame-api':     'yx_i_1757554865',
    'dreame-version': '2.1.6',
};
const SDK_VERSION  = '22';
const VERSION_CODE = '1220';
const SIGN_TYPE    = '5'; // 签到活动类型,status / sign-in 都带 type=5

// ─── 入口 ────────────────────────────────────────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata("linghu_clear") || "false")) {
            $.setdata("", CK_KEY);
            $.setdata("false", "linghu_clear");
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
// 触发条件: 打开灵狐灵购 APP →「商城」或「我的」, my/info 请求 body 里带 sessid + user_id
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
            '请确认已开启 MITM 并打开灵狐灵购「商城 / 我的」页面');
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
    if (ckChanged) $.setdata(String(Date.now()), 'linghu_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.setdata('', 'linghu_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
    $.msg($.name, '✅ 灵狐灵购 Cookie 获取成功',
        `user_id: ${userId}\nsessid: ${maskToken(sessid)}`);
}

// ─── 签到主逻辑 ──────────────────────────────────────────────────────────────
async function main() {
    const raw = $.getdata(CK_KEY);
    if (!raw) {
        saveStatus('none', '未抓取 Cookie');
        $.msg($.name, '🚫 缺少 Cookie',
            '请先开启重写规则,打开灵狐灵购 APP「商城 / 我的」页面');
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

    // 3. 拼通知:今日红包 + 连签天数(查询失败不影响签到主结果)
    const redEnvelope = r.data && r.data.redEnvelope != null
        ? `红包 +${r.data.redEnvelope}` : '';
    let continueDays = '';
    try {
        const st2 = await call('sign-in-status', ck);
        if (st2 && st2.iRet === 1 && st2.data && st2.data.continueSignDays != null) {
            continueDays = `连签 ${st2.data.continueSignDays} 天`;
        }
    } catch (e) {
        debug('查询连签天数异常,忽略: ' + e);
    }

    const body = [redEnvelope, continueDays].filter(Boolean).join(' · ') || '签到成功';
    saveStatus('ok', body, await pointAsset(ck));
    $.msg($.name, '✅ 灵狐灵购签到成功', body);
}

// ─── 调一次 member-center 接口 ───────────────────────────────────────────────
function call(endpoint, ck, extra = {}) {
    return new Promise((resolve) => {
        const params = {
            type:        SIGN_TYPE,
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
        try { old = JSON.parse($.getdata('linghu_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('linghu_status', keep ? keepReward(keep, { s, msg, asset, exp: cookieExp() }) : { s, msg, asset, exp: cookieExp() }, { name: '灵狐灵购', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/linghu', open: 'https://apps.apple.com/app/id6753839135' });
}

// 签名: 把盐塞进 security_key 字段, 所有 key 排序后拼 "k=v&k=v..." 再 md5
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
        const payload = JSON.parse(b64decode(parts[1].replace(/-/g, '+').replace(/_/g, '/')));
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

// 调试日志:BoxJS 设 linghu_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata("linghu_debug") || "false") !== "true") return;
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

function script_netease_netease() {
/**
 * 网易云 · 网易云音乐 App 云贝签到 + 每日云贝任务
 *
 * 抓取:打开网易云音乐 App → 进「云贝中心」,自动抓登录 Cookie;换账号登录后再进一次即可添加多个账号
 * 签到:cron 云贝签到、VIP 签到、听歌/浏览/分享任务、红包雨、免费抽奖、预约领云贝(红包雨分时段,一天跑 5 次)
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = interface3.music.163.com
 * [Script]
 * request if ${url} ~= /^https:\/\/interface3\.music\.163\.com\/x?eapi\/new\/yunbei\/task\/list\/all/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js") with tag="网易云 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/netease.png"
 * cron "5 9,13,17,21,23 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js") with tag="网易云签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/netease.png", timeout=180
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% interface3.music.163.com
 * [Script]
 * 网易云 Cookie = type=http-request,pattern=^https:\/\/interface3\.music\.163\.com\/x?eapi\/new\/yunbei\/task\/list\/all,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/netease.png
 * 网易云签到 = type=cron,cronexp=5 9\,13\,17\,21\,23 * * *,timeout=180,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/netease.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = interface3.music.163.com
 * [rewrite_local]
 * ^https:\/\/interface3\.music\.163\.com\/x?eapi\/new\/yunbei\/task\/list\/all url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js
 * [task_local]
 * 5 9,13,17,21,23 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js, tag=网易云签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/netease.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 网易云签到
 *       cron: '5 9,13,17,21,23 * * *'
 *       timeout: 180
 * http:
 *   mitm:
 *     - "interface3.music.163.com"
 *   script:
 *     - match: ^https:\/\/interface3\.music\.163\.com\/x?eapi\/new\/yunbei\/task\/list\/all
 *       name: 网易云 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   网易云签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/netease/netease.js
 *     interval: 86400
 */

const $ = new Env("网易云");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 netease_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("netease_detail"), st = get("netease_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "netease_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/netease 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("netease_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r3"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const KEY_COOKIE = "netease_cookie";
const CLEAR_KEY = "netease_clear";
const DEBUG_KEY = "netease_debug";
const STATUS_KEY = "netease_status";
const API = "https://interface3.music.163.com/eapi/";
const UA = "NeteaseMusic 9.6.41/7870 (iPhone; iOS 27.0.1; zh_CN)";
const EAPI_KEY = "e82ckenh8dichen8";
const LISTEN_TIMES = 10; // 听歌任务每天 10 首
const SHARE_SONG_ID = 3451010797; // 分享任务用的歌曲
const TASK_BROWSE = 666; // 任务列表里「浏览会员中心」的 actionType
const TASK_SHARE = 3100317; // 任务列表里「分享歌曲」的 actionType
// 云贝中心的小游戏:只抽每天的免费次数,看广告换的次数不碰
const GAMES = [
    { name: "刮刮乐", id: 4274502, source: "AD_INCOME_SCRATCH" },
    { name: "翻卡", id: 4268502, source: "AD_INCOME_RAFFLE_FLIP" },
    { name: "扭蛋", id: 4236504, source: "AD_INCOME_GASHAPON" },
];

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
// 账号列表存在 netease_cookie:[{uid, name, token}],按用户 ID 区分;同账号重抓覆盖,新账号追加
async function getCookie() {
    $.log(`[INFO] 抓取钩子触发 ${$request.url}`);
    const h = $request.headers || {};
    // Loon 走 HTTP/2 时 Cookie 会拆成多个头,全部拼起来再找
    const cookie = Object.keys(h).filter((k) => k.toLowerCase() === "cookie").map((k) => h[k]).join("; ");
    const m = cookie.match(/(?:^|[;,\s])MUSIC_U=([^;,\s]+)/);
    if (!m) {
        $.log("[WARN] Cookie 里没有 MUSIC_U,跳过");
        return;
    }
    const token = m[1];
    const list = loadAccounts();
    // 云贝中心会连发几次同一请求,凭据没变就不重复通知
    if (list.some((a) => a.token === token)) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    const acc = await api(`MUSIC_U=${token}`, "/api/nuser/account/get");
    if (!acc || !acc.account) {
        $.log(`[WARN] 抓到的 Cookie 查不到账号,跳过: ${JSON.stringify(acc).slice(0, 200)}`);
        return;
    }
    const uid = acc.account.id, name = (acc.profile && acc.profile.nickname) || String(uid);
    const i = list.findIndex((a) => a.uid === uid);
    if (i >= 0) list[i] = { uid, name, token };
    else list.push({ uid, name, token });
    saveAccounts(list);
    if (list.length === 1) $.setdata("", STATUS_KEY); // 单账号:新 Cookie 待签到验证,先撤掉旧结果;多账号时保留,别丢了其他账号今天的累计
    $.setdata(String(Date.now()), "netease_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.msg($.name, "✅ 网易云 Cookie 获取成功", `${i >= 0 ? "已更新" : "已添加"}账号:${maskName(name)}(共 ${list.length} 个)\nMUSIC_U: ${mask(token)}`);
}

// 读账号列表;旧版只存了一串 MUSIC_U,读出来当作一个还没查过用户 ID 的账号
function loadAccounts() {
    const raw = $.getdata(KEY_COOKIE);
    if (!raw) return [];
    const list = parseJSON(raw);
    return Array.isArray(list) ? list : [{ uid: 0, name: "", token: raw }];
}

function saveAccounts(list) {
    $.setdata(JSON.stringify(list), KEY_COOKIE);
}

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const list = loadAccounts();
    if (!list.length) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则，打开网易云音乐 App → 进「云贝中心」");
        return;
    }
    // 多个账号同时跑:每个账号内部仍按原来的间隔一项项做,总耗时和单账号差不多,不会超时
    const res = await Promise.all(list.map((a) => runAccount(a).catch((e) => ({ s: "fail", title: "❌ 运行异常", text: `❌ 运行异常:${String(e).slice(0, 100)}`, why: String(e).slice(0, 40) }))));

    // 旧版单账号数据补上用户 ID 和昵称;同一账号重复的只留一条
    const seen = new Set(), next = [];
    list.forEach((a, k) => {
        const r = res[k];
        if (r.uid) Object.assign(a, { uid: r.uid, name: r.name });
        if (a.uid && seen.has(a.uid)) return;
        seen.add(a.uid);
        next.push(a);
    });
    if (JSON.stringify(next) !== $.getdata(KEY_COOKIE)) saveAccounts(next);

    // 一天跑多次:今日云贝按账号累计,当天的旧记录接着加
    const old = parseJSON($.getdata(STATUS_KEY));
    const today = old && old.t && day(old.t) === day(Date.now());
    // 旧版记录只有合计 gain,单账号时算到这个账号上
    const gains = !today ? {} : old.gains ? Object.assign({}, old.gains) : old.gain && res.length === 1 && res[0].uid ? { [res[0].uid]: old.gain } : {};
    res.forEach((r) => { if (r.uid) gains[r.uid] = (gains[r.uid] || 0) + (r.gain || 0); });
    const total = Object.values(gains).reduce((x, y) => x + y, 0);
    const assets = res.filter((r) => r.balance !== undefined).map((r) => r.balance);
    const asset = assets.length ? `云贝 ${assets.join(" / ")}` : undefined;

    if (res.length === 1) {
        const r = res[0];
        if (r.s !== "ok") saveStatus(r.s, r.why);
        else {
            const parts = [total > 0 ? `今日 +${total} 云贝` : "今日已签"];
            if (r.rain) parts.push(`红包雨 ${r.rain}`);
            if (r.undone.length) parts.push(`没完成:${r.undone.join("、")}`);
            saveStatus("ok", parts.join(" · "), asset, total, gains);
        }
        $.msg($.name, r.title, r.text);
        return;
    }

    const count = (s) => res.filter((r) => r.s === s).length;
    const ok = count("ok"), ck = count("cookie"), bad = count("fail");
    const parts = [`${res.length} 个账号:` + [ok && `✅ ${ok}`, ck && `🚫 ${ck}`, bad && `❌ ${bad}`].filter(Boolean).join(" · ")];
    if (total > 0) parts.push(`今日 +${total} 云贝`);
    // 有账号要重抓时整体记为需重抓,汇总里才会提醒
    saveStatus(ck ? "cookie" : bad && !ok ? "fail" : "ok", parts.join(" · "), asset, total, gains);
    const title = ck ? "🚫 有账号 Cookie 已失效" : bad ? "⚠️ 部分账号失败" : res.some((r) => r.undone && r.undone.length) ? "⚠️ 部分没完成" : res.some((r) => r.gain > 0) ? "✅ 签到成功" : "✨ 今日已签到";
    $.msg($.name, title, res.map((r, k) => `👤 ${maskName(r.name || list[k].name) || `账号 ${k + 1}`}\n${r.text}`).join("\n\n"));
}

// 跑一个账号:返回 { s, uid, name, title, text, why, gain, balance, rain, undone }
async function runAccount(a) {
    const cookie = `MUSIC_U=${a.token}`;
    const acc = await api(cookie, "/api/nuser/account/get");
    if (!acc) return { s: "fail", title: "❌ 网络无响应", text: "❌ 账号查询:无响应，稍后手动运行一次", why: "账号查询无响应" };
    if (!acc.account || acc.code === 301) return { s: "cookie", title: "🚫 Cookie 已失效", text: "❌ 登录:已失效\nℹ️ 重新抓取:打开网易云音乐 App → 进「云贝中心」", why: "登录已失效" };
    const uid = acc.account.id, name = (acc.profile && acc.profile.nickname) || a.name;

    // 每项独立跑,一项出错不影响后面
    const steps = [
        ["云贝签到", () => doSign(cookie)],
        ["VIP 签到", () => doVipSign(cookie)],
        ["听歌任务", () => doListen(cookie)],
        ["每日任务", () => doTasks(cookie)],
        ["红包雨", () => doRedPacket(cookie, uid)],
        ["抽奖", () => doGames(cookie)],
        ["预约领云贝", () => doReserve(cookie)],
    ];
    const lines = [], undone = [];
    let gain = 0, rain = "";
    for (const [n, fn] of steps) {
        let r;
        try {
            r = await fn();
        } catch (e) {
            r = { line: `❌ ${n}:${String(e).slice(0, 60)}`, undone: [n] };
        }
        lines.push(...[].concat(r.line));
        gain += r.gain || 0;
        if (r.undone) undone.push(...r.undone);
        if (r.rain) rain = r.rain;
    }

    const home = await api(cookie, "/api/pointmall/point/home/core");
    const balance = home && home.data ? home.data.yunbeiBalance : undefined;
    if (balance !== undefined) lines.push(`云贝 ${balance}`);
    const title = undone.length ? "⚠️ 部分没完成" : gain > 0 ? "✅ 签到成功" : "✨ 今日已签到";
    return { s: "ok", uid, name, title, text: lines.join("\n"), gain, balance, rain, undone };
}

// 云贝签到:已签时返回 sign:false
async function doSign(cookie) {
    const r = await api(cookie, "/api/pointmall/user/sign");
    if (!r || r.code !== 200) return fail("云贝签到", r);
    if (!r.data.sign) return { line: "✅ 云贝签到:今日已签" };
    return { line: `✅ 云贝签到:+${r.data.yunbeiNum} 云贝`, gain: r.data.yunbeiNum };
}

// 会员中心签到:加的是会员成长值,不是云贝
async function doVipSign(cookie) {
    const r = await api(cookie, "/api/vip-center-bff/task/sign");
    if (!r || r.code !== 200) return fail("VIP 签到", r);
    return { line: "✅ VIP 签到:成功" };
}

// 听歌任务「探索小众歌曲」:每天 10 次,每次领一份云贝
async function doListen(cookie) {
    const r = await api(cookie, "/api/ad/power/yunbei/distribution/list");
    if (!r || r.code !== 200 || !r.data) return fail("听歌任务", r);
    const { singleAmount } = r.data;
    let times = r.data.times || 0, gain = 0;
    while (times < LISTEN_TIMES) {
        if (gain) await wait(3, 6); // 每首之间停几秒,不连发
        const c = await api(cookie, "/api/ad/power/yunbei/distribution/create", { yunbeiAmount: singleAmount });
        if (!c || c.code !== 200 || !c.data) {
            $.log(`[ERROR] 听歌任务第 ${times + 1} 首失败: ${JSON.stringify(c).slice(0, 300)}`);
            break;
        }
        times++;
        gain += singleAmount;
    }
    if (times < LISTEN_TIMES) return { line: `⚠️ 听歌任务:${times}/${LISTEN_TIMES}${gain ? ` +${gain} 云贝` : ""}`, gain, undone: ["听歌任务"] };
    return { line: gain ? `✅ 听歌任务:+${gain} 云贝(${times}/${LISTEN_TIMES})` : `✅ 听歌任务:已完成 ${times}/${LISTEN_TIMES}`, gain };
}

// 任务列表里的「浏览会员中心」「分享歌曲」:上报一次后再查列表确认是否完成
async function doTasks(cookie) {
    const list = await api(cookie, "/api/usertool/task/list/all");
    if (!list || list.code !== 200 || !Array.isArray(list.data)) return fail("每日任务", list);
    const want = list.data.filter((t) => (t.actionType === TASK_BROWSE || t.actionType === TASK_SHARE) && !t.completed);
    for (const t of want) {
        const r = t.actionType === TASK_BROWSE
            ? await api(cookie, "/api/yunbei/click/task", { taskId: t.taskId, type: "feizhu", subAction: t.subAction || "", checkToken: "" })
            : await api(cookie, "/api/music/songshare/share/count/add", { songId: SHARE_SONG_ID });
        if (!r || r.code !== 200) $.log(`[ERROR] ${t.taskName} 上报失败: ${JSON.stringify(r).slice(0, 300)}`);
    }
    const after = want.length ? await api(cookie, "/api/usertool/task/list/all") : list;
    const done = new Set(((after && after.data) || []).filter((t) => t.completed).map((t) => t.taskId));
    const lines = [], undone = [];
    let gain = 0;
    for (const t of list.data.filter((t) => t.actionType === TASK_BROWSE || t.actionType === TASK_SHARE)) {
        if (t.completed) lines.push(`✅ ${t.taskName}:今日已完成`);
        else if (done.has(t.taskId)) lines.push(`✅ ${t.taskName}:+${t.taskPoint} 云贝`), (gain += t.taskPoint);
        else lines.push(`⚠️ ${t.taskName}:没完成，请在 App 里手动做`), undone.push(t.taskName);
    }
    return { line: lines.length ? lines : "ℹ️ 每日任务:今天没有浏览/分享任务", gain, undone };
}

// 红包雨:一天 5 个时段各有几局,本时段的次数一次跑完,按最高档领奖
async function doRedPacket(cookie, uid) {
    const info = await api(cookie, "/api/ad/listening/coin/center/red/packet/info", { userId: uid });
    if (!info || info.code !== 200 || !info.data) return fail("红包雨", info);
    const d = info.data;
    const top = (d.coinRank || []).reduce((a, b) => (b.amount > a.amount ? b : a), { rank: 0, amount: 0 });
    let played = 0, gain = 0;
    for (let i = 0; i < (d.remainingChance || 0) && d.hasChance && d.currentActivity; i++) {
        const p = await api(cookie, "/api/ad/listening/coin/center/red/packet/play", { userId: uid, activityId: d.currentActivity });
        if (!p || p.code !== 200 || !p.data) {
            $.log(`[ERROR] 红包雨开局失败: ${JSON.stringify(p).slice(0, 300)}`);
            break;
        }
        await wait(8, 10); // 和 App 里玩一局的时长差不多
        const g = await api(cookie, "/api/ad/right/direct/gain/form", { reqUid: p.data, userId: uid, source: 93, rightType: 6, bizParams: JSON.stringify({ rank: top.rank }) });
        played++;
        if (!g || g.code !== 200) {
            $.log(`[ERROR] 红包雨领奖失败: ${JSON.stringify(g).slice(0, 300)}`);
            continue;
        }
        gain += top.amount;
    }
    const acts = d.activityInfo || [];
    const used = acts.reduce((a, x) => a + (x.usedCount || 0), 0) + played;
    const all = acts.reduce((a, x) => a + (x.count || 0), 0);
    const rain = all ? `${used}/${all}` : "";
    if (!played) return { line: "ℹ️ 红包雨:本时段次数已用完", rain };
    return { line: `✅ 红包雨:+${gain} 云贝(本时段 ${played} 局，今日 ${rain})`, gain, rain };
}

// 刮刮乐 / 翻卡 / 扭蛋:只抽免费次数
async function doGames(cookie) {
    const got = [];
    let gain = 0;
    for (const g of GAMES) {
        const c = await api(cookie, "/api/middle/play/lottery/day/chance/get", { playId: g.id });
        let left = c && c.code === 200 && c.data ? c.data.remainChance : 0;
        while (left-- > 0) {
            if (got.length) await wait(2, 4);
            const r = await api(cookie, "/api/middle/play/do/lottery", { activityId: g.id, drawCount: 1, ext: JSON.stringify({ AD_COIN_CENTER_SOURCE: { sourceCode: g.source } }) });
            if (!r || r.code !== 200 || !r.data) {
                $.log(`[ERROR] ${g.name}抽奖失败: ${JSON.stringify(r).slice(0, 300)}`);
                break;
            }
            const n = (r.data.drawPrizeInfoList || []).reduce((a, x) => a + (x.winCount || 0), 0);
            got.push(`${g.name} +${n}`);
            gain += n;
        }
    }
    if (!got.length) return { line: "ℹ️ 抽奖:今日免费次数已用完" };
    return { line: `✅ 抽奖:${got.join(" · ")} 云贝`, gain };
}

// 预约领云贝:先领昨天预约的奖励,再预约明天
async function doReserve(cookie) {
    let info = await api(cookie, "/api/new/yunbei/activity/reserve/info");
    if (!info || info.code !== 200 || !info.data) return fail("预约领云贝", info);
    const out = [];
    let gain = 0;
    if (info.data.type === "PREV_BOOKED_UNCLAIMED") {
        const amount = info.data.currentAmount || 0;
        const r = await api(cookie, "/api/new/yunbei/activity/reserve/reward/receive", { reqId: info.data.reqId });
        if (r && r.code === 200) out.push(`领取 +${amount} 云贝`), (gain += amount);
        else {
            $.log(`[ERROR] 预约奖励领取失败: ${JSON.stringify(r).slice(0, 300)}`);
            out.push("昨天的奖励没领到");
        }
        info = await api(cookie, "/api/new/yunbei/activity/reserve/info");
        if (!info || !info.data) return { line: `⚠️ 预约领云贝:${out.join(" · ")}`, gain };
    }
    if (info.data.type === "PREV_CLAIMED_NO_BOOKED" || info.data.type === "NO_PREV_NO_BOOK") {
        const r = await api(cookie, "/api/new/yunbei/activity/reserve/booked", { reqId: info.data.reqId });
        if (r && r.code === 200) out.push("已预约明天");
        else {
            $.log(`[ERROR] 预约失败: ${JSON.stringify(r).slice(0, 300)}`);
            return { line: `⚠️ 预约领云贝:${out.concat("预约明天失败").join(" · ")}`, gain, undone: ["预约"] };
        }
    } else if (/BOOKED$/.test(info.data.type)) out.push("明天已预约");
    else out.push(`状态 ${info.data.type}`);
    return { line: `✅ 预约领云贝:${out.join(" · ")}`, gain };
}

function fail(name, r) {
    $.log(`[ERROR] ${name}: ${JSON.stringify(r).slice(0, 300)}`);
    const why = !r ? "无响应" : r.message || `code=${r.code}`;
    return { line: `❌ ${name}:${why}`, undone: [name] };
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
// 调网易云 eapi 接口:请求体按 App 的 eapi 格式加密,响应是明文 JSON
function api(cookie, path, data = {}) {
    const text = JSON.stringify(data);
    const plain = `${path}-36cd479b6b5-${text}-36cd479b6b5-${md5Hex(`nobody${path}use${text}md5forencrypt`)}`;
    const body = `params=${aesEcbHex(plain, EAPI_KEY)}`;
    const url = API + path.replace(/^\/api\//, "");
    const headers = { "content-type": "application/x-www-form-urlencoded", "cookie": cookie, "user-agent": UA };
    return new Promise((resolve) => {
        $.post({ url, headers, body }, (err, resp, res) => {
            if (err) {
                $.log(`[ERROR] ${path} ${err}`);
                return resolve(null);
            }
            debug(`${path} ${text} → ${String(res).slice(0, 500)}`);
            const j = parseJSON(res);
            if (!j) $.log(`[ERROR] ${path} 响应不是 JSON: ${String(res).slice(0, 300)}`);
            resolve(j || { message: `HTTP ${resp && resp.statusCode} ${String(res).slice(0, 100)}` });
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset, gain, gains) {
    const rec = { s, msg: String(msg).slice(0, 100) };
    if (asset) rec.asset = asset;
    if (gain !== undefined) rec.gain = gain; // 今日累计云贝(所有账号合计)
    if (gains) rec.gains = gains; // 按用户 ID 的今日累计,同一天再次运行时接着加
    checkinReport(STATUS_KEY, rec, { name: "网易云", author: "MaYIHEI", run: "http://1.1.1.1/checkin/netease", open: "https://apps.apple.com/app/id590338362" });
}

// 随机停 min~max 秒
function wait(min, max) {
    return new Promise((resolve) => setTimeout(resolve, (min + Math.random() * (max - min)) * 1000));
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

// 昵称脱敏:留首尾各一个字
function maskName(s) {
    s = String(s || "");
    if (s.length <= 2) return s ? s[0] + "*" : "";
    return s[0] + "*".repeat(Math.min(s.length - 2, 3)) + s[s.length - 1];
}

// 调试日志:BoxJS 设 netease_debug=true 才打印接口原始响应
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

// ============ 纯 JS AES-128-ECB 加密 + MD5(Loon 等环境没有 crypto;与 node:crypto 对拍一致)============

const _SB = [];
(function () {
    const p = [], l = [];
    let x = 1;
    for (let i = 0; i < 256; i++) {
        p[i] = x;
        x ^= (x << 1) ^ (x & 0x80 ? 0x11b : 0);
        p[i] &= 0xff;
    }
    for (let i = 0; i < 255; i++) l[p[i]] = i;
    let si = 0;
    for (let i = 0; i < 256; i++) {
        let xx = si ? p[255 - l[si]] : 0;
        let t = xx;
        for (let r = 0; r < 4; r++) {
            t = ((t << 1) | (t >>> 7)) & 0xff;
            xx ^= t;
        }
        xx = (xx ^ 0x63) & 0xff;
        _SB[si] = xx;
        si = si ? p[(l[si] + 1) % 255] : 1;
    }
})();
const _RCON = [1, 2, 4, 8, 16, 32, 64, 128, 27, 54];
function _xt(a) { return ((a << 1) ^ (a & 0x80 ? 0x11b : 0)) & 0xff; }
function _mul(a, b) {
    let r = 0;
    for (; b; b >>= 1) {
        if (b & 1) r ^= a;
        a = _xt(a);
    }
    return r;
}
function _keyExp(key) {
    const Nk = key.length / 4, Nr = Nk + 6, w = [];
    for (let i = 0; i < Nk; i++) w[i] = [key[4 * i], key[4 * i + 1], key[4 * i + 2], key[4 * i + 3]];
    for (let i = Nk; i < 4 * (Nr + 1); i++) {
        let t = w[i - 1].slice();
        if (i % Nk === 0) {
            t.push(t.shift());
            t = t.map((b) => _SB[b]);
            t[0] ^= _RCON[i / Nk - 1];
        } else if (Nk > 6 && i % Nk === 4) {
            t = t.map((b) => _SB[b]);
        }
        w[i] = w[i - Nk].map((b, j) => b ^ t[j]);
    }
    return { w, Nr };
}
function _enc(inp, ks) {
    let s = [[], [], [], []];
    for (let i = 0; i < 16; i++) s[i % 4][i >> 2] = inp[i];
    const ar = (k) => {
        for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) s[r][c] ^= k[c][r];
    };
    ar(ks.w.slice(0, 4));
    for (let rd = 1; rd < ks.Nr; rd++) {
        for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) s[r][c] = _SB[s[r][c]];
        for (let r = 1; r < 4; r++) {
            const row = s[r].slice();
            for (let c = 0; c < 4; c++) s[r][c] = row[(c + r) % 4];
        }
        for (let c = 0; c < 4; c++) {
            const a = [s[0][c], s[1][c], s[2][c], s[3][c]];
            s[0][c] = _mul(a[0], 2) ^ _mul(a[1], 3) ^ a[2] ^ a[3];
            s[1][c] = a[0] ^ _mul(a[1], 2) ^ _mul(a[2], 3) ^ a[3];
            s[2][c] = a[0] ^ a[1] ^ _mul(a[2], 2) ^ _mul(a[3], 3);
            s[3][c] = _mul(a[0], 3) ^ a[1] ^ a[2] ^ _mul(a[3], 2);
        }
        ar(ks.w.slice(4 * rd, 4 * rd + 4));
    }
    for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) s[r][c] = _SB[s[r][c]];
    for (let r = 1; r < 4; r++) {
        const row = s[r].slice();
        for (let c = 0; c < 4; c++) s[r][c] = row[(c + r) % 4];
    }
    ar(ks.w.slice(4 * ks.Nr, 4 * ks.Nr + 4));
    const out = [];
    for (let i = 0; i < 16; i++) out[i] = s[i % 4][i >> 2];
    return out;
}
function utf8Bytes(str) {
    const out = [];
    for (const ch of unescape(encodeURIComponent(str))) out.push(ch.charCodeAt(0));
    return out;
}
// AES-ECB + Pkcs7,key 为 UTF8 字符串,输出大写 hex
function aesEcbHex(plain, keyStr) {
    const ks = _keyExp(utf8Bytes(keyStr));
    const data = utf8Bytes(plain);
    const pad = 16 - (data.length % 16);
    for (let i = 0; i < pad; i++) data.push(pad);
    let hex = "";
    for (let i = 0; i < data.length; i += 16) for (const b of _enc(data.slice(i, i + 16), ks)) hex += b.toString(16).padStart(2, "0");
    return hex.toUpperCase();
}

function md5Hex(str) {
    const rol = (n, c) => (n << c) | (n >>> (32 - c));
    const s = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
        5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
        4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
        6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21];
    const K = [];
    for (let i = 0; i < 64; i++) K[i] = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
    let a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
    const m = utf8Bytes(str);
    const origLen = m.length;
    m.push(0x80);
    while (m.length % 64 !== 56) m.push(0);
    const bitLen = origLen * 8;
    for (let i = 0; i < 8; i++) m.push(Math.floor(bitLen / Math.pow(2, 8 * i)) & 0xff);
    for (let off = 0; off < m.length; off += 64) {
        const M = [];
        for (let i = 0; i < 16; i++)
            M[i] = (m[off + i * 4]) | (m[off + i * 4 + 1] << 8) | (m[off + i * 4 + 2] << 16) | (m[off + i * 4 + 3] << 24);
        let A = a0, B = b0, C = c0, D = d0;
        for (let i = 0; i < 64; i++) {
            let F, g;
            if (i < 16) { F = (B & C) | (~B & D); g = i; }
            else if (i < 32) { F = (D & B) | (~D & C); g = (5 * i + 1) % 16; }
            else if (i < 48) { F = B ^ C ^ D; g = (3 * i + 5) % 16; }
            else { F = C ^ (B | ~D); g = (7 * i) % 16; }
            F = (F + A + K[i] + M[g]) >>> 0;
            A = D; D = C; C = B;
            B = (B + rol(F, s[i])) >>> 0;
        }
        a0 = (a0 + A) >>> 0; b0 = (b0 + B) >>> 0; c0 = (c0 + C) >>> 0; d0 = (d0 + D) >>> 0;
    }
    const hexLE = (n) => { let h = ""; for (let i = 0; i < 4; i++) h += ((n >>> (i * 8)) & 0xff).toString(16).padStart(2, "0"); return h; };
    return hexLE(a0) + hexLE(b0) + hexLE(c0) + hexLE(d0);
}

// ─── 入口(放在最后:加密表等常量要先初始化)──────────────────────────────────
if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie().finally(() => $.done());
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", KEY_COOKIE);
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

function script_amap_amap() {
/**
 * 高德地图 · 高德地图 App 打车福利中心签到领里程 + 会员成长值签到
 *
 * 抓取①:打开高德地图 App → 打车 → 进「福利中心」,抓登录 Cookie 和里程余额
 * 抓取②:打开高德地图 App →「我的」→ 点头像旁的会员等级小字,抓成长值签到
 * 签到:cron 打车每日签到、领成长值,通知带里程余额
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-25
 *
 * ===== Loon =====
 * [MITM]
 * hostname = m5.amap.com, m5-zb.amap.com
 * [Script]
 * response if ${url} ~= /^https:\/\/m5(-zb)?\.amap\.com\/ws\/yuece\/openapi\/activity\/current\/query/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js") with tag="高德地图 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png", requires_body=true
 * request if ${url} ~= /^https:\/\/m5(-zb)?\.amap\.com\/ws\/(vip\/marketing-center\/member-card|user\/mileage\/signin\/calendar|member\/growth-value\/auto\/receive)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js") with tag="高德地图 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png", requires_body=true
 * cron "10 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js") with tag="高德地图签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% m5.amap.com, m5-zb.amap.com
 * [Script]
 * 高德地图 Cookie = type=http-response,pattern=^https:\/\/m5(-zb)?\.amap\.com\/ws\/yuece\/openapi\/activity\/current\/query,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png
 * 高德地图 Cookie 2 = type=http-request,pattern=^https:\/\/m5(-zb)?\.amap\.com\/ws\/(vip\/marketing-center\/member-card|user\/mileage\/signin\/calendar|member\/growth-value\/auto\/receive),requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png
 * 高德地图签到 = type=cron,cronexp=10 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = m5.amap.com, m5-zb.amap.com
 * [rewrite_local]
 * ^https:\/\/m5(-zb)?\.amap\.com\/ws\/yuece\/openapi\/activity\/current\/query url script-response-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js
 * ^https:\/\/m5(-zb)?\.amap\.com\/ws\/(vip\/marketing-center\/member-card|user\/mileage\/signin\/calendar|member\/growth-value\/auto\/receive) url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js
 * [task_local]
 * 10 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js, tag=高德地图签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/amap.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 高德地图签到
 *       cron: '10 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "m5.amap.com"
 *     - "m5-zb.amap.com"
 *   script:
 *     - match: ^https:\/\/m5(-zb)?\.amap\.com\/ws\/yuece\/openapi\/activity\/current\/query
 *       name: 高德地图 Cookie
 *       type: response
 *       require-body: true
 *     - match: ^https:\/\/m5(-zb)?\.amap\.com\/ws\/(vip\/marketing-center\/member-card|user\/mileage\/signin\/calendar|member\/growth-value\/auto\/receive)
 *       name: 高德地图 Cookie
 *       type: request
 *       require-body: true
 * script-providers:
 *   高德地图签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/amap/amap.js
 *     interval: 86400
 */

const $ = new Env("高德地图");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 amap_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("amap_detail"), st = get("amap_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "amap_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/amap 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("amap_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-25.r4"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const KEY_COOKIE = "amap_cookie"; // JSON:{ sessionid, adiu, userId }
const KEY_REPLAY = "amap_replay"; // JSON:{ card, calendar, growth },每项是 App 发过的一条请求 { url, headers, body, t },签到时原样重发
const CLEAR_KEY = "amap_clear";
const DEBUG_KEY = "amap_debug";
const STATUS_KEY = "amap_status";
const API = "https://m5.amap.com/ws/";
const UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 amap/17.06.0.1365 AliApp(amap/17.06.0.1365) NetType/WiFi";
// 打车福利中心「每日签到」活动;活动换期后 show 查不到,通知会提示
const ACT_ID = "5DRBxfzndQq";
const PLAY_ID = "5DRBxfFiaXN";
const CHANNEL = "amap";
const NODE = "Amap";
const SALT = "@oEEln6dQJK7lRfGxQjlyGthZ4loXcRHR";
const RSA_N = BigInt("0xbef300cfa40f68ae05c916b6595e36c44d5a5d688955dba02eab8ebe577a254a29b2401a537ca10a2942dc680f9c679a1750167ba35683563ec811a74128e1f67820d4c9d7c9f4f00180b76e5baebcb3c8eb6ea415336bf330ee85dac5bfdb759ce2f6acd117b3f7d3825a0aa712722f9b142e33896b28ed3072f5f4dba89cd9");
const RSA_E = 65537n;

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
// 福利中心页面加载时的活动查询:请求头带 sessionid,响应里有 uid 和 adiu
function getCookie() {
    $.log(`[INFO] 抓取钩子触发 ${$request.url}`);
    const h = $request.headers || {};
    const header = (name) => Object.keys(h).filter((k) => k.toLowerCase() === name).map((k) => h[k]).join("; ");
    let sessionid = header("sessionid");
    if (!sessionid) {
        // Loon 走 HTTP/2 时 Cookie 会拆成多个头,全部拼起来再找
        const m = header("cookie").match(/(?:^|[;,\s])sessionid=([^;,\s]+)/);
        sessionid = m ? m[1] : "";
    }
    const body = parseJSON($response.body);
    const c = (body && body.content) || {};
    if (!sessionid || !c.uid || !c.adiu) {
        $.log(`[WARN] 没拿全 sessionid/uid/adiu,跳过: sessionid=${!!sessionid} 响应=${String($response.body).slice(0, 200)}`);
        return;
    }
    const ck = { sessionid, adiu: String(c.adiu), userId: String(c.uid) };
    const old = parseJSON($.getdata(KEY_COOKIE));
    // 页面会连发几次同一请求,凭据没变就不重复通知
    if (old && old.sessionid === ck.sessionid && old.userId === ck.userId) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    $.setdata(JSON.stringify(ck), KEY_COOKIE);
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    $.msg($.name, "✅ 高德地图 Cookie 获取成功", `sessionid: ${mask(sessionid)}`);
    $.setdata(String(Date.now()), "amap_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
}

// 里程余额、成长值这几个接口的请求自己构造不出来,存下 App 发过的那条,签到时原样重发;每次进页面都会刷新
const REPLAYS = { card: /\/vip\/marketing-center\/member-card/, calendar: /\/user\/mileage\/signin\/calendar/, growth: /\/member\/growth-value\/auto\/receive/ };
const REPLAY_NAME = { card: "里程余额", calendar: "成长值签到", growth: "成长值签到" };
function saveReplay() {
    const name = Object.keys(REPLAYS).find((k) => REPLAYS[k].test($request.url));
    $.log(`[INFO] 抓取钩子触发 ${name} ${$request.url.split("?")[0]}`);
    if (!name) return;
    const headers = {};
    for (const k in $request.headers || {}) if (!/^(content-length|host|connection|accept-encoding)$/i.test(k)) headers[k] = $request.headers[k];
    const all = parseJSON($.getdata(KEY_REPLAY)) || {};
    const first = !Object.keys(all).some((k) => REPLAY_NAME[k] === REPLAY_NAME[name]);
    all[name] = { url: $request.url, method: $request.method || "POST", headers, body: $request.body || "", t: Date.now() };
    $.setdata(JSON.stringify(all), KEY_REPLAY);
    if (first) $.msg($.name, `✅ 高德地图 Cookie 获取成功`, `ℹ️ 已抓到${REPLAY_NAME[name]}`);
}

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const ck = parseJSON($.getdata(KEY_COOKIE));
    if (!ck || !ck.sessionid) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则,打开高德地图 App → 打车 → 进「福利中心」");
        return;
    }

    const show = await api(ck, "car-place/show", { playTypes: "dailySign", playIDs: PLAY_ID });
    if (!show) {
        saveStatus("fail", "签到查询无响应");
        $.msg($.name, "❌ 网络无响应", "❌ 签到查询:无响应,稍后手动运行一次");
        return;
    }
    if (String(show.code) !== "1") {
        if (isAuthFail(show)) {
            saveStatus("cookie", "登录已失效");
            $.msg($.name, "🚫 Cookie 已失效", `❌ 登录:${show.message || "已失效"}\nℹ️ 重新抓取:打开高德地图 App → 打车 → 进「福利中心」`);
        } else {
            saveStatus("fail", `签到查询失败:${show.message || show.code}`);
            $.msg($.name, "❌ 签到查询失败", `❌ 签到查询:${show.message || `code=${show.code}`}`);
        }
        return;
    }
    const ds = show.data && show.data.playMap && show.data.playMap.dailySign;
    const today = ds && (ds.signList || []).find((x) => x.date === todayCN());
    if (!ds || !today) {
        $.log(`[ERROR] 签到活动数据: ${JSON.stringify(show.data).slice(0, 500)}`);
        saveStatus("fail", "签到活动已换期,等脚本更新");
        $.msg($.name, "❌ 签到活动已换期", "❌ 每日签到:没找到今天的签到,活动可能已换期,等脚本更新");
        return;
    }

    const lines = [];
    let gain = 0, days = ds.continuousDays;
    if (today.isSign === 1) {
        lines.push("✅ 每日签到:今日已签");
    } else {
        const r = await api(ck, "alice/activity/daily_sign/do_sign", { playID: PLAY_ID, signTerm: ds.signTerm, signType: "1", signDay: today.day, div: "" });
        if (r && String(r.code) === "1" && r.data && r.data.signResult === 1) {
            gain = (r.data.award && r.data.award.amount) || 0;
            days = r.data.continuousDays || days;
            lines.push(`✅ 每日签到:+${gain} 里程`);
        } else {
            $.log(`[ERROR] 签到: ${JSON.stringify(r).slice(0, 300)}`);
            const why = !r ? "无响应" : r.message || `code=${r.code}`;
            saveStatus(r && isAuthFail(r) ? "cookie" : "fail", `签到失败:${why}`);
            $.msg($.name, "❌ 签到失败", `❌ 每日签到:${why}`);
            return;
        }
    }
    if (days) lines.push(`ℹ️ 连续签到:${days} 天`);

    const parts = [gain ? `+${gain} 里程` : "今日已签"];
    if (days) parts.push(`连签 ${days} 天`);
    const undone = [];
    const rp = parseJSON($.getdata(KEY_REPLAY)) || {};

    // 成长值:先查签到日历(连签天数),再领取成长值
    if (rp.calendar || rp.growth) {
        const cal = rp.calendar && (await replay("calendar", rp.calendar));
        const got = rp.growth && (await replay("growth", rp.growth));
        const cd = cal && String(cal.code) === "1" && cal.data;
        const gv = got && String(got.code) === "1" && got.data ? got.data.growth_value || 0 : null;
        // 是否签上只看签到日历:领取接口没签到也会返回成功、领到 0
        if (cd && cd.today_signed && gv !== null) {
            lines.push(`✅ 成长值签到:已签 连签 ${cd.continuity_days} 天 · ${gv ? `领取 +${gv}` : "没有可领的"}`);
        } else {
            const why = cd ? (cd.today_signed ? "已签,成长值没领到" : "今天没签上") : !rp.calendar ? "没抓到签到日历" : cal ? `请求已过期 code=${cal.code}` : "无响应";
            lines.push(`❌ 成长值签到:${why},打开一次 App 点「我的」头像旁的会员等级`);
            undone.push(`成长值签到(${why})`);
        }
        if (gv) parts.push(`成长值 +${gv}`);
    } else {
        lines.push("ℹ️ 成长值签到:未抓取,打开 App 点「我的」头像旁的会员等级即可");
    }

    // 里程余额
    let mileage;
    if (rp.card) {
        const card = await replay("card", rp.card);
        const d = card && String(card.code) === "1" && card.data;
        if (d) {
            mileage = d.mileage;
            lines.push(`${d.memberTitle || "会员"} · 里程 ${d.mileage}`);
        } else {
            lines.push("⚠️ 里程余额:请求已过期,进一次打车「福利中心」重新抓取");
        }
    }

    if (undone.length) parts.push(`没完成:${undone.join("、")}`);
    saveStatus(undone.length ? "fail" : "ok", parts.join(" · "), mileage); // 有一项没签上就算失败,签到战报才会提醒
    $.msg($.name, undone.length ? "⚠️ 部分没完成" : gain ? "✅ 签到成功" : "✨ 今日已签到", lines.join("\n"));
}

// 原样重发存下的 App 请求
function replay(name, r) {
    return new Promise((resolve) => {
        $[r.method === "GET" ? "get" : "post"]({ url: r.url, headers: r.headers, body: r.body }, (err, resp, res) => {
            if (err) {
                $.log(`[ERROR] 重放 ${name} ${err}`);
                return resolve(null);
            }
            debug(`重放 ${name} → ${String(res).slice(0, 500)}`);
            const j = parseJSON(res);
            if (!j || String(j.code) !== "1") $.log(`[ERROR] 重放 ${name}: ${String(res).slice(0, 300)}`);
            resolve(j);
        });
    });
}

// 登录失效时返回 code 14「Not login.」
function isAuthFail(r) {
    return String(r.code) === "14";
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
// 调打车页 H5 接口:每次随机一个 16 位 key,RSA 加密后放 xck,参数和请求体用它 XXTEA 加密
function api(ck, path, extra) {
    const key = Array.from({ length: 16 }, () => KEY_CHARS[Math.floor(Math.random() * KEY_CHARS.length)]).join("");
    const sign = md5Hex(CHANNEL + SALT).toUpperCase();
    const query = form({ adiu: ck.adiu, node: NODE, env: "prod", xck_channel: "default", xck: encodeURIComponent(rsaEncrypt(key)), in: encodeURIComponent(xxtea(form({ channel: CHANNEL, sign }), key)) });
    const data = Object.assign({}, extra, {
        bizVersion: "080700", h5version: "8.87.10", platform: "ios", tid: ck.adiu, eId: "", adiu: ck.adiu, diu: ck.adiu, imei: ck.adiu, idfa: ck.adiu,
        enterprise: "0", ts: Date.now(), uid: ck.userId, userId: ck.userId, channel: CHANNEL, dip: "20020", adCode: "", actID: ACT_ID, node: NODE, sign,
    });
    const req = {
        url: `${API}${path}?${query}`,
        headers: { "content-type": "application/x-www-form-urlencoded", "user-agent": UA, "sessionid": ck.sessionid, "cookie": `sessionid=${ck.sessionid}`, "origin": "https://dache.amap.com", "referer": "https://dache.amap.com/" },
        body: `in=${encodeURIComponent(xxtea(form(data), key))}`,
    };
    return new Promise((resolve) => {
        $.post(req, (err, resp, res) => {
            if (err) {
                $.log(`[ERROR] ${path} ${err}`);
                return resolve(null);
            }
            debug(`${path} → ${String(res).slice(0, 500)}`);
            const j = parseJSON(res);
            if (!j) $.log(`[ERROR] ${path} 响应不是 JSON: ${String(res).slice(0, 300)}`);
            resolve(j || { message: `HTTP ${resp && resp.statusCode} ${String(res).slice(0, 100)}` });
        });
    });
}
// 键按字母排序拼成 a=b&c=d
function form(o) {
    return Object.keys(o).sort().map((k) => `${k}=${o[k]}`).join("&");
}
// 今天的北京日期,格式和签到列表一致:12月09日
function todayCN() {
    const d = day(Date.now());
    return `${d.slice(5, 7)}月${d.slice(8, 10)}日`;
}
// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, mileage) {
    msg = String(msg).slice(0, 100);
    const rec = { s, msg };
    if (mileage !== undefined && mileage !== null) rec.asset = `里程 ${mileage}`;
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字,只合并本次的资产等信息
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const old = parseJSON($.getdata(STATUS_KEY));
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport(STATUS_KEY, keep ? keepReward(keep, rec) : rec, { name: "高德地图", author: "MaYIHEI", run: "http://1.1.1.1/checkin/amap", open: "https://apps.apple.com/app/id461703208" });
}
// 保留当天带奖励的旧记录(状态、奖励文字、时间),合并本次的其他字段;本次没有的沿用旧值
function keepReward(old, rec) {
    const out = { s: old.s, msg: old.msg, t: old.t, asset: old.asset, exp: old.exp };
    for (const k in rec) if (rec[k] !== undefined && k !== "s" && k !== "msg") out[k] = rec[k];
    return out;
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
// 调试日志:BoxJS 设 amap_debug=true 才打印接口原始响应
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

// ============ 纯 JS 加密(XXTEA + RSA PKCS#1 v1.5 + MD5 + base64;Loon 等环境没有 crypto)============
const KEY_CHARS = "ABCDEFGHJKMNPQRSTWXYZabcdefhijkmnprstwxyz2345678";
const B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
function utf8Bytes(s) {
    const out = [];
    for (const ch of unescape(encodeURIComponent(s))) out.push(ch.charCodeAt(0));
    return out;
}
function b64enc(bytes) {
    let s = "";
    for (let i = 0; i < bytes.length; i += 3) {
        const n = (bytes[i] << 16) | ((bytes[i + 1] || 0) << 8) | (bytes[i + 2] || 0);
        s += B64[(n >> 18) & 63] + B64[(n >> 12) & 63] + (i + 1 < bytes.length ? B64[(n >> 6) & 63] : "=") + (i + 2 < bytes.length ? B64[n & 63] : "=");
    }
    return s;
}
// 字节 → 32 位小端字数组;末尾按 4 字节补齐,补的字节值 = 补了几个
function toWords(bytes) {
    const pad = 4 - (bytes.length % 4);
    const v = [];
    for (let i = 0; i < Math.floor(bytes.length / 4) + 1; i++) v[i] = ((pad << 24) | (pad << 16) | (pad << 8) | pad) >>> 0;
    for (let i = 0; i < bytes.length; i++) {
        v[i >> 2] = (v[i >> 2] & ~(255 << ((i & 3) << 3))) >>> 0;
        v[i >> 2] = (v[i >> 2] | (bytes[i] << ((i & 3) << 3))) >>> 0;
    }
    return v;
}
// XXTEA 加密后 base64;明文和密钥都在 UTF-8 末尾多带一个 0 字节(和页面里的实现一致)
function xxtea(text, key) {
    const v = toWords(utf8Bytes(text).concat(0));
    const kb = utf8Bytes(key).concat(0);
    while (kb.length < 16) kb.push(0);
    const k = toWords(kb);
    const n = v.length, D = 0x9e3779b9;
    let z = v[n - 1], y, sum = 0;
    for (let q = Math.floor(6 + 52 / n); q > 0; q--) {
        sum = (sum + D) >>> 0;
        const e = (sum >>> 2) & 3;
        for (let p = 0; p < n; p++) {
            y = v[(p + 1) % n];
            const mx = ((((z >>> 5) ^ (y << 2)) + ((y >>> 3) ^ (z << 4))) ^ ((sum ^ y) + (k[(p & 3) ^ e] ^ z))) >>> 0;
            z = v[p] = (v[p] + mx) >>> 0;
        }
    }
    const out = [];
    for (let i = 0; i < n * 4; i++) out.push((v[i >> 2] >>> ((i & 3) << 3)) & 255);
    return b64enc(out);
}
// RSA-1024 公钥加密(PKCS#1 v1.5 随机填充)→ base64
function rsaEncrypt(msg) {
    const k = 128, m = utf8Bytes(msg);
    const block = [0x00, 0x02];
    for (let i = 0; i < k - 3 - m.length; i++) block.push(1 + Math.floor(Math.random() * 255));
    block.push(0x00, ...m);
    let x = 0n;
    for (const b of block) x = (x << 8n) | BigInt(b);
    let r = 1n, base = x % RSA_N, e = RSA_E;
    while (e > 0n) {
        if (e & 1n) r = (r * base) % RSA_N;
        e >>= 1n;
        base = (base * base) % RSA_N;
    }
    let hex = r.toString(16).padStart(k * 2, "0");
    const out = [];
    for (let i = 0; i < hex.length; i += 2) out.push(parseInt(hex.substr(i, 2), 16));
    return b64enc(out);
}
function md5Hex(str) {
    const rol = (n, c) => (n << c) | (n >>> (32 - c));
    const s = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
        5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
        4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
        6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21];
    const K = [];
    for (let i = 0; i < 64; i++) K[i] = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
    let a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
    const m = utf8Bytes(str);
    const origLen = m.length;
    m.push(0x80);
    while (m.length % 64 !== 56) m.push(0);
    const bitLen = origLen * 8;
    for (let i = 0; i < 8; i++) m.push(Math.floor(bitLen / Math.pow(2, 8 * i)) & 0xff);
    for (let off = 0; off < m.length; off += 64) {
        const M = [];
        for (let i = 0; i < 16; i++)
            M[i] = (m[off + i * 4]) | (m[off + i * 4 + 1] << 8) | (m[off + i * 4 + 2] << 16) | (m[off + i * 4 + 3] << 24);
        let A = a0, B = b0, C = c0, D = d0;
        for (let i = 0; i < 64; i++) {
            let F, g;
            if (i < 16) { F = (B & C) | (~B & D); g = i; }
            else if (i < 32) { F = (D & B) | (~D & C); g = (5 * i + 1) % 16; }
            else if (i < 48) { F = B ^ C ^ D; g = (3 * i + 5) % 16; }
            else { F = C ^ (B | ~D); g = (7 * i) % 16; }
            F = (F + A + K[i] + M[g]) >>> 0;
            A = D; D = C; C = B;
            B = (B + rol(F, s[i])) >>> 0;
        }
        a0 = (a0 + A) >>> 0; b0 = (b0 + B) >>> 0; c0 = (c0 + C) >>> 0; d0 = (d0 + D) >>> 0;
    }
    const hexLE = (n) => { let h = ""; for (let i = 0; i < 4; i++) h += ((n >>> (i * 8)) & 0xff).toString(16).padStart(2, "0"); return h; };
    return hexLE(a0) + hexLE(b0) + hexLE(c0) + hexLE(d0);
}

// ─── 入口(放在最后:加密常量要先初始化)──────────────────────────────────────
if (typeof $response !== "undefined") {
    getCookie();
    $.done({});
} else if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    saveReplay();
    $.done({});
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", KEY_COOKIE);
            $.setdata("", KEY_REPLAY);
            $.setdata("false", CLEAR_KEY);
            $.msg($.name, "", "✅ Cookie 已清除,请重新抓取");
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

function script_ikang_ikang() {
/**
 * 爱康 · 爱康 App 会员中心每日签到 + 浏览积分商城任务(积分)
 *
 * 抓取:打开爱康 App →「我的」页,自动抓登录 Cookie
 * 签到:cron 每天自动签到、做浏览任务
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = ikapp.health.ikang.com
 * [Script]
 * request if ${url} ~= /^https:\/\/ikapp\.health\.ikang\.com\/api\/app\/member\//i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js") with tag="爱康 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/ikang.png"
 * cron "20 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js") with tag="爱康签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/ikang.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% ikapp.health.ikang.com
 * [Script]
 * 爱康 Cookie = type=http-request,pattern=^https:\/\/ikapp\.health\.ikang\.com\/api\/app\/member\/,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/ikang.png
 * 爱康签到 = type=cron,cronexp=20 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/ikang.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = ikapp.health.ikang.com
 * [rewrite_local]
 * ^https:\/\/ikapp\.health\.ikang\.com\/api\/app\/member\/ url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js
 * [task_local]
 * 20 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js, tag=爱康签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/ikang.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 爱康签到
 *       cron: '20 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "ikapp.health.ikang.com"
 *   script:
 *     - match: ^https:\/\/ikapp\.health\.ikang\.com\/api\/app\/member\/
 *       name: 爱康 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   爱康签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/ikang/ikang.js
 *     interval: 86400
 */

const $ = new Env("爱康");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 ikang_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("ikang_detail"), st = get("ikang_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "ikang_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/ikang 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("ikang_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r4"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const KEY_TOKEN = "ikang_token";
const CLEAR_KEY = "ikang_clear";
const DEBUG_KEY = "ikang_debug";
const STATUS_KEY = "ikang_status";
const APP = "https://ikapp.health.ikang.com";
const VIP = "https://vipmember.ikang.com";
const VIP_HEADERS = {
    "accept": "application/json, text/plain, */*",
    "origin": VIP,
    "referer": `${VIP}/`,
    "accept-language": "zh-CN,zh-Hans;q=0.9",
    "user-agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148;ikangiOS/ikang/9.3.1",
};
const RECAPTURE = "ℹ️ 重新抓取:打开爱康 App →「我的」页";

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", KEY_TOKEN);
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
    // 「我的」页一进会连发好几个请求,凭据没变就不重复通知
    if ($.getdata(KEY_TOKEN) === token) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    $.setdata(token, KEY_TOKEN);
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    $.msg($.name, "✅ 爱康 Cookie 获取成功", `token: ${mask(token)}`);
    $.setdata(String(Date.now()), "ikang_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
}

// ─── 签到 / 浏览任务 ─────────────────────────────────────────────────────────
async function main() {
    const token = $.getdata(KEY_TOKEN);
    if (!token) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则，打开爱康 App →「我的」页");
        return;
    }

    // 1. 用 App 登录态换会员中心登录态(和 App 里点进会员中心一样)
    const link = await request("GET", `${APP}/api/app/member/getMemberLink?routeParam=/`, { token, clienttype: "iOS", appversion: "9.3.1", comefrom: "37", "user-agent": "Leaf/9.3.1 (iPhone; iOS 18.7; Scale/3.00)" });
    if (link && link.code === 3) return cookieFailed();
    const data = link && link.code === 1 && (String(link.results || "").match(/secretData=([0-9A-Fa-f]+)/) || [])[1];
    if (!data) return failed("进入会员中心失败", link);
    const login = await request("POST", `${VIP}/api/v1/member/login/app/free?data=${data}`);
    const xToken = login && login.code === 1 && login.data && login.data.token;
    if (!xToken) return failed("会员中心登录失败", login);

    const lines = [];
    let gained = 0;

    // 2. 每日签到:先查今天签没签
    const detail = await vip(xToken, "GET", "/api/v1/taskInfo/reward/sign/detail");
    if (!detail || detail.code !== 1 || !detail.data) return failed("查询签到状态失败", detail);
    let signedNow = false;
    let days = Number(detail.data.signDays) || 0;
    if (detail.data.signIn) {
        lines.push(`✅ 每日签到:今日已签${days ? `(本周期第 ${days} 天)` : ""}`);
    } else {
        const s = await vip(xToken, "POST", "/api/v1/taskInfo/reward/sign");
        if (!s || s.code !== 1) return failed("签到失败", s);
        signedNow = true;
        gained += Number(s.data) || 0;
        days += 1;
        lines.push(`✅ 每日签到:+${s.data} 积分(本周期第 ${days} 天)`);
    }

    // 3. 浏览积分商城任务(type 3):没完成才领
    const tasks = await vip(xToken, "GET", "/api/v1/basic/taskInfo/content/list");
    const browse = tasks && tasks.code === 1 && Array.isArray(tasks.data) ? tasks.data.find((t) => t.type === 3) : null;
    if (!browse) {
        $.log(`[WARN] 任务列表里没有浏览任务: ${JSON.stringify(tasks).slice(0, 300)}`);
    } else if (browse.complete) {
        lines.push("✅ 浏览任务:今日已完成");
    } else {
        const b = await vip(xToken, "POST", "/api/v1/taskInfo/reward/browse");
        if (b && b.code === 1) {
            gained += Number(b.data) || 0;
            lines.push(`✅ 浏览任务:+${b.data} 积分`);
        } else {
            $.log(`[WARN] 浏览任务失败: ${JSON.stringify(b).slice(0, 300)}`);
            lines.push(`⚠️ 浏览任务:${(b && b.message) || "请求无响应"}`);
        }
    }

    // 4. 积分余额
    const info = await vip(xToken, "GET", "/api/v1/member/info/basic");
    const points = info && info.code === 1 && info.data ? info.data.integralValue : undefined;
    const asset = points !== undefined ? `积分 ${points}` : undefined;
    saveStatus("ok", gained ? `今日 +${gained} 积分` : "今日已签到", asset);

    if (asset) lines.push(asset);
    $.msg($.name, signedNow ? "✅ 签到成功" : "✨ 今日已签到", lines.join("\n"));
}

// 登录失效:App 接口回 code 3「用户未登录或登陆已过期」
function cookieFailed() {
    saveStatus("cookie", "登录已失效");
    $.msg($.name, "🚫 Cookie 已失效", `❌ 登录:已失效\n${RECAPTURE}`);
}

function failed(what, r) {
    $.log(`[ERROR] ${what}: ${JSON.stringify(r).slice(0, 300)}`);
    const m = (r ? `${what} ${r.message || `code=${r.code}`}` : `${what}:请求无响应`).slice(0, 40);
    saveStatus("fail", m);
    $.msg($.name, "❌ 签到失败", `❌ ${m}`);
}

// ─── 工具函数 ────────────────────────────────────────────────────────────────
function vip(xToken, method, path) {
    return request(method, `${VIP}${path}`, { "x-token": xToken });
}

function request(method, url, headers = {}) {
    const opts = { url, headers: Object.assign({}, VIP_HEADERS, headers) };
    if (method === "POST") opts.body = "";
    return new Promise((resolve) => {
        (method === "POST" ? $.post : $.get)(opts, (err, resp, data) => {
            const path = url.replace(/^https:\/\/[^/]+/, "").split("?")[0];
            if (err) {
                $.log(`[ERROR] ${path} ${err}`);
                return resolve(null);
            }
            debug(`${path} → ${String(data).slice(0, 500)}`);
            const j = parseJSON(data);
            if (!j) $.log(`[ERROR] ${path} 响应不是 JSON: ${String(data).slice(0, 300)}`);
            resolve(j || { message: `HTTP ${resp && resp.statusCode} ${String(data).slice(0, 100)}` });
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    const rec = { s, msg: String(msg).slice(0, 100) };
    if (asset) rec.asset = asset;
    checkinReport(STATUS_KEY, rec, { name: "爱康", author: "MaYIHEI", run: "http://1.1.1.1/checkin/ikang", open: "https://apps.apple.com/app/id1135398319" });
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

function mask(s) {
    if (!s || s.length < 12) return "***";
    return s.slice(0, 6) + "..." + s.slice(-4);
}

// 调试日志:BoxJS 设 ikang_debug=true 才打印接口原始响应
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

function script_smzdm_smzdm() {
/**
 * 什么值得买 · 什么值得买 App 每日签到(积分)
 *
 * 抓取:打开什么值得买 App(首页即可),自动抓登录 Cookie
 * 签到:cron 每天自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = user-api.smzdm.com
 * [Script]
 * request if ${url} ~= /^https:\/\/user-api\.smzdm\.com\/(info\/core|checkin)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js") with tag="什么值得买 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/smzdm.png"
 * cron "25 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js") with tag="什么值得买签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/smzdm.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% user-api.smzdm.com
 * [Script]
 * 什么值得买 Cookie = type=http-request,pattern=^https:\/\/user-api\.smzdm\.com\/(info\/core|checkin),requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/smzdm.png
 * 什么值得买签到 = type=cron,cronexp=25 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/smzdm.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = user-api.smzdm.com
 * [rewrite_local]
 * ^https:\/\/user-api\.smzdm\.com\/(info\/core|checkin) url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js
 * [task_local]
 * 25 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js, tag=什么值得买签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/smzdm.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 什么值得买签到
 *       cron: '25 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "user-api.smzdm.com"
 *   script:
 *     - match: ^https:\/\/user-api\.smzdm\.com\/(info\/core|checkin)
 *       name: 什么值得买 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   什么值得买签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/smzdm/smzdm.js
 *     interval: 86400
 */

const $ = new Env("什么值得买");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 smzdm_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("smzdm_detail"), st = get("smzdm_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "smzdm_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/smzdm 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("smzdm_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r4"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const KEY_COOKIE = "smzdm_cookie";
const CLEAR_KEY = "smzdm_clear";
const DEBUG_KEY = "smzdm_debug";
const STATUS_KEY = "smzdm_status";
const API = "https://user-api.smzdm.com";
const SIGN_KEY = "zok5JtAq3$QixaA%mncn*jGWlEpSL3E1";
const VERSION = "11.2.7";
const UA = `smzdm ${VERSION} rv:175.2 (iPhone 14 Pro Max; iOS 27.0.1; zh_CN)/iphone_smzdmapp/${VERSION}`;
const RECAPTURE = "ℹ️ 重新抓取:打开什么值得买 App(首页即可)";

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    getCookie();
    $.done();
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", KEY_COOKIE);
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
    // Loon HTTP/2 可能把多条 cookie 头合并成数组或逗号串,统一拼成一串再找 sess
    const raw = Object.keys(h).filter((k) => k.toLowerCase() === "cookie").map((k) => [].concat(h[k]).join("; ")).join("; ");
    const sess = (raw.match(/(?:^|[;,]\s*)sess=([^;,]+)/) || [])[1];
    if (!sess) {
        $.log("[WARN] Cookie 里没有 sess(未登录?),跳过");
        return;
    }
    // 打开 App 会连发好几个请求,凭据没变就不重复通知
    if ($.getdata(KEY_COOKIE) === sess) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    $.setdata(sess, KEY_COOKIE);
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    $.msg($.name, "✅ 什么值得买 Cookie 获取成功", `sess: ${mask(sess)}`);
    $.setdata(String(Date.now()), "smzdm_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
}

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const sess = $.getdata(KEY_COOKIE);
    if (!sess) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则，打开什么值得买 App(首页即可)");
        return;
    }

    let r = await api(sess, "/checkin");
    // 服务端偶尔回 -1「主页君较忙，请3秒后再试」,按提示等 3 秒再试一次
    if (r && String(r.error_code) === "-1") {
        $.log(`[WARN] ${r.error_msg},3 秒后重试`);
        await new Promise((ok) => setTimeout(ok, 3000));
        r = await api(sess, "/checkin");
    }
    if (r && String(r.error_code) === "11111") return cookieFailed();
    if (!r || String(r.error_code) !== "0" || !r.data) return failed("签到失败", r);

    const d = r.data;
    const signedNow = String(d.is_signed_today) !== "1"; // 这次请求前今天还没签
    const lines = [];
    const days = Number(d.daily_num) || 0;
    lines.push(`✅ 每日签到:${signedNow ? r.error_msg || "签到成功" : "今日已签"}${days ? `(连签 ${days} 天)` : ""}`);

    // 积分余额
    const info = await api(sess, "/info/core");
    const meta = info && String(info.error_code) === "0" && info.data && info.data.meta;
    const asset = meta ? `积分 ${meta.cpoints} · 经验 ${meta.cexperience}` : undefined;
    if (!meta) $.log(`[WARN] 查询积分失败: ${JSON.stringify(info).slice(0, 300)}`);

    const gain = signedNow && (String(r.error_msg).match(/\+\d+积分/) || [])[0];
    saveStatus("ok", gain ? `今日 ${gain}` : "今日已签到", asset);
    if (asset) lines.push(asset);
    $.msg($.name, signedNow ? "✅ 签到成功" : "✨ 今日已签到", lines.join("\n"));
}

// 登录失效:接口回 11111「请先登录」
function cookieFailed() {
    saveStatus("cookie", "登录已失效");
    $.msg($.name, "🚫 Cookie 已失效", `❌ 登录:已失效\n${RECAPTURE}`);
}

function failed(what, r) {
    $.log(`[ERROR] ${what}: ${JSON.stringify(r).slice(0, 300)}`);
    const m = (r ? `${what} ${r.error_msg || `code=${r.error_code}`}` : `${what}:请求无响应`).slice(0, 40);
    saveStatus("fail", m);
    $.msg($.name, "❌ 签到失败", `❌ ${m}`);
}

// ─── 工具函数 ────────────────────────────────────────────────────────────────
// App 接口:表单参数按 key 排序拼接 + &key=<盐> 取 md5 大写作 sign
function api(sess, path, extra = {}) {
    const p = Object.assign({ basic_v: "0", f: "iphone", time: String(Math.floor(Date.now() / 1000) * 1000), v: VERSION, weixin: "1", zhuanzai_ab: "a" }, extra);
    const base = Object.keys(p).sort().filter((k) => p[k] !== "").map((k) => `${k}=${p[k]}`).join("&");
    p.sign = md5(`${base}&key=${SIGN_KEY}`).toUpperCase();
    const body = Object.keys(p).map((k) => `${k}=${encodeURIComponent(p[k])}`).join("&");
    const opts = { url: `${API}${path}`, headers: { "Content-Type": "application/x-www-form-urlencoded", "User-Agent": UA, Cookie: `sess=${sess}` }, body };
    return new Promise((resolve) => {
        $.post(opts, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${path} ${err}`);
                return resolve(null);
            }
            debug(`${path} → ${String(data).slice(0, 500)}`);
            const j = parseJSON(data);
            if (!j) $.log(`[ERROR] ${path} 响应不是 JSON: ${String(data).slice(0, 300)}`);
            resolve(j || { error_msg: `HTTP ${resp && resp.statusCode} ${String(data).slice(0, 100)}` });
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    const rec = { s, msg: String(msg).slice(0, 100) };
    if (asset) rec.asset = asset;
    checkinReport(STATUS_KEY, rec, { name: "什么值得买", author: "MaYIHEI", run: "http://1.1.1.1/checkin/smzdm", open: "https://apps.apple.com/app/id518213356" });
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

function mask(s) {
    if (!s || s.length < 12) return "***";
    return s.slice(0, 6) + "..." + s.slice(-4);
}

// 调试日志:BoxJS 设 smzdm_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata(DEBUG_KEY) || "false") !== "true") return;
    $.log(`[DEBUG] ${content}`);
}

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

function script_unicom_unicom() {
/**
 * 中国联通 · 中国联通 APP 每日签到(话费红包),抓到的 Cookie 也给 Scripting 移动组件查话费流量
 *
 * 抓取:先划掉后台的「中国联通」APP 再重新打开,APP 自动登录时抓 Cookie;多个号码用 APP 切换账号各抓一次
 * 签到:cron 每天自动签到,顺带做浏览任务、领月签奖励,多个号码依次签
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = m.client.10010.com, loginxhm.10010.com, loginxx.10010.com
 * [Script]
 * request if ${url} ~= /^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js") with tag="中国联通 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png", requires_body=true
 * response if ${url} ~= /^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js") with tag="中国联通 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png", requires_body=true
 * request if ${url} ~= /^https:\/\/m\.client\.10010\.com\/mobileserviceimportant\/home\/queryUserInfoSeven/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js") with tag="中国联通 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png"
 * cron "30 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js") with tag="中国联通签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% m.client.10010.com, loginxhm.10010.com, loginxx.10010.com
 * [Script]
 * 中国联通 Cookie = type=http-request,pattern=^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png
 * 中国联通 Cookie 2 = type=http-response,pattern=^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm,requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png
 * 中国联通 Cookie 3 = type=http-request,pattern=^https:\/\/m\.client\.10010\.com\/mobileserviceimportant\/home\/queryUserInfoSeven,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png
 * 中国联通签到 = type=cron,cronexp=30 9 * * *,timeout=120,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = m.client.10010.com, loginxhm.10010.com, loginxx.10010.com
 * [rewrite_local]
 * ^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js
 * ^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm url script-response-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js
 * ^https:\/\/m\.client\.10010\.com\/mobileserviceimportant\/home\/queryUserInfoSeven url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js
 * [task_local]
 * 30 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js, tag=中国联通签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/unicom.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 中国联通签到
 *       cron: '30 9 * * *'
 *       timeout: 120
 * http:
 *   mitm:
 *     - "m.client.10010.com"
 *     - "loginxhm.10010.com"
 *     - "loginxx.10010.com"
 *   script:
 *     - match: ^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm
 *       name: 中国联通 Cookie
 *       type: request
 *       require-body: true
 *     - match: ^https:\/\/(m\.client|loginxhm|loginxx)\.10010\.com\/mobileService\/(onLine|radomLogin)\.htm
 *       name: 中国联通 Cookie
 *       type: response
 *       require-body: true
 *     - match: ^https:\/\/m\.client\.10010\.com\/mobileserviceimportant\/home\/queryUserInfoSeven
 *       name: 中国联通 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   中国联通 Cookie:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js
 *     interval: 86400
 *   中国联通签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/app/unicom/unicom.js
 *     interval: 86400
 */

const $ = new Env("中国联通");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 unicom_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("unicom_detail"), st = get("unicom_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "unicom_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/unicom 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("unicom_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r7"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const KEY_LOGIN = "unicom_login"; // [{ appId, token, cookie }],Scripting 移动组件从 BoxJS 导入
const KEY_REQ = "unicom_login_req"; // 请求阶段暂存的 appId / token_online,响应阶段配对用
const KEY_NOTIFY = "unicom_login_notify"; // { 手机号: 上次通知时间 },首页抓取 10 分钟内不重复通知
const CLEAR_KEY = "unicom_clear";
const DEBUG_KEY = "unicom_debug";
const STATUS_KEY = "unicom_status";
const RE_HOME = /\/mobileserviceimportant\/home\/queryUserInfoSeven/;
const ACT = "https://activity.10010.com/sixPalaceGridTurntableLottery";
const VERSION = "iphone_c@13.0200";
const APP_UA = `ChinaUnicom4.x/13.2 (com.chinaunicom.mobilebusiness; iOS 18.0) Alamofire/4.7.3 unicom{version:${VERSION}}`;
const WEB_UA = `Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)  unicom{version:${VERSION}};ltst;OSVersion/27.0.1`;
const RECAPTURE = "ℹ️ 重新抓取:划掉中国联通 APP 再重新打开";

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    try {
        if (typeof $response !== "undefined") onLogin();
        else RE_HOME.test($request.url) ? onHome() : onLoginRequest();
    } catch (e) {
        $.log("[ERROR] 抓取失败: " + e);
    }
    $.done({});
} else {
    (async () => {
        if (JSON.parse($.getdata(CLEAR_KEY) || "false")) {
            $.setdata("", KEY_LOGIN);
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

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const list = loadList().filter((it) => it && it.cookie);
    if (!list.length) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则,划掉中国联通 APP 再重新打开");
        return;
    }
    const results = [];
    for (const item of list) results.push(await signOne(item));
    if (results.some((r) => r.renewed)) $.setdata(JSON.stringify(list), KEY_LOGIN);

    const multi = results.length > 1;
    const body = results.map((r) => (multi ? [`📱 ${r.phone}`, ...r.lines] : r.lines).join("\n")).join("\n\n");
    const bad = results.filter((r) => r.state !== "ok");
    const signedNow = results.some((r) => r.signedNow);
    const gain = results.map((r) => r.gain).filter(Boolean);
    const asset = results.filter((r) => r.asset).map((r) => (multi ? `${r.phone} ${r.asset}` : r.asset)).join(";");
    if (!bad.length) saveStatus("ok", signedNow ? `今日 ${gain.join(" ") || "签到成功"}` : "今日已签到", asset);
    else if (bad.some((r) => r.state === "cookie")) saveStatus("cookie", multi ? `${bad.map((r) => r.phone).join("、")} 登录已失效` : "登录已失效", asset);
    else saveStatus("fail", bad[0].error, asset);

    const title = bad.length ? (bad.some((r) => r.state === "cookie") ? "🚫 Cookie 已失效" : "❌ 签到失败") : signedNow ? "✅ 签到成功" : "✨ 今日已签到";
    $.msg($.name, title, body + (bad.some((r) => r.state === "cookie") ? `\n${RECAPTURE}` : ""));
}

// 单个号码:查签到状态(顺带验 Cookie,失效时用 token_online 续登一次)→ 签到 → 浏览任务 → 月签奖励 → 余额
async function signOne(item) {
    const phone = mask(cookieValue(item.cookie, "c_mobile") || "未知号码");
    const imei = cookieValue(item.cookie, "d_deviceCode");
    const out = { phone, lines: [], state: "ok" };
    const contPath = `/signin/getContinuous?taskId=&channel=shouye&imei=${encodeURIComponent(imei)}`;

    let cont = await act(item, "GET", contPath);
    if (!isOk(cont)) {
        $.log(`[WARN] ${phone} 查签到状态失败,尝试续登: ${JSON.stringify(cont).slice(0, 200)}`);
        if (!(await relogin(item))) {
            out.state = "cookie";
            out.lines.push("❌ 登录:已失效");
            return out;
        }
        out.renewed = true;
        cont = await act(item, "GET", contPath);
        if (!isOk(cont)) return fail(out, "查询签到状态失败", cont);
    }

    // 每日签到
    if (cont.data.todayIsSignIn === "y") {
        out.lines.push(`✅ 每日签到:今日已签(连签 ${cont.data.continueCount} 天)`);
    } else {
        const r = await act(item, "POST", "/signin/daySign", "shareCl=&shareCode=");
        const d = (r && r.data) || {};
        if (!isOk(r) || d.status !== "0000") return fail(out, `签到失败 ${d.statusDesc || (r && r.desc) || ""}`.trim(), r);
        out.signedNow = true;
        out.gain = d.redSignMessage || "";
        out.lines.push(`✅ 每日签到:${d.statusDesc || "签到成功"} ${out.gain}(连签 ${Number(cont.data.continueCount || 0) + 1} 天)`);
    }

    // 浏览任务:未完成(1)先完成再领,待领取(0)直接领
    const list = await act(item, "GET", "/task/taskList?type=2");
    const tasks = isOk(list) ? collectTasks(list.data) : [];
    if (!isOk(list)) $.log(`[WARN] ${phone} 任务列表失败: ${JSON.stringify(list).slice(0, 200)}`);
    let done = 0, sum = 0;
    for (const t of tasks) {
        if (t.taskType !== "5" || (t.taskState !== "1" && t.taskState !== "0")) continue;
        if (t.taskState === "1") {
            const c = await act(item, "GET", `/task/completeTask?taskId=${t.id}&orderId=&systemCode=QDQD`);
            if (!isOk(c)) {
                $.log(`[WARN] ${t.taskName} 完成失败: ${JSON.stringify(c).slice(0, 200)}`);
                continue;
            }
            await wait(1000);
        }
        const g = await act(item, "GET", `/task/getTaskReward?taskId=${t.id}`);
        const gd = (g && g.data) || {};
        if (isOk(g) && gd.code === "0000") {
            done++;
            sum += Number(gd.prizeCount) || 0;
            $.log(`[INFO] ${t.taskName} ${gd.prizeNameRed || gd.prizeCount || ""}`);
        } else {
            $.log(`[WARN] ${t.taskName} 领奖失败: ${JSON.stringify(g).slice(0, 200)}`);
        }
        await wait(1000);
    }
    if (done) out.lines.push(`✅ 浏览任务:完成 ${done} 个 +${sum.toFixed(2)}元`);

    // 月签有礼:可领(1)的领掉
    const month = await act(item, "GET", "/floor/getMonthSign");
    for (const t of (isOk(month) && month.data.taskList) || []) {
        if (t.taskStatus !== "1") continue;
        const g = await act(item, "GET", `/task/getTaskReward?taskId=${t.taskId}&taskType=30&id=${t.id}`);
        const gd = (g && g.data) || {};
        if (isOk(g) && gd.code === "0000") out.lines.push(`✅ 月签有礼:${t.taskName} ${gd.prizeNameRed || ""}`.trim());
        else $.log(`[WARN] 月签 ${t.taskName} 领取失败: ${JSON.stringify(g).slice(0, 200)}`);
    }

    // 余额:本月话费红包(act.10010.com)+ 积分
    const tel = await act(item, "POST", "https://act.10010.com/SigninApp/convert/getTelephone", "");
    const pts = await act(item, "GET", "/signin/getIntegral");
    const parts = [];
    if (tel && tel.status === "0000" && tel.data) parts.push(`本月话费红包 ${tel.data.telephone} 元`);
    if (isOk(pts)) parts.push(`积分 ${pts.data.integralTotal}`);
    if (parts.length) {
        out.asset = parts.join(" · ");
        out.lines.push(out.asset);
    }
    return out;
}

function fail(out, msg, r) {
    $.log(`[ERROR] ${out.phone} ${msg}: ${JSON.stringify(r).slice(0, 300)}`);
    out.state = "fail";
    out.error = msg.slice(0, 40);
    out.lines.push(`❌ ${msg}`);
    return out;
}

// 任务列表 type=2:推荐/日常分组在 tagList[].taskDTOList,其余在 taskList,按 id 去重
function collectTasks(data) {
    const seen = {}, out = [];
    const all = [].concat(...((data && data.tagList) || []).map((g) => g.taskDTOList || []), (data && data.taskList) || []);
    for (const t of all) {
        if (!t || !t.id || seen[t.id]) continue;
        seen[t.id] = true;
        out.push(t);
    }
    return out;
}

// Cookie 失效时用 token_online 换一套新 Cookie;新 token 和 Cookie 写回 item,由 main 统一存回 BoxJS
async function relogin(item) {
    if (!item.appId || !item.token) {
        $.log("[WARN] 没有续登凭证(只抓到了首页 Cookie),无法续登");
        return false;
    }
    const body = `appId=${encodeURIComponent(item.appId)}&token_online=${encodeURIComponent(item.token)}&version=${VERSION}`;
    const res = await request("POST", { url: "https://m.client.10010.com/mobileService/onLine.htm", headers: { "User-Agent": APP_UA, Accept: "application/json", "Content-Type": "application/x-www-form-urlencoded" }, body });
    const j = res && parseJSON(res.data);
    if (!j || String(j.code) !== "0") {
        $.log(`[WARN] 续登失败: ${res ? String(res.data).slice(0, 200) : "无响应"}`);
        return false;
    }
    const cookie = mergeCookies(item.cookie, header(res.resp && res.resp.headers, "set-cookie"), true);
    if (!cookieValue(cookie, "ecs_token")) {
        $.log("[WARN] 续登响应里没有 ecs_token");
        return false;
    }
    item.cookie = cookie;
    item.token = str(j.token_online) || item.token;
    $.log("[INFO] 续登成功,已换新 Cookie");
    return true;
}

// 签到页接口:只认 Cookie;path 以 http 开头时用完整地址
async function act(item, method, path, body) {
    const url = /^https?:/.test(path) ? path : ACT + path;
    const headers = { "User-Agent": WEB_UA, Accept: "application/json, text/plain, */*", Origin: "https://img.client.10010.com", Referer: "https://img.client.10010.com/SigininApp/index.html?channel=shouye", Cookie: item.cookie };
    if (method === "POST") headers["Content-Type"] = "application/x-www-form-urlencoded";
    const res = await request(method, method === "POST" ? { url, headers, body: body || "" } : { url, headers });
    if (!res) return null;
    const name = url.split("?")[0].split("/").pop();
    debug(`${name} → ${String(res.data).slice(0, 500)}`);
    const j = parseJSON(res.data);
    if (!j) $.log(`[WARN] ${name} 响应不是 JSON: HTTP ${res.resp && res.resp.statusCode} ${String(res.data).slice(0, 100)}`);
    return j || { desc: `HTTP ${res.resp && res.resp.statusCode} ${String(res.data).slice(0, 60)}` };
}

function request(method, opts) {
    return new Promise((resolve) => {
        $.send(opts, method, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${opts.url.split("?")[0]} ${err}`);
                return resolve(null);
            }
            resolve({ resp, data });
        });
    });
}

function isOk(r) {
    return !!r && r.code === "0000" && !!r.data;
}

function loadList() {
    try {
        const list = JSON.parse($.getdata(KEY_LOGIN) || "[]");
        return Array.isArray(list) ? list : [];
    } catch (e) {
        return [];
    }
}

function wait(ms) {
    return new Promise((ok) => setTimeout(ok, ms));
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg, asset) {
    const rec = { s, msg: String(msg).slice(0, 100) };
    if (asset) rec.asset = asset;
    checkinReport(STATUS_KEY, rec, { name: "中国联通", author: "MaYIHEI", run: "http://1.1.1.1/checkin/unicom", open: "https://apps.apple.com/app/id416457422" });
}

// 调试日志:BoxJS 设 unicom_debug=true 才打印接口原始响应
function debug(content) {
    if (($.getdata(DEBUG_KEY) || "false") !== "true") return;
    $.log(`[DEBUG] ${content}`);
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────

// 登录请求:记下表单里的 appId / token_online(响应里不一定带 appId)
function onLoginRequest() {
    const body = $request.body || "";
    const appId = field(body, "appId");
    const token = field(body, "token_online");
    if (!appId && !token) return;
    $.setdata(JSON.stringify({ appId, token }), KEY_REQ);
}

// 登录响应:token_online 取响应体,appId 取同一次请求的;Cookie = 已存 + 请求带的 + 响应下发的
function onLogin() {
    let body;
    try {
        body = JSON.parse($response.body || "");
    } catch (e) {
        return skip("响应不是 JSON");
    }
    const data = body.data && typeof body.data === "object" ? body.data : {};
    const code = body.code === undefined ? "" : String(body.code);
    if (code && code !== "0" && code !== "0000") return skip(`登录未成功 code=${code}`);

    const setCookie = header($response.headers, "set-cookie");
    const reqCookie = requestCookie();
    let req = {};
    try {
        req = JSON.parse($.getdata(KEY_REQ) || "{}") || {};
    } catch (e) {}

    // desmobile 可能是密文,只认明文手机号
    const phone = [body.desmobile, data.desmobile, cookieValue(setCookie, "c_mobile"), cookieValue(reqCookie, "c_mobile")].map(str).find(isPhone);
    const token = str(body.token_online) || str(data.token_online) || str(req.token);
    const appId = str(body.appId) || str(data.appId) || str(req.appId);
    if (!phone || !token || !appId) {
        return skip(`缺字段:${[!phone && "手机号", !token && "token", !appId && "appId"].filter(Boolean).join("、")}`);
    }

    const r = save(phone, [[reqCookie], [setCookie, true]], { appId, token });
    if (r.error) return skip(r.error);
    $.setdata("", KEY_REQ);
    notify(phone, r);
}

// 首页查询:只更新 Cookie,不动 token;该号还没有 token 时先存 Cookie,等登录抓取补上
function onHome() {
    const reqCookie = requestCookie();
    const m = $request.url.match(/[?&]desmobiel=(\d{11})(?:&|$)/);
    const phone = [m && m[1], cookieValue(reqCookie, "c_mobile")].map(str).find(isPhone);
    if (!phone) return $.log("[WARN] 首页请求里没有手机号,跳过");

    const r = save(phone, [[reqCookie]], null);
    if (r.error) return $.log(`[WARN] ${r.error},跳过`);
    // 组件刷新也会请求首页:同号 10 分钟内只通知一次,已有完整凭证且 Cookie 没变就不通知
    if (Date.now() - lastNotify(phone) < 10 * 60 * 1000) return $.log(`[INFO] ${mask(phone)} 10 分钟内已通知过`);
    if (!r.item.token) {
        $.msg("中国联通", "✅ 中国联通 Cookie 获取成功", `ℹ️ 号码:${mask(phone)}\n⚠️ 已取 Cookie,划掉 APP 重开以获取自动续期凭证`);
        return lastNotify(phone, Date.now());
    }
    if (r.changed) notify(phone, r);
}

// 合并 Cookie 并存进 unicom_login;cred 为空时保留该号已有的 appId / token
function save(phone, sources, cred) {
    let list = [];
    try {
        list = JSON.parse($.getdata(KEY_LOGIN) || "[]");
        if (!Array.isArray(list)) list = [];
    } catch (e) {}
    const idx = list.findIndex((it) => it && cookieValue(it.cookie, "c_mobile") === phone);
    const old = idx >= 0 ? list[idx] : { appId: "", token: "", cookie: "" };

    // 换号时请求 Cookie 可能是旧号的,c_mobile 对不上就不用
    let cookie = old.cookie || "";
    for (const [src, isSet] of sources) {
        const mobile = cookieValue(src, "c_mobile");
        if (src && (!mobile || mobile === phone)) cookie = mergeCookies(cookie, src, isSet);
    }
    if (cookieValue(cookie, "c_mobile") !== phone) cookie = mergeCookies(cookie, `c_mobile=${phone}`);
    const lack = ["ecs_token", "ecs_acc"].filter((k) => !cookieValue(cookie, k));
    if (lack.length) return { error: `Cookie 里没有 ${lack.join("、")}` };

    const item = { appId: cred ? cred.appId : old.appId || "", token: cred ? cred.token : old.token || "", cookie };
    const changed = idx < 0 || item.cookie !== old.cookie || item.token !== old.token || item.appId !== old.appId;
    if (changed) {
        if (idx >= 0) list[idx] = item;
        else list.push(item);
        $.setdata(JSON.stringify(list), KEY_LOGIN);
    }
    if (cred && item.token && item.token !== old.token) $.setdata(String(Date.now()), "unicom_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
    $.log(`[INFO] ${mask(phone)} ${changed ? "已保存" : "未变"},共 ${list.length} 个号码`);
    return { item, changed, isNew: idx < 0, count: list.length };
}

function notify(phone, r) {
    $.msg("中国联通", "✅ 中国联通 Cookie 获取成功", `ℹ️ 号码:${mask(phone)}${r.isNew ? "(新增)" : "(已更新)"}\nℹ️ 已保存:${r.count} 个号码`);
    lastNotify(phone, Date.now());
}

function lastNotify(phone, t) {
    let map = {};
    try {
        map = JSON.parse($.getdata(KEY_NOTIFY) || "{}") || {};
    } catch (e) {}
    if (t === undefined) return Number(map[phone]) || 0;
    map[phone] = t;
    $.setdata(JSON.stringify(map), KEY_NOTIFY);
}

function skip(reason) {
    $.log(`[WARN] ${reason},跳过`);
    $.msg("中国联通", "⚠️ 中国联通 Cookie 未保存", `❌ ${reason}\nℹ️ 划掉 APP 重开再试;仍不行把 Loon 日志发给作者`);
}

// 请求头 Cookie;HTTP/2 多个 cookie 头可能被合成多行并带「cookie:」前缀
function requestCookie() {
    return header($request && $request.headers, "cookie").replace(/^\s*cookie:\s*/gim, "").replace(/\n/g, "; ");
}

function isPhone(p) {
    return /^1\d{10}$/.test(p);
}

function str(v) {
    return v === undefined || v === null ? "" : String(v).trim();
}

function mask(p) {
    return p.slice(0, 3) + "****" + p.slice(7);
}

// 表单或 JSON 请求体里取字段
function field(body, name) {
    try {
        const j = JSON.parse(body);
        if (j && typeof j === "object" && j[name] !== undefined) return str(j[name]);
    } catch (e) {}
    const m = String(body).match(new RegExp("(?:^|&)" + name + "=([^&]*)"));
    if (!m) return "";
    try {
        return decodeURIComponent(m[1].replace(/\+/g, " "));
    } catch (e) {
        return m[1];
    }
}

function header(headers, name) {
    for (const k in headers || {}) {
        if (k.toLowerCase() === name) {
            const v = headers[k];
            return Array.isArray(v) ? v.join(", ") : str(v);
        }
    }
    return "";
}

// Set-Cookie 可能合成一行,Expires 里也带逗号:只在「, 名字=」处切开,每段只留 name=value
function cookiePairs(s) {
    const out = [];
    for (const part of String(s || "").split(/[,;\n]\s*(?=[^;,=\s]+=)/)) {
        const pair = part.split(";")[0].trim();
        const i = pair.indexOf("=");
        if (i > 0) out.push([pair.slice(0, i).trim(), pair.slice(i + 1).trim()]);
    }
    return out;
}

function cookieValue(s, name) {
    const hit = cookiePairs(s).filter(([k]) => k === name).pop();
    return hit ? hit[1] : "";
}

// 旧 Cookie 按名字覆盖上新的,空值视为删除;isSet 时 add 是 Set-Cookie(每段只取第一个 name=value)
function mergeCookies(old, add, isSet) {
    const jar = {};
    for (const [k, v] of cookiePairs(old)) jar[k] = v;
    const pairs = isSet
        ? String(add || "").split(/,\s*(?=[^;,=\s]+=)/).map((line) => cookiePairs(line.split(";")[0])[0]).filter(Boolean)
        : cookiePairs(add);
    for (const [k, v] of pairs) {
        if (v) jar[k] = v;
        else delete jar[k];
    }
    return Object.keys(jar).map((k) => `${k}=${jar[k]}`).join("; ");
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
    this.done = (v = {}) => {
        if (typeof $done !== "undefined") $done(v);
    };
}
}

function script_ppmt_ppmt() {
/**
 * 泡泡玛特 · 微信小程序「泡泡玛特会员俱乐部」每日签到自动 +5 泡泡值
 *
 * 抓取:打开「泡泡玛特会员俱乐部」小程序 → 进「我的」页,触发接口自动抓 JWT
 * 签到:cron 定时自动签到
 *
 * @Author: @Sliverkiss
 * @Modifier: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = popvip.paquapp.com
 * [Script]
 * response if ${url} ~= /^https:\/\/popvip\.paquapp\.com\/miniapp\/v2\/(svip_lite\/user_info|wechat_message\/template_info)/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js") with tag="泡泡玛特 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/popmart.png", requires_body=true
 * cron "0 9 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js") with tag="泡泡玛特签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/popmart.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = popvip.paquapp.com
 * [Script]
 * 泡泡玛特 Cookie = type=http-response,pattern=^https:\/\/popvip\.paquapp\.com\/miniapp\/v2\/(svip_lite\/user_info|wechat_message\/template_info),requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/popmart.png
 * 泡泡玛特签到 = type=cron,cronexp=0 9 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/popmart.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = popvip.paquapp.com
 * [rewrite_local]
 * ^https:\/\/popvip\.paquapp\.com\/miniapp\/v2\/(svip_lite\/user_info|wechat_message\/template_info) url script-response-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js
 * [task_local]
 * 0 9 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js, tag=泡泡玛特签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/popmart.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 泡泡玛特签到
 *       cron: '0 9 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "popvip.paquapp.com"
 *   script:
 *     - match: ^https:\/\/popvip\.paquapp\.com\/miniapp\/v2\/(svip_lite\/user_info|wechat_message\/template_info)
 *       name: 泡泡玛特 Cookie
 *       type: response
 *       require-body: true
 * script-providers:
 *   泡泡玛特签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/ppmt/ppmt.js
 *     interval: 86400
 */
const $ = new Env("泡泡玛特");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 ppmt_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("ppmt_detail"), st = get("ppmt_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "ppmt_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/ppmt 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== 'undefined' && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { 'Content-Type': 'application/json; charset=utf-8' }, body: $.getdata('ppmt_status') || '{}' } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);
const ckName = "ppmt_data";
const userCookie = $.toObj($.isNode() ? process.env[ckName] : $.getdata(ckName)) || [];
$.userIdx = 0, $.userList = [], $.notifyMsg = [];
$.succCount = 0;
const notify = $.isNode() ? require('./sendNotify') : '';
$.is_debug = ($.isNode() ? process.env.IS_DEDUG : $.getdata('is_debug')) || 'false';

async function main() {
    for (let user of $.userList) {
        try {
            let signMsg = await user.signin() ?? "";
            if (user.ckStatus) {
                let userInfo = await user.getUserInfo() || {};
                const phoneStr = userInfo.phone || user.userName || '';
                DoubleLog(`用户: ${phone_num(phoneStr)}\n签到: ${signMsg}`);
                ($.okMsgs = $.okMsgs || []).push(signMsg);
                $.succCount++;
            } else {
                DoubleLog(`⛔️ 「${user.userName ?? `账号${user.index}`}」签到失败, 用户需要去登录`)
            }
        } catch (e) {
            $.log(`[${user.userName || user.index}][ERROR] ${e}`);
            DoubleLog(`⛔️ 账号 ${user.userName || user.index} 处理异常: ${e.message || e}`);
        }
    }
    const failed = $.userList.length - $.succCount;
    saveStatus(failed ? 'cookie' : 'ok', failed ? `${failed} 个账号签到失败,需要重新登录` : ($.okMsgs || []).join(' · ') || '签到成功');
    $.title = `共${$.userList.length}个账号,成功${$.succCount}个,失败${$.userList.length - 0 - $.succCount}个`
    await sendMsg($.notifyMsg.join("\n"), $.avatar ? { $media: $.avatar } : undefined);
}

class UserInfo {
    constructor(user) {
        this.index = ++$.userIdx;
        this.token = "" || user.token || user;          // openid (identity_code)
        this.jwt = user.jwt || "";                       // PopVip-Auth Bearer JWT (新增)
        this.userId = "" || user.userId;
        this.userName = user.userName;                   // phone
        this.avatar = user.avatar;
        this.ckStatus = true;
        this.baseUrl = `https://popvip.paquapp.com`;
        this.headers = {
            'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.73(0x18004921) NetType/WIFI Language/zh_CN',
            'Accept-Encoding': 'gzip,compress,br,deflate',
            'identity_code': this.token,
            'PopVip-Platform': '2',
            'charset': 'utf-8',
            'content-type': 'application/x-www-form-urlencoded;charset=utf-8',
            'Referer': 'https://servicewechat.com/wx9627eb7f4b1c69d5/835/page-frame.html'
        };
        // 如果有 JWT，加上 PopVip-Auth 头（新版鉴权）
        if (this.jwt) {
            this.headers['PopVip-Auth'] = `Bearer ${this.jwt}`;
        }
        this.fetch = async (o) => {
            try {
                if (typeof o === 'string') o = { url: o };
                if (o?.url?.startsWith("/") || o?.url?.startsWith(":")) o.url = this.baseUrl + o.url;
                const res = await Request({ ...o, headers: o.headers || this.headers, url: o.url })
                debug(res, o?.url?.replace(/\/+$/, '').substring(o?.url?.lastIndexOf('/') + 1));
                return res;
            } catch (e) {
                this.ckStatus = false;
                $.log(`[${this.userName || this.index}][ERROR] 请求发起失败!${e}\n`);
            }
        }
    }

    // 仅返回 phone(从 JWT 解),不再调用任何接口,因为通知里已不展示等级/泡泡值/积分
    async getUserInfo() {
        const jwtPayload = parseJWT(this.jwt) || {};
        return {
            phone: jwtPayload.phone || this.userName,
        };
    }

    // 签到 (接口暂未变,先维持不动观察)
    async signin() {
        try {
            const opts = {
                url: `/miniapp/v2/sign_in/everySignDay/`,
                params: { openid: this.token, ...getSign({ openid: this.token }) },
                type: "get",
            }
            let res = await this.fetch(opts);
            if (res?.code != 1) throw new Error(res?.msg || "登录过期");
            let signMsg = `${res?.msg || `${res?.data?.reward_desc}+${res?.data?.reward_val || 0}`}`;
            $.log(`[${this.userName || this.index}][INFO] 签到任务: ${signMsg}`);
            return signMsg;
        } catch (e) {
            this.ckStatus = false;
            $.log(`[${this.userName || this.index}][ERROR] ${e}\n`);
        }
    }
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
        try { old = JSON.parse($.getdata('ppmt_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('ppmt_status', keep ? keepReward(keep, { s, msg, exp: cookieExp() }) : { s, msg, exp: cookieExp() }, { name: '泡泡玛特', author: 'MaYIHEI', run: 'http://1.1.1.1/checkin/ppmt', open: 'weixin://' });
}

// 解析 JWT payload
function parseJWT(token) {
    try {
        if (!token) return null;
        const parts = token.split('.');
        if (parts.length !== 3) return null;
        // base64url -> base64
        let payload = parts[1].replace(/-/g, '+').replace(/_/g, '/');
        while (payload.length % 4) payload += '=';
        // 跨平台 base64 decode
        let decoded;
        if (typeof Buffer !== 'undefined') {
            decoded = Buffer.from(payload, 'base64').toString('utf-8');
        } else if (typeof $ !== 'undefined' && $.CryptoJS) {
            const wa = $.CryptoJS.enc.Base64.parse(payload);
            decoded = $.CryptoJS.enc.Utf8.stringify(wa);
        } else {
            // 降级: 简易 atob
            decoded = decodeURIComponent(escape(atob(payload)));
        }
        return JSON.parse(decoded);
    } catch (e) {
        $.log(`[parseJWT][ERROR] ${e}`);
        return null;
    }
}

// 获取Cookie
async function getCookie() {
    try {
        if ($request && $request.method === 'OPTIONS') return;
        const header = ObjectKeys2LowerCase($request.headers) ?? {};
        if (!header) throw new Error(`错误的运行方式，请切换到cron环境`);

        // 抓 openid (identity_code) 和 JWT (popvip-auth)
        const openid = header.identity_code;
        const authHeader = header['popvip-auth'] || '';
        const jwt = authHeader.replace(/^Bearer\s+/i, '').trim();

        if (!openid) throw new Error("获取token失败, 缺少 identity_code");
        if (!jwt) throw new Error("获取token失败, 缺少 PopVip-Auth (请确保进入了'我的'页面)");

        // 从 JWT payload 解出 user_id 和 phone (新接口响应体已不再返回)
        const payload = parseJWT(jwt);
        if (!payload) throw new Error("获取token失败, JWT 解析异常");

        const newData = {
            "userId": payload.user_id,
            "token": openid,
            "jwt": jwt,
            "userName": payload.phone,
        };

        if (!newData.userId || !newData.userName) {
            throw new Error(`获取token失败, JWT 缺少 user_id 或 phone 字段: ${$.toStr(payload)}`);
        }

        const index = userCookie.findIndex(e => e.userId == newData.userId);
        const ckChanged = index < 0 || userCookie[index].jwt !== newData.jwt;
        index >= 0 ? userCookie[index] = newData : userCookie.push(newData);

        $.setjson(userCookie, ckName);
        $.setdata('', 'ppmt_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        if (ckChanged) $.setdata(String(Date.now()), 'ppmt_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        $.msg($.name, `✅ 泡泡玛特 Cookie 获取成功`, `账号 ${phone_num(newData.userName)}`);

    } catch (e) {
        throw e;
    }
}

function phone_num(phone_num) {
    if (typeof phone_num !== 'string') return String(phone_num || '');
    if (phone_num.length === 11) return phone_num.replace(/(\d{3})\d{4}(\d{4})/, "$1****$2");
    return phone_num;
}

function getSign(t, e = "GET", n = false) {
    function md5(data) {
        return $.CryptoJS.MD5(data).toString();
    }
    function base64Encode(data) {
        const wordArray = $.CryptoJS.enc.Utf8.parse(data);
        return $.CryptoJS.enc.Base64.stringify(wordArray);
    }
    function d(t, e, n) {
        var o = {};
        Object.keys(t).sort().forEach(function (n) {
            o[n] = "POST" === e ? t[n] : t[n]?.toString();
        });
        o.version = "5.13.8";  // 同步更新到当前版本号
        var s = (new Date).getTime().toString();
        var c = JSON.stringify(o) + "PopMartminiApp1117" + s;
        var u = md5(c);
        t.sign = n ? md5(base64Encode(u + "PopMartminiApp0314")) : u;
        t.time = s;
        t.version = "5.13.8";
        return t;
    }
    return d(t, e, n);
}

async function loadCryptoJS() {
    let code = ($.isNode() ? require('crypto-js') : $.getdata('CryptoJS_code')) || '';
    if ($.isNode()) return code;
    if (code && Object.keys(code).length) {
        console.log(`[INFO] 缓存中存在CryptoJS代码, 跳过下载\n`)
        eval(code)
        return createCryptoJS();
    }
    console.log(`[INFO] 开始下载CryptoJS代码\n`)
    return new Promise(async (resolve) => {
        $.getScript(
            'https://cdn.jsdelivr.net/gh/Sliverkiss/QuantumultX@main/Utils/CryptoJS.min.js'
        ).then((fn) => {
            $.setdata(fn, 'CryptoJS_code')
            eval(fn)
            const CryptoJS = createCryptoJS();
            console.log(`[INFO] CryptoJS加载成功, 请继续\n`)
            resolve(CryptoJS)
        })
    })
}

!(async () => {
    try {
        if (typeof $request !== "undefined" && !CHECKIN_RUN) {
            await getCookie();
        } else {
            if (JSON.parse($.getdata("ppmt_clear") || "false")) {
                $.setdata("", ckName);
                $.setdata("false", "ppmt_clear");
                $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
                return;
            }
            if (!userCookie.length) saveStatus('none', '未抓取 Cookie');
            $.CryptoJS = await loadCryptoJS();
            await checkEnv();
            await main();
        }
    } catch (e) {
        throw e;
    }
})()
    .catch((e) => { $.logErr(e), $.msg($.name, `⛔️ script run error!`, e.message || e) })
    .finally(async () => {
        $.done({ ok: 1 });
    });

/** ---------------------------------固定不动区域----------------------------------------- */
async function sendMsg(a, e) { a && ($.isNode() ? await notify.sendNotify($.name, a) : $.msg($.name, $.title || "", a, e)) }
function DoubleLog(o) { o && ($.log(`${o}`), $.notifyMsg.push(`${o}`)) };
async function checkEnv() { try { if (!userCookie?.length) throw new Error("no available accounts found"); $.log(`\n[INFO] 检测到 ${userCookie?.length ?? 0} 个账号\n`), $.userList.push(...userCookie.map((o => new UserInfo(o))).filter(Boolean)) } catch (o) { throw o } }
function debug(g, e = "debug") { "true" === $.is_debug && ($.log(`\n-----------${e}------------\n`), $.log("string" == typeof g ? g : $.toStr(g) || `debug error => t=${g}`), $.log(`\n-----------${e}------------\n`)) }
function ObjectKeys2LowerCase(obj) { return !obj ? {} : Object.fromEntries(Object.entries(obj).map(([k, v]) => [k.toLowerCase(), v])) };
async function Request(t) { "string" == typeof t && (t = { url: t }); try { if (!t?.url) throw new Error("[URL][ERROR] 缺少 url 参数"); let { url: o, type: e, headers: r = {}, body: s, params: a, dataType: n = "form", resultType: u = "data" } = t; const p = e ? e?.toLowerCase() : "body" in t ? "post" : "get", c = o.concat("post" === p ? "?" + $.queryStr(a) : ""), i = t.timeout ? $.isSurge() ? t.timeout / 1e3 : t.timeout : 1e4; "json" === n && (r["Content-Type"] = "application/json;charset=UTF-8"); const y = "string" == typeof s ? s : (s && "form" == n ? $.queryStr(s) : $.toStr(s)), l = { ...t, ...t?.opts ? t.opts : {}, url: c, headers: r, ..."post" === p && { body: y }, ..."get" === p && a && { params: a }, timeout: i }, m = $.http[p.toLowerCase()](l).then((t => "data" == u ? $.toObj(t.body) || t.body : $.toObj(t) || t)).catch((t => $.log(`[${p.toUpperCase()}][ERROR] ${t}\n`))); return Promise.race([new Promise(((t, o) => setTimeout((() => o("当前请求已超时")), i))), m]) } catch (t) { console.log(`[${p.toUpperCase()}][ERROR] ${t}\n`) } }
// 各账号 Cookie(JWT)里最早的过期时间,毫秒;JWT 里没有 exp 就不写
function cookieExp() {
    const exps = userCookie.map((u) => (parseJWT(u.jwt) || {}).exp).filter((x) => typeof x === 'number');
    return exps.length ? Math.min(...exps) * 1000 : undefined;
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

function Env(t, e) { class s { constructor(t) { this.env = t } send(t, e = "GET") { t = "string" == typeof t ? { url: t } : t; let s = this.get; return "POST" === e && (s = this.post), new Promise(((e, i) => { s.call(this, t, ((t, s, o) => { t ? i(t) : e(s) })) })) } get(t) { return this.send.call(this.env, t) } post(t) { return this.send.call(this.env, t, "POST") } } return new class { constructor(t, e) { this.logLevels = { debug: 0, info: 1, warn: 2, error: 3 }, this.logLevelPrefixs = { debug: "[DEBUG] ", info: "[INFO] ", warn: "[WARN] ", error: "[ERROR] " }, this.logLevel = "info", this.name = t, this.http = new s(this), this.data = null, this.dataFile = "box.dat", this.logs = [], this.isMute = !1, this.isNeedRewrite = !1, this.logSeparator = "\n", this.encoding = "utf-8", this.startTime = (new Date).getTime(), Object.assign(this, e), this.log("", `🔔${this.name}, 开始!`) } getEnv() { return "undefined" != typeof $environment && $environment["surge-version"] ? "Surge" : "undefined" != typeof $environment && $environment["stash-version"] ? "Stash" : "undefined" != typeof module && module.exports ? "Node.js" : "undefined" != typeof $task ? "Quantumult X" : "undefined" != typeof $loon ? "Loon" : "undefined" != typeof $rocket ? "Shadowrocket" : void 0 } isNode() { return "Node.js" === this.getEnv() } isQuanX() { return "Quantumult X" === this.getEnv() } isSurge() { return "Surge" === this.getEnv() } isLoon() { return "Loon" === this.getEnv() } isShadowrocket() { return "Shadowrocket" === this.getEnv() } isStash() { return "Stash" === this.getEnv() } toObj(t, e = null) { try { return JSON.parse(t) } catch { return e } } toStr(t, e = null, ...s) { try { return JSON.stringify(t, ...s) } catch { return e } } getjson(t, e) { let s = e; if (this.getdata(t)) try { s = JSON.parse(this.getdata(t)) } catch { } return s } setjson(t, e) { try { return this.setdata(JSON.stringify(t), e) } catch { return !1 } } getScript(t) { return new Promise((e => { this.get({ url: t }, ((t, s, i) => e(i))) })) } runScript(t, e) { return new Promise((s => { let i = this.getdata("@chavy_boxjs_userCfgs.httpapi"); i = i ? i.replace(/\n/g, "").trim() : i; let o = this.getdata("@chavy_boxjs_userCfgs.httpapi_timeout"); o = o ? 1 * o : 20, o = e && e.timeout ? e.timeout : o; const [r, a] = i.split("@"), n = { url: `http://${a}/v1/scripting/evaluate`, body: { script_text: t, mock_type: "cron", timeout: o }, headers: { "X-Key": r, Accept: "*/*" }, timeout: o }; this.post(n, ((t, e, i) => s(i))) })).catch((t => this.logErr(t))) } loaddata() { if (!this.isNode()) return {}; { this.fs = this.fs ? this.fs : require("fs"), this.path = this.path ? this.path : require("path"); const t = this.path.resolve(this.dataFile), e = this.path.resolve(process.cwd(), this.dataFile), s = this.fs.existsSync(t), i = !s && this.fs.existsSync(e); if (!s && !i) return {}; { const i = s ? t : e; try { return JSON.parse(this.fs.readFileSync(i)) } catch (t) { return {} } } } } writedata() { if (this.isNode()) { this.fs = this.fs ? this.fs : require("fs"), this.path = this.path ? this.path : require("path"); const t = this.path.resolve(this.dataFile), e = this.path.resolve(process.cwd(), this.dataFile), s = this.fs.existsSync(t), i = !s && this.fs.existsSync(e), o = JSON.stringify(this.data); s ? this.fs.writeFileSync(t, o) : i ? this.fs.writeFileSync(e, o) : this.fs.writeFileSync(t, o) } } lodash_get(t, e, s) { const i = e.replace(/\[(\d+)\]/g, ".$1").split("."); let o = t; for (const t of i) if (o = Object(o)[t], void 0 === o) return s; return o } lodash_set(t, e, s) { return Object(t) !== t || (Array.isArray(e) || (e = e.toString().match(/[^.[\]]+/g) || []), e.slice(0, -1).reduce(((t, s, i) => Object(t[s]) === t[s] ? t[s] : t[s] = Math.abs(e[i + 1]) >> 0 == +e[i + 1] ? [] : {}), t)[e[e.length - 1]] = s), t } getdata(t) { let e = this.getval(t); if (/^@/.test(t)) { const [, s, i] = /^@(.*?)\.(.*?)$/.exec(t), o = s ? this.getval(s) : ""; if (o) try { const t = JSON.parse(o); e = t ? this.lodash_get(t, i, "") : e } catch (t) { e = "" } } return e } setdata(t, e) { let s = !1; if (/^@/.test(e)) { const [, i, o] = /^@(.*?)\.(.*?)$/.exec(e), r = this.getval(i), a = i ? "null" === r ? null : r || "{}" : "{}"; try { const e = JSON.parse(a); this.lodash_set(e, o, t), s = this.setval(JSON.stringify(e), i) } catch (e) { const r = {}; this.lodash_set(r, o, t), s = this.setval(JSON.stringify(r), i) } } else s = this.setval(t, e); return s } getval(t) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": return $persistentStore.read(t); case "Quantumult X": return $prefs.valueForKey(t); case "Node.js": return this.data = this.loaddata(), this.data[t]; default: return this.data && this.data[t] || null } } setval(t, e) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": return $persistentStore.write(t, e); case "Quantumult X": return $prefs.setValueForKey(t, e); case "Node.js": return this.data = this.loaddata(), this.data[e] = t, this.writedata(), !0; default: return this.data && this.data[e] || null } } initGotEnv(t) { this.got = this.got ? this.got : require("got"), this.cktough = this.cktough ? this.cktough : require("tough-cookie"), this.ckjar = this.ckjar ? this.ckjar : new this.cktough.CookieJar, t && (t.headers = t.headers ? t.headers : {}, t && (t.headers = t.headers ? t.headers : {}, void 0 === t.headers.cookie && void 0 === t.headers.Cookie && void 0 === t.cookieJar && (t.cookieJar = this.ckjar))) } get(t, e = (() => { })) { switch (t.headers && (delete t.headers["Content-Type"], delete t.headers["Content-Length"], delete t.headers["content-type"], delete t.headers["content-length"]), t.params && (t.url += "?" + this.queryStr(t.params)), void 0 === t.followRedirect || t.followRedirect || ((this.isSurge() || this.isLoon()) && (t["auto-redirect"] = !1), this.isQuanX() && (t.opts ? t.opts.redirection = !1 : t.opts = { redirection: !1 })), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: this.isSurge() && this.isNeedRewrite && (t.headers = t.headers || {}, Object.assign(t.headers, { "X-Surge-Skip-Scripting": !1 })), $httpClient.get(t, ((t, s, i) => { !t && s && (s.body = i, s.statusCode = s.status ? s.status : s.statusCode, s.status = s.statusCode), e(t, s, i) })); break; case "Quantumult X": this.isNeedRewrite && (t.opts = t.opts || {}, Object.assign(t.opts, { hints: !1 })), $task.fetch(t).then((t => { const { statusCode: s, statusCode: i, headers: o, body: r, bodyBytes: a } = t; e(null, { status: s, statusCode: i, headers: o, body: r, bodyBytes: a }, r, a) }), (t => e(t && t.error || "UndefinedError"))); break; case "Node.js": let s = require("iconv-lite"); this.initGotEnv(t), this.got(t).on("redirect", ((t, e) => { try { if (t.headers["set-cookie"]) { const s = t.headers["set-cookie"].map(this.cktough.Cookie.parse).toString(); s && this.ckjar.setCookieSync(s, null), e.cookieJar = this.ckjar } } catch (t) { this.logErr(t) } })).then((t => { const { statusCode: i, statusCode: o, headers: r, rawBody: a } = t, n = s.decode(a, this.encoding); e(null, { status: i, statusCode: o, headers: r, rawBody: a, body: n }, n) }), (t => { const { message: i, response: o } = t; e(i, o, o && s.decode(o.rawBody, this.encoding)) })); break } } post(t, e = (() => { })) { const s = t.method ? t.method.toLocaleLowerCase() : "post"; switch (t.body && t.headers && !t.headers["Content-Type"] && !t.headers["content-type"] && (t.headers["content-type"] = "application/x-www-form-urlencoded"), t.headers && (delete t.headers["Content-Length"], delete t.headers["content-length"]), void 0 === t.followRedirect || t.followRedirect || ((this.isSurge() || this.isLoon()) && (t["auto-redirect"] = !1), this.isQuanX() && (t.opts ? t.opts.redirection = !1 : t.opts = { redirection: !1 })), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: this.isSurge() && this.isNeedRewrite && (t.headers = t.headers || {}, Object.assign(t.headers, { "X-Surge-Skip-Scripting": !1 })), $httpClient[s](t, ((t, s, i) => { !t && s && (s.body = i, s.statusCode = s.status ? s.status : s.statusCode, s.status = s.statusCode), e(t, s, i) })); break; case "Quantumult X": t.method = s, this.isNeedRewrite && (t.opts = t.opts || {}, Object.assign(t.opts, { hints: !1 })), $task.fetch(t).then((t => { const { statusCode: s, statusCode: i, headers: o, body: r, bodyBytes: a } = t; e(null, { status: s, statusCode: i, headers: o, body: r, bodyBytes: a }, r, a) }), (t => e(t && t.error || "UndefinedError"))); break; case "Node.js": let i = require("iconv-lite"); this.initGotEnv(t); const { url: o, ...r } = t; this.got[s](o, r).then((t => { const { statusCode: s, statusCode: o, headers: r, rawBody: a } = t, n = i.decode(a, this.encoding); e(null, { status: s, statusCode: o, headers: r, rawBody: a, body: n }, n) }), (t => { const { message: s, response: o } = t; e(s, o, o && i.decode(o.rawBody, this.encoding)) })); break } } time(t, e = null) { const s = e ? new Date(e) : new Date; let i = { "M+": s.getMonth() + 1, "d+": s.getDate(), "H+": s.getHours(), "m+": s.getMinutes(), "s+": s.getSeconds(), "q+": Math.floor((s.getMonth() + 3) / 3), S: s.getMilliseconds() }; /(y+)/.test(t) && (t = t.replace(RegExp.$1, (s.getFullYear() + "").substr(4 - RegExp.$1.length))); for (let e in i) new RegExp("(" + e + ")").test(t) && (t = t.replace(RegExp.$1, 1 == RegExp.$1.length ? i[e] : ("00" + i[e]).substr(("" + i[e]).length))); return t } queryStr(t) { let e = ""; for (const s in t) { let i = t[s]; null != i && "" !== i && ("object" == typeof i && (i = JSON.stringify(i)), e += `${s}=${i}&`) } return e = e.substring(0, e.length - 1), e } msg(e = t, s = "", i = "", o = {}) { const r = t => { const { $open: e, $copy: s, $media: i, $mediaMime: o } = t; switch (typeof t) { case void 0: return t; case "string": switch (this.getEnv()) { case "Surge": case "Stash": default: return { url: t }; case "Loon": case "Shadowrocket": return t; case "Quantumult X": return { "open-url": t }; case "Node.js": return }case "object": switch (this.getEnv()) { case "Surge": case "Stash": case "Shadowrocket": default: { const r = {}; let a = t.openUrl || t.url || t["open-url"] || e; a && Object.assign(r, { action: "open-url", url: a }); let n = t["update-pasteboard"] || t.updatePasteboard || s; if (n && Object.assign(r, { action: "clipboard", text: n }), i) { let t, e, s; if (i.startsWith("http")) t = i; else if (i.startsWith("data:")) { const [t] = i.split(";"), [, o] = i.split(","); e = o, s = t.replace("data:", "") } else { e = i, s = (t => { const e = { JVBERi0: "application/pdf", R0lGODdh: "image/gif", R0lGODlh: "image/gif", iVBORw0KGgo: "image/png", "/9j/": "image/jpg" }; for (var s in e) if (0 === t.indexOf(s)) return e[s]; return null })(i) } Object.assign(r, { "media-url": t, "media-base64": e, "media-base64-mime": o ?? s }) } return Object.assign(r, { "auto-dismiss": t["auto-dismiss"], sound: t.sound }), r } case "Loon": { const s = {}; let o = t.openUrl || t.url || t["open-url"] || e; o && Object.assign(s, { openUrl: o }); let r = t.mediaUrl || t["media-url"]; return i?.startsWith("http") && (r = i), r && Object.assign(s, { mediaUrl: r }), console.log(JSON.stringify(s)), s } case "Quantumult X": { const o = {}; let r = t["open-url"] || t.url || t.openUrl || e; r && Object.assign(o, { "open-url": r }); let a = t["media-url"] || t.mediaUrl; i?.startsWith("http") && (a = i), a && Object.assign(o, { "media-url": a }); let n = t["update-pasteboard"] || t.updatePasteboard || s; return n && Object.assign(o, { "update-pasteboard": n }), console.log(JSON.stringify(o)), o } case "Node.js": return }default: return } }; if (!this.isMute) switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": default: $notification.post(e, s, i, r(o)); break; case "Quantumult X": $notify(e, s, i, r(o)); break; case "Node.js": break }if (!this.isMuteLog) { let t = ["", "==============📣系统通知📣=============="]; t.push(e), s && t.push(s), i && t.push(i), console.log(t.join("\n")), this.logs = this.logs.concat(t) } } debug(...t) { this.logLevels[this.logLevel] <= this.logLevels.debug && (t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(`${this.logLevelPrefixs.debug}${t.map((t => t ?? String(t))).join(this.logSeparator)}`)) } info(...t) { this.logLevels[this.logLevel] <= this.logLevels.info && (t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(`${this.logLevelPrefixs.info}${t.map((t => t ?? String(t))).join(this.logSeparator)}`)) } warn(...t) { this.logLevels[this.logLevel] <= this.logLevels.warn && (t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(`${this.logLevelPrefixs.warn}${t.map((t => t ?? String(t))).join(this.logSeparator)}`)) } error(...t) { this.logLevels[this.logLevel] <= this.logLevels.error && (t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(`${this.logLevelPrefixs.error}${t.map((t => t ?? String(t))).join(this.logSeparator)}`)) } log(...t) { t.length > 0 && (this.logs = [...this.logs, ...t]), console.log(t.map((t => t ?? String(t))).join(this.logSeparator)) } logErr(t, e) { switch (this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": case "Quantumult X": default: this.log("", `❗️${this.name}, 错误!`, e, t); break; case "Node.js": this.log("", `❗️${this.name}, 错误!`, e, void 0 !== t.message ? t.message : t, t.stack); break } } wait(t) { return new Promise((e => setTimeout(e, t))) } done(t = {}) { const e = ((new Date).getTime() - this.startTime) / 1e3; switch (this.log("", `🔔${this.name}, 结束! 🕛 ${e} 秒`), this.log(), this.getEnv()) { case "Surge": case "Loon": case "Stash": case "Shadowrocket": case "Quantumult X": default: $done(t); break; case "Node.js": process.exit(1) } } }(t, e) }
}

function script_miniso_miniso() {
/**
 * 名创优品 · 微信小程序「名创优品」每日签到 mini 币
 *
 * 抓取:打开「名创优品」小程序 → 进会员页(自动刷新会员信息),抓 token
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = member-center.miniso.com
 * [Script]
 * request if ${url} ~= /^https:\/\/member-center\.miniso\.com\/userinfo\/userinfo\/GetUserInfoV3/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js") with tag="名创优品 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/miniso.png"
 * cron "37 7 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js") with tag="名创优品签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/miniso.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = member-center.miniso.com
 * [Script]
 * 名创优品 Cookie = type=http-request,pattern=^https:\/\/member-center\.miniso\.com\/userinfo\/userinfo\/GetUserInfoV3,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/miniso.png
 * 名创优品签到 = type=cron,cronexp=37 7 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/miniso.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = member-center.miniso.com
 * [rewrite_local]
 * ^https:\/\/member-center\.miniso\.com\/userinfo\/userinfo\/GetUserInfoV3 url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js
 * [task_local]
 * 37 7 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js, tag=名创优品签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/miniso.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 名创优品签到
 *       cron: '37 7 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "member-center.miniso.com"
 *   script:
 *     - match: ^https:\/\/member-center\.miniso\.com\/userinfo\/userinfo\/GetUserInfoV3
 *       name: 名创优品 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   名创优品签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/miniso/miniso.js
 *     interval: 86400
 */

const $ = new Env('名创优品');

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 miniso_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("miniso_detail"), st = get("miniso_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "miniso_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_NAME = 'miniso_data';
const SALT = 'ffe232&t%4df!67sx55eas';
const ACTIVITY_ID = '18';
const SIGNIN_TASK_ID = 79;
// 浏览任务通过 taskType=5 动态识别,无需写死 id
// uvClick → browse/finish 的等待秒数,真实抓包 25-39s,任务要求 20s
const BROWSE_WAIT_SEC_MIN = 21;
const BROWSE_WAIT_SEC_MAX = 30;
// 单次接口之间的间隔
const ACTION_INTERVAL_MS = 1500;

$.is_debug = $.getdata('mc_debug') === 'true';
$.userData = $.toObj($.isNode() ? process.env['MINISO_DATA'] : $.getdata(CK_NAME)) || null;
$.messages = [];
$.signSuccess = false;
$.browseSuccess = 0;
$.alreadyDone = 0;


// ============= 主流程 =============
async function main() {
    if (!$.userData) {
        saveStatus('none', '未抓取 Cookie');
        throw new Error('未配置账号 Cookie,请先打开名创优品小程序的"任务中心"页面抓取 ❌');
    }
    const { openid, unionid, uid, skey, weappcode, appcode } = $.userData;
    if (!openid || !skey) {
        saveStatus('cookie', 'Cookie 不完整');
        throw new Error('Cookie 不完整,请重新抓取 ❌');
    }

    $.log(`📱 用户 uid=${uid} openid=${openid.substring(0, 8)}...`);

    // JWT 过期检查
    const jwtPayload = parseJWT(skey);
    if (jwtPayload && jwtPayload.exp && jwtPayload.exp * 1000 < Date.now()) {
        const expDate = new Date(jwtPayload.exp * 1000).toISOString().slice(0, 10);
        saveStatus('cookie', `Cookie 已过期(${expDate})`);
        throw new Error(`Cookie 已过期(${expDate}),请重新抓取 ❌`);
    }
    if (jwtPayload && jwtPayload.PHONE) {
        $.log(`📞 手机号: ${jwtPayload.PHONE.replace(/(\d{3})\d{4}(\d{4})/, '$1****$2')}`);
    }

    // 1. 查 mini币余额(开始)
    const beforeCoin = await getCoin();
    $.beforeCoin = beforeCoin;
    $.log(`💰 当前 mini币: ${beforeCoin}`);

    // 2. 签到
    await signIn();
    await sleep(ACTION_INTERVAL_MS);

    // 3. 查未完成的浏览任务
    const pendingTasks = await getPendingBrowseTasks();
    $.log(`📋 待完成浏览任务: ${pendingTasks.length} 个 [${pendingTasks.map(t => t.taskId).join(', ')}]`);

    if (pendingTasks.length > 0) {
        // 4. 串行处理: 对每个任务 click → 等 → finish → receive
        $.log(`🎯 串行处理 ${pendingTasks.length} 个浏览任务,每个约 ${BROWSE_WAIT_SEC_MIN}-${BROWSE_WAIT_SEC_MAX}s...`);
        for (let i = 0; i < pendingTasks.length; i++) {
            const t = pendingTasks[i];
            const waitSec = randInt(BROWSE_WAIT_SEC_MIN, BROWSE_WAIT_SEC_MAX);
            $.log(`[${i + 1}/${pendingTasks.length}] ${t.taskName} (id=${t.taskId}) - 上报点击,等 ${waitSec}s...`);

            await uvClick(t.taskId);
            await sleep(waitSec * 1000);

            // 关键: 通知服务端"浏览已完成" (multibrands 域,需要 content-sign)
            const finishOk = await browseFinish(t.taskId);
            if (!finishOk) {
                $.messages.push(`❌ ${t.taskName}: browse/finish 失败`);
                continue;
            }

            await sleep(800);
            // 领奖
            await receiveBrowseAward(t.taskId, t.taskName);
            // 任务间随机停顿
            if (i < pendingTasks.length - 1) {
                await sleep(randInt(2000, 5000));
            }
        }
    } else {
        $.messages.push('📋 今日浏览任务已全部完成');
    }

    // 7. 查 mini币余额(结束)
    const afterCoin = await getCoin();
    $.afterCoin = afterCoin;
    const gained = (typeof beforeCoin === 'number' && typeof afterCoin === 'number') ? afterCoin - beforeCoin : '?';
    $.gained = gained;
    $.messages.push(`💰 mini币: ${beforeCoin} → ${afterCoin} (今日 +${gained})`);
    // 浏览任务做完后的余额,补进签到记录
    if ($.signSuccess && typeof afterCoin === 'number') saveStatus('ok', $.signMsg, `mini币 ${afterCoin}`);
}


// ============= 接口封装 =============

// 签到
async function signIn() {
    const res = await apiPost(
        'https://api-saas.miniso.com/task-manage-platform/api/activity/signInTask/award/receive',
        { activityId: ACTIVITY_ID, taskId: SIGNIN_TASK_ID }
    );
    if (res?.code === 200 && res?.success) {
        $.signMsg = '+20 mini币';
        saveStatus('ok', $.signMsg);
        $.messages.push(`✅ 每日签到成功 (+20 mini币)`);
        $.signSuccess = true;
    } else if (/已完成|已签|已经/.test(res?.message || '')) {
        $.signMsg = '今日已签到';
        saveStatus('ok', $.signMsg);
        $.messages.push(`✨ 今日已签到`);
        $.signSuccess = true;
    } else {
        saveStatus('fail', `签到失败: ${res?.message || JSON.stringify(res)}`);
        $.messages.push(`❌ 签到失败: ${res?.message || JSON.stringify(res)}`);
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
        try { old = JSON.parse($.getdata('miniso_status') || 'null'); } catch (e) {}
        if (old && old.s === 'ok' && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport('miniso_status', keep ? keepReward(keep, { s, msg, asset, exp: cookieExp() }) : { s, msg, asset, exp: cookieExp() }, { name: '名创优品', author: 'MaYIHEI', open: 'weixin://' });
}

// 查任务列表,返回所有未完成的浏览任务(taskType=5)
// 不写死 taskId — 名创换任务后自动识别新的,下架的也不会再尝试
async function getPendingBrowseTasks() {
    const url = `https://api-saas.miniso.com/task-manage-platform/api/activity/periodTask/taskDetail?activityId=${ACTIVITY_ID}&unionId=${$.userData.unionid}`;
    const res = await apiGet(url);
    if (res?.code !== 200) {
        $.log(`⚠️  拉取任务列表失败: ${JSON.stringify(res)}`);
        return [];
    }
    const pending = [];
    let totalBrowse = 0;
    for (const period of (res.data || [])) {
        for (const t of (period.periodTasks || [])) {
            if (t.taskType !== 5) continue;  // 只要浏览任务
            totalBrowse++;
            // buttonStatus === 3 = 已领取 UI 状态,跳过
            if (t.buttonStatus === 3) {
                if ($.is_debug) $.log(`  跳过已领取: ${t.taskName}`);
                $.alreadyDone++;
                continue;
            }
            pending.push({ taskId: t.taskId, taskName: t.taskName });
        }
    }
    $.totalBrowse = totalBrowse;
    return pending;
}

// 上报点击
async function uvClick(taskId) {
    const res = await apiPost(
        'https://api-saas.miniso.com/task-manage-platform/api/activity/task/uvClick',
        { activityId: ACTIVITY_ID, taskId: taskId, taskType: 5 }
    );
    if ($.is_debug) $.log(`  uvClick(${taskId}): ${JSON.stringify(res)}`);
}

// 浏览任务完成上报 (multibrands 域,需要 content-sign)
async function browseFinish(taskId) {
    const res = await apiPostMulti(
        'https://api.multibrands.miniso.com/multi-configure-platform/api/activity/task/browse/finish',
        { activityId: 18, taskId: taskId }   // 注意: activityId 是数字
    );
    if (res?.code === 200 && res?.success) {
        if ($.is_debug) $.log(`  browse/finish(${taskId}): ok`);
        return true;
    }
    $.log(`⚠️  browse/finish(${taskId}) 失败: ${JSON.stringify(res)}`);
    return false;
}

// 领浏览任务奖励
async function receiveBrowseAward(taskId, taskName) {
    const res = await apiPost(
        'https://api-saas.miniso.com/task-manage-platform/api/activity/periodTask/award/receive',
        { activityId: ACTIVITY_ID, taskId: taskId }
    );
    if (res?.code === 200 && res?.success) {
        const num = res?.data?.awardNum || 10;
        const name = res?.data?.awardName || `${num} mini币`;
        $.messages.push(`✅ ${taskName}: ${name}`);
        $.browseSuccess++;
        return;
    }
    // "不存在已完成待领取的奖励" / "已领取" / "已完成" 都当作已签状态
    const msg = res?.message || '';
    if (/已领取|已完成|不存在.*奖励/.test(msg)) {
        $.messages.push(`✨ ${taskName}: 今日已完成`);
        $.alreadyDone++;
        return;
    }
    $.messages.push(`❌ ${taskName}: ${msg || '失败'}`);
}

// 查 mini币余额
async function getCoin() {
    const res = await apiGet('https://api-saas.miniso.com/task-manage-platform/api/virtualCoin/member');
    return res?.data?.quantity ?? '?';
}


// ============= 签名 + 请求 =============

function getSignature(time, nonce) {
    return md5(`#storeexpress1.0#${SALT}#${time}#${nonce}`).toUpperCase();
}

function genNonce() {
    const chars = '1234567890qwertyuiopasdfghjklzxc';
    let out = '';
    for (let i = 0; i < chars.length; i++) {
        out += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    return out;
}

function buildHeaders() {
    const time = Date.now().toString();
    const nonce = genNonce();
    const sig = getSignature(time, nonce);
    const u = $.userData;
    return {
        'Host': 'api-saas.miniso.com',
        'Connection': 'keep-alive',
        'can-flash-send': 'true',
        'tenant': 'MINISO',
        'tenant-code': 'MINISO',
        'time': time,
        'nonce': nonce,
        'signature': sig,
        'version': 'storeexpress1.0',
        'X-Mi-Version': '5.1.70',
        'x-client-source': 'MINISO_WX_MINI',
        'content-type': 'application/json',
        'content-uid': String(u.uid || ''),
        'content-openid': u.openid || '',
        'content-unionid': u.unionid || '',
        'content-skey': u.skey || '',
        'content-weappcode': String(u.weappcode || '52'),
        'content-appcode': String(u.appcode || '51'),
        'content-sceneid': '1089',
        'content-latitude': '[object Undefined]',
        'content-longitude': '[object Undefined]',
        'content-pageType': '%E6%BD%AE%E7%8E%A9%E7%AD%BE%E5%88%B0%E9%A1%B5%E9%9D%A2',
        'content-pageName': '%E6%BD%AE%E7%8E%A9%E7%AD%BE%E5%88%B0%E9%A1%B5%E9%9D%A2',
        'X-Mi-Store-Id': 'Z8GW',
        'X-Mi-City': '',
        'Accept-Encoding': 'gzip,compress,br,deflate',
        'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.73(0x1800492e) NetType/4G Language/zh_CN',
        'Referer': 'https://servicewechat.com/wx2a212470bade49bf/1092/page-frame.html',
    };
}

function apiGet(url) {
    return request({ url, method: 'GET', headers: buildHeaders() });
}

function apiPost(url, body) {
    const headers = buildHeaders();
    return request({ url, method: 'POST', headers, body: JSON.stringify(body) });
}

// === multibrands 域专用: 业务签名 content-sign ===
// 算法: MD5("k1=v1&k2=v2&...&key=0704demo"),字段含 body + openid + nonce(content-nonce),按 key 字典序
function getContentSign(body, openid, contentNonce) {
    const merged = Object.assign({}, body, { openid: openid, nonce: contentNonce });
    const keys = Object.keys(merged).sort();
    const parts = [];
    for (const k of keys) {
        let v = merged[k];
        if (v && typeof v === 'object') v = JSON.stringify(v);
        // 抓包看是 k=v 形式 (空值会被脚本原版逻辑跳过,这里简化:有值就拼)
        if (v !== '' && v !== null && v !== undefined) {
            parts.push(`${k}=${v}`);
        }
    }
    const plain = parts.join('&') + '&key=0704demo';
    return md5(plain).toUpperCase();
}

function buildMultiHeaders(body) {
    const base = buildHeaders();
    base['Host'] = 'api.multibrands.miniso.com';
    base['content-pageType'] = '%E8%90%BD%E5%9C%B0%E9%A1%B5';
    base['content-pageName'] = '%E8%90%BD%E5%9C%B0%E9%A1%B5';
    // multibrands 域专属: content-sign
    const contentNonce = Date.now().toString();
    base['content-nonce'] = contentNonce;
    base['content-sign'] = getContentSign(body, $.userData.openid, contentNonce);
    return base;
}

function apiPostMulti(url, body) {
    const headers = buildMultiHeaders(body);
    return request({ url, method: 'POST', headers, body: JSON.stringify(body) });
}

function request(opt) {
    return new Promise((resolve) => {
        const cb = (err, resp, data) => {
            if (err) {
                $.log(`❌ 请求出错: ${JSON.stringify(err)}`);
                return resolve(null);
            }
            const code = resp?.statusCode || resp?.status;
            if ($.is_debug) $.log(`  [${code}] ${opt.method} ${opt.url}\n    -> ${(data || '').substring(0, 200)}`);
            if (code !== 200) {
                $.log(`⚠️  HTTP ${code}: ${(data || '').substring(0, 200)}`);
            }
            try {
                resolve(JSON.parse(data));
            } catch (e) {
                resolve({ raw: data });
            }
        };
        if (opt.method === 'POST') $.post(opt, cb);
        else $.get(opt, cb);
    });
}


// ============= cookie 抓取(http-request 模式) =============
function getCookie() {
    try {
        if ($request.method === 'OPTIONS') return;
        const h = ObjectKeys2LowerCase($request.headers);
        const openid = h['content-openid'];
        const unionid = h['content-unionid'];
        const uid = h['content-uid'];
        const skey = h['content-skey'];
        const weappcode = h['content-weappcode'];
        const appcode = h['content-appcode'];

        if (!openid || !skey) {
            $.log(`⚠️ 缺少 openid 或 skey, 当前请求头: ${Object.keys(h).join(',')}`);
            return;
        }

        const newData = { openid, unionid, uid, skey, weappcode, appcode };
        const ckChanged = (($.getjson(CK_NAME, {}) || {}).skey) !== skey;
        $.setjson(newData, CK_NAME);
        if (ckChanged) $.setdata(String(Date.now()), 'miniso_ck'); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        $.setdata('', 'miniso_status'); // 新 Cookie 待签到验证,先撤掉旧的体检结果

        const phone = (parseJWT(skey) || {}).PHONE || '';
        const masked = phone ? phone.replace(/(\d{3})\d{4}(\d{4})/, '$1****$2') : openid.substring(0, 8) + '...';
        $.msg($.name, '✅ 名创优品 Cookie 获取成功', `账号: ${masked}`);
    } catch (e) {
        $.log(`❌ Cookie 抓取异常: ${e.message || e}`);
    }
}


// ============= 工具 =============

function parseJWT(token) {
    try {
        if (!token) return null;
        const parts = token.split('.');
        if (parts.length !== 3) return null;
        let payload = parts[1].replace(/-/g, '+').replace(/_/g, '/');
        while (payload.length % 4) payload += '=';
        let decoded;
        if (typeof Buffer !== 'undefined') {
            decoded = Buffer.from(payload, 'base64').toString('utf-8');
        } else {
            decoded = decodeURIComponent(escape(atob(payload)));
        }
        return JSON.parse(decoded);
    } catch (e) {
        return null;
    }
}

function ObjectKeys2LowerCase(obj) {
    return Object.fromEntries(Object.entries(obj || {}).map(([k, v]) => [k.toLowerCase(), v]));
}

// 纯 JS MD5 (无外部依赖,Loon/Surge/QX/Stash/Node 通用)
function md5(s){
    function rh(n){var s='',j;for(var i=0;i<=3;i++){j=(n>>>(i*8))&255;s+='0123456789abcdef'.charAt((j>>>4)&15)+'0123456789abcdef'.charAt(j&15);}return s;}
    function ad(x,y){var l=(x&65535)+(y&65535);return ((x>>16)+(y>>16)+(l>>16))<<16|l&65535;}
    function rol(n,c){return n<<c|n>>>32-c;}
    function cm(q,a,b,x,s,t){return ad(rol(ad(ad(a,q),ad(x,t)),s),b);}
    function ff(a,b,c,d,x,s,t){return cm((b&c)|((~b)&d),a,b,x,s,t);}
    function gg(a,b,c,d,x,s,t){return cm((b&d)|(c&(~d)),a,b,x,s,t);}
    function hh(a,b,c,d,x,s,t){return cm(b^c^d,a,b,x,s,t);}
    function ii(a,b,c,d,x,s,t){return cm(c^(b|(~d)),a,b,x,s,t);}
    function c2b(s){var b=[],m=(1<<8)-1;for(var i=0;i<s.length*8;i+=8)b[i>>5]|=(s.charCodeAt(i/8)&m)<<i%32;return b;}
    s=unescape(encodeURIComponent(s));
    var x=c2b(s),a=1732584193,b=-271733879,c=-1732584194,d=271733878;
    x[s.length>>2]|=128<<((s.length%4)*8);x[(((s.length+8)>>6)*16)+14]=s.length*8;
    for(var i=0;i<x.length;i+=16){var oa=a,ob=b,oc=c,od=d;
        a=ff(a,b,c,d,x[i+0],7,-680876936);d=ff(d,a,b,c,x[i+1],12,-389564586);c=ff(c,d,a,b,x[i+2],17,606105819);b=ff(b,c,d,a,x[i+3],22,-1044525330);
        a=ff(a,b,c,d,x[i+4],7,-176418897);d=ff(d,a,b,c,x[i+5],12,1200080426);c=ff(c,d,a,b,x[i+6],17,-1473231341);b=ff(b,c,d,a,x[i+7],22,-45705983);
        a=ff(a,b,c,d,x[i+8],7,1770035416);d=ff(d,a,b,c,x[i+9],12,-1958414417);c=ff(c,d,a,b,x[i+10],17,-42063);b=ff(b,c,d,a,x[i+11],22,-1990404162);
        a=ff(a,b,c,d,x[i+12],7,1804603682);d=ff(d,a,b,c,x[i+13],12,-40341101);c=ff(c,d,a,b,x[i+14],17,-1502002290);b=ff(b,c,d,a,x[i+15],22,1236535329);
        a=gg(a,b,c,d,x[i+1],5,-165796510);d=gg(d,a,b,c,x[i+6],9,-1069501632);c=gg(c,d,a,b,x[i+11],14,643717713);b=gg(b,c,d,a,x[i+0],20,-373897302);
        a=gg(a,b,c,d,x[i+5],5,-701558691);d=gg(d,a,b,c,x[i+10],9,38016083);c=gg(c,d,a,b,x[i+15],14,-660478335);b=gg(b,c,d,a,x[i+4],20,-405537848);
        a=gg(a,b,c,d,x[i+9],5,568446438);d=gg(d,a,b,c,x[i+14],9,-1019803690);c=gg(c,d,a,b,x[i+3],14,-187363961);b=gg(b,c,d,a,x[i+8],20,1163531501);
        a=gg(a,b,c,d,x[i+13],5,-1444681467);d=gg(d,a,b,c,x[i+2],9,-51403784);c=gg(c,d,a,b,x[i+7],14,1735328473);b=gg(b,c,d,a,x[i+12],20,-1926607734);
        a=hh(a,b,c,d,x[i+5],4,-378558);d=hh(d,a,b,c,x[i+8],11,-2022574463);c=hh(c,d,a,b,x[i+11],16,1839030562);b=hh(b,c,d,a,x[i+14],23,-35309556);
        a=hh(a,b,c,d,x[i+1],4,-1530992060);d=hh(d,a,b,c,x[i+4],11,1272893353);c=hh(c,d,a,b,x[i+7],16,-155497632);b=hh(b,c,d,a,x[i+10],23,-1094730640);
        a=hh(a,b,c,d,x[i+13],4,681279174);d=hh(d,a,b,c,x[i+0],11,-358537222);c=hh(c,d,a,b,x[i+3],16,-722521979);b=hh(b,c,d,a,x[i+6],23,76029189);
        a=hh(a,b,c,d,x[i+9],4,-640364487);d=hh(d,a,b,c,x[i+12],11,-421815835);c=hh(c,d,a,b,x[i+15],16,530742520);b=hh(b,c,d,a,x[i+2],23,-995338651);
        a=ii(a,b,c,d,x[i+0],6,-198630844);d=ii(d,a,b,c,x[i+7],10,1126891415);c=ii(c,d,a,b,x[i+14],15,-1416354905);b=ii(b,c,d,a,x[i+5],21,-57434055);
        a=ii(a,b,c,d,x[i+12],6,1700485571);d=ii(d,a,b,c,x[i+3],10,-1894986606);c=ii(c,d,a,b,x[i+10],15,-1051523);b=ii(b,c,d,a,x[i+1],21,-2054922799);
        a=ii(a,b,c,d,x[i+8],6,1873313359);d=ii(d,a,b,c,x[i+15],10,-30611744);c=ii(c,d,a,b,x[i+6],15,-1560198380);b=ii(b,c,d,a,x[i+13],21,1309151649);
        a=ii(a,b,c,d,x[i+4],6,-145523070);d=ii(d,a,b,c,x[i+11],10,-1120210379);c=ii(c,d,a,b,x[i+2],15,718787259);b=ii(b,c,d,a,x[i+9],21,-343485551);
        a=ad(a,oa);b=ad(b,ob);c=ad(c,oc);d=ad(d,od);
    }
    return rh(a)+rh(b)+rh(c)+rh(d);
}

function sleep(ms) { return new Promise(r => setTimeout(r, ms)); }
function randInt(min, max) { return Math.floor(Math.random() * (max - min + 1)) + min; }

async function sendMsg(subtitle, body) {
    if (!body) return;
    if ($.isNode()) {
        try {
            const notify = require('./sendNotify');
            await notify.sendNotify($.name + ' ' + subtitle, body);
        } catch (e) { $.log(body); }
    } else {
        $.msg($.name, subtitle, body);
    }
}

if (typeof $request !== "undefined") {
    getCookie();
    $.done();
} else {
    !(async () => {
        if (JSON.parse($.getdata("miniso_clear") || "false")) {
            $.setdata("", CK_NAME);
            $.setdata("false", "miniso_clear");
            $.msg($.name, "", "✅ Cookie 已清除，请重新抓取");
            $.done();
            return;
        }
        await main();
    })()
        .catch(e => { $.messages.push(`❌ ${e.message || e}`); $.log(e); })
        .finally(async () => {
            // 构造汇总副标题
            const signTxt = $.signSuccess ? '签到 ✓' : '签到 ✗';
            const done = $.browseSuccess + $.alreadyDone;
            const total = $.totalBrowse || 9;
            const browseTxt = `浏览 ${done}/${total}`;
            const coinTxt = (typeof $.gained === 'number') ? `+${$.gained} mini币` : '';
            const subtitle = [signTxt, browseTxt, coinTxt].filter(Boolean).join(' · ');
            await sendMsg(subtitle, $.messages.join('\n').trim());
            $.done();
        });
}


// Cookie(skey 是 JWT)的过期时间,毫秒;JWT 里没有 exp 就不写
function cookieExp() {
    const p = $.userData && $.userData.skey ? parseJWT($.userData.skey) : null;
    return p && typeof p.exp === 'number' ? p.exp * 1000 : undefined;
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

function script_longde_longde() {
/**
 * 龙德广场 · 每日签到(每日签到送积分)
 *
 * 抓取:打开「龙德广场」小程序 → 进「我的」→「签到」页,自动抓 token(JWT 到 2099)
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
 * request if ${url} ~= /https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js") with tag="龙德广场 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/longde.png"
 * cron "5 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js") with tag="龙德广场签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/longde.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = a.china-smartech.com
 * [Script]
 * 龙德广场 Cookie = type=http-request,pattern=https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/longde.png
 * 龙德广场签到 = type=cron,cronexp=5 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/longde.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = a.china-smartech.com
 * [rewrite_local]
 * https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js
 * [task_local]
 * 5 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js, tag=龙德广场签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/longde.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 龙德广场签到
 *       cron: '5 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "a.china-smartech.com"
 *   script:
 *     - match: https:\/\/a\.china-smartech\.com\/restful\/mall\/\d+\/checkInForm
 *       name: 龙德广场 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   龙德广场签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/longde/longde.js
 *     interval: 86400
 */

const $ = new Env("龙德广场");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 longde_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("longde_detail"), st = get("longde_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "longde_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/longde 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("longde_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);
const CK_NAME = "longde_token";
$.token = ($.isNode() ? process.env.LONGDE_TOKEN : $.getdata(CK_NAME)) || "";
$.is_debug = ($.isNode() ? process.env.IS_DEBUG : $.getdata("is_debug")) || "false";
$.messages = [];

const HOST = "https://a.china-smartech.com";
const VERSION = "v2.7.24t4livepoint";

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

// 会员积分余额(和北京华联同一套 member.info 接口,余额优先 data.balance,否则 data.point);查不到就不写
async function pointAsset(mallId, memberId) {
    if (!memberId) return undefined;
    const res = await request("GET", `restful/mall/${mallId}/member/${memberId}`, null);
    debug(res, "member.info");
    const d = res && res.data;
    const point = d && (typeof d.balance === "number" ? d.balance : typeof d.point === "number" ? d.point : null);
    return point != null ? `积分 ${point}` : undefined;
}

async function checkin() {
    const payload = parseJWT($.token);
    if (!payload || !payload.mall_id) {
        saveStatus("cookie", "Cookie 解析失败");
        throw new Error("JWT 解析失败,请重新抓取 token");
    }
    const mallId = payload.mall_id;
    $.log(`[INFO] mall_id=${mallId} user_id=${payload.sub}`);

    // 查签到状态(可选,提供丰富通知信息;签名可能因 mgms 不完全匹配,但接口宽容)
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

    // 成功
    if (res.code === 200 && res.data) {
        const { point, point_total, total_point, extra, num } = res.data;
        const earned = point_total || point || 0;
        const extraLine = extra && extra > 0 ? ` (含连签 +${extra})` : "";
        const totalLine = typeof total_point === "number" ? `, 累计 ${total_point} 分` : "";
        const numLine = typeof num === "number" ? `\n📅 本月已签 ${num} 天` : "";
        saveStatus("ok", `签到成功 +${earned} 分`, await pointAsset(mallId, payload.sub));
        $.messages.push(`✅ 签到成功: +${earned} 分${extraLine}${totalLine}${numLine}`);
        return;
    }

    // 已签
    if (res.code === 422 || /已签|已经签到/.test(res.msg || "")) {
        saveStatus("ok", "今日已签到", await pointAsset(mallId, payload.sub));
        $.messages.push(`✨ 今日已签到${res.msg ? `: ${res.msg}` : ""}`);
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
        try { old = JSON.parse($.getdata("longde_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("longde_status", keep ? keepReward(keep, { s, msg, asset, exp: cookieExp() }) : { s, msg, asset, exp: cookieExp() }, { name: "龙德广场", author: "MaYIHEI", run: "http://1.1.1.1/checkin/longde", open: "weixin://" });
}

function request(method, path, body) {
    return new Promise((resolve) => {
        const headers = {
            "Accept": "application/json",
            "content-type": "application/json",
            "Authorization": `Bearer ${$.token}`,
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.73(0x18004931) NetType/WIFI Language/zh_CN",
            "Referer": "https://servicewechat.com/wxbed463d49f94aaf3/197/page-frame.html",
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
        if (!payload || !payload.mall_id) {
            $.log("[WARN] JWT 解析失败,放弃保存");
            return;
        }
        if (newToken === $.token) {
            $.log("[INFO] token 未变化");
            return;
        }
        $.setdata(newToken, CK_NAME);
        $.setdata("", "longde_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        $.setdata(String(Date.now()), "longde_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        const expDate = payload.exp ? new Date(payload.exp * 1000).toLocaleDateString() : "?";
        $.msg($.name, "✅ 龙德广场 Cookie 获取成功", `mall_id: ${payload.mall_id}\n有效至: ${expDate}`);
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
        if (JSON.parse($.getdata("longde_clear") || "false")) {
            $.setdata("", CK_NAME);
            $.setdata("false", "longde_clear");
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

function script_linli_linli() {
/**
 * 林里 · 每日签到
 *
 * 首次抓取:打开「林里」小程序 → 进入签到页,自动抓取 Cookie
 * 后续更新:Cookie 到期前后打开小程序首页或鸭币商城,自动保存新 Cookie
 * 定时任务:每日签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = webapi.qmai.cn
 * [Script]
 * request if ${url} ~= /^https:\/\/webapi\.qmai\.cn\/web\/(cmk-center\/sign\/(activityInfo|userSignStatistics|userSignRecordCalendar)|catering\/common\/common-info|mall-apiserver\/integral\/(home\/index|item\/goods(\/detail)?))/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js") with tag="林里 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linli.png", requires_body=true
 * cron "0 10 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js") with tag="林里签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linli.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = webapi.qmai.cn
 * [Script]
 * 林里 Cookie = type=http-request,pattern=^https:\/\/webapi\.qmai\.cn\/web\/(cmk-center\/sign\/(activityInfo|userSignStatistics|userSignRecordCalendar)|catering\/common\/common-info|mall-apiserver\/integral\/(home\/index|item\/goods(\/detail)?)),requires-body=true,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linli.png
 * 林里签到 = type=cron,cronexp=0 10 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linli.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = webapi.qmai.cn
 * [rewrite_local]
 * ^https:\/\/webapi\.qmai\.cn\/web\/(cmk-center\/sign\/(activityInfo|userSignStatistics|userSignRecordCalendar)|catering\/common\/common-info|mall-apiserver\/integral\/(home\/index|item\/goods(\/detail)?)) url script-request-body https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js
 * [task_local]
 * 0 10 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js, tag=林里签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/linli.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 林里签到
 *       cron: '0 10 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "webapi.qmai.cn"
 *   script:
 *     - match: ^https:\/\/webapi\.qmai\.cn\/web\/(cmk-center\/sign\/(activityInfo|userSignStatistics|userSignRecordCalendar)|catering\/common\/common-info|mall-apiserver\/integral\/(home\/index|item\/goods(\/detail)?))
 *       name: 林里 Cookie
 *       type: request
 *       require-body: true
 * script-providers:
 *   林里签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/linli/linli.js
 *     interval: 86400
 */

const $ = new Env("林里");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 linli_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("linli_detail"), st = get("linli_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "linli_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/linli 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("linli_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = "linli_data";
const CK_CLEAR = "linli_clear";
const CK_DEBUG = "linli_debug";
const SIGN_BASE = "https://webapi.qmai.cn/web/cmk-center/sign";
const DROP_HEADERS = ["content-length", "host", "connection", "accept-encoding"];

$.is_debug = ($.isNode() ? process.env.IS_DEBUG : $.getdata(CK_DEBUG)) || "false";
$.messages = [];

function captureCookie() {
    try {
        const headers = cleanHeaders($request.headers || {});
        const lower = lowerKeys(headers);
        const token = lower["qm-user-token"] || "";
        const body = parseJSON($request.body, {});
        const old = parseJSON($.getdata(CK_KEY), {});
        const activityId = body.activityId || old.activityId || "";
        const appid = body.appid || old.appid || "wx26c7aaacfa017719";
        const storeId = lower["store-id"] || body.storeId || old.storeId || "";

        $.log(`[capture] token=${token ? "有" : "无"} activityId=${activityId || "无"} storeId=${storeId || "无"}`);
        if (!token || !storeId || !appid) {
            $.log("[capture] Cookie 字段不完整,已忽略本次请求");
            return;
        }
        if (!activityId) {
            $.log("[capture] 首次配置仍需进入签到页获取活动信息");
            return;
        }

        const oldToken = lowerKeys(old.headers || {})["qm-user-token"] || "";
        const data = {
            headers,
            activityId: String(activityId),
            storeId: String(storeId),
            appid: String(appid),
            capturedAt: Date.now(),
        };
        const saved = $.setdata(JSON.stringify(data), CK_KEY);
        const checked = parseJSON($.getdata(CK_KEY), {});
        if (!saved || checked.activityId !== data.activityId) {
            throw new Error("Cookie 写入失败");
        }
        if (oldToken !== token) $.setdata("", "linli_status"); // 新 Cookie 待签到验证,先撤掉旧的体检结果
        if (oldToken !== token) $.setdata(String(Date.now()), "linli_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
        if (!oldToken) {
            $.msg($.name, "✅ 林里 Cookie 获取成功", "可关闭抓包,定时自动签到");
        } else if (oldToken !== token) {
            $.msg($.name, "♻️ 林里 Cookie 已自动更新", "以后打开小程序首页即可更新,无需再进签到页");
        }
    } catch (e) {
        $.log(`[ERROR] Cookie 抓取异常: ${e.message || e}`);
    }
}

function maybeClear() {
    if (($.getdata(CK_CLEAR) || "false") !== "true") return false;
    $.setdata("", CK_KEY);
    $.setdata("false", CK_CLEAR);
    $.msg($.name, "🗑 已清除 Cookie", "重新进入林里小程序签到页抓取");
    return true;
}

function loadAuth() {
    const raw = $.isNode() ? process.env.LINLI_DATA : $.getdata(CK_KEY);
    const auth = parseJSON(raw, null);
    if (!auth || !auth.headers || !auth.activityId || !auth.storeId || !auth.appid) {
        saveStatus("none", "未抓取 Cookie");
        throw new Error("未配置 Cookie,请进入林里小程序签到页抓取");
    }
    return auth;
}

async function checkin(auth) {
    const headers = cleanHeaders(auth.headers);
    const common = { activityId: auth.activityId, appid: auth.appid };
    const before = await api(SIGN_BASE + "/userSignStatistics", headers, common);
    debug(before, "userSignStatistics(before)");
    assertAuth(before);

    if (isSigned(before)) {
        saveStatus("ok", "今日已签到", await duckAsset(headers, auth));
        $.messages.push(formatStatus("✨ 今日已签到", before));
        return;
    }

    const sign = await api(SIGN_BASE + "/takePartInSign", headers, {
        activityId: auth.activityId,
        storeId: auth.storeId,
        appid: auth.appid,
    });
    debug(sign, "takePartInSign");
    assertAuth(sign);

    if (sign && sign.status === true) {
        const rewards = rewardText(sign.data && sign.data.rewardDetailList);
        saveStatus("ok", `签到成功${rewards ? ` ${rewards}` : ""}`, await duckAsset(headers, auth));
        const after = await api(SIGN_BASE + "/userSignStatistics", headers, common);
        debug(after, "userSignStatistics(after)");
        $.messages.push(formatStatus(`✅ 签到成功${rewards ? `: ${rewards}` : ""}`, after));
        return;
    }

    const message = String((sign && sign.message) || "");
    if (/已签到|重复签到/.test(message)) {
        saveStatus("ok", "今日已签到", await duckAsset(headers, auth));
        $.messages.push("✨ 今日已签到");
        return;
    }
    saveStatus("fail", `签到失败: ${message || short(sign)}`);
    throw new Error(`签到失败: ${message || short(sign)}`);
}

// 鸭币余额:积分商城商品详情里带当前鸭币(userPoints),借「单杯免单券」这个商品查;查不到就不写
async function duckAsset(headers, auth) {
    const res = await api("https://webapi.qmai.cn/web/mall-apiserver/integral/item/goods/detail", headers, { goodsId: "1281777364363137025", appid: auth.appid });
    debug(res, "goods detail(鸭币)");
    const n = res && res.status === true && res.data ? Number(res.data.userPoints) : NaN;
    return Number.isFinite(n) ? `鸭币 ${n}` : undefined;
}

function api(url, headers, body) {
    return new Promise((resolve) => {
        const path = url.replace("https://webapi.qmai.cn/web", "");
        const opts = { url, headers, body: JSON.stringify(body) };
        $.post(opts, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] POST ${path}: ${short(err)}`);
                resolve(null);
                return;
            }
            const result = parseJSON(data, null);
            if (!result) $.log(`[ERROR] ${path} 响应解析失败: ${String(data || "").slice(0, 300)}`);
            resolve(result);
        });
    });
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
        try { old = JSON.parse($.getdata("linli_status") || "null"); } catch (e) {}
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport("linli_status", keep ? keepReward(keep, { s, msg, asset }) : { s, msg, asset }, { name: "林里", author: "MaYIHEI", run: "http://1.1.1.1/checkin/linli", open: "weixin://" });
}

function assertAuth(res) {
    if (!res) {
        saveStatus("fail", "网络无响应");
        throw new Error("网络无响应,请稍后重试");
    }
    const message = String(res.message || "");
    if ([9001, 10008, 41000].includes(Number(res.code)) || /token|登录|鉴权|未授权|失效|过期/i.test(message)) {
        saveStatus("cookie", `Cookie 已失效: ${message || `code=${res.code}`}`);
        throw new Error(`Cookie 已失效,请重新进入签到页抓取: ${message || `code=${res.code}`}`);
    }
}

function isSigned(res) {
    return !!(res && res.status === true && res.data && Number(res.data.signStatus) === 1);
}

function formatStatus(prefix, res) {
    const data = (res && res.data) || {};
    const days = Number(data.signDays);
    return Number.isFinite(days) && days > 0 ? `${prefix} · 连续 ${days} 天` : prefix;
}

function rewardText(list) {
    if (!Array.isArray(list)) return "";
    return list.map((item) => item && item.rewardName ? `+${item.sendNum || 1} ${item.rewardName}` : "").filter(Boolean).join("、");
}

function cleanHeaders(raw) {
    const out = {};
    Object.keys(raw || {}).forEach((key) => {
        if (key.startsWith(":")) return;
        if (DROP_HEADERS.includes(key.toLowerCase())) return;
        out[key] = raw[key];
    });
    if (!lowerKeys(out)["content-type"]) out["content-type"] = "application/json";
    return out;
}

function lowerKeys(obj) {
    const out = {};
    Object.keys(obj || {}).forEach((key) => { out[key.toLowerCase()] = obj[key]; });
    return out;
}

function parseJSON(value, fallback) {
    if (value && typeof value === "object") return value;
    try { return JSON.parse(value); } catch (_) { return fallback; }
}

function short(value) {
    return (typeof value === "string" ? value : JSON.stringify(value || {})).slice(0, 300);
}

function debug(content, title) {
    if ($.is_debug !== "true") return;
    $.log(`\n----- ${title} -----`);
    $.log(short(content));
    $.log("----- end -----\n");
}

if (typeof $request !== "undefined" && !CHECKIN_RUN) {
    captureCookie();
    $.done();
} else {
    (async () => {
        if (maybeClear()) return;
        const auth = loadAuth();
        await checkin(auth);
    })().catch((e) => {
        $.messages.push(`❌ ${e.message || e}`);
        $.logErr(e);
    }).finally(() => {
        if ($.messages.length) $.msg($.name, "", $.messages.join("\n"));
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

function script_youzan_youzan() {
/**
 * 影视飓风 · 影视飓风 Club 小程序每日签到领积分
 *
 * 抓取:打开影视飓风 Club 小程序 → 进「每日签到」页,自动抓登录 Cookie
 * 签到:cron 定时自动签到
 *
 * @Author: MaYIHEI <https://github.com/MaYIHEI/paperclip>
 * @Channel: Telegram 频道 https://t.me/mayihei
 * @Updated: 2026-12-11
 *
 * ===== Loon =====
 * [MITM]
 * hostname = h5.youzan.com
 * [Script]
 * request if ${url} ~= /^https:\/\/h5\.youzan\.com\/wscump\/checkin\/get_activity_by_yzuid_v2\.json\?.*app_id=wx92782ef90ebc836d/i then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js") with tag="影视飓风 Cookie", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youzan.png"
 * cron "55 8 * * *" then script("https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js") with tag="影视飓风签到", img_url="https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youzan.png"
 *
 * ===== Surge =====
 * [MITM]
 * hostname = %APPEND% h5.youzan.com
 * [Script]
 * 影视飓风 Cookie = type=http-request,pattern=^https:\/\/h5\.youzan\.com\/wscump\/checkin\/get_activity_by_yzuid_v2\.json\?.*app_id=wx92782ef90ebc836d,requires-body=false,max-size=0,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youzan.png
 * 影视飓风签到 = type=cron,cronexp=55 8 * * *,timeout=60,script-path=https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js,img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youzan.png
 *
 * ===== Quantumult X =====
 * [MITM]
 * hostname = h5.youzan.com
 * [rewrite_local]
 * ^https:\/\/h5\.youzan\.com\/wscump\/checkin\/get_activity_by_yzuid_v2\.json\?.*app_id=wx92782ef90ebc836d url script-request-header https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js
 * [task_local]
 * 55 8 * * * https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js, tag=影视飓风签到, img-url=https://raw.githubusercontent.com/MaYIHEI/pin/refs/heads/main/app/youzan.png, enabled=true
 *
 * ===== Stash =====
 * cron:
 *   script:
 *     - name: 影视飓风签到
 *       cron: '55 8 * * *'
 *       timeout: 60
 * http:
 *   mitm:
 *     - "h5.youzan.com"
 *   script:
 *     - match: ^https:\/\/h5\.youzan\.com\/wscump\/checkin\/get_activity_by_yzuid_v2\.json\?.*app_id=wx92782ef90ebc836d
 *       name: 影视飓风 Cookie
 *       type: request
 *       require-body: false
 * script-providers:
 *   影视飓风签到:
 *     url: https://raw.githubusercontent.com/MaYIHEI/paperclip/refs/heads/main/miniprogram/youzan/youzan.js
 *     interval: 86400
 */

const $ = new Env("影视飓风");

// 签到合集开启「统一通知」时不单独弹通知,结果由签到汇总统一发送
$.merge = typeof $argument === "string" ? /(^|&)merge=true(&|$)/.test($argument) : typeof $argument === "object" && !!$argument && $argument.merge === true; // Surge 传字符串,Loon 传对象
// 签到明细:签到时把要弹的通知原文存进 youzan_detail(一次运行弹多条就拼在一起),签到战报点开时显示;抓 Cookie 时不存;再跑只得到「今日已签」时战报仍显示上次的明细
{
    const post = $.msg.bind($), sent = [], run = Date.now(), capture = typeof $request !== "undefined" && !/^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
    $.msg = (t = "", s = "", b = "", ...o) => {
        if (!capture) {
            sent.push([s, b].filter(Boolean).join("\n"));
            const get = (k) => { try { return JSON.parse($.getdata(k) || "null"); } catch (e) { return null; } };
            const old = get("youzan_detail"), st = get("youzan_status");
            // 上一次运行的明细留作 prev:再跑一次只得到「今日已签」、状态保留了上次的奖励时,战报显示 prev
            const prev = old && old.r !== run ? (st && st.t >= (old.r || 0) ? { t: old.t, r: old.r, text: old.text } : old.prev) : old && old.prev;
            $.setdata(JSON.stringify({ t: Date.now(), r: run, text: sent.join("\n\n").slice(0, 4000), prev }), "youzan_detail");
        }
        return $.merge ? console.log([t, s, b].filter((x) => typeof x === "string" && x).join("\n")) : post(t, s, b, ...o);
    };
}

// 补签入口:请求 http://1.1.1.1/checkin/youzan 时现跑一次签到,跑完把本脚本的签到状态作为响应返回
const CHECKIN_RUN = typeof $request !== "undefined" && /^http:\/\/1\.1\.1\.1\/checkin\//.test($request.url);
if (CHECKIN_RUN) { const end = $.done.bind($); $.done = () => end({ response: { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" }, body: $.getdata("youzan_status") || "{}" } }); }

const SCRIPT_VERSION = "2026-12-11.r2"; // 改一次 +1,确认拉到最新版
$.log(`[INFO] 脚本版本 ${SCRIPT_VERSION}`);

const CK_KEY = "youzan_data"; // {appId, kdtId, checkinId, token, extra}
const CLEAR_KEY = "youzan_clear";
const DEBUG_KEY = "youzan_debug";
const STATUS_KEY = "youzan_status";
const API = "https://h5.youzan.com";
const UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 27_0_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.81(0x18005126) NetType/WIFI Language/zh_CN";
const CAPTURE_HINT = "ℹ️ 重新抓取:打开影视飓风 Club 小程序 → 进「每日签到」页";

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
            saveStatus("fail", String(e).slice(0, 40));
            $.msg($.name, "❌ 运行异常", `❌ ${String(e).slice(0, 200)}`);
        }
    })().finally(() => $.done());
}

// ─── 抓 Cookie ───────────────────────────────────────────────────────────────
function getCookie() {
    $.log(`[INFO] 抓取钩子触发 ${$request.url}`);
    const q = query($request.url);
    const h = $request.headers || {};
    const extra = Object.keys(h).filter((k) => k.toLowerCase() === "extra-data").map((k) => h[k])[0];
    if (!q.kdt_id || !q.app_id || !q.checkinId || !q.access_token || !extra) {
        $.log(`[WARN] 缺字段,跳过 kdt_id=${q.kdt_id} app_id=${q.app_id} checkinId=${q.checkinId} token=${!!q.access_token} extra=${!!extra}`);
        return;
    }
    const old = parseJSON($.getdata(CK_KEY)) || {};
    // 进签到页会连发几次同一请求,凭据没变就不重复通知
    if (old.token === q.access_token && old.extra === extra && old.checkinId === q.checkinId) {
        $.log("[INFO] Cookie 未变化");
        return;
    }
    $.setdata(JSON.stringify({ appId: q.app_id, kdtId: q.kdt_id, checkinId: q.checkinId, token: q.access_token, extra }), CK_KEY);
    $.setdata("", STATUS_KEY); // 新 Cookie 待签到验证,先撤掉旧的结果
    $.msg($.name, "✅ 影视飓风 Cookie 获取成功", `access_token: ${mask(q.access_token)}`);
    $.setdata(String(Date.now()), "youzan_ck"); // Cookie 抓取时间(变了才记),签到战报显示 Cookie 已用几天
}

// ─── 签到 ────────────────────────────────────────────────────────────────────
async function main() {
    const ck = parseJSON($.getdata(CK_KEY));
    if (!ck || !ck.token) {
        saveStatus("none", "未抓取 Cookie");
        $.msg($.name, "🚫 缺少 Cookie", "ℹ️ 抓取:开启重写规则，打开影视飓风 Club 小程序 → 进「每日签到」页");
        return;
    }
    const qs = `checkinId=${ck.checkinId}&app_id=${ck.appId}&kdt_id=${ck.kdtId}&access_token=${ck.token}`;
    const headers = { "content-type": "application/json", "extra-data": ck.extra, "user-agent": UA, "referer": `https://servicewechat.com/${ck.appId}/18/page-frame.html` };
    const fail = (s, m) => {
        saveStatus(s, m);
        $.msg($.name, s === "cookie" ? "🚫 Cookie 已失效" : "❌ 签到失败", s === "cookie" ? `❌ 登录:已失效\n${CAPTURE_HINT}` : `❌ 每日签到:${m}`);
    };
    const already = (days) => {
        const tail = days ? ` · 连签 ${days} 天` : "";
        saveStatus("ok", `今日已签到${tail}`);
        $.msg($.name, "✨ 今日已签到", `✅ 每日签到:今日已签${days ? `\nℹ️ 连续签到:${days} 天` : ""}`);
    };

    // 1. 查今日签到状态
    const info = await request(`${API}/wscump/checkin/get_activity_by_yzuid_v2.json?${qs}`, headers);
    if (!info) return fail("fail", "签到状态查询无响应，稍后手动运行一次");
    if (info.code !== 0 || !info.data) {
        $.log(`[ERROR] 签到状态查询失败: ${JSON.stringify(info).slice(0, 300)}`);
        return fail("fail", `签到状态查询失败 ${info.msg || `code=${info.code}`}`.slice(0, 40));
    }
    if (info.data.isOpen === false) return fail("fail", "签到活动已关闭");
    if (info.data.isCheckin) return already(info.data.continuesDay);

    // 2. 签到(登录失效时服务端拿不到用户,状态查询照样回「未签」,要到这一步才报错)
    const res = await request(`${API}/wscump/checkin/checkinV2.json?${qs}`, headers);
    if (!res) return fail("fail", "签到请求无响应，稍后手动运行一次");
    if (res.code === 1000030071) return already(info.data.continuesDay);
    if (res.code === 1000000002 || /userId/.test(res.msg || "")) return fail("cookie", "登录已失效");
    const d = res.data || {};
    if (res.code !== 0 || !d.success) {
        $.log(`[ERROR] 签到失败: ${JSON.stringify(res).slice(0, 300)}`);
        return fail("fail", `签到失败 ${res.msg || `code=${res.code}`}`.slice(0, 40));
    }
    const reward = (d.list || []).filter((x) => x.isSuccess !== false).map((x) => (x.infos && x.infos.title) || "").filter(Boolean).join("、") || "成功";

    // 3. 签到后再查一次连签天数
    const after = await request(`${API}/wscump/checkin/get_activity_by_yzuid_v2.json?${qs}`, headers);
    const days = after && after.data && after.data.continuesDay;
    saveStatus("ok", `+${reward}${days ? ` · 连签 ${days} 天` : ""}`);
    $.msg($.name, "✅ 签到成功", `✅ 每日签到:+${reward}${days ? `\nℹ️ 连续签到:${days} 天` : ""}`);
}

// ─── 工具函数 ─────────────────────────────────────────────────────────────────
function mask(s) {
    if (!s || s.length < 12) return "***";
    return s.slice(0, 6) + "..." + s.slice(-4);
}

function query(url) {
    const out = {};
    (url.split("?")[1] || "").split("&").forEach((p) => {
        const i = p.indexOf("=");
        if (i > 0) out[p.slice(0, i)] = decodeURIComponent(p.slice(i + 1));
    });
    return out;
}

function request(url, headers) {
    return new Promise((resolve) => {
        $.get({ url, headers }, (err, resp, data) => {
            if (err) {
                $.log(`[ERROR] ${url.split("?")[0]} ${err}`);
                return resolve(null);
            }
            debug(`${url.split("?")[0]} → ${String(data).slice(0, 500)}`);
            const j = parseJSON(data);
            if (!j) $.log(`[ERROR] ${url.split("?")[0]} 响应不是 JSON: ${String(data).slice(0, 300)}`);
            resolve(j || { msg: `HTTP ${resp && resp.statusCode} ${String(data).slice(0, 100)}` });
        });
    });
}

// 记录本次结果,供「签到汇总」:ok 正常 / cookie 需重新抓取 / fail 其他失败 / none 未使用
function saveStatus(s, msg) {
    msg = String(msg).slice(0, 100);
    const rec = { s, msg };
    // 同一天已有带奖励的成功记录时,再次运行得到的「今日已签」不覆盖它的奖励文字
    let keep = null;
    if (s === "ok" && /^今日已/.test(msg)) {
        const old = parseJSON($.getdata(STATUS_KEY));
        if (old && old.s === "ok" && !/^今日已/.test(old.msg) && day(old.t) === day(Date.now())) keep = old;
    }
    checkinReport(STATUS_KEY, keep ? keepReward(keep, rec) : rec, { name: "影视飓风", author: "MaYIHEI", run: "http://1.1.1.1/checkin/youzan", open: "weixin://" });
}

// 北京时间 YYYY-MM-DD
function day(t) {
    return new Date(t + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

function parseJSON(s) {
    try { return JSON.parse(s); } catch (e) { return null; }
}

// 调试日志:BoxJS 设 youzan_debug=true 才打印接口原始响应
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
