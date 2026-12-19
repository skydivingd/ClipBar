/**
 * 单位转换（PopClip 无此官方扩展，为需求自研）
 * 识别「数字+量词」文本，弹出同组全部单位的换算菜单。
 * 支持：
 * - 阿拉伯数字：3.5公斤 / 25°C / 100米
 * - 中文数字：三十五公里 / 两斤 / 廿五度
 * - 中文计量组合：半斤 / 一打 / 三两 / 两斤半 / 二两半 / 三块五毛
 * - 口语尾数：四块三(4.3元) / 七毛六(0.76元) / 一米八(1.8米) / 3斤2两(3.2斤)
 * - 组：重量、长度、体积、面积、时间、功率、能量、压力、速度、电压、电流、电阻、频率、
 *       数据量、货币、数量（个打双对）、人民币找零（元角分）
 * - 需求 25-12：全部度量衡支持英文单位识别（含复数/全称/缩写），换算结果附英文单位
 * - 需求 25-16：货币识别（含 $/€/£/¥/￥/USD 前置后置写法），结果附英文代码+货币符号；
 *   识别到元/块/角/分（口语人民币）时，除找零外还给出多币种参考换算（基准 CNY）
 * - 单位符号大小写不敏感（3kw = 3kW = 3KW），兼容 ㎏/㎞/㎝/㎜/㎡/㎎ 等合字符号
 */

export interface ConvItem {
  label: string;
  text: string;
}

export interface ConvResult {
  title: string;
  items: ConvItem[];
}

interface UnitRule {
  /** 匹配量词（含别名） */
  names: string[];
  /** 归一化到基准单位的系数 */
  factor: number;
  /** 展示名 */
  label: string;
  /** 英文名/符号（需求 25-12：换算结果附英文单位显示；空串不显示） */
  en?: string;
  /** 货币符号（需求 25-16：货币结果附 (代码 符号)；非货币不设） */
  symbol?: string;
}

const MASS: UnitRule[] = [
  { names: ['公斤', '千克', 'kg', '㎏', 'kg.', 'kilogram', 'kilograms'], factor: 1, label: '公斤', en: 'kg' },
  { names: ['克', 'g', 'gram', 'grams'], factor: 0.001, label: '克', en: 'g' },
  // 需求 27-5：'G' 已移除——“5G 网络”被误判为 5克；克重写小写 g 或全称,
  { names: ['毫克', 'mg', '㎎', 'milligram', 'milligrams'], factor: 0.000001, label: '毫克', en: 'mg' },
  { names: ['吨', 't', 'ton', 'tonne', 'tons', 'tonnes'], factor: 1000, label: '吨', en: 't' },
  { names: ['磅', '磅lb', 'lb', 'lb.', 'lbs', 'pound', 'pounds'], factor: 0.45359237, label: '磅', en: 'lb' },
  { names: ['盎司', 'oz', 'ounce', 'ounces'], factor: 0.0283495, label: '盎司', en: 'oz' },
  { names: ['斤'], factor: 0.5, label: '斤', en: 'jin' },
  { names: ['两'], factor: 0.05, label: '两', en: 'liang' },
  { names: ['钱'], factor: 0.005, label: '钱', en: 'qian' }
];

const LENGTH: UnitRule[] = [
  { names: ['公里', '千米', 'km', '㎞', 'kilometer', 'kilometers', 'kilometre', 'kilometres'], factor: 1000, label: '公里', en: 'km' },
  { names: ['米', 'm', 'meter', 'meters', 'metre', 'metres'], factor: 1, label: '米', en: 'm' },
  { names: ['分米', 'dm', 'decimeter'], factor: 0.1, label: '分米', en: 'dm' },
  { names: ['厘米', 'cm', '㎝', 'centimeter', 'centimeters', 'centimetre'], factor: 0.01, label: '厘米', en: 'cm' },
  { names: ['毫米', 'mm', '㎜', 'millimeter', 'millimeters'], factor: 0.001, label: '毫米', en: 'mm' },
  { names: ['英里', 'mile', 'mi', 'miles'], factor: 1609.344, label: '英里', en: 'mi' },
  { names: ['海里', 'nmi', 'nauticalmile', 'nauticalmiles'], factor: 1852, label: '海里', en: 'nmi' },
  { names: ['码', 'yard', 'yards', 'yd'], factor: 0.9144, label: '码', en: 'yd' },
  { names: ['英尺', 'foot', 'feet', 'ft'], factor: 0.3048, label: '英尺', en: 'ft' },
  { names: ['英寸', 'inch', 'inches', 'in', '″'], factor: 0.0254, label: '英寸', en: 'in' },
  { names: ['里'], factor: 500, label: '里', en: 'li' },
  { names: ['丈'], factor: 10 / 3, label: '丈', en: 'zhang' },
  { names: ['尺'], factor: 1 / 3, label: '尺', en: 'chi' },
  { names: ['寸'], factor: 1 / 30, label: '寸', en: 'cun' }
];

