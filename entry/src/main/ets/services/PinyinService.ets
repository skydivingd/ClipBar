import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'ClipBar';

interface PinyinRawData {
  pinyin: Record<string, string>;
  common: string[];
}

/** 易读错词级精确读音（生僻地名/专名/历史词）：整串命中直接使用，避免逐字多音误判 */
const WORD_PRON: Record<string, string> = {
  // 地名
  '蚌埠': 'bèng bù', '亳州': 'bó zhōu', '番禺': 'pān yú', '六安': 'lù ān',
  '乐亭': 'lào tíng', '蔚县': 'yù xiàn', '铅山': 'yán shān', '台州': 'tāi zhōu',
  '鄄城': 'juàn chéng', '茌平': 'chí píng', '黟县': 'yī xiàn', '隰县': 'xí xiàn',
  '柘城': 'zhè chéng', '砀山': 'dàng shān', '涡阳': 'guō yáng', '长垣': 'cháng yuán',
  '阆中': 'làng zhōng', '郴州': 'chēn zhōu', '涪陵': 'fú líng', '儋州': 'dān zhōu',
  '东莞': 'dōng guǎn', '巴彦淖尔': 'bā yàn nào ěr', '准噶尔': 'zhǔn gá ěr',
  '喀什': 'kā shí', '大栅栏': 'dà shí làn r', '并州': 'bīng zhōu',
  // 高频多音词
  '重庆': 'chóng qìng', '重新': 'chóng xīn', '重阳': 'chóng yáng', '长江': 'cháng jiāng',
  '银行': 'yín háng', '行业': 'háng yè', '行长': 'háng zhǎng', '同行': 'tóng háng', '之行': 'zhī xíng',
  '音乐': 'yīn yuè', '快乐': 'kuài lè', '市长': 'shì zhǎng',
  '生长': 'shēng zhǎng', '长大': 'zhǎng dà', '还有': 'hái yǒu', '归还': 'guī huán',
  '因为': 'yīn wèi', '认为': 'rèn wéi', '处理': 'chǔ lǐ', '到处': 'dào chù',
  '数据': 'shù jù', '教师': 'jiào shī', '教书': 'jiāo shū', '传说': 'chuán shuō',
  '下降': 'xià jiàng', '投降': 'tóu xiáng', '背着': 'bēi zhe', '背包': 'bēi bāo',
  '一切': 'yī qiè', '调查': 'diào chá', '调整': 'tiáo zhěng', '打折': 'dǎ zhé',
  '上涨': 'shàng zhǎng', '涨价': 'zhǎng jià', '了解': 'liǎo jiě', '目的': 'mù dì',
  '觉得': 'jué de', '睡觉': 'shuì jiào', '重要': 'zhòng yào', '只要': 'zhǐ yào',
  // 历史专名
  '吐蕃': 'tǔ bō', '龟兹': 'qiū cí', '月氏': 'yuè zhī', '冒顿': 'mò dú',
  '单于': 'chán yú', '可汗': 'kè hán', '阏氏': 'yān zhī', '吐谷浑': 'tǔ yù hún',
  // 姓氏易读错（单字）
  '仇': 'qiú', '单': 'shàn', '解': 'xiè', '朴': 'piáo', '查': 'zhā',
  '区': 'ōu', '员': 'yùn', '种': 'chóng', '盖': 'gě', '缪': 'miào',
  '燕': 'yān', '阚': 'kàn', '都': 'dū', '繁': 'pó', '召': 'shào'
};

/** 常见多音字（命中即认为"易读错"，触发拼音展示；读音用字典默认值或上表覆盖） */
const MULTI_PRON_CHARS: string =
  '重行长乐还差弹调数教觉背切降转传累宿折涨帖咽落血薄便参藏斗恶缝冠和卡量率难屏强曲省系鲜相兴应载只种朝曾泊脉扁拗档空供担泡涨塞圈缝数壳蚌';

/**
 * 需求 24-10：多音字读音全集。
 * 词表（WORD_PRON）命中 = 语境明确，显示语境读音；
 * 未在词表中的多音字 / 语境不明确 → 显示全部读音（「xíng/háng」）。
 */
