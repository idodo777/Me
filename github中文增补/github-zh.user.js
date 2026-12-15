// ==UserScript==
// @name         GitHub 汉化
// @namespace    idodo777
// @version      1.0
// @description  GitHub 页面英文汉化
// @match        https://github.com/*
// @grant        none
// ==/UserScript==
(function(){
const map={
'Commit changes...':'提交更改...','Cancel changes':'取消更改','Load diff':'加载差异',
'This file was deleted.':'此文件已删除。','Actions':'操作','More':'更多',
'Code':'代码','Issues':'议题','Pull requests':'拉取请求','Discussions':'讨论',
'Settings':'设置','Delete':'删除','Edit':'编辑','Save':'保存','Cancel':'取消',
'Create':'创建','Update':'更新','Add file':'添加文件','Upload files':'上传文件',
'Go to file':'转到文件','Search':'搜索','Sign in':'登录','Sign out':'退出',
'Your repositories':'你的仓库','New repository':'新建仓库','Fork':'复刻',
'Star':'星标','Watch':'关注','Branches':'分支','Tags':'标签','Releases':'发布',
'Contributors':'贡献者','About':'关于','README':'自述文件','License':'许可证',
'Clone':'克隆','Download ZIP':'下载 ZIP','Open with':'打开方式',
'Commit':'提交','Commits':'提交记录','History':'历史','Blame':'追溯',
'Raw':'原始','Copy':'复制','Copied!':'已复制！','Delete file':'删除文件',
'Delete directory':'删除目录','Rename':'重命名','Move':'移动',
'Propose changes':'提议更改','Create pull request':'创建拉取请求',
'Merge pull request':'合并拉取请求','Close':'关闭','Reopen':'重新打开',
'Commit changes':'提交更改','Commit message':'提交说明','Extended description':'详细说明',
'Add an optional extended description...':'添加可选的详细说明...',
'There was an error committing your changes:':'提交更改时出错：',
'See what changed':'查看变更','Learn more':'了解更多',
'Create a':'创建','new branch':'新分支','for this commit':'用于此次提交',
'about pull requests':'关于拉取请求','Commit directly to the':'直接提交到',
'Comment':'评论','Review':'审查','Approve':'批准','Request changes':'请求更改'
};
function tr(n){
 if(n.nodeType===3){const t=n.textContent.trim();if(map[t])n.textContent=n.textContent.replace(t,map[t]);}
 else if(n.nodeType===1&&!/SCRIPT|STYLE|TEXTAREA|INPUT/.test(n.tagName)){
  n.childNodes.forEach(tr);
  if(n.placeholder&&map[n.placeholder])n.placeholder=map[n.placeholder];
  if(n.title&&map[n.title])n.title=map[n.title];
 }
}
tr(document.body);
new MutationObserver(ms=>ms.forEach(m=>m.addedNodes.forEach(tr))).observe(document.body,{childList:true,subtree:true});
})();
