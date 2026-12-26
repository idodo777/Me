// @pipe-pmod 1 module
// 汽水音乐去广告（Pipe .pmod 版）
// 上游作者: 豆豆大人（自研）；上游更新时间: 0.4（2026-12-02 抓包）
// 拦截数量: 13；脚本数量: 1
// 来源: https://github.com/idodo777/Me/tree/main/BDmusic
// 规则 10 条 + 开屏脚本 2 处注册；脚本用仓库 yaml 实际指向的 BDmusic-v04.js。解密只留脚本主机，REJECT 域名不解密。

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
const bdScript = (() => {
// 汽水音乐去广告
return async function (ctx) {
  try {
    if (!ctx.response) return {};
    const url = (ctx.request && ctx.request.url) || "";
    let s = "";
    try {
      s = await ctx.response.text();
    } catch (e) {
      return {};
    }
    if (!s) return {};
    let o;
    try {
      o = JSON.parse(s);
    } catch (e) {
      return {};
    }
    if (!o || typeof o !== "object") return {};

    // 开屏拉取：launches 置空
    if (/\/luna\/advert\/splash\/(brand|launch)\/retrieve/.test(url)) {
      if (!Array.isArray(o.launches)) return {};
      if (o.launches.length === 0) return {};
      o.launches = [];
      return { body: JSON.stringify(o) };
    }

    // 广告配置：开屏清干净
    if (/\/luna\/ads\/config/.test(url)) {
      let changed = false;
      if (Array.isArray(o.ad_unit_configs)) {
        for (const cfg of o.ad_unit_configs) {
          if (!cfg || typeof cfg !== "object") continue;
          const scene = cfg.ad_supported_scene;
          if (!scene || scene.ad_type !== 1) continue;
          if (typeof cfg.show_time_ms === "number" && cfg.show_time_ms !== 1) {
            cfg.show_time_ms = 1;
            changed = true;
          }
          if (typeof cfg.cold_realtime_load_timeout_ms === "number" && cfg.cold_realtime_load_timeout_ms !== 100) {
            cfg.cold_realtime_load_timeout_ms = 100;
            changed = true;
          }
          if (typeof cfg.hot_realtime_load_timeout_ms === "number" && cfg.hot_realtime_load_timeout_ms !== 100) {
            cfg.hot_realtime_load_timeout_ms = 100;
            changed = true;
          }
          if (typeof cfg.freq_per_day === "number" && cfg.freq_per_day !== 0) {
            cfg.freq_per_day = 0;
            changed = true;
          }
          if (Array.isArray(cfg.ad_sources) && cfg.ad_sources.length !== 0) {
            cfg.ad_sources = [];
            changed = true;
          }
        }
      }
      if (o.splash_config && typeof o.splash_config === "object") {
        if (Array.isArray(o.splash_config.adn_groups) && o.splash_config.adn_groups.length !== 0) {
          o.splash_config.adn_groups = [];
          changed = true;
        }
        const dsp = o.splash_config.dsp_config;
        if (dsp && typeof dsp === "object" && Array.isArray(dsp.dsp_list) && dsp.dsp_list.length !== 0) {
          dsp.dsp_list = [];
          changed = true;
        }
      }
      if (!changed) return {};
      return { body: JSON.stringify(o) };
    }

    return {};
  } catch (e) {
    return {};
  }
}

})();

export default {
  meta:{name:"汽水音乐去广告",desc:"拦截广告域名并清空开屏拉取与开屏配置。",author:"豆豆大人",version:"0.5",homepage:"https://github.com/idodo777/Me/tree/main/BDmusic",platforms:["ios"]},
  configure(ctx){
    ctx.rules(['DOMAIN,ads5-normal-hl.zijieapi.com,REJECT', 'DOMAIN,win.gdt.qq.com,REJECT', 'DOMAIN,v2.gdt.qq.com,REJECT', 'DOMAIN,pgdt.ugdtimg.com,REJECT', 'DOMAIN,gdt.qq.com,REJECT', 'DOMAIN,open.e.kuaishou.com,REJECT', 'DOMAIN,imp.voiceads.cn,REJECT', 'DOMAIN,p9-ad-sign.byteimg.com,REJECT', 'DOMAIN,tap-dsp.iem.taptap.cn,REJECT', 'DOMAIN,dig.bdurl.net,REJECT']);
    ctx.handler("splash",{type:"response",url:"*://api5-lf.qishui.com/luna/advert/splash/*/*"});
    ctx.handler("config",{type:"response",url:"*://api5-lf.qishui.com/luna/ads/config*"});
  },
  handlers:{
    splash:{response:async(request,response,pipe)=>__apply(await bdScript(__ctx(pipe,{request,response})),response)},
    config:{response:async(request,response,pipe)=>__apply(await bdScript(__ctx(pipe,{request,response})),response)},
  },
};