const POLY: Record<string, string[]> = {
  '重': ['chóng', 'zhòng'],
  '行': ['xíng', 'háng', 'hàng'],
  '长': ['cháng', 'zhǎng'],
  '乐': ['lè', 'yuè'],
  '还': ['hái', 'huán'],
  '差': ['chā', 'chà', 'chāi', 'cī'],
  '弹': ['dàn', 'tán'],
  '调': ['diào', 'tiáo'],
  '数': ['shù', 'shǔ', 'shuò'],
  '教': ['jiào', 'jiāo'],
  '觉': ['jué', 'jiào'],
  '背': ['bèi', 'bēi'],
  '切': ['qiē', 'qiè'],
  '降': ['jiàng', 'xiáng'],
  '转': ['zhuǎn', 'zhuàn'],
  '传': ['chuán', 'zhuàn'],
  '累': ['lèi', 'léi', 'lěi'],
  '宿': ['sù', 'xiǔ', 'xiù'],
  '折': ['zhé', 'shé', 'zhē'],
  '涨': ['zhǎng', 'zhàng'],
  '帖': ['tiē', 'tiě', 'tiè'],
  '咽': ['yān', 'yàn', 'yè'],
  '落': ['luò', 'là', 'lào'],
  '血': ['xuè', 'xiě'],
  '薄': ['báo', 'bó', 'bò'],
  '便': ['biàn', 'pián'],
  '参': ['cān', 'shēn', 'cēn'],
  '藏': ['cáng', 'zàng'],
  '斗': ['dòu', 'dǒu'],
  '恶': ['è', 'wù', 'ě'],
  '缝': ['fèng', 'féng'],
  '冠': ['guān', 'guàn'],
  '和': ['hé', 'hè', 'huó', 'huò', 'hú'],
  '卡': ['kǎ', 'qiǎ'],
  '量': ['liàng', 'liáng'],
  '率': ['lǜ', 'shuài'],
  '难': ['nán', 'nàn'],
  '屏': ['píng', 'bǐng'],
  '强': ['qiáng', 'qiǎng', 'jiàng'],
  '曲': ['qū', 'qǔ'],
  '省': ['shěng', 'xǐng'],
  '系': ['xì', 'jì'],
  '鲜': ['xiān', 'xiǎn'],
  '相': ['xiāng', 'xiàng'],
  '兴': ['xīng', 'xìng'],
  '应': ['yīng', 'yìng'],
  '载': ['zǎi', 'zài'],
  '只': ['zhǐ', 'zhī'],
  '种': ['zhǒng', 'zhòng', 'chóng'],
  '朝': ['cháo', 'zhāo'],
  '曾': ['céng', 'zēng'],
  '泊': ['bó', 'pō'],
  '脉': ['mài', 'mò'],
  '扁': ['biǎn', 'piān'],
  '拗': ['ào', 'ǎo', 'niù'],
  '档': ['dàng'],
  '空': ['kōng', 'kòng'],
  '供': ['gōng', 'gòng'],
  '担': ['dān', 'dàn'],
  '泡': ['pào', 'pāo'],
  '塞': ['sāi', 'sè', 'sài'],
  '圈': ['quān', 'juàn', 'juān'],
  '壳': ['ké', 'qiào'],
  '蚌': ['bàng', 'bèng'],
  '着': ['zhe', 'zhuó', 'zháo', 'zhāo'],
  '了': ['le', 'liǎo'],
  '得': ['dé', 'děi', 'de'],
  '地': ['dì', 'de'],
  '都': ['dū', 'dōu'],
  '好': ['hǎo', 'hào'],
  '间': ['jiān', 'jiàn'],
  '角': ['jiǎo', 'jué'],
  '假': ['jiǎ', 'jià'],
  '尽': ['jǐn', 'jìn'],
  '看': ['kàn', 'kān'],
  '倒': ['dǎo', 'dào'],
  '待': ['dài', 'dāi'],
  '当': ['dāng', 'dàng'],
  '分': ['fēn', 'fèn'],
  '干': ['gān', 'gàn'],
  '给': ['gěi', 'jǐ'],
  '号': ['hào', 'háo'],
  '华': ['huá', 'huà'],
  '划': ['huá', 'huà'],
  '会': ['huì', 'kuài'],
  '混': ['hùn', 'hún'],
  '几': ['jǐ', 'jī'],
  '家': ['jiā', 'jie'],
  '结': ['jié', 'jiē'],
  '劲': ['jìn', 'jìng'],
  '据': ['jù', 'jū'],
  '卷': ['juàn', 'juǎn'],
  '埋': ['mái', 'mán'],
  '模': ['mó', 'mú'],
  '宁': ['níng', 'nìng'],
  '弄': ['nòng', 'lòng'],
  '迫': ['pò', 'pǎi'],
  '纤': ['xiān', 'qiàn'],
  '抢': ['qiǎng', 'qiāng'],
  '扫': ['sǎo', 'sào'],
  '丧': ['sāng', 'sàng'],
  '色': ['sè', 'shǎi'],
  '扇': ['shàn', 'shān'],
  '少': ['shǎo', 'shào'],
  '舍': ['shě', 'shè'],
  '似': ['sì', 'shì'],
  '沓': ['tà', 'dá'],
  '叨': ['tāo', 'dāo'],
  '提': ['tí', 'dī'],
  '挑': ['tiāo', 'tiǎo'],
  '同': ['tóng', 'tòng'],
  '吐': ['tǔ', 'tù'],
  '委': ['wěi', 'wēi'],
  '削': ['xiāo', 'xuē'],
  '吓': ['xià', 'hè'],
  '要': ['yào', 'yāo'],
  '叶': ['yè', 'xié'],
  '殷': ['yīn', 'yān'],
  '饮': ['yǐn', 'yìn'],
  '晕': ['yūn', 'yùn'],
  '扎': ['zhā', 'zā', 'zhá'],
  '爪': ['zhǎo', 'zhuǎ'],
  '赚': ['zhuàn', 'zuàn'],
  '钻': ['zuān', 'zuàn']
};

