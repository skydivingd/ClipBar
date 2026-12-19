/**
 * 需求 24-11：数学/物理公式计算 + 化学式摩尔质量。
 * - 算式：+ - * / ^ %(取模) ! 括号、√、函数(sin/cos/tan/asin/acos/atan/ln/log/log2/sqrt/abs)、常量 pi/e
 * - 表达式含运算符或函数才按算式处理（纯数字不算）
 * - 化学式（H2O / C6H12O6 / NaCl / CaCO3…）：仅由元素符号与数字组成 → 摩尔质量 g/mol
 * ArkTS 无嵌套函数：递归下降解析器用类状态实现（Parser 类）。
 */

/** 常用元素相对原子量（IUPAC 常用值，保留 3 位） */
const ATOMIC: Record<string, number> = {
  'H': 1.008, 'He': 4.003, 'Li': 6.941, 'Be': 9.012, 'B': 10.811, 'C': 12.011, 'N': 14.007,
  'O': 15.999, 'F': 18.998, 'Ne': 20.18, 'Na': 22.99, 'Mg': 24.305, 'Al': 26.982, 'Si': 28.086,
  'P': 30.974, 'S': 32.065, 'Cl': 35.453, 'Ar': 39.948, 'K': 39.098, 'Ca': 40.078, 'Ti': 47.867,
  'Cr': 51.996, 'Mn': 54.938, 'Fe': 55.845, 'Ni': 58.693, 'Cu': 63.546, 'Zn': 65.38, 'Ga': 69.723,
  'Ge': 72.64, 'As': 74.922, 'Se': 78.96, 'Br': 79.904, 'Kr': 83.8, 'Rb': 85.468, 'Sr': 87.62,
  'Ag': 107.868, 'Cd': 112.412, 'In': 114.818, 'Sn': 118.71, 'Sb': 121.76, 'I': 126.904,
  'Ba': 137.327, 'La': 138.905, 'W': 183.84, 'Pt': 195.084, 'Au': 196.967, 'Hg': 200.592,
  'Pb': 207.2, 'Bi': 208.98, 'Ce': 140.116, 'Nd': 144.242, 'U': 238.029
};

/** 单个 token */
interface Token {
  kind: 'num' | 'op' | 'func' | 'lp' | 'rp';
  value: string;
}

/** 递归下降解析器（类状态，避免嵌套函数） */
class Parser {
  private tokens: Token[] = [];
  private pos: number = 0;

  constructor(tokens: Token[]) {
    this.tokens = tokens;
  }

  private peek(): Token | null {
    return this.pos < this.tokens.length ? this.tokens[this.pos] : null;
  }

  private next(): Token | null {
    const t: Token | null = this.pos < this.tokens.length ? this.tokens[this.pos] : null;
    this.pos++;
    return t;
  }

  parse(): number | null {
    const v: number | null = this.parseExpr();
    if (v === null || this.pos !== this.tokens.length) {
      return null;
    }
    return v;
  }

  private parseExpr(): number | null {
    let left: number | null = this.parseTerm();
    while (left !== null) {
      const t: Token | null = this.peek();
      if (t === null || t.kind !== 'op' || (t.value !== '+' && t.value !== '-')) {
        break;
      }
      this.pos++;
      const right: number | null = this.parseTerm();
      if (right === null) {
        return null;
      }
      left = t.value === '+' ? left + right : left - right;
    }
    return left;
  }

  private parseTerm(): number | null {
    let left: number | null = this.parseUnary();
    while (left !== null) {
      const t: Token | null = this.peek();
      if (t === null || t.kind !== 'op' || (t.value !== '*' && t.value !== '/' && t.value !== '%')) {
        break;
      }
      this.pos++;
      const right: number | null = this.parseUnary();
      if (right === null) {
        return null;
      }
      if (t.value === '*') {
        left = left * right;
      } else if (t.value === '/') {
        left = left / right;
      } else {
        left = left % right;
      }
    }
    return left;
  }

  private parseUnary(): number | null {
    const t: Token | null = this.peek();
    if (t !== null && t.kind === 'op' && t.value === '-') {
      this.pos++;
      const v: number | null = this.parseUnary();
      return v === null ? null : -v;
    }
    return this.parsePower();
  }

  private parsePower(): number | null {
    const base: number | null = this.parsePostfix();
    if (base === null) {
      return null;
    }
    const t: Token | null = this.peek();
    if (t !== null && t.kind === 'op' && t.value === '^') {
      this.pos++;
      const exp: number | null = this.parseUnary(); // 右结合
      if (exp === null) {
        return null;
      }
      return Math.pow(base, exp);
    }
    return base;
  }