const VOLUME: UnitRule[] = [
  { names: ['立方米', 'm3', 'cbm', 'cubicmeter', 'cubicmeters'], factor: 1000, label: '立方米', en: 'm³' },
  { names: ['升', 'L', '公升', 'liter', 'liters', 'litre', 'litres'], factor: 1, label: '升', en: 'L' },
  { names: ['毫升', 'ml', 'mL', 'milliliter', 'milliliters'], factor: 0.001, label: '毫升', en: 'ml' },
  { names: ['立方厘米', 'cm3', 'cc'], factor: 0.001, label: '立方厘米', en: 'cm³' },
  { names: ['加仑', 'gal', 'gallon', 'gallons'], factor: 3.785412, label: '加仑', en: 'gal' },
  { names: ['夸脱', 'quart', 'qt', 'quarts'], factor: 0.946353, label: '夸脱', en: 'qt' },
  { names: ['品脱', 'pint', 'pt', 'pints'], factor: 0.473176, label: '品脱', en: 'pt' },
  { names: ['杯', 'cup', 'cups'], factor: 0.236588, label: '杯', en: 'cup' },
  { names: ['液盎司', 'floz', 'fluidounce', 'fluidounces'], factor: 0.0295735, label: '液盎司', en: 'fl oz' },
  { names: ['斗'], factor: 10, label: '斗', en: 'dou' }
];

/**
 * 货币（需求 25-16：识别到货币即换算；结果附英文代码+货币符号；基准 CNY）。
 * factor = 1 单位该币 = n 人民币（离线参考汇率 2026-12 大致水平，非实时行情）。
 * 「元/角/分」口语人民币在下方 MONEY 组（找零 + 多币种联动换算）。
 * 需求 27-5：MONEY 的「分」改为全称「分钱」——裸「X分」（考试分数/评分/分钟）误报过高，
 * 口语找零表迷用「分钱/三分钱」或链式尾数（七毛六），尾数链 CHAIN 同步指向全称。
 */
const CURRENCY: UnitRule[] = [
  { names: ['人民币', 'CNY', 'cny', 'RMB', 'rmb'], factor: 1, label: '人民币', en: 'CNY', symbol: '¥' },
  { names: ['美元', 'USD', 'usd', 'dollar', 'dollars'], factor: 7.25, label: '美元', en: 'USD', symbol: '$' },
  { names: ['欧元', 'EUR', 'eur', 'euro', 'euros'], factor: 7.85, label: '欧元', en: 'EUR', symbol: '€' },
  { names: ['日元', 'JPY', 'jpy', '円', 'yen'], factor: 0.0475, label: '日元', en: 'JPY', symbol: '¥' },
  { names: ['英镑', 'GBP', 'gbp', 'pound'], factor: 9.15, label: '英镑', en: 'GBP', symbol: '£' },
  { names: ['港币', '港圆', 'HKD', 'hkd'], factor: 0.93, label: '港币', en: 'HKD', symbol: 'HK$' },
  { names: ['澳门元', 'MOP', 'mop'], factor: 0.905, label: '澳门元', en: 'MOP', symbol: 'MOP$' },
  { names: ['新台币', 'TWD', 'twd'], factor: 0.2237, label: '新台币', en: 'TWD', symbol: 'NT$' },
  { names: ['韩元', 'KRW', 'krw'], factor: 0.0052, label: '韩元', en: 'KRW', symbol: '₩' },
  { names: ['新加坡元', '新币', 'SGD', 'sgd'], factor: 5.4, label: '新加坡元', en: 'SGD', symbol: 'S$' },
  { names: ['澳元', 'AUD', 'aud'], factor: 4.75, label: '澳元', en: 'AUD', symbol: 'A$' },
  { names: ['加元', 'CAD', 'cad'], factor: 5.25, label: '加元', en: 'CAD', symbol: 'C$' },
  { names: ['瑞士法郎', '瑞士法朗', 'CHF', 'chf'], factor: 8.2, label: '瑞士法郎', en: 'CHF', symbol: 'Fr' },
  { names: ['卢布', 'RUB', 'rub'], factor: 0.073, label: '卢布', en: 'RUB', symbol: '₽' },
  { names: ['泰铢', 'THB', 'thb'], factor: 0.21, label: '泰铢', en: 'THB', symbol: '฿' },
  { names: ['马来西亚林吉特', '林吉特', 'MYR', 'myr'], factor: 1.55, label: '林吉特', en: 'MYR', symbol: 'RM' },
  { names: ['新西兰元', 'NZD', 'nzd'], factor: 4.25, label: '新西兰元', en: 'NZD', symbol: 'NZ$' },
  { names: ['印度卢比', '卢比', 'INR', 'inr'], factor: 0.084, label: '卢比', en: 'INR', symbol: '₹' },
  { names: ['兹罗提', 'PLN', 'pln'], factor: 1.82, label: '兹罗提', en: 'PLN', symbol: 'zł' },
  { names: ['瑞典克朗', '克朗', 'SEK', 'sek'], factor: 0.73, label: '瑞典克朗', en: 'SEK', symbol: 'kr' }
];

/** 人民币找零组（需求 25-16：命中时联动多币种换算，基准 CNY） */
const MONEY: UnitRule[] = [
  { names: ['元', '圆'], factor: 1, label: '元', en: 'CNY', symbol: '¥' },
  { names: ['块'], factor: 1, label: '块', en: 'CNY', symbol: '¥' },
  { names: ['角', '毛'], factor: 0.1, label: '角', en: 'jiao' },
  { names: ['分', '分钱'], factor: 0.01, label: '分', en: 'fen' }
];

/**
 * 需求 27-5：不参与主扫描匹配、但保留在 factorOf/链式尾数中的名字。
 * 「X分」（考试分数/评分）误报过高——主命中只认全称「分钱」，尾数继承（七毛六）仍可用。
 */
const SCAN_EXCLUDED_NAMES: string[] = ['分'];

const COUNT: UnitRule[] = [
  { names: ['打', 'dozen', 'dozens'], factor: 12, label: '打', en: 'dozen' },
  { names: ['双', '对', 'pair', 'pairs'], factor: 2, label: '双', en: 'pair' },
  { names: ['个'], factor: 1, label: '个', en: 'each' }
];

