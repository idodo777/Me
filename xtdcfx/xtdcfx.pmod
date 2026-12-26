// @pipe-pmod 1 module
// 系统电池分析（Pipe .pmod 版）
// 上游作者: ddm1023；上游更新时间: 本地声明式重 build 版
// 拦截数量: 1；脚本数量: 0
// 来源: https://github.com/idodo777/Me/tree/main/xtdcfx

export default {
  meta:{name:"系统电池分析",desc:"解锁会员。",author:"ddm1023",version:"0.1",homepage:"https://github.com/idodo777/Me/tree/main/xtdcfx",platforms:["ios"]},
  configure(ctx){
    ctx.http({
      decrypt:{hosts:["apis.zhangthree.cn"]},
      bodies:[{match:"^https?://apis\\.zhangthree\\.cn/vip/storekit/purchases/sync",jq:"if type != \"object\" then . elif (.data | type) != \"object\" then . else .data += {\"member\":true,\"adFree\":true,\"entitlementStatus\":\"ACTIVE\",\"risk\":\"LOW\",\"action\":\"ALLOW\",\"serverVerifiedUntil\":\"2099-09-09T09:09:09Z\",\"vip\":true,\"expiresAt\":\"2099-09-09T09:09:09Z\",\"privileges\":[\"member\",\"vip\",\"ad_free\"],\"offlineGraceUntil\":\"2099-09-09T09:09:09Z\",\"signedEntitlementToken\":\"TEST_SIGNED_ENTITLEMENT_TOKEN\"} end"}],
    });
  },
};