  private parsePostfix(): number | null {
    let v: number | null = this.parseAtom();
    while (v !== null) {
      const t: Token | null = this.peek();
      if (t !== null && t.kind === 'op' && t.value === '!') {
        this.pos++;
        if (v < 0 || v > 170 || !Number.isInteger(v)) {
          return null;
        }
        let acc: number = 1;
        for (let i: number = 2; i <= v; i++) {
          acc *= i;
        }
        v = acc;
      } else {
        break;
      }
    }
    return v;
  }

  private parseAtom(): number | null {
    const t: Token | null = this.next();
    if (t === null) {
      return null;
    }
    if (t.kind === 'num') {
      return Number(t.value);
    }
    if (t.kind === 'lp') {
      const v: number | null = this.parseExpr();
      const r: Token | null = this.next();
      if (v === null || r === null || r.kind !== 'rp') {
        return null;
      }
      return v;
    }
    if (t.kind === 'func') {
      const fn: string = t.value;
      const o: Token | null = this.next();
      if (o === null || o.kind !== 'lp') {
        return null;
      }
      const arg: number | null = this.parseExpr();
      const c: Token | null = this.next();
      if (arg === null || c === null || c.kind !== 'rp') {
        return null;
      }
      return Parser.applyFunc(fn, arg);
    }
    return null;
  }

  private static applyFunc(fn: string, arg: number): number | null {
    if (fn === 'sin') {
      return Math.sin(arg);
    }
    if (fn === 'cos') {
      return Math.cos(arg);
    }
    if (fn === 'tan') {
      return Math.tan(arg);
    }
    if (fn === 'asin') {
      return Math.asin(arg);
    }
    if (fn === 'acos') {
      return Math.acos(arg);
    }
    if (fn === 'atan') {
      return Math.atan(arg);
    }
    if (fn === 'ln') {
      return arg > 0 ? Math.log(arg) : null;
    }
    if (fn === 'log') {
      return arg > 0 ? Math.log10(arg) : null;
    }
    if (fn === 'log2') {
      return arg > 0 ? Math.log2(arg) : null;
    }
    if (fn === 'sqrt') {
      return arg >= 0 ? Math.sqrt(arg) : null;
    }
    if (fn === 'abs') {
      return Math.abs(arg);
    }
    return null;
  }
}

export class MathService {
  /** 文本是否可作为算式（含运算符或函数名） */
  static isExpr(text: string): boolean {
    const s: string = text.trim();
    if (s.length === 0 || s.length > 120) {
      return false;
    }
    if (!/[0-9]/.test(s)) {
      return false;
    }
    return /[+\-*/^%!×÷]/.test(s) || MathService.hasFunc(s) || s.indexOf('√') >= 0;
  }