const AREA: UnitRule[] = [
  { names: ['平方公里', 'km2', 'sqkm', 'squarekilometer', 'squarekilometers'], factor: 1000000, label: '平方公里', en: 'km²' },
  { names: ['公顷', 'ha', 'hectare', 'hectares'], factor: 10000, label: '公顷', en: 'ha' },
  { names: ['㎡', '平方米', '平米', 'sqm', 'squaremeter', 'squaremeters'], factor: 1, label: '平方米', en: 'm²' },
  { names: ['亩'], factor: 2000 / 3, label: '亩', en: 'mu' },
  { names: ['英亩', 'acre', 'acres'], factor: 4046.856, label: '英亩', en: 'acre' },
  { names: ['平方英尺', 'sqft', 'squarefoot', 'squarefeet'], factor: 0.092903, label: '平方英尺', en: 'ft²' },
  { names: ['平方厘米', 'sqcm', 'squarecentimeter'], factor: 0.0001, label: '平方厘米', en: 'cm²' }
];

/** 时间（月只认「个月/month」，避免把「3月20日」当时间换算；不收单字母 s/d/h——会被 H2SO4、2H2O 等化学式前缀误命中） */
const TIME: UnitRule[] = [
  { names: ['毫秒', 'ms', 'millisecond', 'milliseconds'], factor: 0.001, label: '毫秒', en: 'ms' },
  { names: ['秒', 'sec', 'secs', 'second', 'seconds'], factor: 1, label: '秒', en: 's' },
  { names: ['分钟', 'min', 'mins', 'minute', 'minutes'], factor: 60, label: '分钟', en: 'min' },
  { names: ['小时', 'hr', 'hrs', 'hour', 'hours'], factor: 3600, label: '小时', en: 'h' },
  { names: ['天', 'day', 'days'], factor: 86400, label: '天', en: 'd' },
  { names: ['周', '星期', 'week', 'weeks'], factor: 604800, label: '周', en: 'wk' },
  { names: ['个月', 'month', 'months'], factor: 2592000, label: '个月', en: 'mo' }
];

/** 功率（基准：瓦） */
const POWER: UnitRule[] = [
  { names: ['瓦', '瓦特', 'W', 'watt', 'watts'], factor: 1, label: '瓦', en: 'W' },
  { names: ['千瓦', 'kW', 'KW', 'kilowatt', 'kilowatts'], factor: 1000, label: '千瓦', en: 'kW' },
  { names: ['兆瓦', 'MW', 'megawatt', 'megawatts'], factor: 1000000, label: '兆瓦', en: 'MW' },
  { names: ['马力', 'hp', 'HP', 'horsepower'], factor: 745.6999, label: '马力', en: 'hp' }
];

/** 能量（基准：焦耳） */
const ENERGY: UnitRule[] = [
  { names: ['焦耳', '焦', 'J', 'joule', 'joules'], factor: 1, label: '焦耳', en: 'J' },
  { names: ['千焦', 'kJ', 'kilojoule', 'kilojoules'], factor: 1000, label: '千焦', en: 'kJ' },
  { names: ['卡', '卡路里', 'cal', 'calorie', 'calories'], factor: 4.1868, label: '卡', en: 'cal' },
  { names: ['千卡', '大卡', 'kcal', 'kilocalorie', 'kilocalories'], factor: 4186.8, label: '千卡', en: 'kcal' },
  { names: ['千瓦时', 'kWh', 'KWH', 'kilowatthour', 'kilowatthours'], factor: 3600000, label: '千瓦时', en: 'kWh' }
];

/** 压力（基准：帕） */
const PRESSURE: UnitRule[] = [
  { names: ['帕', '帕斯卡', 'Pa', 'pascal', 'pascals'], factor: 1, label: '帕', en: 'Pa' },
  { names: ['千帕', 'kPa', 'kilopascal'], factor: 1000, label: '千帕', en: 'kPa' },
  { names: ['百帕', 'hPa'], factor: 100, label: '百帕', en: 'hPa' },
  { names: ['巴', 'bar', 'bars'], factor: 100000, label: '巴', en: 'bar' },
  { names: ['大气压', 'atm', 'atmosphere', 'atmospheres'], factor: 101325, label: '标准大气压', en: 'atm' },
  { names: ['毫米汞柱', 'mmHg'], factor: 133.322, label: '毫米汞柱', en: 'mmHg' },
  { names: ['psi', 'PSI'], factor: 6894.757, label: 'psi', en: 'psi' }
];

/** 速度（基准：米/秒；需求 27-5：中文名「节」移除——“第3节”误报，用 knot/knots） */
const SPEED: UnitRule[] = [
  { names: ['米每秒', 'm/s', 'mps'], factor: 1, label: '米每秒', en: 'm/s' },
  { names: ['公里每小时', '千米每小时', 'km/h', 'kmh', 'kph'], factor: 1 / 3.6, label: '公里每小时', en: 'km/h' },
  { names: ['英里每小时', 'mph'], factor: 0.44704, label: '英里每小时', en: 'mph' },
  { names: ['knot', 'knots'], factor: 0.514444, label: '节', en: 'kn' }
];

/** 电压（基准：伏） */
const VOLTAGE: UnitRule[] = [
  { names: ['伏', '伏特', 'V', 'volt', 'volts'], factor: 1, label: '伏', en: 'V' },
  { names: ['毫伏', 'mV', 'millivolt', 'millivolts'], factor: 0.001, label: '毫伏', en: 'mV' },
  { names: ['千伏', 'kV', 'kilovolt', 'kilovolts'], factor: 1000, label: '千伏', en: 'kV' }
];