/**
 * 生僻字检测与拼音标注
 * 数据源：PopClip Pinyin 联音字典（20850 字）+《通用规范汉字表》一级字表（3500 常用字，rawfile/common3500.txt）
 * 规则：
 * - 《通用规范汉字表》3500 常用字，不标注拼音
 * - 3500 字之外的汉字（含生僻字）→ 在汉字后标注带调拼音，如「蚌(bèng)」
 * - 3500 字内的多音字 → 按词语读音标注（词表优先）；语境不明确时显示全部读音（需求 24-10，如「行(xíng/háng)」）
 * - 词级读音表（地名/专名/姓氏/高频多音词）整词命中时逐字标注
 */
export class PinyinService {
  private static pinyin: Record<string, string> | null = null;
  private static commonSet: Set<string> | null = null;
  private static loading: boolean = false;

  /** 预加载 rawfile 数据（应用启动时调用一次） */
  static async init(ctx: common.Context): Promise<void> {
    if (PinyinService.pinyin !== null || PinyinService.loading) {
      return;
    }
    PinyinService.loading = true;
    try {
      const rm = ctx.resourceManager;
      const buf: Uint8Array = await rm.getRawFileContent('pinyin_data.json');
      const txt: string = new util.TextDecoder('utf-8').decodeToString(buf);
      const data: PinyinRawData = JSON.parse(txt) as PinyinRawData;
      PinyinService.pinyin = data.pinyin;
      const set: Set<string> = new Set<string>();
      // 优先加载《通用规范汉字表》一级字表（3500 常用字）；缺失时退回 pinyin_data.json 的 GB2312 表
      let loaded: number = 0;
      try {
        const cbuf: Uint8Array = await rm.getRawFileContent('common3500.txt');
        const cstr: string = new util.TextDecoder('utf-8').decodeToString(cbuf);
        for (let i = 0; i < cstr.length; i++) {
          const ch: string = cstr[i];
          if (PinyinService.inCjk(ch)) {
            set.add(ch);
          }
        }
        loaded = set.size;
      } catch (ce) {
        for (let i = 0; i < data.common.length; i++) {
          set.add(data.common[i]);
        }
        loaded = set.size;
      }
      PinyinService.commonSet = set;
      hilog.info(DOMAIN, TAG, 'pinyin data loaded: common=%{public}d', loaded);
    } catch (e) {
      const err = e as Error;
      hilog.error(DOMAIN, TAG, 'pinyin init failed: %{public}s', err.message);
    } finally {
      PinyinService.loading = false;
    }
  }

  /** 是否 CJK 统一表意文字（字符表过滤用） */
  private static inCjk(ch: string): boolean {
    const cp: number = ch.charCodeAt(0);
    return (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0x3400 && cp <= 0x4DBF) || cp >= 0x20000;
  }

