/**
 * Translates AERO's simulation code from TypeScript to Luau, so the Roblox version computes the same numbers.
 *
 *   node tools/ts2luau.mjs            writes src/shared/engine and src/shared/data
 *
 * The TypeScript checker supplies the type of every expression, which settles what Luau cannot guess: whether an index is a number
 * (arrays become 1-based), whether + joins text, and whether a condition can be 0 or "" (both false in JavaScript, true in Luau).
 * Anything outside the supported subset stops the run with the file and line. Nothing is translated by guesswork.
 */
import { createRequire } from 'node:module'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { AFTER, REWRITE, SHOWN } from './corrections.mjs'

const HERE = dirname(fileURLToPath(import.meta.url)), ROOT = resolve(HERE, '..'), AERO = resolve(ROOT, '../aero')
const TS_HOME = process.env.TS_HOME ?? ['comparc', 'kinbridge', 'noonmark', 'sciolyarc'].map((d) => resolve(ROOT, '..', d)).find((d) => existsSync(join(d, 'node_modules/typescript/lib/typescript.js')))
if (!TS_HOME) throw new Error('Needs TypeScript 5. Set TS_HOME to a folder whose node_modules has it.')
const ts = createRequire(join(TS_HOME, 'package.json'))('typescript')
const K = ts.SyntaxKind

/** source file -> output module */
const FILES = {
  'src/engine/math.ts': 'engine/Math', 'src/engine/rules.ts': 'engine/Rules', 'src/engine/aero.ts': 'engine/Aero', 'src/engine/vehicle.ts': 'engine/Vehicle', 'src/engine/lap.ts': 'engine/Lap',
  'src/engine/drive.ts': 'engine/Drive', 'src/engine/dynamics.ts': 'engine/Dynamics', 'src/engine/race.ts': 'engine/Race', 'src/engine/optimize.ts': 'engine/Optimize', 'src/engine/compare.ts': 'engine/Compare',
  'src/engine/handling.ts': 'engine/Handling', 'src/engine/wavelet.ts': 'engine/Wavelet',
  'src/three/path.ts': 'engine/Path',
  'src/data/types.ts': 'data/Types', 'src/data/variants.ts': 'data/Variants', 'src/data/components.ts': 'data/Components', 'src/data/params.ts': 'data/Params', 'src/data/config.ts': 'data/Config',
  'src/data/teams.ts': 'data/Teams', 'src/data/describe.ts': 'data/Describe', 'src/data/parts.ts': 'data/Parts', 'src/data/sources.ts': 'data/Sources',
}
/** The circuit path and the room beside the road, cut out of the scene builder (which also draws with three.js and cannot be translated whole). */
const VIRTUAL = {
  'src/three/path.ts': () => {
    const w = readFileSync(join(AERO, 'src/three/world.ts'), 'utf8'), cut = (a, b, end = true) => { const i = w.indexOf(a), j = w.indexOf(b, i); if (i < 0 || j < 0) throw new Error(`world.ts changed: cannot find ${i < 0 ? a : b}`); return w.slice(i, end ? j + b.length : j) }
    const room = cut('    const kc = blur(P.k, 10), want', '    this.kerb = kerb;', false).replaceAll('this.ext', 'ext').replace('ext = [blur', 'const ext: [Float32Array, Float32Array] = [blur').replace('(hash.get(k) ?? hash.set(k, []).get(k)!).push(i)', 'let l = hash.get(k); if (!l) { l = []; hash.set(k, l) } l.push(i)').replace('ks = blur(P.k, 14), ', '').replace('lim[sd][i] = lim[sd][(i + 1) % n] = m', 'lim[sd][i] = m; lim[sd][(i + 1) % n] = m')
    const gravel = `const gravel: [Float32Array, Float32Array] = [new Float32Array(n), new Float32Array(n)]
    for (const sd of [0, 1]) { const sg = sd ? -1 : 1; for (let p = 0; p <= Math.floor(n / 2); p++) { const i = (p * 2) % n; const out = -kc[i] * sg, ahead = maxAbs(kc, (i + 20) % n, 40), gr = L.theme === 'park' ? smooth(.0035, .009, Math.max(out, out > -.001 ? ahead * .8 : 0)) : 0; gravel[sd][i] = gr; gravel[sd][(i + 1) % n] = gr } }`
    if (!w.includes("gr = L.theme === 'park' ? smooth(.0035, .009, Math.max(out, out > -.001 ? ahead * .8 : 0)) : 0")) throw new Error('world.ts changed: gravel rule')
    return `import type { CircuitFile } from '@/data/types'\nimport { lerp, smooth } from '@/engine/math'\nimport type { Road } from '@/engine/drive'\n${cut('export type Theme', '\nconst NOISE', false).replace('  /** Pose on', '  /** Pose on')}\n${cut('function maxAbs', 'return m }')}
/** The road as the driving model needs it: width to the barriers, kerbs and gravel, left and right. */
export function roadOf(P: Path, L: Look): Road { const n = P.n, street = L.theme === 'street'
${room}    ${gravel}
    return { n, length: P.length, cx: P.cx, cy: P.cy, cz: P.cz, lx: P.lx, lz: P.lz, hw: P.hw, off: P.off, bank: P.bank, ext, kerb, gravel, theme: L.theme } }\n`
  },
}
const VTEXT = Object.fromEntries(Object.entries(VIRTUAL).map(([k, f]) => [k, f()]))
/** JSON imports -> data modules written by tools/data.mjs */
const JSONS = { 'geometry.json': 'data/Geometry', 'modelMetrics.json': 'data/Metrics' }

/** Small rewrites made to the TypeScript before translation, where a construct has no safe direct form. Each must match exactly once. */
const PATCH = {
  'src/data/config.ts': [['Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4)', '`c${Math.floor(Math.random() * 1e9)}-${Date.now() % 1e9}`']],
  'src/engine/optimize.ts': [['while (k < sp.n && ++idx[k] === res) idx[k++] = 0', 'while (k < sp.n) { idx[k]++; if (idx[k] !== res) break; idx[k] = 0; k++ }']],
}
for (const [f, l] of [...Object.entries(REWRITE), ...Object.entries(SHOWN)]) PATCH[f] = [...(PATCH[f] ?? []), ...l] // what the Roblox version corrects
/** Functions built on 32-bit arithmetic, written by hand in JS.luau. The parity test checks them like everything else. */
const HAND = {
  'src/engine/math.ts': { rng: 'rng = JS.rng' },
  'src/data/config.ts': { configHash: null },
}

const opts = { target: ts.ScriptTarget.ES2023, module: ts.ModuleKind.ESNext, moduleResolution: ts.ModuleResolutionKind.Bundler, strict: true, resolveJsonModule: true, skipLibCheck: true, noEmit: true, baseUrl: AERO, paths: { '@/*': ['src/*'] }, types: [], lib: ['lib.es2023.d.ts', 'lib.dom.d.ts'], allowImportingTsExtensions: true }
const host = ts.createCompilerHost(opts), read = host.getSourceFile.bind(host)
const exists = host.fileExists.bind(host), readText = host.readFile.bind(host)
host.fileExists = (n) => !!VTEXT[relative(AERO, n)] || exists(n)
host.readFile = (n) => VTEXT[relative(AERO, n)] ?? readText(n)
host.getSourceFile = (name, lang, ...rest) => {
  const vt = VTEXT[relative(AERO, name)]; if (vt) return ts.createSourceFile(name, vt, lang, true)
  const p = PATCH[relative(AERO, name)]; if (!p) return read(name, lang, ...rest)
  let text = readFileSync(name, 'utf8'); for (const [a, b] of p) { if (text.split(a).length !== 2) throw new Error(`${name}: a rewrite no longer matches: ${a}`); text = text.replace(a, () => b) }
  return ts.createSourceFile(name, text, lang, true)
}
const program = ts.createProgram(Object.keys(FILES).map((f) => join(AERO, f)), opts, host), C = program.getTypeChecker(), F = ts.TypeFlags

