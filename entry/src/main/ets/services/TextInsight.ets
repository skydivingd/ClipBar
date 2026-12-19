import { UnitConverter } from './UnitConverter';

/**
 * 需求 24-1（后半）：多特征词提取 + 地址识别 + App 分享文案识别。
 * 一段文字里混有多个链接/邮箱/电话/度量衡时，逐类提取全部候选；
 * 动作执行侧（FloatBar.runAction）据候选数决定直接执行或弹「选择目标」菜单。
 */

/** 官方 URL 正则（PopClip GenericURLRegex 固化版），全局可用 */
const URL_GLOBAL: RegExp =
  /((?:https?|ftp|mailto|file):\/\/(?:[^\s()<>]+|\([^\s()]+\))+(?:\([^\s()]+\)|[^\s`!()\[\]{};:'".,<>?«»“”‘’])|www\.[^\s`!()\[\]{};:'".,<>?«»“”‘’]+)/gi;
const EMAIL_GLOBAL: RegExp = /[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/g;
const PHONE_CAND: RegExp = /\+?\d[\d\s\-()（）]{5,18}/g;
/**
 * 需求 27-2：无协议裸域名（example.com/article、baidu.com、shop.example.cn/x?y=1）
 * —— 现有正则只认 http(s):// 或 www. 开头，裸域名识别不到。
 */
const BARE_DOMAIN_GLOBAL: RegExp =
  /(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?\.)+(?:com|cn|net|org|io|ai|cc|tv|me|vip|top|xyz|shop|site|online|tech|app|dev|gov|edu|info|club|pro|icu)(?:\/[a-zA-Z0-9._~:/?#@!$&*+,;=%-]*)?/gi;

export type FeatureKind = 'url' | 'email' | 'phone' | 'amount' | 'address';

/** 地址关键词判定（需求 24-5）：含行政区划/街道后缀且非纯短词 */
const ADDR_KEYWORDS: string[] =
  ['省', '市', '自治区', '区', '县', '镇', '乡', '街道', '街', '路', '大道', '道', '巷', '楼', '栋', '单元', '室', '号'];

/** App 分享文案识别（需求 24-6）平台清单 */
export interface AppShareDef {
  key: string;
  title: string;
  /** 弹条图标文字（白字风格，与系统符号统一） */
  glyph: string;
  patterns: RegExp[];
  /** 目标包名候选（逐个探测安装状态） */
  bundles: string[];
  deeplink: string;
  /** Web 回退地址模板（{query} 占位） */
  webTemplate: string;
}

export const APP_SHARE_DEFS: AppShareDef[] = [
  {
    key: 'appshare_douyin', title: '打开抖音', glyph: '抖',
    patterns: [/douyin/i, /抖音/],
    bundles: ['com.ss.android.ugc.aweme'],
    deeplink: 'snssdk1128://',
    webTemplate: 'https://www.douyin.com/search/{query}'
  },
  {
    key: 'appshare_xianyu', title: '打开闲鱼', glyph: '闲',
    patterns: [/闲鱼/, /xyun/i, /m\.tb\.cn/],
    bundles: ['com.taobao.idlefish'],
    deeplink: 'fleamarket://',
    webTemplate: 'https://www.goofish.com/search?q={query}'
  },
  {
    key: 'appshare_taobao', title: '打开淘宝App', glyph: '宝',
    patterns: [/淘宝/, /淘口令/, /[¥₴€￥][A-Za-z0-9]{6,}[¥₴€￥]/],
    bundles: ['com.taobao.taobao'],
    deeplink: 'taobao://',
    webTemplate: 'https://s.taobao.com/search?q={query}'
  },
  {
    key: 'appshare_jd', title: '打开京东App', glyph: '购',
    patterns: [/京东/, /openapp\.jdmobile/],
    bundles: ['com.jingdong.app.mall', 'com.jd.jdharmony'],
    deeplink: 'openapp.jdmobile://',
    webTemplate: 'https://so.m.jd.com/ware/search.action?keyword={query}'
  },
  {
    key: 'appshare_pdd', title: '打开拼多多', glyph: '拼',
    patterns: [/拼多多/, /pinduoduo/i],
    bundles: ['com.xunmeng.pinduoduo'],
    deeplink: 'pinduoduo://',
    webTemplate: 'https://mobile.yangkeduo.com/search_result.html?search_key={query}'
  },
  {
    key: 'appshare_zhihu', title: '打开知乎', glyph: '知',
    patterns: [/知乎/, /zhihu\.com/i],
    bundles: ['com.zhihu.android'],
    deeplink: 'zhihu://',
    webTemplate: 'https://www.zhihu.com/search?type=content&q={query}'
  }
];

export class TextInsight {
  /** 提取某类特征的全部候选（去重、截断到前 5 个） */
  static extract(text: string, kind: FeatureKind): string[] {
    const raw: string[] = [];
    if (kind === 'url') {
      const m: RegExpMatchArray | null = text.match(URL_GLOBAL);
      if (m !== null) {
        raw.push(...m);
      }
      // 需求 27-2：裸域名（不带协议/www）——排除邮箱组成部分与前缀相连字符
      const bare: RegExpMatchArray | null = text.match(BARE_DOMAIN_GLOBAL);
      if (bare !== null) {
        for (let b = 0; b < bare.length; b++) {
          const cand: string = bare[b];
          if (cand.indexOf('@') >= 0) {
            continue; // 邮箱内部域名（交给 email 类）
          }
          const idx: number = text.indexOf(cand);
          if (idx > 0) {
            const prev: string = text.charAt(idx - 1);
            // 域名嵌在更长 token 里（邮箱 a@xxx.com / 路径 foo.bar.com）不重报，交给 URL 正则
            if (/[a-zA-Z0-9@._-]/.test(prev)) {
              continue;
            }
          }
          raw.push(cand);
        }
      }
    } else if (kind === 'email') {
      const m: RegExpMatchArray | null = text.match(EMAIL_GLOBAL);
      if (m !== null) {
        raw.push(...m);
      }
    } else if (kind === 'phone') {
      const m: RegExpMatchArray | null = text.match(PHONE_CAND);
      if (m !== null) {
        for (let i = 0; i < m.length; i++) {
          const t: string = m[i].trim();
          // 剔除疑似时间/日期/数量的噪声：候选需以数字结尾或括号结尾
          if (t.length >= 7 && /[0-9)]$/.test(t)) {
            raw.push(t);
          }
        }
      }
    } else if (kind === 'amount') {
      raw.push(...TextInsight.extractAmounts(text));
    } else if (kind === 'address') {
      const a: string = TextInsight.firstAddress(text);
      if (a.length > 0) {
        raw.push(a);
      }
    }
    const out: string[] = [];
    for (let i = 0; i < raw.length && out.length < 8; i++) {
      const v: string = raw[i].trim();
      if (v.length > 0 && out.indexOf(v) < 0) {
        out.push(v);
      }
    }
    return out;
  }

  /**
   * 数量+单位候选（需求 26-1 后半：阿拉伯/中文/英文数字都要支持）：
   * 正则分三路粗采后用 UnitConverter 校验（先做货币前置符号规整，需求 25-16）。
   * "四块三"（中文数字）此前漏提导致弹条误标红——本方法修复后正常可用。
   */
  private static extractAmounts(text: string): string[] {
    const source: string = UnitConverter.normalizeCurrency(text);
    const raw: string[] = [];
    // ① 阿拉伯数字起点：3.5公斤 / 500MB / 220V
    const m1: RegExpMatchArray | null = source.match(/[0-9][0-9.,]*\s*[\u4e00-\u9fa5A-Za-z°℃%]{1,4}/g);
    if (m1 !== null) {
      raw.push(...m1);
    }
    // ② 中文数字起点：四块三 / 两斤半 / 半斤 / 三块五毛（需求 26-1）
    const m2: RegExpMatchArray | null = source.match(/[零一二三四五六七八九十百千万亿两廿卅半]+[\u4e00-\u9fa5°℃%]{1,4}/g);
    if (m2 !== null) {
      raw.push(...m2);
    }
    // ③ 英文数词起点：twenty dollars / ninety days / one hundred and five（需求 26-1）
    const m3: RegExpMatchArray | null =
      source.match(/(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|billion)(?:[\s-]+(?:and|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|billion))*\s*[\u4e00-\u9fa5A-Za-z°℃%]{1,8}/gi);
    if (m3 !== null) {
      raw.push(...m3);
    }
    const out: string[] = [];
    for (let i = 0; i < raw.length && out.length < 8; i++) {
      const seg: string = raw[i].trim();
      if (seg.length > 0 && out.indexOf(seg) < 0 && UnitConverter.isApplicable(seg)) {
        out.push(seg);
      }
    }
    return out;
  }

  /** 含任意电话/邮箱/链接特征（目标类型动作的适用性判定，包含语义） */
  static hasKind(text: string, kind: FeatureKind): boolean {
    return TextInsight.extract(text, kind).length > 0;
  }

  /** 地址识别：长度≥6 且含行政区划/街道关键词且含数字，或以省市区县开头 */
  static isAddress(text: string): boolean {
    return TextInsight.firstAddress(text).length > 0;
  }

  /** 提取首个地址片段（从关键词向外扩展到分隔符/行首行尾） */
  static firstAddress(text: string): string {
    let s: string = text.trim();
    // 需求 25-1（后半）：长段落不再整体放弃——按行/分句拆开逐段检测，
    // 否则「段落里明明有地址却整段判定不适用」造成误标红。
    if (s.length > 120) {
      const parts: string[] = s.split(/[\n。；;！？!?]/);
      for (let p = 0; p < parts.length; p++) {
        const seg: string = parts[p].trim();
        if (seg.length >= 6 && seg.length <= 120) {
          const hit: string = TextInsight.addressInSegment(seg);
          if (hit.length > 0) {
            return hit;
          }
        }
      }
      // 分句都不含完整地址：截取首个关键词附近一段再试（限长防误命中）
      const win: string = TextInsight.addressWindow(s);
      if (win.length > 0) {
        return win;
      }
      return '';
    }
    return TextInsight.addressInSegment(s);
  }

  /** 单段（≤120 字）地址判定与提取（原 firstAddress 主体逻辑） */
  private static addressInSegment(s: string): string {
    if (s.length < 6) {
      // 太短的 "3号楼"（4字）也放行：含数字+楼栋关键词的单独判断
      const kwOnly: boolean = /(\d+号[楼栋室]?)$/.test(s) && s.length >= 4;
      if (!kwOnly) {
        return '';
      }
    }
    let hit: boolean = false;
    for (let i = 0; i < ADDR_KEYWORDS.length; i++) {
      if (s.indexOf(ADDR_KEYWORDS[i]) >= 0) {
        hit = true;
        break;
      }
    }
    if (!hit) {
      return '';
    }
    // 有数字（门牌/邮编），或以省市县开头也行
    const hasDigit: boolean = /[0-9]/.test(s);
    const startsAdmin: boolean = /^(北京|上海|天津|重庆|河北|山西|内蒙古|辽宁|吉林|黑龙江|江苏|浙江|安徽|福建|江西|山东|河南|湖北|湖南|广东|广西|海南|四川|贵州|云南|西藏|陕西|甘肃|青海|宁夏|新疆|香港|澳门|台湾)/.test(s);
    if (!hasDigit && !startsAdmin) {
      return '';
    }
    // 从首个行政区划/街道关键词向前找到行首（含省市区前缀），向后取到行尾
    const admins: string[] = ['自治区', '省', '市', '区', '县', '镇', '乡', '街道'];
    let start: number = 0;
    for (let a = 0; a < admins.length; a++) {
      const idx: number = s.indexOf(admins[a]);
      if (idx > 0 && idx < 12) {
        start = Math.max(start, idx + admins[a].length);
      }
    }
    // 命中「楼/栋/号」类但无行政区划时，从包含数字的起点回溯
    if (start === 0) {
      const m: RegExpMatchArray | null = s.match(/[0-9][^，。；;,!!？?\n]*$/);
      if (m === null || m.index === undefined) {
        return s;
      }
      let back: number = m.index;
      // 向前吸收连续非分隔符字符（不越过标点）
      while (back > 0 && '，。；;,.！!？?\n '.indexOf(s.charAt(back - 1)) < 0) {
        back--;
      }
      return s.substring(back).trim();
    }
    return s.substring(start).trim();
  }

  /** 超长文本兜底：截取首个地址关键词向前后各约 50 字的窗口再判定 */
  private static addressWindow(s: string): string {
    let kwIdx: number = -1;
    for (let i = 0; i < ADDR_KEYWORDS.length && kwIdx < 0; i++) {
      kwIdx = s.indexOf(ADDR_KEYWORDS[i]);
    }
    if (kwIdx < 0) {
      return '';
    }
    let from: number = kwIdx;
    while (from > 0 && kwIdx - from < 60 && '，。；;,.！!？?\n'.indexOf(s.charAt(from - 1)) < 0) {
      from--;
    }
    let to: number = kwIdx;
    while (to < s.length && to - kwIdx < 60 && '，。；;,.！!？?\n'.indexOf(s.charAt(to)) < 0) {
      to++;
    }
    const seg: string = s.substring(from, to).trim();
    if (seg.length < 6) {
      return '';
    }
    return TextInsight.addressInSegment(seg);
  }

  /** App 分享文案命中（需求 24-6）：返回平台定义列表（可多个，一般取首个） */
  static appShares(text: string): AppShareDef[] {
    const out: AppShareDef[] = [];
    for (let i = 0; i < APP_SHARE_DEFS.length; i++) {
      const def: AppShareDef = APP_SHARE_DEFS[i];
      for (let p = 0; p < def.patterns.length; p++) {
        if (def.patterns[p].test(text)) {
          out.push(def);
          break;
        }
      }
    }
    return out;
  }
}
