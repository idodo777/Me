// @pipe-pmod 1 module
// 吾爱破解签到（Pipe .pmod 版）
// 上游作者: 自研（参考 Yuheng0101/ONZ3V）；上游更新时间: 本地 wuai 版（上游脚本 v1.1.5，2026-06-10）
// 拦截数量: 0；脚本数量: 2
// 来源: https://github.com/idodo777/Me/tree/main/52pojie
// 按仓库 wuai.yaml（自研版）移植：抓 Cookie + 每天 10:30 签到；凭证只存 Pipe storage，不进文件。

// Egern ctx 垫片：原脚本逻辑原样，只把 ctx.env/storage/notify/http/request/response 接到 Pipe handler。
function __plainHeaders(h){const o={};try{for(const k of h.keys())o[k.toLowerCase()]=h.get(k);}catch(e){}o.get=(n)=>{try{return h.get(n);}catch(e){return o[String(n).toLowerCase()]||null;}};return o;}
function __wrapMsg(m){if(!m)return undefined;return{url:m.url,method:m.method,status:m.status,headers:__plainHeaders(m.headers),text:()=>m.clone().text(),json:()=>m.clone().json(),arrayBuffer:()=>m.clone().arrayBuffer(),bytes:async()=>new Uint8Array(await m.clone().arrayBuffer())};}
async function __fetch(method,url,opts={}){const o={method,headers:opts.headers||{}};if(opts.body!==undefined)o.body=typeof opts.body==='string'||opts.body instanceof Uint8Array?opts.body:JSON.stringify(opts.body);if(opts.policy)o.policy=opts.policy;if(opts.followRedirect===false||opts.redirect==='manual')o.redirect='manual';if(opts.timeout)o.signal=AbortSignal.timeout(opts.timeout);const r=await fetch(url,o);return{status:r.status,headers:__plainHeaders(r.headers),text:()=>r.clone().text(),json:()=>r.clone().json(),arrayBuffer:()=>r.clone().arrayBuffer(),bytes:async()=>new Uint8Array(await r.clone().arrayBuffer())};}
function __ctx(pipe,opts={}){return{env:opts.env||{},widgetFamily:opts.family,device:opts.device||{isDarkMode:false},
storage:{get:(k)=>pipe.storage.get(k)??null,set:(k,v)=>pipe.storage.set(k,v),getJSON:(k)=>{const v=pipe.storage.get(k);return v===undefined?null:v;},setJSON:(k,v)=>pipe.storage.set(k,v)},
notify:(n)=>pipe.notify({title:n.title,subtitle:n.subtitle,body:n.body,url:n.url||(n.action&&n.action.url),copy:n.copy}),
http:{get:(u,o)=>__fetch('GET',u,o),post:(u,o)=>__fetch('POST',u,o)},
request:__wrapMsg(opts.request),response:__wrapMsg(opts.response),abort:()=>({__abort:true})};}
function __apply(result,response){if(!result||typeof result!=='object')return undefined;if(result.__abort)return Response.error();if(result.body!==undefined||result.status!==undefined){const st=result.status||(response&&response.status)||200;return new Response(st===204||st===205||st===304?null:(result.body??null),{status:st,headers:result.headers||(response?Object.fromEntries(response.headers.entries()):{})});}return undefined;}
function __widgetText(o,lines=[]){if(!o||typeof o!=='object')return lines;if(o.type==='text'&&o.text)lines.push(String(o.text));for(const c of o.children||[])__widgetText(c,lines);return lines;}
const captureScript = (() => {
// 吾爱破解 · 抓取 Cookie（Egern 原生版）
// 命中 home.php 请求时读取 Cookie 头，含 _auth 才保存；抓到后请关掉模块里的抓取开关。
return async function (ctx) {
  // 抓取开关（模块设置页 GETCK）：关掉后直接放行，不抓取、不通知；未设置默认开
  if (ctx.env && ctx.env.GETCK === "false") return {};
  try {
    const ck = ctx.request.headers.get('cookie') || '';
    if (ck && ck.includes('_auth=')) {
      const old = ctx.storage.get('wuai_cookie');
      if (old !== ck) ctx.storage.set('wuai_cookie', ck);
      const last = Number(ctx.storage.get('wuai_ck_time') || 0);
      const now = Date.now();
      if (old !== ck || now - last >= 6 * 3600 * 1000) {
        ctx.storage.set('wuai_ck_time', String(now));
        ctx.notify({ title: '吾爱破解', body: '✅ Cookie 抓取成功，可以关掉抓取开关了' });
      }
    }
  } catch (e) {}
  return {};
}

})();
const signScript = (() => {
// 吾爱破解 · 每日签到（Egern 原生版 v4）
// 机制：带完整 Cookie 领取 Discuz 签到任务 home.php?mod=task&do=apply&id=2，按返回文案判读结果；任何结果都发通知。
// 注意：Cookie 必须原样全发——站点防护会在浏览器里写验证 Cookie，只发 _auth/_saltkey 会被防护直接 400 拦掉（上游脚本的过滤写法已实锤 400）。
// 另：签到接口受站点防护（waf_zw_verify）保护，撞上验证页/400 时按通知里的办法在浏览器里过验证后重新抓 Cookie。
return async function (ctx) {
  const TITLE = '吾爱破解签到';
  try {
    const ck = ctx.storage.get('wuai_cookie');
    if (!ck || !String(ck).includes('_auth=')) {
      ctx.notify({ title: TITLE, body: '❌ 还没有可用的 Cookie：打开模块的抓取开关，去吾爱破解刷新一次主页，抓到后再关掉开关' });
      return;
    }
    const resp = await ctx.http.get('https://www.52pojie.cn/home.php?mod=task&do=apply&id=2', {
      headers: {
        'Cookie': String(ck),
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:101.0) Gecko/20100101 Firefox/101.0',
        'Referer': 'https://www.52pojie.cn/home.php'
      },
      timeout: 30000
    });
    const body = await resp.text();
    let msg;
    if (/waf_zw_verify|zw_verify/.test(body)) {
      msg = '🛡️ 站点弹了人机验证（waf）：去浏览器打开吾爱破解过一次验证，再开抓取开关刷新主页重新抓 Cookie，之后定时签到才会通';
    } else if (/暂停签到|开放注册/.test(body)) {
      msg = '⏸️ 吾爱开放注册期间暂停签到，站点恢复后会自动继续，不用管';
    } else if (/恭喜|已完成|签到成功/.test(body)) {
      msg = '✅ 签到成功';
    } else if (/下期再来|已经签到|已签到|今日已签/.test(body)) {
      msg = '⚠️ 今天已经签过了';
    } else if (/先登录|需要登录|尚未登录/.test(body)) {
      msg = '❌ Cookie 已失效，重新抓一次';
    } else if (resp.status === 400) {
      msg = '🛡️ 请求被站点防护拦了（400）：去浏览器打开吾爱破解，确认能正常打开、过掉验证，再开抓取开关刷新主页重新抓 Cookie';
    } else if (resp.status === 403) {
      msg = '⚠️ 服务器暂停签到（403）';
    } else {
      const snippet = body.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 60);
      msg = '❓ 服务器返回未识别（HTTP ' + resp.status + '）：' + snippet;
    }
    ctx.notify({ title: TITLE, body: msg });
  } catch (e) {
    ctx.notify({ title: TITLE, body: '❌ 签到出错：' + (e && e.message ? e.message : String(e)) });
  }
}

})();

export default {
  meta:{name:"52破解",desc:"吾爱破解抓 Cookie 后每天 10:30 自动签到，抓到后关掉抓取开关。",author:"豆豆大人 & Muse聪明豆",version:"0.1",homepage:"https://github.com/idodo777/Me/tree/main/52pojie",platforms:["ios"]},
  settings:{getck:{type:"switch",title:"抓取 Cookie",desc:"登录吾爱破解并刷新主页抓 Cookie，抓到后关闭。",default:true}},
  connects:["www.52pojie.cn"],
  configure(ctx){
    ctx.handler("capture",{type:"request",url:"https://www.52pojie.cn/home.php*"});
    ctx.handler("sign",{type:"cron",cron:"30 10 * * *",timeout:"60s"});
  },
  handlers:{
    capture:{request:async(request,pipe)=>{await captureScript(__ctx(pipe,{request,env:{GETCK:pipe.settings.getck?"true":"false"}}));}},
    sign:{cron:async(run,pipe)=>{await signScript(__ctx(pipe,{}));}},
  },
};
