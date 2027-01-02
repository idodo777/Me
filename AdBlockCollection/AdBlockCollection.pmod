// 去广告合集（Pipe 原生 .pmod 版）
// 拦截数量：3
// 脚本数量：2
// 按 Pipe 新规范（具名导出 meta + handlers）重做，功能与 Surge 版一致。

export const meta = {
  api: 1,
  id: "me.idodo777.ad-block-collection",
  name: "去广告合集",
  desc: "拦截邮储/浦大喜奔/买单吧开屏广告 1.0",
  version: "1.0",
  homepage: "https://github.com/idodo777/Me/tree/main/AdBlockCollection",
  system: ["ios"],
  permissions: ["mitm"],
  mitm: [
    "login-service.mobile-bank.psbc.com",
    "image.spdbccc.com.cn",
    "images.spdbccc.com.cn",
    "creditcardapp.bankcomm.cn",
    "creditcardapp.bankcomm.com",
    "creditcard.bankcomm.cn",
    "creditcard.bankcomm.com",
  ],
};

// meta.mitm 只是权限声明，layer.decrypt 才是真正开启解密的名单（2027-01-01 糖心实测）
export const layer = {
  decrypt: [
    "login-service.mobile-bank.psbc.com",
    "image.spdbccc.com.cn",
    "images.spdbccc.com.cn",
    "creditcardapp.bankcomm.cn",
    "creditcardapp.bankcomm.com",
    "creditcard.bankcomm.cn",
    "creditcard.bankcomm.com",
  ],
};

// ==========================
// 普大喜奔开屏尺寸拦截
// 仅拦截实际分辨率为 1125 x 1931 的图片,非苹果17手机自行修改分辨率,否则不生效.
// 支持 JPEG / JPG / PNG / GIF / WebP，其他尺寸、其他格式全部放行
// ==========================

const TARGET_WIDTH = 1125;
const TARGET_HEIGHT = 1931;

function readBE32(bytes, offset) {
  return (
    ((bytes[offset] << 24) >>> 0) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3]
  ) >>> 0;
}

function getPNGSize(bytes) {
  if (bytes.length < 24) return null;
  const isPNG =
    bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e &&
    bytes[3] === 0x47 && bytes[4] === 0x0d && bytes[5] === 0x0a &&
    bytes[6] === 0x1a && bytes[7] === 0x0a;
  if (!isPNG) return null;
  return { type: "PNG", width: readBE32(bytes, 16), height: readBE32(bytes, 20) };
}

function getGIFSize(bytes) {
  if (bytes.length < 10) return null;
  const isGIF =
    bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 &&
    bytes[3] === 0x38 && (bytes[4] === 0x37 || bytes[4] === 0x39) &&
    bytes[5] === 0x61;
  if (!isGIF) return null;
  return {
    type: "GIF",
    width: bytes[6] | (bytes[7] << 8),
    height: bytes[8] | (bytes[9] << 8),
  };
}

function getJPEGSize(bytes) {
  if (bytes.length < 4 || bytes[0] !== 0xff || bytes[1] !== 0xd8) return null;
  let pos = 2;
  while (pos + 8 < bytes.length) {
    if (bytes[pos] !== 0xff) { pos++; continue; }
    while (pos < bytes.length && bytes[pos] === 0xff) pos++;
    if (pos >= bytes.length) break;
    const marker = bytes[pos++];
    if (
      marker === 0xd8 || marker === 0xd9 || marker === 0x01 ||
      (marker >= 0xd0 && marker <= 0xd7)
    ) continue;
    if (pos + 1 >= bytes.length) break;
    const segmentLength = (bytes[pos] << 8) | bytes[pos + 1];
    if (segmentLength < 2 || pos + segmentLength > bytes.length) break;
    const isSOF =
      marker === 0xc0 || marker === 0xc1 || marker === 0xc2 || marker === 0xc3 ||
      marker === 0xc5 || marker === 0xc6 || marker === 0xc7 || marker === 0xc9 ||
      marker === 0xca || marker === 0xcb || marker === 0xcd || marker === 0xce ||
      marker === 0xcf;
    if (isSOF && segmentLength >= 7) {
      const height = (bytes[pos + 3] << 8) | bytes[pos + 4];
      const width = (bytes[pos + 5] << 8) | bytes[pos + 6];
      return { type: "JPEG", width, height };
    }
    pos += segmentLength;
  }
  return null;
}

