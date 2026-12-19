import { calendarManager } from '@kit.CalendarKit';
import { common, abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

export interface ParsedDate {
  year: number;
  month: number;
  day: number;
}

/** 具名节日/纪念日（month/day 公历固定；year 非 undefined 为农历节日某年对照，仅该年有效） */
interface NamedDay {
  names: string[];
  month: number;
  day: number;
  /** 农历节日的公历对照年（如 2026 年春节=2月17日）；undefined=每年固定 */
  year?: number;
}

/** 节日命中结果：基准日期 + 节日名之后的剩余文本（用于解析前/后偏移） */
export interface FestivalMatch {
  base: ParsedDate | null;
  rest: string;
}

/** （节日名, 节日定义）对：按名称长度降序排序用 */
interface FestivalPair {
  name: string;
  fest: NamedDay;
}

/** 节日/纪念日表（names 内部按长度降序匹配，避免「七七事变」抢先吃掉「七七事变纪念日」） */
const FESTIVALS: NamedDay[] = [
  // 公历固定节日/纪念日
  { names: ['元旦', '新年'], month: 1, day: 1 },
  { names: ['情人节'], month: 2, day: 14 },
  { names: ['妇女节', '三八妇女节'], month: 3, day: 8 },
  { names: ['植树节'], month: 3, day: 12 },
  { names: ['愚人节'], month: 4, day: 1 },
  { names: ['劳动节', '五一劳动节', '五一'], month: 5, day: 1 },
  { names: ['青年节', '五四青年节'], month: 5, day: 4 },
  { names: ['儿童节', '六一儿童节', '六一'], month: 6, day: 1 },
  { names: ['建党节'], month: 7, day: 1 },
  { names: ['七七事变纪念日', '七七事变记念日', '七七事变', '卢沟桥事变'], month: 7, day: 7 },
  { names: ['建军节', '八一建军节'], month: 8, day: 1 },
  { names: ['教师节'], month: 9, day: 10 },
  { names: ['抗战胜利纪念日', '抗战胜利记念日', '抗战胜利'], month: 9, day: 3 },
  { names: ['九一八事变', '九一八'], month: 9, day: 18 },
  { names: ['国庆节', '国庆'], month: 10, day: 1 },
  { names: ['双十一', '光棍节'], month: 11, day: 11 },
  { names: ['双十二'], month: 12, day: 12 },
  { names: ['国家公祭日', '南京大屠杀公祭日', '公祭日'], month: 12, day: 13 },
  { names: ['平安夜'], month: 12, day: 24 },
  { names: ['圣诞节', '圣诞'], month: 12, day: 25 },
  // 清明（公历近似固定 4/4~4/6，2026 为 4/5）
  { names: ['清明节', '清明'], month: 4, day: 5 },
  // 农历节日的 2026 年公历对照（仅 2026 有效，其他年份不命中）
  { names: ['春节', '大年初一'], month: 2, day: 17, year: 2026 },
  { names: ['元宵节', '元宵', '上元节'], month: 3, day: 3, year: 2026 },
  { names: ['端午节', '端午'], month: 6, day: 19, year: 2026 },
  { names: ['七夕节', '七夕'], month: 8, day: 19, year: 2026 },
  { names: ['中秋节', '中秋'], month: 9, day: 25, year: 2026 },
  { names: ['重阳节', '重阳'], month: 10, day: 26, year: 2026 }
];

/**
 * 日历服务：把复制内容添加为全天日程。
 * 支持日期写法：
 * - 口语相对日：今天/明天/后天/大后天/昨天/前天/大前天
 * - 相对天数：3天后 / 三天后 / 两天前（阿拉伯与中文数字均可）
 * - 周几：周三 / 星期三 / 下周三 / 上周五 / 下下周二（今天未到则本周，否则下周）
 * - 绝对日期：2026-12-20 / 2026年12月20日 / 12月20日 / 12/20（已过去归明年）
 * - 参照偏移：2026年12月3日的前一天 / 12月3日后一周 / 12月3日前两天
 * - 节日/纪念日：国庆节的前一天 / 七七事变纪念日的后一天 / 春节 / 国庆节
 * - 无日期 → 今天
 */
export class CalendarService {
  /** 从文本解析日期；解析不到返回 null */
  static parseDate(text: string): ParsedDate | null {
    const today: Date = new Date();

    // 1) 参照具体日期 + 前/后偏移（优先级最高，避免"12月3日的前一天"被当作 12月3日）
    let m: RegExpMatchArray | null = text.match(
      /(\d{4})[年\-/.](\d{1,2})[月\-/.](\d{1,2})[日号]?\s*的?\s*(前|后)\s*([零一二两三四五六七八九十百廿卅\d]+)?\s*(个?天|日|周|星期|礼拜|个?月|年)?/);
    if (m !== null) {
      const base: ParsedDate | null =
        CalendarService.valid(Number(m[1]), Number(m[2]), Number(m[3]));
      if (base !== null) {
        return CalendarService.offsetFrom(base, m[4], m[5], m[6]);
      }
    }
    m = text.match(/(\d{1,2})月(\d{1,2})[日号]?\s*的?\s*(前|后)\s*([零一二两三四五六七八九十百廿卅\d]+)?\s*(个?天|日|周|星期|礼拜|个?月|年)?/);
    if (m !== null) {
      const base: ParsedDate | null = CalendarService.resolveYear(today.getFullYear(), Number(m[1]), Number(m[2]));
      if (base !== null) {
        return CalendarService.offsetFrom(base, m[3], m[4], m[5]);
      }
    }

    // 2) 节日/纪念日：命中名称后可带（的）前/后偏移（"国庆节的前一天"），也可直接用该日期（"国庆节 出游"）
    const fest: FestivalMatch | null = CalendarService.matchFestival(text, today);
    if (fest !== null && fest.base !== null) {
      const om: RegExpMatchArray | null = fest.rest.match(/^\s*的?\s*(前|后)\s*([零一二两三四五六七八九十百廿卅\d]+)?\s*(个?天|日|周|星期|礼拜|个?月|年)?/);
      if (om !== null) {
        return CalendarService.offsetFrom(fest.base, om[1], om[2], om[3]);
      }
      return fest.base;
    }

    // 3) 口语相对日（先长后短，避免"大后天"命中"后天"）
    if (text.indexOf('大后天') >= 0) {
      return CalendarService.offset(today, 3);
    }
    if (text.indexOf('大前天') >= 0) {
      return CalendarService.offset(today, -3);
    }
    if (text.indexOf('后天') >= 0) {
      return CalendarService.offset(today, 2);
    }
    if (text.indexOf('前天') >= 0) {
      return CalendarService.offset(today, -2);
    }
    if (text.indexOf('明天') >= 0) {
      return CalendarService.offset(today, 1);
    }
    if (text.indexOf('昨天') >= 0) {
      return CalendarService.offset(today, -1);
    }
    if (text.indexOf('今天') >= 0) {
      return CalendarService.offset(today, 0);
    }

    // 3) N天后 / N天前（阿拉伯或中文数字）
    m = text.match(/([零一二两三四五六七八九十廿\d]+)\s*个?\s*天\s*(后|前)/);
    if (m !== null) {
      const n: number | null = CalendarService.numOf(m[1]);
      if (n !== null) {
        return CalendarService.offset(today, m[2] === '后' ? n : -n);
      }
    }

    // 4) 周几：下下周X / 下周X / 上周X / 周X / 星期X / 礼拜X
    m = text.match(/(下下|下|上上|上)?(?:周|星期|礼拜)([一二三四五六七日天])/);
    if (m !== null) {
      return CalendarService.weekdayOf(today, m[1] !== undefined ? m[1] : '', m[2]);
    }

    // 5) 2026-12-20 / 2026年12月20日 / 2026.12.20
    m = text.match(/(\d{4})[年\-/.](\d{1,2})[月\-/.](\d{1,2})[日号]?/);
    if (m !== null) {
      return CalendarService.valid(Number(m[1]), Number(m[2]), Number(m[3]));
    }
    // 6) 12月20日 / 12月20号
    m = text.match(/(\d{1,2})月(\d{1,2})[日号]?/);
    if (m !== null) {
      return CalendarService.resolveYear(today.getFullYear(), Number(m[1]), Number(m[2]));
    }
    // 7) 12/20 或 12-20（排除小数：分隔符不能是点，且两侧不能紧贴数字）
    m = text.match(/(?:^|[^\d.])(\d{1,2})[/\-](\d{1,2})[日号]?(?![\d.])/);
    if (m !== null) {
      return CalendarService.resolveYear(today.getFullYear(), Number(m[1]), Number(m[2]));
    }
    return null;
  }

  /** 中文数字串 → 数值（零-九、两、十、百、千、万、廿、卅） */
  static cnToInt(s: string): number {
    const digits: Record<string, number> = {
      '零': 0, '一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '七': 7, '八': 8, '九': 9, '两': 2
    };
    const units: Record<string, number> = { '十': 10, '百': 100, '千': 1000 };
    let total: number = 0;
    let section: number = 0;
    let digitVal: number = -1;
    for (let i = 0; i < s.length; i++) {
      const c: string = s.charAt(i);
      if (digits[c] !== undefined) {
        digitVal = digits[c];
      } else if (units[c] !== undefined) {
        section += (digitVal <= 0 ? 1 : digitVal) * units[c];
        digitVal = -1;
      } else if (c === '廿') {
        section += 20;
        digitVal = -1;
      } else if (c === '卅') {
        section += 30;
        digitVal = -1;
      } else if (c === '万') {
        total = (total + section + Math.max(digitVal, 0)) * 10000;
        section = 0;
        digitVal = -1;
      } else if (c === '亿') {
        total = (total + section + Math.max(digitVal, 0)) * 100000000;
        section = 0;
        digitVal = -1;
      }
    }
    return total + section + Math.max(digitVal, 0);
  }

  /** 阿拉伯/中文数字串 → 数值；无法解析返回 null */
  static numOf(s: string): number | null {
    if (/^\d+(\.\d+)?$/.test(s)) {
      return Number(s);
    }
    if (/^[零一二三四五六七八九十百千万亿两廿卅]+$/.test(s)) {
      return CalendarService.cnToInt(s);
    }
    return null;
  }

  /** 在文本中查找节日/纪念日名，返回基准日期与名称之后的剩余文本（用于解析前/后偏移） */
  private static matchFestival(text: string, today: Date): FestivalMatch | null {
    // 收集全部（名称,节日）对，按名称长度降序：长名优先（七七事变纪念日 > 七七事变）
    const pairs: FestivalPair[] = [];
    for (let i = 0; i < FESTIVALS.length; i++) {
      const f: NamedDay = FESTIVALS[i];
      for (let k = 0; k < f.names.length; k++) {
        pairs.push({ name: f.names[k], fest: f });
      }
    }
    pairs.sort((a: FestivalPair, b: FestivalPair) => b.name.length - a.name.length);
    for (let i = 0; i < pairs.length; i++) {
      const name: string = pairs[i].name;
      const idx: number = text.indexOf(name);
      if (idx < 0) {
        continue;
      }
      const f: NamedDay = pairs[i].fest;
      let base: ParsedDate | null = null;
      if (f.year !== undefined) {
        // 农历节日仅在有对照的年份命中（如 2026 年春节=2月17日）
        if (f.year !== today.getFullYear()) {
          continue;
        }
        base = CalendarService.valid(f.year, f.month, f.day);
      } else {
        // 公历节日：当年；若今年已过（将来语义）归明年
        base = CalendarService.resolveYear(today.getFullYear(), f.month, f.day);
      }
      if (base !== null) {
        return { base: base, rest: text.substring(idx + name.length) };
      }
    }
    return null;
  }

  /** 基准日期 + 前/后 + 数量 + 单位（天/周/月/年） */
  private static offsetFrom(base: ParsedDate, dir: string, numStr: string, unitStr: string): ParsedDate {
    let n: number = 1;
    if (numStr !== undefined && numStr.length > 0) {
      const v: number | null = CalendarService.numOf(numStr);
      if (v !== null) {
        n = v;
      }
    }
    const sign: number = dir === '前' ? -1 : 1;
    const u: string = unitStr !== undefined ? unitStr : '';
    if (u === '' || u === '天' || u === '日' || u === '个天') {
      return CalendarService.addDays(base, sign * n);
    }
    if (u === '周' || u === '星期' || u === '礼拜') {
      return CalendarService.addDays(base, sign * n * 7);
    }
    if (u === '月' || u === '个月') {
      return CalendarService.addMonths(base, sign * n);
    }
    if (u === '年') {
      return CalendarService.addMonths(base, sign * n * 12);
    }
    return CalendarService.addDays(base, sign * n);
  }

  /** 周几解析：prefix 为 ''/上/下/上上/下下 */
  private static weekdayOf(today: Date, prefix: string, wdChar: string): ParsedDate {
    const map: Record<string, number> = {
      '一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '日': 0, '天': 0
    };
    const target: number = map[wdChar] !== undefined ? map[wdChar] : 1;
    const cur: number = today.getDay();
    let diff: number = (target - cur + 7) % 7;
    if (prefix === '下') {
      diff += 7;
    } else if (prefix === '下下') {
      diff += 14;
    } else if (prefix === '上') {
      diff -= 7;
    } else if (prefix === '上上') {
      diff -= 14;
    }
    return CalendarService.offset(today, diff);
  }

  private static addDays(base: ParsedDate, days: number): ParsedDate {
    const d: Date = new Date(base.year, base.month - 1, base.day + days);
    return { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
  }

  private static addMonths(base: ParsedDate, months: number): ParsedDate {
    const d: Date = new Date(base.year, base.month - 1 + months, base.day);
    // 目标月没有该日（如 1月31日 + 1月）→ 回退到月末
    if (d.getDate() !== base.day) {
      const e: Date = new Date(base.year, base.month + months, 0);
      return { year: e.getFullYear(), month: e.getMonth() + 1, day: e.getDate() };
    }
    return { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
  }

  private static offset(base: Date, days: number): ParsedDate {
    const d: Date = new Date(base.getFullYear(), base.getMonth(), base.getDate() + days);
    return { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate() };
  }

  /** 无年份的月日：若已过去则视为明年 */
  private static resolveYear(year: number, month: number, day: number): ParsedDate | null {
    const p: ParsedDate | null = CalendarService.valid(year, month, day);
    if (p === null) {
      return null;
    }
    const now: Date = new Date();
    const thisYear: Date = new Date(p.year, p.month - 1, p.day, 23, 59, 59);
    if (thisYear.getTime() < now.getTime()) {
      return CalendarService.valid(p.year + 1, month, day);
    }
    return p;
  }

  private static valid(y: number, m: number, d: number): ParsedDate | null {
    if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) {
      return null;
    }
    const probe: Date = new Date(y, m - 1, d);
    if (probe.getMonth() !== m - 1 || probe.getDate() !== d) {
      return null;
    }
    return { year: y, month: m, day: d };
  }

  /**
   * 添加全天日程。返回用户可读结果描述；失败抛出 BusinessError。
   * @param text 复制内容（作为日程标题）
   * @param ctx UIAbilityContext（用于权限申请）
   */
  static async addToCalendar(text: string, ctx: common.UIAbilityContext): Promise<string> {
    // 1. 运行时申请写日历权限（normal 级 user_grant）
    const atManager = abilityAccessCtrl.createAtManager();
    const perms: Array<Permissions> = ['ohos.permission.WRITE_CALENDAR'];
    const res = await atManager.requestPermissionsFromUser(ctx, perms);
    let granted: boolean = false;
    if (res.authResults.length > 0) {
      granted = res.authResults[0] === 0;
    }
    if (!granted) {
      throw new Error('用户未授权写日历权限');
    }

    // 2. 解析日期（无日期 → 今天）
    const parsed: ParsedDate | null = CalendarService.parseDate(text);
    const target: ParsedDate = parsed !== null ? parsed : CalendarService.offset(new Date(), 0);
    const start: number = new Date(target.year, target.month - 1, target.day).getTime();
    const end: number = start + 86400000;

    // 3. 获取日历并写入
    const mgr: calendarManager.CalendarManager = calendarManager.getCalendarManager(ctx);
    let cal: calendarManager.Calendar;
    try {
      cal = await mgr.getCalendar();
    } catch (e) {
      // 无默认日历时创建一个本地日历
      cal = await mgr.createCalendar({ name: 'ClipBar', displayName: 'ClipBar' } as calendarManager.CalendarAccount);
    }
    const ev: calendarManager.Event = {
      type: calendarManager.EventType.NORMAL,
      title: text,
      startTime: start,
      endTime: end,
      isAllDay: true
    };
    await cal.addEvent(ev);
    const msg: string = parsed !== null
      ? `已添加到 ${target.year}年${target.month}月${target.day}日 日程`
      : '未识别日期，已添加到今天';
    hilog.info(DOMAIN, TAG, 'calendar event added: %{public}s (title len=%{public}d)', msg, text.length);
    return msg;
  }
}