/** 电流（基准：安） */
const CURRENT: UnitRule[] = [
  { names: ['安', '安培', 'A', 'amp', 'amps', 'ampere', 'amperes'], factor: 1, label: '安', en: 'A' },
  { names: ['毫安', 'mA', 'milliamp', 'milliampere'], factor: 0.001, label: '毫安', en: 'mA' },
  { names: ['微安', 'uA', 'μA', 'microamp', 'microampere'], factor: 0.000001, label: '微安', en: 'μA' }
];

/** 电阻（基准：欧姆） */
const RESISTANCE: UnitRule[] = [
  { names: ['欧', '欧姆', 'Ω', 'ohm', 'ohms'], factor: 1, label: '欧姆', en: 'Ω' },
  { names: ['千欧', 'kΩ', 'KΩ', 'kiloohm'], factor: 1000, label: '千欧', en: 'kΩ' },
  { names: ['兆欧', 'MΩ', 'megohm'], factor: 1000000, label: '兆欧', en: 'MΩ' }
];

/** 频率（基准：赫兹） */
const FREQUENCY: UnitRule[] = [
  { names: ['赫兹', '赫', 'Hz', 'hertz'], factor: 1, label: '赫兹', en: 'Hz' },
  { names: ['千赫', 'kHz', 'KHz', 'kilohertz'], factor: 1000, label: '千赫', en: 'kHz' },
  { names: ['兆赫', 'MHz', 'megahertz'], factor: 1000000, label: '兆赫', en: 'MHz' },
  { names: ['吉赫', 'GHz', 'gigahertz'], factor: 1000000000, label: '吉赫', en: 'GHz' }
];

/** 数据量（基准：字节，十进制 KB=1000） */
const DATA: UnitRule[] = [
  { names: ['字节', 'B', 'byte', 'bytes'], factor: 1, label: '字节', en: 'B' },
  { names: ['KB', 'kb', 'kilobyte', 'kilobytes'], factor: 1000, label: 'KB', en: 'KB' },
  { names: ['MB', 'mb', 'megabyte', 'megabytes'], factor: 1e6, label: 'MB', en: 'MB' },
  { names: ['GB', 'gb', 'gigabyte', 'gigabytes'], factor: 1e9, label: 'GB', en: 'GB' },
  { names: ['TB', 'tb', 'terabyte', 'terabytes'], factor: 1e12, label: 'TB', en: 'TB' }
];

const GROUPS: UnitRule[][] = [MASS, LENGTH, VOLUME, MONEY, COUNT, AREA, TIME, POWER, ENERGY, PRESSURE, SPEED, VOLTAGE, CURRENT, RESISTANCE, FREQUENCY, DATA, CURRENCY];

/** 摄氏↔华氏独立处理（仿射转换）；「度」按口语当摄氏度。
 * 需求 27-5：'C'/'c' 移除（裸字母误命中太多）；中文数字+度另在扫描层拋弃（“百度”） */
const TEMP_NAMES: string[] = ['摄氏度', '°C', '℃', 'celsius', '度'];
/** 华氏别名（C 不可用小写歧义太大，华氏全名入组） */
const TEMP_F_NAMES: string[] = ['华氏度', '°F', '℉', 'fahrenheit', 'F'];

/** 次级单位链（口语尾数继承）：主单位 → 下一级单位（十进制） */
const CHAIN: Record<string, string> = {
  '元': '角', '块': '角', '角': '分', '毛': '分',
  '斤': '两', '两': '钱',
  '米': '分米', '分米': '厘米', '厘米': '毫米',
  '丈': '尺', '尺': '寸', '斗': '升'
};

/**
 * 英文数词表（需求 26-1：英文数字也应可解析，如 twenty dollars / ninety days）。
 * 不收 a/an（"a meeting" 会与米的前缀 m 误命中）；不收 zero（无意义）。
 */
const EN_WORDS: Record<string, number> = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7,
  'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12, 'thirteen': 13,
  'fourteen': 14, 'fifteen': 15, 'sixteen': 16, 'seventeen': 17, 'eighteen': 18,
  'nineteen': 19, 'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50,
  'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90
};
const EN_SCALES: Record<string, number> = {
  'hundred': 100, 'thousand': 1000, 'million': 1000000, 'billion': 1000000000
};
/** 英文数词短语（连续数词 + 连接词 and，允许空格或连字符分隔；长词在前防 nine 抢先 ninety） */
const EN_PHRASE_RE: RegExp =
  /^(?:(?:nineteen|ninety|eighteen|eighty|seventeen|seventy|sixteen|sixty|fifteen|fifty|fourteen|forty|thirteen|thirty|twelve|eleven|ten|nine|eight|seven|six|five|four|three|two|twenty|one|hundred|thousand|million|billion)(?:[\s-]+(?:and|nineteen|ninety|eighteen|eighty|seventeen|seventy|sixteen|sixty|fifteen|fifty|fourteen|forty|thirteen|thirty|twelve|eleven|ten|nine|eight|seven|six|five|four|three|two|twenty|one|hundred|thousand|million|billion))*)/i;

export class UnitConverter {
  /** 文本是否含可转换的「数量+单位」 */
  static isApplicable(text: string): boolean {
    return UnitConverter.parseAll(text) !== null;
  }

  /** 解析文本，返回转换结果描述（旧接口，兼容）；无法识别返回 null */
  static parse(text: string): string | null {
    const r: ConvResult | null = UnitConverter.parseAll(text);
    if (r === null) {
      return null;
    }
    const parts: string[] = [];
    for (let i = 0; i < r.items.length; i++) {
      parts.push(r.items[i].text);
    }
    return `${r.title} ≈ ${parts.join(' ≈ ')}`;
  }