  /** 是否为 CJK 汉字（含扩展区） */
  private static isHan(ch: string): boolean {
    const cp: number = ch.charCodeAt(0);
    return (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0x3400 && cp <= 0x4DBF) || cp >= 0x20000;
  }

  /** 是否需标注：不在《通用规范汉字表》3500 常用字内的汉字 */
  private static isRare(ch: string): boolean {
    const set: Set<string> | null = PinyinService.commonSet;
    if (set === null) {
      return false;
    }
    return !set.has(ch);
  }

  /** 是否多音字（易读错，需标注读音） */
  private static isMultiPron(ch: string): boolean {
    return MULTI_PRON_CHARS.indexOf(ch) >= 0;
  }

  /**
   * 需求判定（需求 12-3，全汉字文本）：
   * - 3500 常用字之外的字 → 汉字后标注带调拼音
   * - 3500 常用字内的多音字 → 按词语读音标注（词表 > 字典默认）
   * - 无生僻字、无多音字 → 原文返回
   * 输出示例：「蚌(bèng)埠(bù)」「重(chóng)庆(qìng)之行」「犇(bēn)腾」
   */
  static previewFor(text: string): string {
    if (PinyinService.pinyin === null || text.length === 0 || text.length > 12) {
      return text;
    }
    let allHan: boolean = true;
    let need: boolean = false;
    for (let i = 0; i < text.length; i++) {
      const ch: string = text[i];
      if (!PinyinService.isHan(ch)) {
        allHan = false;
        break;
      }
      if (PinyinService.isRare(ch) || PinyinService.isMultiPron(ch)) {
        need = true;
      }
    }
    if (!allHan) {
      return text;
    }
    // 词级读音优先（整词命中：蚌埠/重庆/银行…）；命中词表的整词都需要标注
    const syl: string[] = PinyinService.wordSyllables(text);
    for (let i = 0; i < text.length; i++) {
      if (syl[i].length > 0) {
        need = true;
        break;
      }
    }
    if (!need) {
      return text;
    }
    let out: string = '';
    for (let i = 0; i < text.length; i++) {
      const ch: string = text[i];
      const annotate: boolean = syl[i].length > 0 || PinyinService.isRare(ch) || PinyinService.isMultiPron(ch);
      if (!annotate) {
        out += ch;
        continue;
      }
      if (syl[i].length > 0) {
        // 词表命中 = 语境明确，用词内读音（如「重庆」chóng qìng）
        out += `${ch}(${syl[i]})`;
        continue;
      }
      // 需求 24-10：多音字显示全部读音（语境明确优先词表，单字/未知名次显示 xíng/háng）
      const poly: string[] | undefined = POLY[ch];
      if (poly !== undefined) {
        out += `${ch}(${poly.join('/')})`;
        continue;
      }
      let py: string = '';
      const single: string | undefined = WORD_PRON[ch];
      if (single !== undefined) {
        py = single;
      } else {
        const d: string | undefined = PinyinService.pinyin[ch];
        if (d !== undefined) {
          py = d;
        }
      }
      out += py.length > 0 ? `${ch}(${py})` : ch;
    }
    return out;
  }

  /** 词级读音逐字分配：WORD_PRON 长词优先、非重叠匹配；未命中位置为空串 */
  private static wordSyllables(text: string): string[] {
    const out: string[] = [];
    const used: boolean[] = [];
    for (let i = 0; i < text.length; i++) {
      out.push('');
      used.push(false);
    }
    const keys: string[] = Object.keys(WORD_PRON);
    keys.sort((a: string, b: string) => b.length - a.length);
    for (let k = 0; k < keys.length; k++) {
      const key: string = keys[k];
      const parts: string[] = WORD_PRON[key].split(' ');
      if (parts.length !== key.length) {
        continue; // 读音数与字数不符（轻声/儿化），回退逐字字典
      }
      let from: number = 0;
      while (true) {
        const idx: number = text.indexOf(key, from);
        if (idx < 0) {
          break;
        }
        let free: boolean = true;
        for (let i = idx; i < idx + key.length; i++) {
          if (used[i]) {
            free = false;
            break;
          }
        }
        if (free) {
          for (let i = 0; i < key.length; i++) {
            out[idx + i] = parts[i];
            used[idx + i] = true;
          }
        }
        from = idx + 1;
      }
    }
    return out;
  }
}