function getWebPSize(bytes) {
  if (bytes.length < 30) return null;
  const riff = String.fromCharCode(bytes[0],bytes[1],bytes[2],bytes[3]);
  const webp = String.fromCharCode(bytes[8],bytes[9],bytes[10],bytes[11]);
  if (riff !== "RIFF" || webp !== "WEBP") return null;
  const kind = String.fromCharCode(bytes[12],bytes[13],bytes[14],bytes[15]);
  if (kind === "VP8X") {
    const w = 1 + (bytes[24] | (bytes[25]<<8) | (bytes[26]<<16));
    const h = 1 + (bytes[27] | (bytes[28]<<8) | (bytes[29]<<16));
    return { type: "WebP", width: w, height: h };
  }
  if (kind === "VP8L") {
    if (bytes[20] !== 0x2f) return null;
    const bits = bytes[21] | (bytes[22]<<8) | (bytes[23]<<16) | (bytes[24]<<24);
    return { type: "WebP", width: 1 + (bits & 0x3fff), height: 1 + ((bits>>>14) & 0x3fff) };
  }
  if (kind === "VP8 ") {
    if (bytes[23]!==0x9d || bytes[24]!==0x01 || bytes[25]!==0x2a) return null;
    const w = (bytes[26] | (bytes[27]<<8)) & 0x3fff;
    const h = (bytes[28] | (bytes[29]<<8)) & 0x3fff;
    return { type: "WebP", width: w, height: h };
  }
  return null;
}

// 1x1 透明 PNG：命中时返回它，App 显示空白且缓存被覆盖，不会回退旧开屏图
const BLANK_PNG = new Uint8Array([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,1,0,0,0,1,8,6,0,0,0,31,21,196,137,0,0,0,10,73,68,65,84,120,156,99,0,1,0,0,5,0,1,13,10,45,180,0,0,0,0,73,69,78,68,174,66,96,130]);