  /**
   * 货币符号前置/代码写法规整为「数字+中文币名」后置写法（需求 25-16）：
   * 「$100」→「100美元」「￥50」→「50人民币」「€9.9」→「9.9欧元」
   * 「USD 100」「RMB 500」「£20」「¥1200」「100 USD」「20 EUR」等全部规整。
   * parseAll 与弹条适用性判定（TextInsight.extractAmounts）共用。
   */
  static normalizeCurrency(text: string): string {
    return text
      .replace(/\$\s*(\d[\d,]*(?:\.\d+)?)/g, '$1 美元')
      .replace(/[￥¥]\s*(\d[\d,]*(?:\.\d+)?)/g, '$1 人民币')
      .replace(/€\s*(\d[\d,]*(?:\.\d+)?)/g, '$1 欧元')
      .replace(/£\s*(\d[\d,]*(?:\.\d+)?)/g, '$1 英镑')
      .replace(/USD\s*(\d[\d,]*(?:\.\d+)?)/gi, '$1 美元')
      .replace(/(CNY|RMB)\s*(\d[\d,]*(?:\.\d+)?)/gi, '$2 人民币')
      .replace(/EUR\s*(\d[\d,]*(?:\.\d+)?)/gi, '$1 欧元')
      .replace(/JPY\s*(\d[\d,]*(?:\.\d+)?)/gi, '$1 日元')
      .replace(/GBP\s*(\d[\d,]*(?:\.\d+)?)/gi, '$1 英镑')
      .replace(/HKD\s*(\d[\d,]*(?:\.\d+)?)/gi, '$1 港币')
      .replace(/(\d[\d,]*(?:\.\d+)?)\s*USD/gi, '$1 美元')
      .replace(/(\d[\d,]*(?:\.\d+)?)\s*CNY/gi, '$1 人民币')
      .replace(/(\d[\d,]*(?:\.\d+)?)\s*EUR/gi, '$1 欧元')
      .replace(/(\d[\d,]*(?:\.\d+)?)\s*JPY/gi, '$1 日元')
      .replace(/(\d[\d,]*(?:\.\d+)?)\s*GBP/gi, '$1 英镑')
      .replace(/(\d[\d,]*(?:\.\d+)?)\s*RMB/gi, '$1 人民币');
  }

  /**
   * 单位名表（最长前缀匹配所需）：全组名 + 温度名，过滤 SCAN_EXCLUDED_NAMES（需求 27-5）。
   */
  private static buildTables(): NameTable {
    const allNames: string[] = ['°F', '华氏度', '℉', 'fahrenheit'];
    for (let g = 0; g < GROUPS.length; g++) {
      for (let r = 0; r < GROUPS[g].length; r++) {
        const rule: UnitRule = GROUPS[g][r];
        for (let k = 0; k < rule.names.length; k++) {
          if (SCAN_EXCLUDED_NAMES.indexOf(rule.names[k]) < 0) {
            allNames.push(rule.names[k]);
          }
        }
      }
    }
    for (let k = 0; k < TEMP_NAMES.length; k++) {
      allNames.push(TEMP_NAMES[k]);
    }
    allNames.sort((a: string, b: string) => b.length - a.length);
    // 大小写不敏感（3kw / 3KW / 3kW 均可）：lower→原名的映射供扫描回填
    const lowerToName: Record<string, string> = {};
    for (let i = 0; i < allNames.length; i++) {
      const ln: string = allNames[i].toLowerCase();
      if (lowerToName[ln] === undefined) {
        lowerToName[ln] = allNames[i];
      }
    }
    const t: NameTable = { allNames: allNames, lowerToName: lowerToName };
    return t;
  }

  /** 解析文本，返回结构化转换结果（首个命中）；无法识别返回 null（兼容旧接口） */
  static parseAll(text: string): ConvResult | null {
    const list: ConvResult[] = UnitConverter.parseMultiple(text);
    if (list.length === 0) {
      return null;
    }
    return list[0];
  }

  /**
   * 需求 27-1：解析文本中**全部**「数量+单位」命中，每组一个换算区段。
   * 短文本（≤60 字）直接全文扫描；长文本先按标点分句、逐句扫（不再因超长整段放弃）。
   * 上限 6 组（弹条候选菜单另有 8 条上限）。
   */
  static parseMultiple(text: string): ConvResult[] {
    if (text.length === 0) {
      return [];
    }
    const segments: string[] = [];
    if (text.length <= 60) {
      segments.push(text);
    } else {
      // 按标点/换行拆句（保留含数字的句子；不含数字的句子跳过）
      const parts: string[] = text.split(/[，。；、！？；\n,;!?()（）]/);
      let buf: string = '';
      for (let p = 0; p < parts.length; p++) {
        const seg: string = parts[p].trim();
        if (seg.length > 0 && /[0-9零一二三四五六七八九十百千万亿两廿卅半]/.test(seg)) {
          if (buf.length + seg.length <= 60 && seg.length <= 60) {
            buf = buf.length > 0 ? `${buf}，${seg}` : seg;
          } else {
            if (buf.length > 0) {
              segments.push(buf);
            }
            buf = seg.length <= 60 ? seg : '';
          }
        }
        if (segments.length >= 8) {
          break;
        }
      }
      if (buf.length > 0 && segments.length < 8) {
        segments.push(buf);
      }
    }
    const table: NameTable = UnitConverter.buildTables();
    const out: ConvResult[] = [];
    const seenTitles: string[] = [];
    for (let s = 0; s < segments.length && out.length < 6; s++) {
      const normalized: string = UnitConverter.normalizeCurrency(segments[s]);
      const hits: ScanHit[] = UnitConverter.scanAll(normalized, table.allNames, table.lowerToName);
      for (let h = 0; h < hits.length && out.length < 6; h++) {
        const r: ConvResult | null = UnitConverter.hitToResult(hits[h]);
        if (r !== null && seenTitles.indexOf(r.title) < 0) {
          seenTitles.push(r.title);
          out.push(r);
        }
      }
    }
    return out;
  }