const LUA_WORDS = new Set(['and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'if', 'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then', 'true', 'until', 'while'])
/** names that would hide a Luau library the output uses */
const HIDES = new Set(['math', 'table', 'string', 'bit32', 'buffer', 'type', 'error', 'next', 'select', 'JS', 'pairs', 'ipairs', 'tostring', 'tonumber', 'assert', 'script', 'require', 'self'])
const id = (n) => (LUA_WORDS.has(n) || HIDES.has(n) ? n + '_' : n.replace(/\$/g, '_S'))

class Mod {
  constructor(sf, out) { this.sf = sf; this.out = out; this.imports = new Map(); this.requires = new Map(); this.exports = []; this.tmp = 0; this.loops = []; this.pre = null; this.js = false; this.self = 0 }
  fail(n, why) { const p = this.sf.getLineAndCharacterOfPosition(n.getStart(this.sf)); throw new Error(`${relative(AERO, this.sf.fileName)}:${p.line + 1}:${p.character + 1} ${why}\n    ${n.getText(this.sf).slice(0, 140)}`) }
  t(n) { return C.getTypeAtLocation(n) }
  fresh(p = 't') { return `_${p}${++this.tmp}` }

  // ---- types -------------------------------------------------------------------------------------------------------------
  every(t, f) { return t.isUnion() ? t.types.every((q) => this.every(q, f)) : f(t) }
  some(t, f) { return t.isUnion() ? t.types.some((q) => this.some(q, f)) : f(t) }
  isNum(t) { return this.every(t, (q) => !!(q.flags & F.NumberLike)) }
  isStr(t) { return this.every(t, (q) => !!(q.flags & F.StringLike)) }
  isAny(t) { return !!(t.flags & (F.Any | F.Unknown)) }
  mayNum(t) { return this.isAny(t) || this.some(t, (q) => !!(q.flags & F.NumberLike) && !(q.isNumberLiteral?.() && q.value !== 0)) }
  mayStr(t) { return this.isAny(t) || this.some(t, (q) => !!(q.flags & F.StringLike) && !(q.isStringLiteral?.() && q.value !== '')) }
  isBool(t) { return this.every(t, (q) => !!(q.flags & (F.BooleanLike | F.Null | F.Undefined | F.Void))) }
  name(t) { return t.aliasSymbol?.name ?? t.symbol?.name ?? '' }
  isArr(t) { return this.every(this.nn(t), (q) => C.isArrayType(q) || C.isTupleType(q) || /^(Float64Array|Float32Array|Uint8Array|Int32Array|Uint16Array|ArrayLike|ReadonlyArray)$/.test(q.symbol?.name ?? '') || (!!(q.flags & F.TypeParameter) && !!C.getBaseConstraintOfType(q) && this.isArr(C.getBaseConstraintOfType(q)))) }
  isTyped(t) { return this.every(this.nn(t), (q) => /^(Float64Array|Float32Array|Uint8Array|Int32Array|Uint16Array)$/.test(q.symbol?.name ?? '')) }
  isMap(t) { return this.nn(t).symbol?.name === 'Map' }
  isF32(t) { return this.nn(t).symbol?.name === 'Float32Array' }
  nn(t) { return C.getNonNullableType(t) }

  // ---- expressions -------------------------------------------------------------------------------------------------------
  /** Condition with JavaScript truthiness. */
  cond(n) {
    n = this.strip(n)
    if (n.kind === K.PrefixUnaryExpression && n.operator === K.ExclamationToken) return `not (${this.cond(n.operand)})`
    if (n.kind === K.BinaryExpression && (n.operatorToken.kind === K.AmpersandAmpersandToken || n.operatorToken.kind === K.BarBarToken)) return `(${this.cond(n.left)}) ${n.operatorToken.kind === K.BarBarToken ? 'or' : 'and'} (${this.cond(n.right)})`
    const t = this.t(n), e = this.ex(n)
    if (this.isAny(t)) { this.js = true; return `JS.truthy(${e})` }
    const nul = this.some(t, (q) => !!(q.flags & (F.Null | F.Undefined | F.Void))), num = this.mayNum(t), str = this.mayStr(t)
    if (num && !str && !nul && this.isNum(t)) return `${this.par(e)} ~= 0`
    if (str && !num && !nul && this.isStr(t)) return `${this.par(e)} ~= ""`
    if (num || str) { this.js = true; return `JS.truthy(${e})` }
    return e
  }
  strip(n) { while (n.kind === K.ParenthesizedExpression || n.kind === K.AsExpression || n.kind === K.NonNullExpression || n.kind === K.SatisfiesExpression) n = n.expression; return n }
  simple(e) { return /^[\w.]+$/.test(e) || /^"[^"\\]*"$/.test(e) || /^-?[\d.]+(e-?\d+)?$/.test(e) }
  par(e) { return this.simple(e) || /^[\w.:]+(\((?:[^()]|\([^()]*\))*\)|\[[^\[\]]*\])*$/.test(e) ? e : `(${e})` }
  /** 1-based index from a 0-based expression */
  ix(n) {
    const s = this.strip(n)
    if (s.kind === K.NumericLiteral) return String(Number(s.text) + 1)
    if (s.kind === K.BinaryExpression && this.strip(s.right).kind === K.NumericLiteral) { const v = Number(this.strip(s.right).text), op = s.operatorToken.kind; if (Number.isInteger(v) && (op === K.PlusToken || op === K.MinusToken)) { const k = (op === K.PlusToken ? v : -v) + 1, l = this.par(this.ex(s.left)); return k === 0 ? l : k > 0 ? `${l} + ${k}` : `${l} - ${-k}` } }
    return `${this.par(this.ex(n))} + 1`
  }
  index(n) { // element access target
    const o = this.ex(n.expression), it = this.t(n.argumentExpression), ot = this.nn(this.t(n.expression)), b = this.base(o)
    if (this.isStr(it)) { const a = this.strip(n.argumentExpression); return a.kind === K.StringLiteral && /^[A-Za-z_]\w*$/.test(a.text) && !LUA_WORDS.has(a.text) ? `${b}.${a.text}` : `${b}[${this.ex(n.argumentExpression)}]` }
    if (this.isAny(it) && ot.getStringIndexType?.() && !this.isArr(ot)) return `${b}[${this.ex(n.argumentExpression)}]`
    if (this.isNum(it) && (this.isArr(ot) || this.isAny(ot))) return `${b}[${this.ix(n.argumentExpression)}]`
    if (this.isStr(ot)) return `string.sub(${o}, ${this.ix(n.argumentExpression)}, ${this.ix(n.argumentExpression)})`
    if (this.every(it, (q) => !!(q.flags & (F.StringLike | F.TypeParameter | F.Index)))) return `${b}[${this.ex(n.argumentExpression)}]`
    this.fail(n, `cannot tell the kind of index (${C.typeToString(it)} on ${C.typeToString(ot)})`)
  }
  base(e) { return /^[A-Za-z_][\w.]*(\((?:[^()]|\([^()]*\))*\)|\[[^\[\]]*(\[[^\[\]]*\])*[^\[\]]*\]|\.\w+)*$/.test(e) ? e : `(${e})` }
  str(s) { return JSON.stringify(s).replace(/\\u([0-9a-f]{4})/gi, '\\u{$1}') }
  /** Put statements before the current one. Refused where that would change the order of evaluation. */
  hoist(line, n) { if (!this.pre) this.fail(n, 'an assignment inside this expression cannot be moved out'); this.pre.push(line) }

  ex(n) {
    switch (n.kind) {
      case K.ParenthesizedExpression: { const e = this.ex(n.expression); return this.simple(e) ? e : `(${e})` }
      case K.AsExpression: case K.NonNullExpression: case K.SatisfiesExpression: return this.ex(n.expression)
      case K.NumericLiteral: return String(Number(n.text))
      case K.StringLiteral: case K.NoSubstitutionTemplateLiteral: return this.str(n.text)
      case K.TrueKeyword: return 'true'
      case K.FalseKeyword: return 'false'
      case K.NullKeyword: return 'nil'
      case K.ThisKeyword: return 'self'
      case K.Identifier: return this.ident(n)
      case K.TemplateExpression: return this.template(n)
      case K.PropertyAccessExpression: return this.prop(n)
      case K.ElementAccessExpression: { if (n.questionDotToken) return this.opt(n); return this.index(n) }
      case K.CallExpression: return this.call(n)
      case K.NewExpression: return this.make(n)
      case K.PrefixUnaryExpression: return this.unary(n)
      case K.PostfixUnaryExpression: return this.step(n)
      case K.BinaryExpression: return this.binary(n)
      case K.ConditionalExpression: return this.choose(n)
      case K.ArrowFunction: case K.FunctionExpression: return this.fn(n)
      case K.ArrayLiteralExpression: return this.array(n)
      case K.ObjectLiteralExpression: return this.object(n)
      case K.TypeOfExpression: this.js = true; return `JS.typeof(${this.ex(n.expression)})`
    }
    this.fail(n, `unsupported expression ${K[n.kind]}`)
  }
  ident(n) {
    if (n.text === 'undefined') return 'nil'
    if (n.text === 'Infinity') return 'math.huge'
    if (n.text === 'NaN') return '(0 / 0)'
    const im = this.imports.get(n.text)
    if (im) { const sym = C.getSymbolAtLocation(n), d = sym?.declarations?.[0]; if (d && (d.kind === K.ImportSpecifier || d.kind === K.ImportClause)) return im }
    return id(n.text)
  }
  template(n) {
    let out = n.head.text ? [this.str(n.head.text)] : []
    for (const s of n.templateSpans) { out.push(this.text(s.expression)); if (s.literal.text) out.push(this.str(s.literal.text)) }
    if (out.length === 1) out.unshift('""')
    return out.join(' .. ')
  }
  /** an expression as text, written as JavaScript would write it */
  text(n) { const t = this.t(n), e = this.ex(n); if (this.isStr(t)) return this.simple(e) || /^[\w.:]+\(.*\)$/.test(e) ? e : `(${e})`; this.js = true; return `JS.str(${e})` }
  prop(n) {
    if (n.questionDotToken || this.inChain(n)) return this.opt(n)
    const name = n.name.text, o = n.expression, ot = this.t(o)
    if (o.kind === K.Identifier && o.text === 'Math') return name === 'PI' ? 'math.pi' : this.fail(n, 'unknown Math value')
    if (o.kind === K.PropertyAccessExpression && o.getText(this.sf) === 'import.meta') this.fail(n, 'import.meta')
    if (name === 'length') { if (this.isStr(ot) || this.isArr(ot) || this.isAny(ot)) return `#${this.base(this.ex(o))}`; if (this.nn(ot).getProperty('length')) return `${this.base(this.ex(o))}.length`; this.fail(n, `length of ${C.typeToString(ot)}`) }
    if (this.getter(n)) return `${this.base(this.ex(o))}:${id(name)}()`
    return `${this.base(this.ex(o))}.${LUA_WORDS.has(name) ? name + '_' : name}`
  }
  getter(n) { const s = C.getSymbolAtLocation(n.name); return !!s && !!(s.flags & ts.SymbolFlags.GetAccessor) }
  inChain(n) { let q = n.expression; while (q && (q.kind === K.PropertyAccessExpression || q.kind === K.ElementAccessExpression || q.kind === K.CallExpression)) { if (q.questionDotToken) return true; q = q.expression } return false }
  /** a?.b.c?.[d] as a small function when the base is not a plain name */
  opt(n) {
    if (n.kind === K.CallExpression) { const c = this.ex(n.expression), a = n.arguments.map((q) => this.ex(q)).join(', '); if (!this.simple(c)) this.fail(n, 'optional call on a complex value'); return `(if ${c} then ${c}(${a}) else nil)` }
    const parts = []; let q = n
    while (q.kind === K.PropertyAccessExpression || q.kind === K.ElementAccessExpression) { parts.unshift([q, !!q.questionDotToken]); q = q.expression; while (q.kind === K.ParenthesizedExpression || q.kind === K.AsExpression || q.kind === K.NonNullExpression) q = q.expression }
    let cur = this.ex(q); const tests = []
    if (!this.simple(cur)) { this.js = true; const keys = parts.map(([p]) => (p.kind === K.PropertyAccessExpression ? this.str(p.name.text) : this.isNum(this.t(p.argumentExpression)) ? this.ix(p.argumentExpression) : this.ex(p.argumentExpression))); return `JS.dig(${cur}, ${keys.join(', ')})` }
    for (const [p, o] of parts) { if (o) tests.push(cur); if (p.kind === K.PropertyAccessExpression && p.name.text === 'length') { cur = `#${cur}` } else cur = p.kind === K.PropertyAccessExpression ? `${cur}.${p.name.text}` : `${cur}[${this.isNum(this.t(p.argumentExpression)) ? this.ix(p.argumentExpression) : this.ex(p.argumentExpression)}]` }
    return `(if ${tests.join(' and ')} then ${cur} else nil)`
  }
  unary(n) {
    const o = n.operator
    if (o === K.MinusToken) return `-${this.par(this.ex(n.operand))}`
    if (o === K.PlusToken) return `tonumber(${this.ex(n.operand)})`
    if (o === K.ExclamationToken) { const c = this.cond(n.operand), s = this.strip(n.operand); return this.isBool(this.t(s)) && !this.some(this.t(s), (q) => !!(q.flags & (F.Null | F.Undefined))) ? `not ${this.par(c)}` : `not (${c})` }
    if (o === K.PlusPlusToken || o === K.MinusMinusToken) return this.step(n)
    this.fail(n, 'unsupported unary operator')
  }
  /** i++ and ++i used for their value */
  step(n) {
    const v = this.ex(n.operand), d = n.operator === K.PlusPlusToken ? 1 : -1, post = n.kind === K.PostfixUnaryExpression
    if (this.pre && this.simple(v)) { if (post) { const k = this.fresh('p'); this.pre.push(`local ${k} = ${v}`); this.pre.push(`${v} += ${d}`); return k } this.pre.push(`${v} += ${d}`); return v }
    this.fail(n, 'a counter changed inside this expression cannot be moved out')
  }
  binary(n) {
    const op = n.operatorToken.kind, L = n.left, R = n.right
    if (op >= K.FirstAssignment && op <= K.LastAssignment) { this.assign(n, (l) => this.hoist(l, n)); const l = this.strip(L); return this.ex(l) }
    if (op === K.CommaToken) this.fail(n, 'comma expression')
    if (op === K.PlusToken) { const lt = this.t(L), rt = this.t(R); if (this.isNum(lt) && this.isNum(rt)) return `${this.ar(L, 1)} + ${this.ar(R, 1)}`; const text = (t) => !this.isAny(t) && this.mayStr(t); if (text(lt) || text(rt)) return `${this.text(L)} .. ${this.text(R)}`; return `${this.ar(L, 1)} + ${this.ar(R, 1)}` }
    if (op === K.MinusToken) return `${this.ar(L, 1)} - ${this.ar(R, 1.5)}`
    if (op === K.AsteriskToken) return `${this.ar(L, 2)} * ${this.ar(R, 2)}`
    if (op === K.SlashToken) return `${this.ar(L, 2)} / ${this.ar(R, 2.5)}`
    if (op === K.PercentToken) { this.js = true; return `JS.rem(${this.ex(L)}, ${this.ex(R)})` }
    if (op === K.AsteriskAsteriskToken) return `${this.par(this.ex(L))} ^ ${this.par(this.ex(R))}`
    const cmp = { [K.LessThanToken]: '<', [K.GreaterThanToken]: '>', [K.LessThanEqualsToken]: '<=', [K.GreaterThanEqualsToken]: '>=', [K.EqualsEqualsEqualsToken]: '==', [K.ExclamationEqualsEqualsToken]: '~=' }[op]
    if (cmp) return `${this.ar(L, .8)} ${cmp} ${this.ar(R, .8)}`
    if (op === K.QuestionQuestionToken) { const l = this.ex(L); if (this.some(this.t(L), (q) => !!(q.flags & F.BooleanLike)) || this.isAny(this.t(L))) { if (this.simple(l)) return `(if ${l} ~= nil then ${l} else ${this.ex(R)})`; this.js = true; return `JS.either(${l}, ${this.ex(R)})` } return `(${l} or ${this.par(this.ex(R))})` }
    if (op === K.BarBarToken || op === K.AmpersandAmpersandToken) {
      const t = this.t(L), falsyKept = this.mayNum(t) || this.mayStr(t), word = op === K.BarBarToken ? 'or' : 'and'
      if (!falsyKept) return `(${this.ex(L)} ${word} ${this.par(this.ex(R))})`
      const l = this.ex(L); if (this.isBool(this.t(n)) && this.isBool(this.t(R))) return `(${this.cond(L)} ${word} ${this.par(this.ex(R))})`
      this.js = true; if (op === K.BarBarToken) return `(if ${this.cond(L)} then ${l} else ${this.ex(R)})`
      return `(if ${this.cond(L)} then ${this.ex(R)} else ${l})`
    }
    if (op === K.BarToken && this.strip(R).kind === K.NumericLiteral && this.strip(R).text === '0') return `math.floor(${this.ex(L)})` // only used on non-negative values
    if (op === K.GreaterThanGreaterThanToken) return `math.floor(${this.ex(L)} / ${2 ** Number(this.strip(R).text)})`
    this.fail(n, `unsupported operator ${n.operatorToken.getText(this.sf)}`)
  }
  /** operand of an arithmetic operator, bracketed when it binds less tightly */
  ar(n, level) {
    const s = this.strip(n), e = this.ex(n), k = s.kind
    if (/^\(.*\)$/.test(e) && this.balanced(e)) return e
    if (k === K.BinaryExpression) { const o = s.operatorToken.kind, l = o === K.PlusToken || o === K.MinusToken ? 1 : o === K.AsteriskToken || o === K.SlashToken ? 2 : o === K.AsteriskAsteriskToken ? 3 : 0; return l < level || (l === Math.floor(level) && level % 1) ? `(${e})` : e }
    if (k === K.PrefixUnaryExpression || k === K.ConditionalExpression || k === K.ArrowFunction) return `(${e})`
    return e
  }
  balanced(e) { let d = 0; for (let i = 0; i < e.length; i++) { if (e[i] === '"') { i++; while (e[i] !== '"') { if (e[i] === '\\') i++; i++ } continue } if (e[i] === '(') d++; if (e[i] === ')') { d--; if (!d && i < e.length - 1) return false } } return true }
  /** Runs f where hoisting is not allowed, since the branch may not be reached. */
  closed(f) { const p = this.pre; this.pre = null; try { return f() } finally { this.pre = p } }
  choose(n) {
    const c = this.cond(n.condition), a = this.closed(() => this.ex(n.whenTrue)); let b = this.closed(() => this.ex(n.whenFalse))
    if (/^\(if /.test(b) && this.balanced(b)) b = b.slice(1, -1).replace(/^if /, '')
    else return `(if ${c} then ${a} else ${b})`
    return `(if ${c} then ${a} elseif ${b})`
  }
  array(n) {
    if (!n.elements.some((e) => e.kind === K.SpreadElement)) return n.elements.length ? `{ ${n.elements.map((e) => this.ex(e)).join(', ')} }` : '{}'
    if (n.elements.length === 1) return `table.clone(${this.iter(n.elements[0].expression)})`
    this.js = true; const g = []; let run = []
    for (const e of n.elements) if (e.kind === K.SpreadElement) { if (run.length) g.push(`{ ${run.join(', ')} }`); run = []; g.push(this.iter(e.expression)) } else run.push(this.ex(e))
    if (run.length) g.push(`{ ${run.join(', ')} }`)
    return `JS.concat(${g.join(', ')})`
  }
  /** something that is spread or looped over, as a list */
  iter(n) { const s = this.strip(n), t = this.t(n); if (s.kind === K.CallExpression && s.expression.kind === K.PropertyAccessExpression && s.expression.name.text === 'keys' && this.isArr(this.t(s.expression.expression))) { this.js = true; return `JS.indices(${this.ex(s.expression.expression)})` } if (this.isArr(t) || this.isAny(t)) return this.ex(n); this.fail(n, `cannot loop over ${C.typeToString(t)}`) }
  key(p) { const nm = p.name; if (nm.kind === K.Identifier || nm.kind === K.StringLiteral) return /^[A-Za-z_]\w*$/.test(nm.text) && !LUA_WORDS.has(nm.text) ? nm.text : LUA_WORDS.has(nm.text) ? nm.text + '_' : `[${this.str(nm.text)}]`; if (nm.kind === K.NumericLiteral) return `[${nm.text}]`; if (nm.kind === K.ComputedPropertyName) return `[${this.ex(nm.expression)}]`; this.fail(p, 'object key') }
  object(n) {
    const part = (ps) => `{ ${ps.map((p) => (p.kind === K.ShorthandPropertyAssignment ? `${this.key(p)} = ${this.ident(p.name)}` : p.kind === K.PropertyAssignment ? `${this.key(p)} = ${this.ex(p.initializer)}` : this.fail(p, 'object member'))).join(', ')} }`
    if (!n.properties.length) return '{}'
    if (!n.properties.some((p) => p.kind === K.SpreadAssignment)) return part(n.properties)
    this.js = true; const g = []; let run = []
    for (const p of n.properties) if (p.kind === K.SpreadAssignment) { if (run.length) g.push(part(run)); run = []; g.push(this.ex(p.expression)) } else run.push(p)
    if (run.length) g.push(part(run))
    return `JS.merge(${g.join(', ')})`
  }
  /** Literal keys of an object type in the order the source declares them, so sums run in the same order as in JavaScript. */
  keysOf(n) { const t = this.nn(this.t(n)), ps = t.getProperties?.() ?? []; return ps.length && !this.isAny(t) && !t.getStringIndexType() ? `{ ${ps.map((p) => this.str(p.name)).join(', ')} }` : null }
  args(a) { return a.map((q) => (q.kind === K.SpreadElement ? `table.unpack(${this.iter(q.expression)})` : this.ex(q))).join(', ') }
  arity(n) { const s = this.t(n).getCallSignatures?.()[0]; const f = this.strip(n); return f.kind === K.ArrowFunction ? f.parameters.length : s ? s.parameters.length : 1 }

  call(n) {
    if (n.questionDotToken) return this.opt(n)
    const f = n.expression, a = n.arguments
    if (f.kind === K.Identifier && f.text === 'Number') { this.js = true; return this.isBool(this.t(a[0])) ? `(if ${this.cond(a[0])} then 1 else 0)` : `JS.num(${this.ex(a[0])})` }
    if (f.kind === K.Identifier && f.text === 'String') return this.text(a[0])
    if (f.kind === K.PropertyAccessExpression) {
      const o = f.expression, m = f.name.text
      if (o.kind === K.Identifier && !this.imports.has(o.text)) {
        if (o.text === 'Math') return this.maths(n, m, a)
        if (o.text === 'Date') return 'os.time() * 1000'
        if (o.text === 'Number' && m === 'isFinite') { this.js = true; return `JS.finite(${this.ex(a[0])})` }
        if (o.text === 'Array' && m === 'isArray') return `type(${this.ex(a[0])}) == "table"`
        if ((o.text === 'Array' || o.text === 'Float32Array') && m === 'from') {
          const q = this.strip(a[0]); if (q.kind === K.ObjectLiteralExpression) { const len = q.properties[0], l = len.kind === K.ShorthandPropertyAssignment ? this.ident(len.name) : this.ex(len.initializer); this.js = true; return `JS.build(${l}, ${this.closed(() => this.cb(a[1], 1))})` }
          return a[1] ? this.fail(n, 'Array.from with a mapper') : `table.clone(${this.ex(a[0])})`
        }
        if (o.text === 'Object') {
          this.js = true; const ks = this.keysOf(a[0])
          if (m === 'fromEntries') return `JS.fromEntries(${this.ex(a[0])})`
          if (m === 'keys') return ks ?? `JS.keys(${this.ex(a[0])})`
          if (m === 'values') return `JS.values(${this.ex(a[0])}${ks ? `, ${ks}` : ''})`
          if (m === 'entries') return `JS.entries(${this.ex(a[0])}${ks ? `, ${ks}` : ''})`
          if (m === 'assign') return `JS.assign(${this.args(a)})`
        }
      }
      const t = this.t(o)
      if (this.nn(t).symbol?.name === 'Set' && m === 'has') return `(${this.base(this.ex(o))}[${this.ex(a[0])}] == true)`
      if (this.isMap(t)) { const b = this.base(this.ex(o)); if (m === 'get') return `${b}[${this.ex(a[0])}]`; if (m === 'set') { this.hoist(`${b}[${this.ex(a[0])}] = ${this.ex(a[1])}`, n); return 'nil' } if (m === 'has') return `(${b}[${this.ex(a[0])}] ~= nil)` }
      if (this.isArr(t)) return this.list(n, o, m, a)
      if (this.isStr(t)) return this.words(n, o, m, a)
      if (this.isNum(t) && m === 'toFixed') { this.js = true; return `JS.fixed(${this.ex(o)}, ${a[0] ? this.ex(a[0]) : 0})` }
      if (this.isAny(t)) { if (m === 'reduce' || m === 'map' || m === 'slice') return this.list(n, o, m, a); if (m === 'replace') return this.words(n, o, m, a); if (m === 'toFixed') { this.js = true; return `JS.fixed(${this.ex(o)}, ${this.ex(a[0])})` } this.fail(n, `method ${m} on an untyped value`) }
      const d = C.getSymbolAtLocation(f.name)?.declarations?.[0]
      if (d && d.kind === K.MethodDeclaration) return `${this.base(this.ex(o))}:${id(m)}(${this.args(a)})`
      return `${this.base(this.ex(o))}.${LUA_WORDS.has(m) ? m + '_' : m}(${this.args(a)})`
    }
    return `${this.base(this.ex(f))}(${this.args(a)})`
  }
  maths(n, m, a) {
    const e = () => this.args(a), one = { floor: 'math.floor', ceil: 'math.ceil', sqrt: 'math.sqrt', sin: 'math.sin', cos: 'math.cos', tan: 'math.tan', atan: 'math.atan', atan2: 'math.atan2', acos: 'math.acos', asin: 'math.asin', exp: 'math.exp', log: 'math.log', abs: 'math.abs', sign: 'math.sign' }[m]
    if (one) return `${one}(${e()})`
    if (m === 'min' || m === 'max') return `math.${m}(${e()})`
    if (m === 'pow') return `${this.par(this.ex(a[0]))} ^ ${this.par(this.ex(a[1]))}`
    if (m === 'round') return `math.floor(${this.ex(a[0])} + 0.5)`
    if (m === 'random') return 'math.random()'
    if (m === 'hypot') { this.js = true; return `JS.hypot(${e()})` }
    this.fail(n, `Math.${m}`)
  }
  /** Callback. Array positions passed to it stay 0-based, as the TypeScript wrote them. */
  cb(n, need) { const s = this.strip(n); if (s.kind === K.ArrowFunction) return this.fn(s); return this.ex(n) }
  list(n, o, m, a) {
    const l = this.ex(o); this.js = true
    const c = () => this.closed(() => this.cb(a[0]))
    switch (m) {
      case 'push': { this.js = false || this.js; if (a.length === 1 && a[0].kind !== K.SpreadElement) return `table.insert(${l}, ${this.par(this.ex(a[0]))})`; return `JS.push(${l}, ${this.args(a)})` }
      case 'map': return `JS.map(${l}, ${c()})`
      case 'filter': { const f = this.strip(a[0]); if (f.kind === K.Identifier && f.text === 'Boolean') return `JS.compact(${l})`; return `JS.filter(${l}, ${c()})` }
      case 'forEach': return `JS.each(${l}, ${c()})`
      case 'some': return `JS.some(${l}, ${c()})`
      case 'every': return `JS.every(${l}, ${c()})`
      case 'find': return `JS.find(${l}, ${c()})`
      case 'reduce': return `JS.reduce(${l}, ${c()}, ${this.ex(a[1])})`
      case 'sort': return `JS.sort(${l}, ${c()})`
      case 'slice': return `JS.slice(${l}${a.length ? ', ' + this.args(a) : ''})`
      case 'flatMap': return `JS.flatMap(${l}, ${c()})`
      case 'fill': return `JS.fill(${l}, ${this.ex(a[0])})`
      case 'includes': return `(table.find(${l}, ${this.ex(a[0])}) ~= nil)`
      case 'join': return `JS.join(${l}, ${this.ex(a[0])})`
      case 'pop': return `table.remove(${l})`
    }
    this.fail(n, `array method ${m}`)
  }
  words(n, o, m, a) {
    const s = this.ex(o); this.js = true
    if (m === 'toLowerCase') return `string.lower(${s})`
    if (m === 'toUpperCase') return `string.upper(${s})`
    if (m === 'slice') return `JS.sub(${s}, ${this.args(a)})`
    if (m === 'charCodeAt') return `string.byte(${s}, ${this.ix(a[0])})`
    if (m === 'padStart') return `JS.pad(${s}, ${this.args(a)})`
    if (m === 'replace') { const r = this.strip(a[0]); if (r.kind === K.RegularExpressionLiteral && /^\/[\w ]\/g$/.test(r.text)) return `(string.gsub(${s}, ${this.str(r.text[1])}, ${this.ex(a[1])}))` }
    this.fail(n, `text method ${m}`)
  }
  make(n) {
    const c = n.expression.getText(this.sf), a = n.arguments ?? []
    if (/^(Float64Array|Float32Array|Uint8Array|Int32Array)$/.test(c)) return `table.create(${this.ex(a[0])}, 0)`
    if (c === 'Array') { this.js = true; return `JS.blank(${this.ex(a[0])})` }
    if (c === 'Set') { this.js = true; return `JS.set(${this.ex(a[0])})` }
    if (c === 'Map') return '{}'
    if (c === 'Error') return this.ex(a[0])
    return `${this.ex(n.expression)}.new(${this.args(a)})`
  }

  // ---- functions ---------------------------------------------------------------------------------------------------------
  params(n, head) {
    const out = []
    n.parameters.forEach((p, i) => {
      let nm
      if (p.name.kind === K.Identifier) nm = id(p.name.text); else { nm = this.fresh('a'); this.bind(p.name, nm, head) }
      if (p.initializer) head.push(`if ${nm} == nil then ${nm} = ${this.ex(p.initializer)} end`)
      out.push(nm)
    })
    return out.join(', ')
  }
  fn(n, name) {
    const head = [], keep = this.pre, loops = this.loops; this.loops = []; this.pre = null
    const ps = this.params(n, head)
    let body
    if (n.body.kind === K.Block) body = this.block(n.body)
    else { const e = this.strip(n.body), v = this.voidish(e); this.pre = []; const s = v ? this.effect(e) : `return ${this.ex(n.body)}`; body = [...this.pre, s].filter(Boolean).join('\n') }
    this.pre = keep; this.loops = loops
    return `${name ?? 'function'}(${ps})\n${[...head, body].join('\n')}\nend`
  }
  /** bodies that are run for their effect */
  voidish(e) { return (e.kind === K.CallExpression && e.expression.kind === K.PropertyAccessExpression && e.expression.name.text === 'set' && this.isMap(this.t(e.expression.expression))) || (e.kind === K.BinaryExpression && e.operatorToken.kind >= K.FirstAssignment && e.operatorToken.kind <= K.LastAssignment && !!(this.t(e).flags & F.Void)) }
  effect(e) { return this.expr(e) }

  // ---- statements --------------------------------------------------------------------------------------------------------
  /** Collects statements that must run first, then the statement itself. */
  withPre(f) { const p = this.pre; this.pre = []; const s = f(), q = this.pre; this.pre = p; return [...q, s].filter((x) => x !== '').join('\n') }
  block(n) {
    const list = n.kind === K.Block ? n.statements : [n], early = []
    // a function may use a variable that this block declares further down
    for (const s of list) if (s.kind === K.VariableStatement) for (const d of s.declarationList.declarations) if (d.name.kind === K.Identifier) {
      const sym = C.getSymbolAtLocation(d.name); let hit = false; const look = (q) => { if (hit || q.pos >= d.pos) return; if (q.kind === K.Identifier && q.text === d.name.text && C.getSymbolAtLocation(q) === sym) hit = true; ts.forEachChild(q, look) }
      list.forEach(look); if (hit) { early.push(id(d.name.text)); (this.pred ??= new Set()).add(sym) }
    }
    return [...(early.length ? [`local ${early.join(', ')}`] : []), ...list.map((s) => this.st(s))].filter(Boolean).join('\n')
  }
  st(n) {
    switch (n.kind) {
      case K.VariableStatement: return this.vars(n.declarationList)
      case K.ExpressionStatement: return this.withPre(() => this.expr(n.expression))
      case K.ReturnStatement: return n.expression ? this.withPre(() => `return ${this.ex(n.expression)}`) : 'return'
      case K.IfStatement: return this.iff(n)
      case K.ForStatement: return this.forr(n)
      case K.ForOfStatement: return this.forOf(n)
      case K.WhileStatement: return this.whil(n)
      case K.Block: return `do\n${this.block(n)}\nend`
      case K.BreakStatement: return 'break'
      case K.ContinueStatement: { const i = this.loops[this.loops.length - 1]; return i ? `${i}\ncontinue` : 'continue' }
      case K.ThrowStatement: return `error(${this.ex(n.expression)}, 0)`
      case K.FunctionDeclaration: return this.fn(n, `local function ${id(n.name.text)}`)
      case K.EmptyStatement: case K.InterfaceDeclaration: case K.TypeAliasDeclaration: return ''
    }
    this.fail(n, `unsupported statement ${K[n.kind]}`)
  }
  expr(e) {
    e = this.strip(e)
    if (e.kind === K.BinaryExpression) {
      const op = e.operatorToken.kind
      if (op >= K.FirstAssignment && op <= K.LastAssignment) { const out = []; this.assign(e, (l) => out.push(l)); return out.join('\n') }
      if (op === K.CommaToken) { const a = this.expr(e.left); if (a) this.pre.push(a); return this.expr(e.right) }
      if (op === K.AmpersandAmpersandToken) return `if ${this.cond(e.left)} then\n${this.closed(() => this.withPre(() => this.expr(e.right)))}\nend`
    }
    if (e.kind === K.PostfixUnaryExpression || (e.kind === K.PrefixUnaryExpression && (e.operator === K.PlusPlusToken || e.operator === K.MinusMinusToken))) return `${this.ex(e.operand)} += ${e.operator === K.PlusPlusToken ? 1 : -1}`.replace('+= -1', '-= 1')
    if (e.kind === K.CallExpression && e.questionDotToken) { const c = this.ex(e.expression); return `if ${c} then\n${c}(${this.args(e.arguments)})\nend` }
    if (e.kind === K.CallExpression) { if (e.expression.kind === K.PropertyAccessExpression && e.expression.name.text === 'set' && this.isMap(this.t(e.expression.expression))) { const v = this.ex(e.arguments[1]); return `${this.base(this.ex(e.expression.expression))}[${this.ex(e.arguments[0])}] = ${v}` } const c = this.ex(e); return /^\(/.test(c) ? `local _ = ${c}` : c }
    if (e.kind === K.ConditionalExpression) return `if ${this.cond(e.condition)} then\n${this.closed(() => this.withPre(() => this.expr(e.whenTrue)))}\nelse\n${this.closed(() => this.withPre(() => this.expr(e.whenFalse)))}\nend`
    this.fail(e, `a statement that does nothing`)
  }
  assign(e, put) {
    const op = e.operatorToken.kind, L = this.strip(e.left)
    if (op === K.EqualsToken) {
      if (L.kind === K.ArrayLiteralExpression || L.kind === K.ObjectLiteralExpression) {
        const r = this.strip(e.right)
        if (L.kind === K.ArrayLiteralExpression && r.kind === K.ArrayLiteralExpression && L.elements.length === r.elements.length) return put(`${L.elements.map((q) => this.ex(q)).join(', ')} = ${r.elements.map((q) => this.ex(q)).join(', ')}`)
        this.fail(e, 'destructuring assignment')
      }
      // a = b = c runs from the right
      const r = this.strip(e.right)
      if (r.kind === K.BinaryExpression && r.operatorToken.kind === K.EqualsToken) { const names = [L]; let q = r; while (q.kind === K.BinaryExpression && q.operatorToken.kind === K.EqualsToken) { names.push(this.strip(q.left)); q = this.strip(q.right) } const v = this.ex(q); if (this.simple(v) || /^\{/.test(v)) { if (/^\{/.test(v)) this.fail(e, 'shared table in a chained assignment'); names.reverse().forEach((m) => put(`${this.ex(m)} = ${v}`)) } else { const k = this.fresh('v'); put(`local ${k} = ${v}`); names.reverse().forEach((m) => put(`${this.ex(m)} = ${k}`)) } return }
      const keep = this.pre; let v; if (!this.pre) { this.pre = []; v = this.ex(e.right); const q = this.pre; this.pre = keep; q.forEach(put) } else v = this.ex(e.right)
      let to = this.ex(L)
      if (to.startsWith('(')) { if (L.kind !== K.ElementAccessExpression) this.fail(e, 'assignment target'); const k = this.fresh('o'); put(`local ${k} = ${this.ex(L.expression)}`); to = `${k}[${this.isNum(this.t(L.argumentExpression)) ? this.ix(L.argumentExpression) : this.ex(L.argumentExpression)}]` }
      return put(`${to} = ${v}`)
    }
    const o = { [K.PlusEqualsToken]: '+=', [K.MinusEqualsToken]: '-=', [K.AsteriskEqualsToken]: '*=', [K.SlashEqualsToken]: '/=' }[op]
    if (!o) this.fail(e, 'assignment operator')
    if (o === '+=' && !this.isAny(this.t(L)) && this.mayStr(this.t(L))) return put(`${this.ex(L)} ..= ${this.text(e.right)}`)
    const v = this.ex(e.right); put(`${this.ex(L)} ${o} ${v}`)
  }
  vars(list, only) {
    return list.declarations.map((d) => this.withPre(() => {
      if (d.name.kind === K.Identifier) {
        const nm = id(d.name.text)
        const f = d.initializer && this.strip(d.initializer), known = this.pred?.has(C.getSymbolAtLocation(d.name))
        if (!d.initializer) return known ? `${nm} = nil` : `local ${nm}`
        if (known) return f.kind === K.ArrowFunction ? `${nm} = ${this.fn(f)}` : `${nm} = ${this.ex(d.initializer)}`
        if (f.kind === K.ArrowFunction) return this.fn(f, `local function ${nm}`)
        let own = false; const look = (q) => { if (q.kind === K.Identifier && q.text === d.name.text && !(q.parent.kind === K.PropertyAccessExpression && q.parent.name === q) && !(q.parent.kind === K.PropertyAssignment && q.parent.name === q)) own = true; ts.forEachChild(q, look) }; look(d.initializer)
        return own ? `local ${nm}\n${nm} = ${this.ex(d.initializer)}` : `local ${nm} = ${this.ex(d.initializer)}`
      }
      const out = [], src = this.strip(d.initializer); let v = this.ex(d.initializer)
      if (d.name.kind === K.ArrayBindingPattern && src.kind === K.ArrayLiteralExpression) return `local ${d.name.elements.map((q) => id(q.name.text)).join(', ')} = ${src.elements.map((q) => this.ex(q)).join(', ')}`
      if (!/^[\w]+$/.test(v)) { const k = this.fresh('d'); out.push(`local ${k} = ${v}`); v = k }
      this.bind(d.name, v, out); return out.join('\n')
    })).join('\n')
  }
  bind(p, v, out) {
    p.elements.forEach((q, i) => {
      if (q.kind === K.OmittedExpression) return
      const from = p.kind === K.ArrayBindingPattern ? `${v}[${i + 1}]` : `${v}.${(q.propertyName ?? q.name).text}`
      if (q.name.kind !== K.Identifier) { const k = this.fresh('d'); out.push(`local ${k} = ${from}`); return this.bind(q.name, k, out) }
      out.push(`local ${id(q.name.text)} = ${from}${q.initializer ? ` or ${this.ex(q.initializer)}` : ''}`)
    })
  }
  iff(n) {
    const p = this.pre; this.pre = []; const c = this.cond(n.expression), q = this.pre; this.pre = p
    let s = `if ${c} then\n${this.block(n.thenStatement)}`
    if (n.elseStatement) { if (n.elseStatement.kind === K.IfStatement) { const e = this.iff(n.elseStatement); s += /^if /.test(e) ? `\nelse${e.slice(0, -4)}` : `\nelse\n${e}` } else s += `\nelse\n${this.block(n.elseStatement)}` }
    return [...q, `${s}\nend`].join('\n')
  }
  /** whether a name is written anywhere inside a node */
  written(n, name) { let hit = false; const go = (q) => { if (hit) return; if ((q.kind === K.PostfixUnaryExpression || q.kind === K.PrefixUnaryExpression) && (q.operator === K.PlusPlusToken || q.operator === K.MinusMinusToken) && q.operand.getText(this.sf) === name) hit = true; if (q.kind === K.BinaryExpression && q.operatorToken.kind >= K.FirstAssignment && q.operatorToken.kind <= K.LastAssignment && q.left.getText(this.sf) === name) hit = true; ts.forEachChild(q, go) }; go(n); return hit }
  forr(n) {
    const init = n.initializer, c = n.condition, inc = n.incrementor
    if (init?.kind === K.VariableDeclarationList && init.declarations.length === 1 && c?.kind === K.BinaryExpression && inc) {
      const v = init.declarations[0], nm = v.name.text, op = c.operatorToken.kind, stepBy = this.stepOf(inc, nm), bound = this.strip(c.right)
      const steady = bound.kind === K.NumericLiteral || bound.kind === K.Identifier || bound.kind === K.PropertyAccessExpression || bound.kind === K.BinaryExpression || bound.kind === K.CallExpression
      const names = new Set(); const go = (q) => { if (q.kind === K.Identifier) names.add(q.text); ts.forEachChild(q, go) }; go(c.right)
      const fixed = [...names].every((q) => !this.written(n.statement, q)) && ![...names].some((q) => new RegExp(`\\b${q}\\.push\\(`).test(n.statement.getText(this.sf)))
      if (c.left.getText(this.sf) === nm && stepBy !== null && steady && fixed && !this.written(n.statement, nm) && (op === K.LessThanToken || op === K.LessThanEqualsToken || op === K.GreaterThanEqualsToken || op === K.GreaterThanToken)) {
        const whole = this.whole(c.right) && this.whole(v.initializer), up = op === K.LessThanToken || op === K.LessThanEqualsToken
        const strict = op === K.LessThanToken || op === K.GreaterThanToken
        let end = this.ex(c.right)
        if (strict) end = whole ? this.shift(end, up ? -1 : 1) : up ? `math.ceil(${end}) - 1` : `math.floor(${end}) + 1`
        this.loops.push(null); const b = this.block(n.statement); this.loops.pop()
        return `for ${id(nm)} = ${this.ex(v.initializer)}, ${end}${stepBy === '1' ? '' : `, ${stepBy}`} do\n${b}\nend`
      }
    }
    const head = init ? (init.kind === K.VariableDeclarationList ? this.vars(init) : this.withPre(() => this.expr(init))) : ''
    const step = inc ? this.withPre(() => this.expr(inc)) : ''
    // for (let q = n; q--;) counts down as part of its test
    const t = c && this.strip(c)
    if (t?.kind === K.PostfixUnaryExpression && !inc) { const v = this.ex(t.operand); this.loops.push(null); const b = this.block(n.statement); this.loops.pop(); return `do\n${head}\nwhile ${v} ~= 0 do\n${v} -= 1\n${b}\nend\nend` }
    this.loops.push(step || null); const b = this.block(n.statement); this.loops.pop()
    return `do\n${head}\nwhile ${c ? this.cond(c) : 'true'} do\n${b}${this.ends(b) ? '' : `\n${step}`}\nend\nend`
  }
  ends(b) { return /\n(break|continue)$/.test('\n' + b) }
  stepOf(e, nm) { e = this.strip(e); if ((e.kind === K.PostfixUnaryExpression || e.kind === K.PrefixUnaryExpression) && e.operand.getText(this.sf) === nm) return e.operator === K.PlusPlusToken ? '1' : '-1'; if (e.kind === K.BinaryExpression && e.operatorToken.kind === K.PlusEqualsToken && e.left.getText(this.sf) === nm) { return this.ex(e.right) } return null }
  shift(e, d) { const m = /^(.*?) ([+-]) (\d+)$/.exec(e); if (/^-?\d+$/.test(e)) return String(Number(e) + d); if (m && !/[*/]/.test(m[1])) { const k = (m[2] === '+' ? 1 : -1) * Number(m[3]) + d; return k === 0 ? m[1] : `${m[1]} ${k > 0 ? '+' : '-'} ${Math.abs(k)}` } return `${this.par(e)} ${d > 0 ? '+' : '-'} 1` }
  /** expressions that are certainly whole numbers in this code base */
  whole(n) { n = this.strip(n); if (n.kind === K.NumericLiteral) return Number.isInteger(Number(n.text)); if (n.kind === K.PropertyAccessExpression) return n.name.text === 'length' || n.name.text === 'n' || n.name.text === 'laps'; if (n.kind === K.Identifier) return !/^(x|y|m|s|t)$/.test(n.text) || true; if (n.kind === K.CallExpression) return /^Math\.(floor|ceil|round)$/.test(n.expression.getText(this.sf)) || (/^Math\.(min|max)$/.test(n.expression.getText(this.sf)) && n.arguments.every((a) => this.whole(a))); if (n.kind === K.BinaryExpression) { const o = n.operatorToken.kind; return (o === K.PlusToken || o === K.MinusToken || o === K.AsteriskToken) && this.whole(n.left) && this.whole(n.right) } return false }
  forOf(n) {
    const d = n.initializer.declarations[0].name, s = this.strip(n.expression)
    this.loops.push(null); let head = '', nm
    if (d.kind === K.Identifier) nm = id(d.text); else { nm = this.fresh('e'); const o = []; this.bind(d, nm, o); head = o.join('\n') + '\n' }
    const l = this.iter(n.expression), b = this.block(n.statement); this.loops.pop()
    return `for _, ${nm} in ${l} do\n${head}${b}\nend`
  }
  whil(n) {
    const p = this.pre; this.pre = []; const c = this.cond(n.expression), q = this.pre; this.pre = p
    this.loops.push(null); const b = this.block(n.statement); this.loops.pop()
    return q.length ? `while true do\n${q.join('\n')}\nif not (${c}) then break end\n${b}\nend` : `while ${c} do\n${b}\nend`
  }

  // ---- classes and modules -----------------------------------------------------------------------------------------------
  cls(n) {
    const nm = id(n.name.text), out = [`local ${nm} = {}`, `${nm}.__index = ${nm}`], fields = []; let ctor
    for (const m of n.members) {
      if (m.kind === K.PropertyDeclaration) fields.push(`${m.name.text} = ${m.initializer ? this.ex(m.initializer) : 'nil'}`)
      else if (m.kind === K.Constructor) ctor = m
    }
    if (ctor) {
      const head = [], ps = this.params(ctor, head), props = ctor.parameters.filter((p) => p.modifiers?.length).map((p) => `self.${p.name.text} = ${id(p.name.text)}`)
      out.push(`function ${nm}.new(${ps})\n${head.join('\n')}\nlocal self = setmetatable({ ${fields.join(', ')} }, ${nm})\n${props.join('\n')}\n${this.block(ctor.body)}\nreturn self\nend`)
    }
    for (const m of n.members) if (m.kind === K.MethodDeclaration || m.kind === K.GetAccessor) out.push(this.fn(m, `function ${nm}:${id(m.name.text)}`))
    return out.join('\n')
  }
  /** configHash: the text is translated, the hash comes from JS.fnv */
  hash(n) { const s = n.body.statements[0].declarationList.declarations[0]; if (s.name.text !== 's') this.fail(n, 'configHash changed shape'); return `${n.name.text} = function(${n.parameters.map((p) => p.name.text).join(', ')})\nreturn JS.fnv(${this.ex(s.initializer)})\nend` }
  up(to) { const from = this.out.split('/'), t = to.split('/'); return from[0] === t[0] ? `script.Parent.${t[1]}` : `script.Parent.Parent.${t[0]}.${t[1]}` }
  need(to) { const nm = to.split('/')[1] + 'M'; this.requires.set(nm, this.up(to)); return nm }
  run() {
    const body = [], sf = this.sf
    for (const n of sf.statements) if (n.kind === K.ImportDeclaration && !n.importClause?.isTypeOnly) {
      const spec = n.moduleSpecifier.text, js = Object.keys(JSONS).find((k) => spec.endsWith(k))
      if (js) { const m = this.need(JSONS[js]); if (n.importClause.name) this.imports.set(n.importClause.name.text, m); continue }
      const r = ts.resolveModuleName(spec, sf.fileName, opts, host).resolvedModule, key = r && relative(AERO, r.resolvedFileName), to = FILES[key]
      const names = (n.importClause?.namedBindings?.elements ?? []).filter((e) => { if (e.isTypeOnly) return false; let s = C.getSymbolAtLocation(e.name); if (s.flags & ts.SymbolFlags.Alias) s = C.getAliasedSymbol(s); return !!(s.flags & ts.SymbolFlags.Value) })
      if (!names.length) continue
      if (!to) this.fail(n, `imports ${spec}, which is not translated`)
      const m = this.need(to); for (const e of names) this.imports.set(e.name.text, `${m}.${(e.propertyName ?? e.name).text}`)
    }
    const exported = (n) => n.modifiers?.some((m) => m.kind === K.ExportKeyword)
    const early = [] // names used above the line that defines them, which only works in Luau when they are declared first
    const seen = new Map(); const scan = (q) => { if (q.kind === K.Identifier && !seen.has(q.text)) seen.set(q.text, q.pos); ts.forEachChild(q, scan) }; scan(sf)
    for (const n of sf.statements) {
      if ([K.ImportDeclaration, K.InterfaceDeclaration, K.TypeAliasDeclaration, K.ExportDeclaration].includes(n.kind)) continue
      const doc = ts.getLeadingCommentRanges(sf.text, n.pos)?.map((r) => sf.text.slice(r.pos, r.end)).filter((c) => c.startsWith('/**')).pop()
      const note = doc && n !== sf.statements[0] ? doc.replace(/^\/\*\*\s*|\s*\*\/$/g, '').split('\n').map((l) => `-- ${l.replace(/^\s*\* ?/, '')}`.trimEnd()).join('\n') + '\n' : ''
      if (n.kind === K.VariableStatement) { for (const d of n.declarationList.declarations) if (exported(n)) this.exports.push(d.name.text); const ds = n.declarationList.declarations, first = ds.some((d) => d.name.kind === K.Identifier && seen.get(d.name.text) < d.name.pos); let code = this.st(n); if (first) for (const d of ds) { const nm = id(d.name.text); early.push(nm); code = code.replace(new RegExp(`(^|\\n)local function ${nm}\\(`), `$1${nm} = function(`).replace(new RegExp(`(^|\\n)local ${nm} =`), `$1${nm} =`) } body.push(note + code) }
      else if (n.kind === K.FunctionDeclaration && HAND[relative(AERO, sf.fileName)]?.[n.name.text] !== undefined) {
        const h = HAND[relative(AERO, sf.fileName)][n.name.text] ?? this.hash(n); this.js = true; if (exported(n)) this.exports.push(n.name.text); early.push(n.name.text); body.push(note + h)
      }
      else if (n.kind === K.FunctionDeclaration) { if (exported(n)) this.exports.push(n.name.text); early.push(id(n.name.text)); body.push(note + this.fn(n, `function ${id(n.name.text)}`).replace(/^function (\w+)/, '$1 = function')) }
      else if (n.kind === K.ClassDeclaration) { if (exported(n)) this.exports.push(n.name.text); body.push(note + this.cls(n)) }
      else body.push(note + this.st(n))
    }
    const src = relative(AERO, sf.fileName), first = ts.getLeadingCommentRanges(sf.text, 0)?.[0], intro = first ? sf.text.slice(first.pos, first.end).replace(/^\/\*\*\s*|\s*\*\/$/g, '').split('\n').map((l) => `-- ${l.replace(/^\s*\* ?/, '')}`.trimEnd()).join('\n') + '\n' : ''
    const req = [...this.requires].map(([k, v]) => `local ${k} = require(${v})`); if (this.js) req.unshift(`local JS = require(${this.out.startsWith('engine/') ? 'script.Parent.JS' : 'script.Parent.Parent.engine.JS'})`)
    const mutable = this.exports.filter((x) => new RegExp(`(?:^|\\n)let [^\\n]*\\b${x}\\b`).test(sf.text))
    if (mutable.length) throw new Error(`${src}: exported let ${mutable}`)
    return `--!native\n--!optimize 2\n--!nolint\n-- Made from aero/${src} by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.\n${intro}${req.join('\n')}\n${early.length ? `local ${early.join(', ')}\n` : ''}\n${body.join('\n')}\n\nreturn {\n${this.exports.map((e) => `\t${e} = ${id(e)},`).join('\n')}\n}\n`
  }
}

/** Places where a long calculation may pause, so that the screen keeps moving. JS.rest does nothing unless the client sets it. */
const PAUSE = { 'engine/Lap': [['temps = tyres(V, T, o, v, st, rho, m, base)', 'JS.rest()\ntemps = tyres(V, T, o, v, st, rho, m, base)'], ['for it = 0, iters - 1 do\n', 'for it = 0, iters - 1 do\nJS.rest()\n']], 'engine/Dynamics': [['for i = 0, N - 1 do\n', 'for i = 0, N - 1 do\nJS.rest()\n']] }
let bad = 0
for (const [f, out] of Object.entries(FILES)) {
  if (process.argv[2] && !f.includes(process.argv[2])) continue
  try { let code = new Mod(program.getSourceFile(join(AERO, f)), out).run(); for (const [a, b] of PAUSE[out] ?? []) { if (code.split(a).length !== 2) throw new Error(`${out}: the place for a pause was not found once`); code = code.replace(a, () => b) } code = AFTER[out]?.(code) ?? code; const p = join(ROOT, 'src/shared', out + '.luau'); mkdirSync(dirname(p), { recursive: true }); writeFileSync(p, code); console.log('ok  ', out) }
  catch (e) { bad++; console.log('FAIL', process.env.TRACE ? e.stack : e.message) }
}
process.exit(bad ? 1 : 0)