export const handlers = {
  //邮储银行
  // 开屏广告弹窗广告
  // 主机名 login-service.mobile-bank.psbc.com
  psbcSplash: {
    type: "request",
    host: "login-service.mobile-bank.psbc.com",
    url: "^https://login-service\\.mobile-bank\\.psbc\\.com(?::443)?/sn00/api/public/v1/getStartUpAdvPicture/T020078(?:\\?.*)?$",
    body: "none",
    maxSize: 8388608,
    timeoutMs: 60000,
    handle() {
      return new Response("{}", {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    },
  },

  //普大喜奔
  // 开屏广告
  // 主机名 image.spdbccc.com.cn, images.spdbccc.com.cn
  // 仅拦截实际分辨率为 1125 x 1931 的图片,非苹果17手机自行修改分辨率,否则不生效.
  spdbSplashImage: {
    type: "response",
    host: "image.spdbccc.com.cn",
    url: "^https?://images?\\.spdbccc\\.com\\.cn/.+",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        const bytes = new Uint8Array(await response.arrayBuffer());
        const info = getPNGSize(bytes) || getGIFSize(bytes) || getJPEGSize(bytes) || getWebPSize(bytes);
        if (!info) { pipe?.log?.info?.("[SPDB] 未识别格式放行 " + request.url); return; }
        pipe?.log?.info?.("[SPDB] 图片 " + info.type + " " + info.width + "x" + info.height + " " + request.url);
        if (info.width === TARGET_WIDTH && info.height === TARGET_HEIGHT) {
          pipe?.log?.info?.(
            "[SPDB] 命中开屏广告 " + info.type + " " +
            info.width + "x" + info.height + "，已拦截"
          );
          return new Response(BLANK_PNG, { status: 200, headers: { "Content-Type": "image/png" } });
        }
      } catch (error) {
        // 出错默认放行
        return;
      }
    },
  },
  spdbSplashImages: {
    type: "response",
    host: "images.spdbccc.com.cn",
    url: "^https?://images?\\.spdbccc\\.com\\.cn/.+",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        const bytes = new Uint8Array(await response.arrayBuffer());
        const info = getPNGSize(bytes) || getGIFSize(bytes) || getJPEGSize(bytes) || getWebPSize(bytes);
        if (!info) { pipe?.log?.info?.("[SPDB] 未识别格式放行 " + request.url); return; }
        pipe?.log?.info?.("[SPDB] 图片 " + info.type + " " + info.width + "x" + info.height + " " + request.url);
        if (info.width === TARGET_WIDTH && info.height === TARGET_HEIGHT) {
          pipe?.log?.info?.(
            "[SPDB] 命中开屏广告 " + info.type + " " +
            info.width + "x" + info.height + "，已拦截"
          );
          return new Response(BLANK_PNG, { status: 200, headers: { "Content-Type": "image/png" } });
        }
      } catch (error) {
        // 出错默认放行
        return;
      }
    },
  },

  //买单吧
  // 开屏广告
  // 主机名 creditcardapp.bankcomm.cn, creditcardapp.bankcomm.com, creditcard.bankcomm.cn, creditcard.bankcomm.com
  // 仅拦截实际分辨率为 1242 × 2688 的图片,非苹果17手机自行修改分辨率,否则不生效.
  // 脚本原文判断范围：宽>=1100、高>=2200、高宽比1.90~2.40（1242x2688在范围内）
  maidanbaSplashCn: {
    type: "response",
    host: "creditcard.bankcomm.cn",
    url: "^https?://creditcard\\.bankcomm\\.cn/tofimg/bucket-pj-btss-tfcn-dmz/OSS-F/.+",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        const bytes = new Uint8Array(await response.arrayBuffer());
        const info = getPNGSize(bytes) || getGIFSize(bytes) || getJPEGSize(bytes) || getWebPSize(bytes);
        if (!info) { pipe?.log?.info?.("[MDB-AD] 未识别格式放行 " + request.url); return; }
        const ratio = info.width > 0 ? info.height / info.width : 0;
        pipe?.log?.info?.("[MDB-AD] 图片 " + info.type + " " + info.width + "x" + info.height + " ratio=" + ratio.toFixed(3) + " " + request.url);
        if (info.width >= 1100 && info.height >= 2200 && ratio >= 1.90 && ratio <= 2.40) {
          pipe?.log?.info?.("[MDB-AD] 命中买单吧开屏广告，已拦截");
          return new Response(BLANK_PNG, { status: 200, headers: { "Content-Type": "image/png" } });
        }
      } catch (error) {
        return;
      }
    },
  },
  maidanbaSplashCom: {
    type: "response",
    host: "creditcard.bankcomm.com",
    url: "^https?://creditcard\\.bankcomm\\.com/tofimg/bucket-pj-btss-tfcn-dmz/OSS-F/.+",
    body: "buffered",
    maxSize: 8388608,
    timeoutMs: 60000,
    async handle(request, response, pipe) {
      try {
        const bytes = new Uint8Array(await response.arrayBuffer());
        const info = getPNGSize(bytes) || getGIFSize(bytes) || getJPEGSize(bytes) || getWebPSize(bytes);
        if (!info) { pipe?.log?.info?.("[MDB-AD] 未识别格式放行 " + request.url); return; }
        const ratio = info.width > 0 ? info.height / info.width : 0;
        pipe?.log?.info?.("[MDB-AD] 图片 " + info.type + " " + info.width + "x" + info.height + " ratio=" + ratio.toFixed(3) + " " + request.url);
        if (info.width >= 1100 && info.height >= 2200 && ratio >= 1.90 && ratio <= 2.40) {
          pipe?.log?.info?.("[MDB-AD] 命中买单吧开屏广告，已拦截");
          return new Response(BLANK_PNG, { status: 200, headers: { "Content-Type": "image/png" } });
        }
      } catch (error) {
        return;
      }
    },
  },
};