  /** 单命中 → 换算结果（温度仿射 / MONEY 联动多币 / 各组全列） */
  private static hitToResult(hit: ScanHit): ConvResult | null {
    // 温度：摄氏↔华氏双向
    const tIdx: number = TEMP_NAMES.findIndex((n: string) => n.toLowerCase() === hit.unit.toLowerCase());
    if (tIdx >= 0) {
      const items: ConvItem[] = [
        { label: '华氏度', text: `${UnitConverter.round(hit.value * 9 / 5 + 32)}°F (fahrenheit)` },
        { label: '开尔文', text: `${UnitConverter.round(hit.value + 273.15)} K (kelvin)` }
      ];
      return { title: `${UnitConverter.round(hit.value)}°C`, items: items };
    }
    const tFIdx: number = TEMP_F_NAMES.findIndex((n: string) => n.toLowerCase() === hit.unit.toLowerCase());
    if (tFIdx >= 0) {
      const items: ConvItem[] = [
        { label: '摄氏度', text: `${UnitConverter.round((hit.value - 32) * 5 / 9)}°C (celsius)` },
        { label: '开尔文', text: `${UnitConverter.round((hit.value - 32) * 5 / 9 + 273.15)} K (kelvin)` }
      ];
      return { title: `${UnitConverter.round(hit.value)}°F`, items: items };
    }

    // 各组：列出同组全部其他单位（附英文单位，需求 25-12）
    for (let g = 0; g < GROUPS.length; g++) {
      const group: UnitRule[] = GROUPS[g];
      const uLower: string = hit.unit.toLowerCase();
      const srcIdx: number = group.findIndex((r: UnitRule) => UnitConverter.hasName(r, uLower));
      if (srcIdx < 0) {
        continue;
      }
      const src: UnitRule = group[srcIdx];
      const base: number = hit.value * src.factor;
      const items: ConvItem[] = [];
      // 需求 25-16：人民币口语（元/块/角/分）→ 找零换算 + 多币种参考（基准 CNY）
      if (group === MONEY) {
        for (let i = 0; i < group.length; i++) {
          if (i === srcIdx) {
            continue;
          }
          const t: UnitRule = group[i];
          const val: string = UnitConverter.round(hit.value * src.factor / t.factor);
          items.push({ label: t.label, text: `${val}${t.label} (${t.en})` });
        }
        for (let i = 1; i < CURRENCY.length; i++) {
          const t: UnitRule = CURRENCY[i];
          const val: string = UnitConverter.round(base / t.factor);
          const sym: string = t.symbol !== undefined && t.symbol.length > 0 ? ` ${t.symbol}` : '';
          items.push({ label: t.label, text: `${val}${t.label} (${t.en}${sym})` });
        }
        const srcSym: string = src.symbol !== undefined ? ` ${src.symbol}` : '';
        return { title: `${UnitConverter.round(hit.value)}${src.label} (${src.en}${srcSym})`, items: items };
      }
      for (let i = 0; i < group.length; i++) {
        if (i === srcIdx) {
          continue;
        }
        const t: UnitRule = group[i];
        const val: string = UnitConverter.round(base / t.factor);
        const en: string = UnitConverter.enOf(t);
        items.push({ label: t.label, text: `${val}${t.label}${en}` });
      }
      if (items.length === 0) {
        return null;
      }
      return { title: `${UnitConverter.round(hit.value)}${src.label}${UnitConverter.enOf(src)}`, items: items };
    }
    return null;
  }

  /** 单位英文描述：货币 → (USD $)；普通单位 → (kg)；中文独有 → (jin) 拼音 */
  private static enOf(rule: UnitRule): string {
    const en: string = rule.en !== undefined && rule.en.length > 0 ? ` (${rule.en}` : '';
    if (en.length === 0) {
      return '';
    }
    if (rule.symbol !== undefined && rule.symbol.length > 0) {
      return `${en} ${rule.symbol})`;
    }
    return `${en})`;
  }

  /**
   * 需求 27-1：扫描文本中**全部**「数字+单位（+尾数）」命中（每命中后跳过其区间继续扫）。
   * 数字：阿拉伯（3 / 3.5）/ 中文（三十五 / 两 / 半 / 廿五）/ 英文数词（twenty）；
   * 单位：allNames 最长前缀匹配；尾数："两斤半"的半、"七毛六"的六、"3斤2两"的 2两。
   * 需求 27-5 歧义防御：中文数字后跟「度」（百度/一度）/「个」（十万个为什么）判为非度量。
   */
  private static scanAll(text: string, allNames: string[], lowerToName: Record<string, string>): ScanHit[] {
    const hits: ScanHit[] = [];
    let i: number = 0;
    while (i < text.length && hits.length < 8) {
      const h: ScanHit | null = UnitConverter.tryScanAt(text, i, allNames, lowerToName);
      if (h !== null) {
        hits.push(h);
        i = Math.max(h.nextPos, i + 1);
      } else {
        i++;
      }
    }
    return hits;
  }

