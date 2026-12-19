/**
 * 需求 24-13/24-14：英文大小写格式化 + 多行文本整理。
 * 全部以「菜单行 → 点击输出剪贴板」的方式提供（复用通用选择菜单 PickView，mode=copy）。
 */

export interface ToolRow {
  label: string;
  value: string;
  /** 行说明（小字） */
  sub: string;
}

export class TextTools {
  /** 需求 24-13：大小写格式化四式（输出剪贴板） */
  static caseRows(text: string): ToolRow[] {
    const s: string = text;
    const rows: ToolRow[] = [];
    rows.push({ label: '全部大写', value: s.toUpperCase(), sub: 'UPPERCASE' });
    rows.push({ label: '全部小写', value: s.toLowerCase(), sub: 'lowercase' });
    rows.push({ label: '每词首字母大写', value: TextTools.titleCase(s), sub: 'Title Case' });
    rows.push({ label: '句首字母大写', value: TextTools.sentenceCase(s), sub: 'Sentence case（其余小写）' });
    return rows;
  }

  /** Title Case：每个单词首字母大写 */
  static titleCase(s: string): string {
    return s.replace(/\b([a-zA-Z])([a-zA-Z']*)/g, (_m: string, p1: string, p2: string): string => {
      return p1.toUpperCase() + p2.toLowerCase();
    });
  }

  /** Sentence case：句首大写，其余小写（按 .!? 分句，保持换行） */
  static sentenceCase(s: string): string {
    const lower: string = s.toLowerCase();
    let out: string = '';
    let capitalize: boolean = true;
    for (let i: number = 0; i < lower.length; i++) {
      const ch: string = lower.charAt(i);
      if (capitalize && /[a-z]/.test(ch)) {
        out += ch.toUpperCase();
        capitalize = false;
      } else if ('.!?'.indexOf(ch) >= 0) {
        out += ch;
        capitalize = true;
      } else if (capitalize && /[ \t\n]/.test(ch)) {
        out += ch; // 句首空白跳过
      } else {
        out += ch;
      }
    }
    return out;
  }

  /** 需求 24-14：多行整理（输出剪贴板） */
  static tidyRows(text: string): ToolRow[] {
    const lines: string[] = text.split('\n');
    const rows: ToolRow[] = [];
    rows.push({
      label: '合并为一行', value: lines.map((l: string): string => l.trim()).filter((l: string): boolean => l.length > 0).join(' '),
      sub: '全部行以空格连接'
    });
    rows.push({
      label: '去除空行', value: lines.filter((l: string): boolean => l.trim().length > 0).join('\n'),
      sub: '保留非空行与缩进'
    });
    rows.push({
      label: '去除行首尾空格', value: lines.map((l: string): string => l.trim()).join('\n'),
      sub: 'Trim 每行'
    });
    rows.push({
      label: '连续空格精简为一个', value: text.replace(/[ \t]+/g, ' '),
      sub: '不影响换行'
    });
    rows.push({
      label: '换行替换为逗号', value: lines.map((l: string): string => l.trim()).filter((l: string): boolean => l.length > 0).join('，'),
      sub: '中文逗号连接'
    });
    rows.push({
      label: '换行替换为空格', value: lines.map((l: string): string => l.trim()).filter((l: string): boolean => l.length > 0).join(' '),
      sub: ''
    });
    const rev: string[] = lines.slice().reverse();
    rows.push({
      label: '行序反转', value: rev.join('\n'),
      sub: '末行变首行'
    });
    const sorted: string[] = lines.slice().sort((a: string, b: string): number => a.localeCompare(b));
    rows.push({
      label: '行按 A-Z 排序', value: sorted.join('\n'),
      sub: '按字典序'
    });
    return rows;
  }

  /** 是否含可整理的多行内容 */
  static isTidyable(text: string): boolean {
    const lines: string[] = text.split('\n');
    return lines.length >= 2 || / {2,}/.test(text) || /\n\s*\n/.test(text);
  }
}