  private static hasFunc(s: string): boolean {
    const fl: string[] = ['sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'ln', 'log2', 'log', 'sqrt', 'abs', 'mod', 'pi'];
    const low: string = s.toLowerCase();
    for (let i = 0; i < fl.length; i++) {
      if (low.indexOf(fl[i]) >= 0) {
        return true;
      }
    }
    return false;
  }

  /** 是否纯化学式（元素符号+数字组合，至少两种元素或带数字） */
  static isFormula(text: string): boolean {
    const s: string = text.trim();
    if (s.length < 2 || s.length > 40) {
      return false;
    }
    if (!/^[A-Z][a-z]?[0-9]*([A-Z][a-z]?[0-9]*)+$/.test(s)) {
      return false;
    }
    const segs: RegExpMatchArray | null = s.match(/[A-Z][a-z]?[0-9]*/g);
    if (segs === null) {
      return false;
    }
    for (let i = 0; i < segs.length; i++) {
      const sym: string = segs[i].replace(/[0-9]/g, '');
      if (ATOMIC[sym] === undefined) {
        return false;
      }
    }
    return segs.length >= 2;
  }

  /** 化学式摩尔质量（g/mol），非法返回 -1 */
  static molarMass(formula: string): number {
    const s: string = formula.trim();
    const segs: RegExpMatchArray | null = s.match(/[A-Z][a-z]?[0-9]*/g);
    if (segs === null) {
      return -1;
    }
    let total: number = 0;
    for (let i = 0; i < segs.length; i++) {
      const seg: string = segs[i];
      const m: RegExpMatchArray | null = seg.match(/^([A-Z][a-z]?)([0-9]*)$/);
      if (m === null) {
        return -1;
      }
      const sym: string = m[1];
      const mass: number | undefined = ATOMIC[sym];
      if (mass === undefined) {
        return -1;
      }
      const n: number = m[2].length > 0 ? Number(m[2]) : 1;
      total += mass * n;
    }
    return total;
  }

  /**
   * 求值入口：算式 → 计算结果字符串；化学式 → 摩尔质量 "98.079 g/mol"；都不是返回 null。
   * 化学式允许带说明词（如「H2SO4 摩尔质量」），按首个空白分隔词判定。
   */
  static evaluate(text: string): string | null {
    if (MathService.isExpr(text)) {
      const v: number | null = MathService.evalExpr(text);
      if (v !== null && Number.isFinite(v)) {
        return MathService.format(v);
      }
      return null;
    }
    const first: string = text.trim().split(/\s+/)[0];
    if (MathService.isFormula(first)) {
      const mm: number = MathService.molarMass(first);
      if (mm > 0) {
        return `${MathService.format(mm)} g/mol`;
      }
    }
    return null;
  }

  private static format(v: number): string {
    if (Math.abs(v) >= 1e12 || (Math.abs(v) < 1e-6 && v !== 0)) {
      const e: string = v.toExponential(4);
      return e.replace(/\.?0+e/, 'e');
    }
    const r: number = Math.round(v * 1e6) / 1e6;
    return String(r);
  }

  private static evalExpr(src: string): number | null {
    let norm: string = MathService.replaceRange(src)
      .replace(/×/g, '*').replace(/÷/g, '/')
      .replace(/π/g, ' pi ').replace(/–|—/g, '-')
      .replace(/，/g, ',');
    const tokens: Token[] | null = MathService.tokenize(norm);
    if (tokens === null) {
      return null;
    }
    const parser: Parser = new Parser(tokens);
    return parser.parse();
  }

  /** 去掉尾部「=」，等价于「... 等于多少」的提问式表达 */
  private static replaceRange(src: string): string {
    let s: string = src.replace(/等于.*$/, '').replace(/=$/, '').replace(/：$/, '');
    return s.replace(/是多少$/, '');
  }

  private static tokenize(s: string): Token[] | null {
    const tokens: Token[] = [];
    let i: number = 0;
    while (i < s.length) {
      const ch: string = s.charAt(i);
      if (ch === ' ' || ch === '\t' || ch === '\n' || ch === ',' || ch === '=' || ch === '？' || ch === '?') {
        i++;
        continue;
      }
      if (ch === '√') {
        tokens.push({ kind: 'func', value: 'sqrt' });
        i++;
        continue;
      }
      if (/[0-9.]/.test(ch)) {
        let j: number = i;
        while (j < s.length && /[0-9]/.test(s.charAt(j))) {
          j++;
        }
        // 科学计数 1e3 / 1E-3
        if (j < s.length && (s.charAt(j) === 'e' || s.charAt(j) === 'E')) {
          let k: number = j + 1;
          if (k < s.length && (s.charAt(k) === '+' || s.charAt(k) === '-')) {
            k++;
          }
          let d0: number = k;
          while (k < s.length && /[0-9]/.test(s.charAt(k))) {
            k++;
          }
          if (k > d0) {
            j = k;
          }
        }
        const numStr: string = s.substring(i, j);
        if (numStr === '.') {
          return null;
        }
        tokens.push({ kind: 'num', value: numStr });
        i = j;
        continue;
      }
      if (/[a-zA-Z]/.test(ch)) {
        let j: number = i;
        while (j < s.length && /[a-zA-Z0-9_]/.test(s.charAt(j))) {
          j++;
        }
        const word: string = s.substring(i, j).toLowerCase();
        if (word === 'pi') {
          tokens.push({ kind: 'num', value: String(Math.PI) });
        } else if (word === 'e') {
          tokens.push({ kind: 'num', value: String(Math.E) });
        } else if (word === 'mod') {
          tokens.push({ kind: 'op', value: '%' });
        } else if (word === 'sqrt' || word === 'sin' || word === 'cos' || word === 'tan' ||
          word === 'asin' || word === 'acos' || word === 'atan' || word === 'ln' ||
          word === 'log' || word === 'log2' || word === 'abs') {
          tokens.push({ kind: 'func', value: word });
        } else {
          return null;
        }
        i = j;
        continue;
      }
      if (ch === '(' || ch === '（') {
        tokens.push({ kind: 'lp', value: '(' });
        i++;
        continue;
      }
      if (ch === ')' || ch === '）') {
        tokens.push({ kind: 'rp', value: ')' });
        i++;
        continue;
      }
      if ('+-*/^%!'.indexOf(ch) >= 0) {
        tokens.push({ kind: 'op', value: ch });
        i++;
        continue;
      }
      return null; // 非法字符
    }
    return tokens;
  }
}