  /** 从位置 i 尝试解析一个「数字+单位（+尾数）」，失败返回 null；nextPos 为扫码跳进位置 */
  private static tryScanAt(text: string, i: number, allNames: string[], lowerToName: Record<string, string>): ScanHit | null {
    const cnNumChars: string = '零一二三四五六七八九十百千万亿两廿卅半';
    // 0) 英文数词短语（需求 26-1）：twenty dollars / ninety days / one hundred and five
    if (/[A-Za-z]/.test(text.charAt(i))) {
      return UnitConverter.scanEnglishAt(text, i, allNames, lowerToName);
    }
    // 1) 数字起点：阿拉伯优先，其次中文数字串
    const arab: RegExpMatchArray | null = text.substring(i).match(/^(\d+(?:\.\d+)?)/);
    let valueStr: string = '';
    let isArab: boolean = false;
    if (arab !== null) {
      valueStr = arab[1];
      isArab = true;
    } else {
      let j: number = i;
      while (j < text.length && cnNumChars.indexOf(text.charAt(j)) >= 0) {
        j++;
      }
      if (j > i) {
        valueStr = text.substring(i, j);
      }
    }
    if (valueStr.length === 0) {
      return null;
    }
    // 2) 数字后最长前缀匹配单位（大小写不敏感：3kw/3kW/3KW 均可）
    let afterRaw: string = text.substring(i + valueStr.length);
    let after: string = afterRaw.trimStart();
    let unit: string = UnitConverter.matchUnit(after, allNames, lowerToName);
    // "两"既是数字(2)又是单位、且"半"可缀于串尾（二两半）：
    // 数字串吞掉尾部字符导致无单位时，从尾部逐字回退让给单位
    let tries: number = 0;
    while (unit.length === 0 && !isArab && valueStr.length > 1 && tries < 3) {
      valueStr = valueStr.substring(0, valueStr.length - 1);
      afterRaw = text.substring(i + valueStr.length);
      after = afterRaw.trimStart();
      unit = UnitConverter.matchUnit(after, allNames, lowerToName);
      tries++;
    }
    if (unit.length === 0) {
      return null;
    }
    // 数量组（个/双/对）只认中文数字：避免"买3个重5公斤"误命中"3个"
    const group: UnitRule[] | null = UnitConverter.groupOf(unit);
    if (group !== null && group === COUNT && isArab) {
      return null;
    }
    // 需求 27-5：中文数字 + 多义泛用单位（百度/一度空间/十万个为什么）→ 非度量
    if (!isArab && (unit === '度' || unit === '个')) {
      return null;
    }
    // 需求 27-5：大写 G 是通信代际（5G/4G 网络），只有小写 g 才是克（大小写不敏感匹配的专项防御）
    if (unit === 'g' && after.length > 0 && after.charAt(0) === 'G') {
      return null;
    }
    // 3) 主数值
    let value: number;
    if (valueStr === '半') {
      value = 0.5;
    } else {
      const n: number | null = UnitConverter.numOf(valueStr);
      if (n === null) {
        return null;
      }
      value = n;
    }
    // 扫码跳进位置：数字 + 空隙 + 单位（尾数部分按下面实际消耗追加）
    let nextPos: number = i + valueStr.length + (afterRaw.length - after.length) + unit.length;
    // 4) 尾数解析（单位后剩余部分）
    let restRaw: string = after.substring(unit.length);
    let rest: string = restRaw.trimStart();
    const mainFactor: number = UnitConverter.factorOf(unit);
    if (rest.startsWith('半')) {
      value += 0.5;
      nextPos = i + valueStr.length + (afterRaw.length - after.length) + unit.length
        + (restRaw.length - rest.length) + 1;
    } else {
      const tail: RegExpMatchArray | null = rest.match(/^([零一二三四五六七八九廿\d]+(?:\.\d+)?)\s*([^\s，。、,\.]{1,3})?/);
      if (tail !== null) {
        const tn: number | null = UnitConverter.numOf(tail[1]);
        if (tn !== null) {
          let tailFactor: number = -1;
          // 显式次级单位（如"3斤2两"的"两"、"三块五毛"的"毛"）
          if (tail[2] !== undefined && tail[2].length > 0) {
            const tailUnit: string = tail[2];
            const f: number = UnitConverter.factorOf(tailUnit);
            if (f > 0 && f < mainFactor) {
              tailFactor = f;
            }
          }
          // 无显式单位 → 继承十进制链的下一级（"七毛六"："毛"→"分"；"一米八"："米"→"分米"）
          if (tailFactor < 0) {
            const sub: string | undefined = CHAIN[unit.length > 0 ? UnitConverter.labelOf(unit) : ''];
            if (sub !== undefined) {
              tailFactor = UnitConverter.factorOf(sub);
            }
          }
          if (tailFactor > 0) {
            value += tn * tailFactor / mainFactor;
            // 尾数被消耗：跳过尾数数字（+ 显式次级单位若有）
            let tailLen: number = tail[1].length;
            if (tail[2] !== undefined && tailFactor === UnitConverter.factorOf(tail[2])) {
              tailLen += tail[2].length;
            }
            nextPos = i + valueStr.length + (afterRaw.length - after.length) + unit.length
              + (restRaw.length - rest.length) + tailLen;
          }
        }
      }
    }
    const hit: ScanHit = { value: value, unit: unit, nextPos: nextPos };
    return hit;
  }

