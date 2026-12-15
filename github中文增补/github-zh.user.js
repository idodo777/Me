// ==UserScript==
// @name         GitHub 汉化
// @namespace    idodo777
// @version      2.0
// @description  GitHub 页面英文汉化
// @match        https://github.com/*
// @grant        none
// ==/UserScript==
(function(){
const phrases={
'Commit changes...':'提交更改...','Cancel changes':'取消更改','Load diff':'加载差异',
'This file was deleted.':'此文件已删除。','Commit changes':'提交更改',
'Commit message':'提交说明','Extended description':'详细说明',
'Add an optional extended description...':'添加可选的详细说明...',
'There was an error committing your changes:':'提交更改时出错：',
'See what changed':'查看变更','Learn more about pull requests':'了解拉取请求',
'Learn more':'了解更多','Go to file':'转到文件','Add file':'添加文件',
'Upload files':'上传文件','New repository':'新建仓库','Your repositories':'你的仓库',
'Pull requests':'拉取请求','Create pull request':'创建拉取请求',
'Merge pull request':'合并拉取请求','Delete file':'删除文件','Delete directory':'删除目录',
'Download ZIP':'下载 ZIP','Sign in':'登录','Sign out':'退出','Saving...':'保存中...',
'Loading':'加载中','Please wait':'请稍候','Are you sure?':'确定吗？',
'This action cannot be undone':'此操作无法撤销','Last commit':'上次提交',
'View all':'查看全部','Show more':'显示更多','Show less':'收起',
'Open':'打开','Closed':'已关闭','Merged':'已合并','Draft':'草稿'
};
const words={
Actions:'操作',More:'更多',Code:'代码',Issues:'议题',Discussions:'讨论',Settings:'设置',
Delete:'删除',Edit:'编辑',Save:'保存',Cancel:'取消',Create:'创建',Update:'更新',
Search:'搜索',Fork:'复刻',Star:'星标',Watch:'关注',Branches:'分支',Tags:'标签',
Releases:'发布',Contributors:'贡献者',About:'关于',License:'许可证',Clone:'克隆',
Commit:'提交',Commits:'提交记录',History:'历史',Blame:'追溯',Raw:'原始',Copy:'复制',
Rename:'重命名',Move:'移动',Close:'关闭',Reopen:'重新打开',Comment:'评论',Review:'审查',
Approve:'批准',Branch:'分支',File:'文件',Files:'文件',Directory:'目录',Repository:'仓库',
Repositories:'仓库',Profile:'个人资料',Notifications:'通知',Followers:'关注者',
Following:'正在关注',Overview:'概览',Projects:'项目',Packages:'软件包',Security:'安全',
Insights:'洞察',Wiki:'维基',New:'新建',Add:'添加',Remove:'移除',Change:'更改',
Changes:'更改',View:'查看',Download:'下载',Upload:'上传',Share:'分享',Public:'公开',
Private:'私有',Owner:'所有者',Member:'成员',Team:'团队',Organization:'组织',
Description:'说明',Title:'标题',Name:'名称',Language:'语言',Version:'版本',
Date:'日期',Time:'时间',Author:'作者',Message:'说明',Details:'详情',Summary:'摘要',
Preview:'预览',Write:'撰写',Submit:'提交',Confirm:'确认',Continue:'继续',Back:'返回',
Next:'下一步',Done:'完成',Yes:'是',No:'否',All:'全部',None:'无',Default:'默认',
Enable:'启用',Disable:'禁用',Enabled:'已启用',Disabled:'已禁用',Active:'活跃',
Archived:'已归档',Pinned:'已置顶',Popular:'热门',Recent:'最近',Created:'创建于',
Updated:'更新于',Pushed:'推送于',Stars:'星标',Forks:'复刻',Watching:'关注中',
Followers2:'',Agents:'智能体',Copilot:'智能助手',Saving:'保存中',Loading2:'加载中',
Deleting:'删除中',Creating:'创建中',Updating:'更新中',Renaming:'重命名中'
};
function trText(t){
 const s=t.trim();if(!s)return t;
 if(phrases[s])return t.replace(s,phrases[s]);
 let out=s,hit=false;
 for(const k in phrases){if(out.includes(k)){out=out.split(k).join(phrases[k]);hit=true;}}
 out=out.replace(/[A-Za-z]+/g,w=>{
  const c=w[0].toUpperCase()+w.slice(1);
  if(words[c]){hit=true;return words[c];}
  if(words[w]){hit=true;return words[w];}
  return w;
 });
 return hit?t.replace(s,out):t;
}
function tr(n){
 if(n.nodeType===3){const v=trText(n.textContent);if(v!==n.textContent)n.textContent=v;}
 else if(n.nodeType===1&&!/SCRIPT|STYLE|TEXTAREA|INPUT|CODE|PRE/.test(n.tagName)){
  n.childNodes.forEach(tr);
  ['placeholder','title','aria-label'].forEach(a=>{
   const v=n.getAttribute&&n.getAttribute(a);
   if(v){const x=trText(v);if(x!==v)n.setAttribute(a,x);}
  });
 }
}
tr(document.body);
new MutationObserver(ms=>ms.forEach(m=>m.addedNodes.forEach(tr))).observe(document.body,{childList:true,subtree:true});
})();