  /**
   * 英文数词短语解析（需求 26-1）：数词序列 → 数值 + 紧随的整词单位。
   * 单位必须整词精确匹配（非前缀），避免 "a meeting" 误命中米(m)：
   * "twenty dollars"→20美元；"ninety days"→90天；解析失败返回 null。
   */
  private static scanEnglishAt(text: string, i: number, allNames: string[], lowerToName: Record<string, string>): ScanHit | null {
    const sub: string = text.substring(i);
    const m: RegExpMatchArray | null = sub.match(EN_PHRASE_RE);
    if (m === null || m.index === undefined || m.index !== 0) {
      return null;
    }
    const phrase: string = m[0];
    const value: number = UnitConverter.enPhraseToValue(phrase);
    if (value <= 0) {
      return null;
    }
    // 短语后的单位：整词精确匹配（大小写不敏感）
    const afterRaw: string = sub.substring(phrase.length);
    const after: string = afterRaw.trimStart();
    const tokM: RegExpMatchArray | null = after.match(/^[a-zA-Z°%一-龥]+/);
    if (tokM === null) {
      return null;
    }
    const unitTok: string = tokM[0].toLowerCase();
    for (let k = 0; k < allNames.length; k++) {
      if (allNames[k].toLowerCase() === unitTok) {
        const hit: ScanHit = {
          value: value, unit: lowerToName[unitTok],
          nextPos: i + phrase.length + (afterRaw.length - after.length) + tokM[0].length
        };
        return hit;
      }
    }
    return null;
  }

  /** 英文数词短语 → 数值（twenty=20 / one hundred and five=105 / two thousand five hundred=2500） */
  private static enPhraseToValue(phrase: string): number {
    const tokens: string[] = phrase.toLowerCase().split(/[\s-]+/);
    let total: number = 0;
    let current: number = 0;
    for (let t = 0; t < tokens.length; t++) {
      const w: string = tokens[t];
      if (w === 'and') {
        continue;
      }
      if (EN_WORDS[w] !== undefined) {
        current += EN_WORDS[w];
      } else if (w === 'hundred') {
        current = Math.max(current, 1) * 100;
      } else {
        const scale: number = EN_SCALES[w] !== undefined ? EN_SCALES[w] : 1;
        total += Math.max(current, 1) * scale;
        current = 0;
      }
    }
    return total + current;
  }

  /**
   * 英文数词短语解析（需求 26-1）：数词序列 → 数值 + 紧随的整词单位。
   * 单位必须整词精确匹配（非前缀），避免 "a meeting" 误命中米(m)：
   * “twenty dollars”→20美元；“ninety days”→90天；解析失败返回 null。
   * （已由 scanEnglishAt + enPhraseToValue 取代，此方法删除）
   */

  /** 最长前缀匹配单位名（大小写不敏感），返回匹配到的原名 */
  private static matchUnit(after: string, allNames: string[], lowerToName: Record<string, string>): string {
    const lower: string = after.toLowerCase();
    for (let k = 0; k < allNames.length; k++) {
      const ln: string = allNames[k].toLowerCase();
      if (lower.startsWith(ln)) {
        return lowerToName[ln];
      }
    }
    return '';
  }

  /** 数字串 → 数值（阿拉伯或中文） */
  private static numOf(s: string): number | null {
    if (/^\d+(\.\d+)?$/.test(s)) {
      return Number(s);
    }
    if (s === '半') {
      return 0.5;
    }
    if (/^[零一二三四五六七八九十百千万亿两廿卅]+$/.test(s)) {
      return UnitConverter.cnToInt(s);
    }
    return null;
  }

  /** 中文数字 → 数值（零-九、两、十百千万、廿卅） */
  private static cnToInt(s: string): number {
    const digits: Record<string, number> = {
      '零': 0, '一': 1, '二': 2, '三': 3, '四': 4, '五': 5,
      '六': 6, '七': 7, '八': 8, '九': 9, '两': 2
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

  private static groupOf(unit: string): UnitRule[] | null {
    const u: string = unit.toLowerCase();
    for (let g = 0; g < GROUPS.length; g++) {
      const grp: UnitRule[] = GROUPS[g];
      for (let r = 0; r < grp.length; r++) {
        if (UnitConverter.hasName(grp[r], u)) {
          return grp;
        }
      }
    }
    return null;
  }

  /** 单位规则是否含该名（大小写不敏感） */
  private static hasName(rule: UnitRule, unitLower: string): boolean {
    for (let i = 0; i < rule.names.length; i++) {
      if (rule.names[i].toLowerCase() === unitLower) {
        return true;
      }
    }
    return false;
  }

  private static factorOf(unit: string): number {
    const u: string = unit.toLowerCase();
    for (let g = 0; g < GROUPS.length; g++) {
      const grp: UnitRule[] = GROUPS[g];
      for (let r = 0; r < grp.length; r++) {
        if (UnitConverter.hasName(grp[r], u)) {
          return grp[r].factor;
        }
      }
    }
    return -1;
  }

  private static labelOf(unit: string): string {
    const u: string = unit.toLowerCase();
    for (let g = 0; g < GROUPS.length; g++) {
      const grp: UnitRule[] = GROUPS[g];
      for (let r = 0; r < grp.length; r++) {
        if (UnitConverter.hasName(grp[r], u)) {
          return grp[r].label;
        }
      }
    }
    return unit;
  }

  private static round(v: number): string {
    // 小于 1 的结果保留 4 位小数（避免 3.5公斤→0吨），其余保留 2 位
    const scale: number = Math.abs(v) < 1 && Math.abs(v) > 0 ? 10000 : 100;
    const r: number = Math.round(v * scale) / scale;
    return String(r);
  }
}

/** 扫描命中：数值（已含尾数折算）+ 单位名 + 扫码跳进位置（需求 27-1 多命中） */
interface ScanHit {
  value: number;
  unit: string;
  nextPos: number;
}

/** 单位名表（需求 27-5 抽出复用） */
interface NameTable {
  allNames: string[];
  lowerToName: Record<string, string>;
}
