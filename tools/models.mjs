/**
 * Converts AERO's Blender car models into compact meshes that the Roblox client builds at run time.
 *
 *   node tools/models.mjs [name …]      e.g. ferrari common wheels
 *
 * For every part: undo the glTF packing, simplify to a stated error in metres, colour the vertices from the material table and the baked
 * occlusion, project the livery the way the original shader does, and merge everything that shares a part, a side and a finish.
 * Shape changes of a specification (chord, camber, inlet …) are kept as offsets per point, so one file serves every specification.
 * Output: src/assets/<file>.txt = one line of JSON, then Base64 of Zstandard data. Long files continue in <file>~2.txt and so on.
 * Axes: x rearwards, y up, z to the driver's left, metres, origin on the reference plane at the front axle.
 */
import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { save } from './save.mjs'

const ROOT = resolve(import.meta.dirname, '..'), AERO = resolve(ROOT, '../aero'), OUT = join(ROOT, 'src/assets'), req = createRequire(join(AERO, 'package.json'))
const { NodeIO } = await import(req.resolve('@gltf-transform/core')), { ALL_EXTENSIONS } = await import(req.resolve('@gltf-transform/extensions')), { MeshoptDecoder, MeshoptSimplifier, MeshoptEncoder } = await import(req.resolve('meshoptimizer'))
await MeshoptDecoder.ready; await MeshoptSimplifier.ready; await MeshoptEncoder.ready
const { parts: { PARTS, PART_OF_NODE } } = await import(pathToFileURL(join(ROOT, 'build/test/engine.mjs')).href)
const PART = Object.fromEntries(PARTS.map((p) => [p.id, p])), GEO = JSON.parse(readFileSync(join(ROOT, 'tools/cars/data/shape.json'), 'utf8')), CARS = join(ROOT, 'build/cars/web')
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder })
// the material table and livery shifts, read from the source so they cannot drift apart
const matText = readFileSync(join(AERO, 'src/three/materials.ts'), 'utf8'), slice = (a) => { const i = matText.indexOf(a), j = matText.indexOf('= {', i) + 2; return matText.slice(j, matText.indexOf('\n}', j) + 2) }
const FW_SHIFT_Z = .62, MIRROR_SHIFT_X = -1.26, MATS = eval('(' + slice('export const MATS') + ')'), LIVERY_NODES = eval('(' + slice('export const LIVERY_NODES') + ')')
LIVERY_NODES.floorboard = [-.76, .55, 4] // the outward faces of the floor boards carry a partner's name
const X0 = -1.35, X1 = 4.25, ZH = 1.05, YH = 1, L = X1 - X0, H = L * .75, SIDE = ZH / H

const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16) / 255)
let HEAD = [0, 0, 1] // helmet: middle along the car, lowest and highest point
const TEMPER = [[1, 1, 1], [1, .88, .62], [.86, .58, .30], [.52, .27, .40], [.17, .25, .62], [.42, .58, .74], [.62, .64, .66]]
const temper = (t) => { t = clamp(t) * 6; const i = Math.min(5, Math.floor(t)), f = t - i; return TEMPER[i].map((v, k) => v + (TEMPER[i + 1][k] - v) * f) }
// Roblox adds no light of its own to near-black surfaces, so those colours are raised to what a photograph of carbon and rubber shows
const lift = (c, k = 1) => c.map((v) => v + .155 * k * (1 - clamp(v / .42)) ** 2), DEEP = new Set(['black', 'gap', 'liner', 'display'])
MATS.fastener = { c: '#7d7e82', r: .6 }
const CAST = new Set(['alloy', 'magnesium', 'silver', 'bronze', 'titanium', 'caliper', 'core']), CLOTH = new Set(['glove', 'pad', 'strap'])
const finish = (m) => { const d = MATS[m] ?? MATS.carbon; return m === 'led' ? 'glow' : m === 'sidewall' ? 'tyre' : m === 'disc' ? 'disc' : m === 'helmet' ? 'helmet' : m === 'suit' ? 'suit' : CLOTH.has(m) ? 'cloth' : m === 'rimtint' ? 'ring' : m === 'band' ? 'accent' : d.weave ? (m === 'gloss' ? 'weavegloss' : 'weave') : CAST.has(m) ? 'cast' : (d.m ?? 0) >= .6 ? 'metal' : (d.coat ?? 0) >= .7 || d.r <= .3 ? 'gloss' : 'matte' }
const TINTED = new Set(['helmet', 'suit', 'accent', 'tyre', 'tread', 'panel', 'ring', 'weave', 'weavegloss'])
const wearsLivery = (node, m) => LIVERY_NODES[node] && ['paint', 'gloss', 'carbon'].includes(m) && !(node === 'nose' && m !== 'paint') && !(node === 'sidepods' && m === 'carbon') && !(['sp_inlets', 'monocoque', 'ck_mirrors', 'engine_cover', 'ec_intake'].includes(node) && m !== 'paint')

/** One primitive with plain attributes: P position, N normal, A occlusion and heat, D offsets per shape change. */
function* primitives(doc) {
  for (const n of doc.getRoot().listNodes()) {
    const mesh = n.getMesh(); if (!mesh) continue; const M = n.getWorldMatrix(), node = n.getName()
    for (const p of mesh.listPrimitives()) {
      const a = p.getAttribute('POSITION'), b = p.getAttribute('NORMAL'), c = p.getAttribute('COLOR_0'), k = a.getCount(), P = new Float32Array(k * 3), N = new Float32Array(k * 3), A = new Float32Array(k * 2), v = []
      for (let i = 0; i < k; i++) {
        a.getElement(i, v); for (let q = 0; q < 3; q++) P[i * 3 + q] = M[q] * v[0] + M[4 + q] * v[1] + M[8 + q] * v[2] + M[12 + q]
        b.getElement(i, v); let l = 0; const w = [0, 1, 2].map((q) => M[q] * v[0] + M[4 + q] * v[1] + M[8 + q] * v[2]); l = Math.hypot(...w) || 1; for (let q = 0; q < 3; q++) N[i * 3 + q] = w[q] / l
        if (c) { c.getElement(i, v); A[i * 2] = v[0]; A[i * 2 + 1] = v[1] } else A[i * 2] = 1
      }
      const D = {}, names = mesh.getExtras().targetNames ?? []
      p.listTargets().forEach((t, j) => { const e = t.getAttribute('POSITION'), o = new Float32Array(k * 3); if (!e) return; for (let i = 0; i < k; i++) { e.getElement(i, v); for (let q = 0; q < 3; q++) o[i * 3 + q] = M[q] * v[0] + M[4 + q] * v[1] + M[8 + q] * v[2] } D[names[j] ?? t.getName()] = o })
      yield { node, mat: p.getMaterial().getName(), P, N, A, D, I: new Uint32Array(p.getIndices().getArray()) }
    }
  }
}
// the bodywork, whose screws are flush quarter-turn fasteners a few millimetres wide
const BODY = /^(nose|monocoque|sidepods|sp_inlets|engine_cover|ec_intake|floor|floorboard|diffuser|halo|tail|tcam|ck_mirrors|[fr]w_\w+)_hd$/
/** Screws on the bodywork: two thirds of their size and dull grey, as painted-over and blackened fasteners look from a metre away. */
function* small(q) {
  if (!BODY.test(q.node) || !['metal', 'titanium', 'steel', 'black'].includes(q.mat)) { yield q; return }
  const n = q.P.length / 3, up = new Int32Array(n).map((_, i) => i), root = (i) => { while (up[i] !== i) i = up[i] = up[up[i]]; return i }, at = new Map()
  for (let i = 0; i < n; i++) { const k = `${Math.round(q.P[i * 3] * 5e4)}|${Math.round(q.P[i * 3 + 1] * 5e4)}|${Math.round(q.P[i * 3 + 2] * 5e4)}`, j = at.get(k); if (j === undefined) at.set(k, i); else up[root(i)] = root(j) }
  for (let t = 0; t < q.I.length; t += 3) { up[root(q.I[t])] = root(q.I[t + 1]); up[root(q.I[t + 1])] = root(q.I[t + 2]) }
  const box = new Map(); for (let i = 0; i < n; i++) { const r = root(i); let b = box.get(r); if (!b) box.set(r, (b = [9, 9, 9, -9, -9, -9])); for (let k = 0; k < 3; k++) { b[k] = Math.min(b[k], q.P[i * 3 + k]); b[k + 3] = Math.max(b[k + 3], q.P[i * 3 + k]) } }
  const tiny = new Set(); for (const [r, b] of box) { const s = [b[3] - b[0], b[4] - b[1], b[5] - b[2]].sort((a, c) => a - c); if (s[2] < .0145 && s[0] < .0085) tiny.add(r) }
  const P = q.P.slice(); for (let i = 0; i < n; i++) { const r = root(i); if (tiny.has(r)) { const b = box.get(r); for (let k = 0; k < 3; k++) { const c = (b[k] + b[k + 3]) / 2; P[i * 3 + k] = c + (P[i * 3 + k] - c) * .66 } } }
  const near = [], rest = []; for (let t = 0; t < q.I.length; t += 3) (tiny.has(root(q.I[t])) ? near : rest).push(q.I[t], q.I[t + 1], q.I[t + 2])
  if (rest.length) yield { ...q, I: new Uint32Array(rest) }
  if (near.length) yield { ...q, P, mat: q.mat === 'black' ? 'black' : 'fastener', I: new Uint32Array(near) }
}
/** The sidepod carries a mask that says where the paint ends. The cut is made here, on the full model, so that the edge stays a clean curve. */
function* masked(q) {
  if (q.node !== 'sidepods' || q.mat !== 'paint') { yield q; return }
  // the mask is only as fine as the mesh, so it is evened out along the surface first
  { const n = q.P.length / 3, at = new Map(), id = new Int32Array(n); for (let i = 0; i < n; i++) { const k = [0, 1, 2].map((c) => Math.round(q.P[i * 3 + c] * 2e4)).join(); if (!at.has(k)) at.set(k, at.size); id[i] = at.get(k) }
    const m = at.size, near = Array.from({ length: m }, () => new Set()); for (let t = 0; t < q.I.length; t += 3) for (let k = 0; k < 3; k++) { const a = id[q.I[t + k]], b = id[q.I[t + (k + 1) % 3]]; if (a !== b) { near[a].add(b); near[b].add(a) } }
    let h = new Float32Array(m); for (let i = 0; i < n; i++) h[id[i]] = q.A[i * 2 + 1]
    for (let r = 0; r < 6; r++) h = h.map((v, i) => { if (!near[i].size) return v; let s = 0; for (const j of near[i]) s += h[j]; return v * .4 + .6 * s / near[i].size })
    const A = q.A.slice(); for (let i = 0; i < n; i++) A[i * 2 + 1] = h[id[i]]; q = { ...q, A } }
  const P = [...q.P], N = [...q.N], A = [...q.A], D = Object.fromEntries(Object.entries(q.D).map(([k, v]) => [k, [...v]])), made = new Map(), out = [[], []]
  const f = (i) => (P[i * 3 + 1] > .56 ? -1 : A[i * 2 + 1] - .5) || 1e-9
  const between = (i, j) => { if (i > j) [i, j] = [j, i]; const k = i * 1e6 + j; let m = made.get(k); if (m !== undefined) return m; const t = f(i) / (f(i) - f(j)), mix = (a, w) => { for (let c = 0; c < w; c++) a.push(a[i * w + c] + (a[j * w + c] - a[i * w + c]) * t) }; m = P.length / 3; mix(P, 3); mix(N, 3); mix(A, 2); for (const d of Object.values(D)) mix(d, 3); made.set(k, m); return m }
  for (let t = 0; t < q.I.length; t += 3) {
    const v = [q.I[t], q.I[t + 1], q.I[t + 2]], s = v.map((i) => f(i) >= 0); if (s[0] === s[1] && s[1] === s[2]) { out[s[0] ? 1 : 0].push(...v); continue }
    const poly = [[], []]; for (let k = 0; k < 3; k++) { const a = v[k], b = v[(k + 1) % 3]; poly[s[k] ? 1 : 0].push(a); if (s[k] !== s[(k + 1) % 3]) { const m = between(a, b); poly[0].push(m); poly[1].push(m) } }
    poly.forEach((p, k) => { for (let i = 1; i + 1 < p.length; i++) out[k].push(p[0], p[i], p[i + 1]) })
  }
  const F = (a) => new Float32Array(a), H = F(A); for (let i = 1; i < H.length; i += 2) H[i] = 0
  const same = { ...q, P: F(P), N: F(N), A: H, D: Object.fromEntries(Object.entries(D).map(([k, v]) => [k, F(v)])) }
  // the mask is high where the carbon is bare
  if (out[0].length) yield { ...same, I: new Uint32Array(out[0]) }
  if (out[1].length) yield { ...same, I: new Uint32Array(out[1]), mat: 'carbon' }
}
/** Panel gaps and labels lie on the surface; they stand clear of it, or simplifying the surface would let it show through in places. */
function proud(q) {
  const h = q.mat === 'gap' ? .0009 : q.mat === 'label' ? .0005 : q.mat === 'rimtint' ? .0011 : 0; if (!h) return q
  const P = q.P.slice(); for (let i = 0; i < P.length; i++) P[i] += q.N[i] * h; return { ...q, P }
}
const FINE = new Set(['band', 'rimtint', 'gap', 'label', 'gold'])
/** Fewer triangles for a largest deviation of err metres; loose pieces smaller than that disappear. */
function simplify(q, err, keep = 0) {
  if (FINE.has(q.mat)) err = Math.min(err, .00022)
  const n = q.P.length / 3, attr = new Float32Array(n * 5); for (let i = 0; i < n; i++) { attr.set(q.N.subarray(i * 3, i * 3 + 3), i * 5); attr[i * 5 + 3] = q.A[i * 2]; attr[i * 5 + 4] = q.A[i * 2 + 1] }
  const [I] = MeshoptSimplifier.simplifyWithAttributes(q.I, q.P, 3, attr, 5, [err * 9, err * 9, err * 9, err * 5, err * 2.1].map((w) => w * 1), null, Math.max(0, Math.floor(keep * q.I.length / 3) * 3), err, ['ErrorAbsolute', 'Prune'])
  return { ...q, I }
}

class Bucket {
  constructor() { this.v = []; this.map = new Map(); this.i = [] }
  vert(p, n, c, uv, d) { const k = `${p.map((x) => Math.round(x * 2e4))}|${n.map((x) => Math.round(x * 160))}|${c.map((x) => Math.round(x * 63))}|${uv ? uv.map((x) => Math.round(x * 8192)) : ''}|${d ? d.map((x) => Math.round(x * 2e3)) : ''}`; let j = this.map.get(k); if (j === undefined) { j = this.v.length; this.v.push([p, n, c, uv, d]); this.map.set(k, j) } return j }
  tri(a, b, c) { if (a !== b && b !== c && a !== c) this.i.push(a, b, c) }
}
/** Splits a polygon where f changes sign; vertices are arrays of numbers. */
const cut = (poly, f) => { const pos = [], neg = []; for (let i = 0; i < poly.length; i++) { const a = poly[i], b = poly[(i + 1) % poly.length], fa = f(a), fb = f(b); (fa >= 0 ? pos : neg).push(a); if ((fa >= 0) !== (fb >= 0)) { const t = fa / (fa - fb), m = a.map((x, k) => x + (b[k] - x) * t); pos.push(m); neg.push(m) } } return [pos, neg].map((q) => (q.length >= 3 ? q : [])) }

/** Adds a primitive to the buckets. key(part, group, side, finish) names the bucket. */
function add(buckets, q, key, pivotOf, sides, shapes) {
  const base = q.node.replace(/_hd$/, ''), wheel = /^w[fr]_/.exec(base), part = PART_OF_NODE[wheel ? 'w_' + base.slice(3) : base] ?? 'monocoque', d = MATS[q.mat] ?? MATS.carbon, pv = pivotOf(base), g = /^([fr]w)_flap([12])$/.exec(base), group = g ? g[1] + g[2] : wheel ? base.slice(0, 2) + (/(tyre|rim|disc)$/.test(base) ? '_spin' : '_hub') : ''
  const liv = wearsLivery(q.node, q.mat), sh = LIVERY_NODES[q.node] ?? [0, 0], mode = sh[2] ?? 0, f = q.mat === 'rubber' && /_tyre$/.test(base) ? 'tread' : /^ck_steering/.test(base) && (q.mat === 'wheelface' || q.mat === 'display') ? 'panel' : finish(q.mat), col = TINTED.has(f) ? [1, 1, 1] : lift(hex(d.c), DEEP.has(q.mat) ? .45 : 1), split = sides && !wheel && (PART[part].explode?.[1] ?? 0) !== 0
  const bucket = (side, fin) => { const k = key(part, group, side, fin); let b = buckets.get(k); if (!b) buckets.set(k, (b = new Bucket())); b.meta ??= { part, group, side, fin, pv, shapes }; return b }
  const shade = (ao, lo) => lo + (1 - lo) * clamp(ao)
  const emit = (poly, side, fin, colour, uvOf) => { if (poly.length < 3) return; const b = bucket(side, fin), id = poly.map((v) => b.vert([v[0] - pv[0], v[1] - pv[1], v[2] - pv[2]], [v[3], v[4], v[5]], colour(v), uvOf?.(v), shapes ? v.slice(8) : null)); for (let i = 1; i + 1 < id.length; i++) b.tri(id[0], id[i], id[i + 1]) }
  const plain = (v) => { let c = col; if (d.fx === 1 && v[7] > .004) c = c.map((x, i) => x * temper(v[7])[i]); const s = shade(v[6], .42); return c.map((x) => clamp(x * s)) }
  for (let t = 0; t < q.I.length; t += 3) {
    const poly = [0, 1, 2].map((k) => { const i = q.I[t + k]; return [q.P[i * 3], q.P[i * 3 + 1], q.P[i * 3 + 2], q.N[i * 3], q.N[i * 3 + 1], q.N[i * 3 + 2], q.A[i * 2], q.A[i * 2 + 1], ...(shapes ?? []).flatMap((s) => { const o = q.D[s]; return o ? [o[i * 3], o[i * 3 + 1], o[i * 3 + 2]] : [0, 0, 0] })] })
    const mean = (k) => (poly[0][k] + poly[1][k] + poly[2][k]) / 3, side = split ? (mean(2) >= 0 ? 'L' : 'R') : ''
    if (f === 'tyre') { // printed ring: angle and radius; both sides of the tyre read the right way round
      const outer = mean(2) >= 0 ? 1 : -1, a0 = Math.atan2(mean(1), mean(0)) / (2 * Math.PI), u = (v) => { let a = Math.atan2(v[1], v[0]) / (2 * Math.PI); a -= Math.round(a - a0); return -a * outer }
      // the picture holds the four quarters of the print, one under the other
      const R = (v) => clamp(1 - (Math.hypot(v[0], v[1]) - .262) / .062, .012, .988), at = u(poly[0]), near = [-2, -1, 0, 1, 2, 3].map((k) => (Math.floor(at * 4) + k) / 4); let pieces = [poly]
      for (const c of near) pieces = pieces.flatMap((h) => cut(h, (v) => u(v) - c)).filter((h) => h.length)
      for (const h of pieces) { const q4 = Math.floor(h.reduce((a, v) => a + u(v), 0) / h.length * 4), row = ((q4 % 4) + 4) % 4; emit(h, side, 'tyre', (v) => Array(3).fill(shade(v[6], .6)), (v) => [clamp(u(v) * 4 - q4, .0006, .9994), (row + R(v)) / 4]) }
      continue
    }
    if (f === 'tread') { // round the wheel and across it, for the worn surface
      const a0 = Math.atan2(mean(1), mean(0)) / (2 * Math.PI), u = (v) => { let a = Math.atan2(v[1], v[0]) / (2 * Math.PI); a -= Math.round(a - a0); return a }
      emit(poly, side, f, (v) => Array(3).fill(shade(v[6], .6)), (v) => [(u(v) + 1) / 2, clamp(.5 + v[2] / .46, .002, .998)]); continue
    }
    if (f === 'ring') { // the painted face of the wheel seen from the side, 480 mm across: front wheel on the left half of the picture, rear on the right
      const outer = mean(2) >= 0 ? 1 : -1, off = base.startsWith('wr_') ? .5 : 0
      emit(poly, side, f, (v) => Array(3).fill(shade(v[6], .6)), (v) => [off + clamp(.5 + v[0] * outer / .48, .002, .998) / 2, clamp(.5 - v[1] / .48, .002, .998)]); continue
    }
    if (f === 'panel') { // the printed face of the steering wheel, 240 by 180 mm, on its own tilted plane
      emit(poly, side, f, () => [1, 1, 1], (v) => [clamp(-v[2] / .24 + .5, .001, .999), clamp(.5 - ((v[0] - 1.045) * -.374607 + (v[1] - .585) * .927184) / .18, .001, .999)]); continue
    }
    if (f === 'helmet') { // round the head and from the chin to the crown
      const a0 = Math.atan2(mean(2), mean(0) - HEAD[0]) / (2 * Math.PI), u = (v) => { let a = Math.atan2(v[2], v[0] - HEAD[0]) / (2 * Math.PI); a -= Math.round(a - a0); return a }
      emit(poly, side, f, (v) => Array(3).fill(shade(v[6], .5)), (v) => [(u(v) + 1) / 2, clamp((HEAD[2] - v[1]) / (HEAD[2] - HEAD[1]), .002, .998)]); continue
    }
    if (!liv) { emit(poly, side, f, plain); continue }
    // livery: car axes are x, y = -z, z = y. A triangle that faces partly down or partly sideways is cut where the original changes over,
    // so that the edge between paint and carbon, and between the side and top pictures, runs smoothly across the triangles.
    if (mode === 4) { const n = Math.hypot(mean(3), mean(4), mean(5)) || 1; if (!sides || mean(5) / n * Math.sign(mean(2)) < .56) { emit(poly, side, 'weave', (v) => Array(3).fill(shade(v[6], .42))); continue } }
    const wide = (v, k) => v[k] / (Math.hypot(v[3], v[4], v[5]) || 1); let faces = [poly]
    const edges = [...(mode >= 3 ? [] : [(v) => wide(v, 4) + .55, (v) => Math.abs(wide(v, 5)) - .75]), ...(mode === 2 || mode === 4 ? [] : [mode === 1 ? (v) => Math.abs(wide(v, 5)) - .56 : (v) => Math.abs(wide(v, 5)) - Math.abs(wide(v, 4)) * .72])]
    for (const e of edges) faces = faces.flatMap((h) => cut(h, e)).filter((h) => h.length)
    for (const poly of faces) {
    const mean = (k) => poly.reduce((a, v) => a + v[k], 0) / poly.length
    const nl = Math.hypot(mean(3), mean(4), mean(5)) || 1, ny = -mean(5) / nl, nz = mean(4) / nl, left = mode === 1 ? ny <= 0 : -mean(2) <= 0
    const isSide = mode === 2 || mode === 4 ? true : mode === 1 ? Math.abs(ny) > .56 : Math.abs(ny) > Math.abs(nz) * .72
    let paint = poly, bare = []
    if (mode >= 3) { /* cut already, see masked and above */ } else if (nz < -.55 && Math.abs(ny) < .75) { bare = poly; paint = [] }
    if (bare.length) emit(bare, side, 'weave', (v) => Array(3).fill(shade(v[6], .42)))
    if (!paint.length) continue
    const U = (v) => { const x = v[0] + sh[0]; return isSide && !left ? (X1 - x) / L : (x - X0) / L }, V = (v) => (isSide ? clamp((ZH - (v[1] + sh[1])) / H, .0008, SIDE - .0008) + (left ? 0 : SIDE) : clamp((YH + v[2]) / H, .0008, 2 * YH / H - .0008) + 2 * SIDE - .5)
    // v above is measured inside the row of tiles: sides use sheet rows 0 to .5, the top view uses .5 to 1
    if (sides) { // close up: sixteen tiles, a quarter of the car long and a quarter of the sheet high
      const S = (v) => V(v) + (isSide ? 0 : .5); let pieces = [paint]
      for (const c of [.25, .5, .75]) pieces = pieces.flatMap((h) => cut(h, (v) => U(v) - c)).filter((h) => h.length); if (!isSide) pieces = pieces.flatMap((h) => cut(h, (v) => S(v) - .75)).filter((h) => h.length)
      for (const h of pieces) { const avg = (g) => h.reduce((a, v) => a + g(v), 0) / h.length, cu = Math.min(3, Math.max(0, Math.floor(avg(U) * 4))), ro = Math.min(3, Math.max(0, Math.floor(avg(S) * 4))); emit(h, side, `paint${ro * 4 + cu}`, (v) => Array(3).fill(shade(v[6], .5)), (v) => [clamp(U(v) * 4 - cu, .0006, .9994), clamp(S(v) * 4 - ro, .0008, .9992)]) }
      continue
    }
    const halves = cut(paint, (v) => U(v) - .5), row = isSide ? 0 : 1
    halves.forEach((h, k) => { const right = k === 0; if (h.length) emit(h, side, `pfar${row * 2 + (right ? 1 : 0)}`, (v) => Array(3).fill(shade(v[6], .5)), (v) => [clamp((U(v) - (right ? .5 : 0)) * 2, .0006, .9994), clamp(V(v) * 2, .0008, .9992)]) })
    }
  }
}

// ---- packing ---------------------------------------------------------------------------------------------------------------
const oct = (n) => { const s = Math.abs(n[0]) + Math.abs(n[1]) + Math.abs(n[2]) || 1; let x = n[0] / s, y = n[1] / s; if (n[2] < 0) [x, y] = [(1 - Math.abs(y)) * (x >= 0 ? 1 : -1), (1 - Math.abs(x)) * (y >= 0 ? 1 : -1)]; return [Math.round(x * 32000) + 32768, Math.round(y * 32000) + 32768] }
function pack(buckets) {
  const meta = [], bytes = [], put16 = (a) => { let p = 0; const lo = Buffer.alloc(a.length), hi = Buffer.alloc(a.length); a.forEach((v, i) => { const d = (v - p) & 65535; p = v; lo[i] = d & 255; hi[i] = d >> 8 }); bytes.push(lo, hi) }
  let tris = 0, verts = 0
  for (const b of [...buckets.values()]) {
    if (!b.i.length) continue
    // keep within what one editable mesh may hold
    for (let s = 0; s < b.i.length; s += 57000) {
      const idx = new Uint32Array(b.i.slice(s, s + 57000)), [remap, n] = MeshoptEncoder.reorderMesh(idx, true, true), V = Array(n); remap.forEach((to, from) => { if (to < n) V[to] = b.v[from] })
      const lo = [0, 1, 2].map((k) => Math.min(...V.map((v) => v[0][k]))), hi = [0, 1, 2].map((k) => Math.max(...V.map((v) => v[0][k]))), sc = lo.map((v, k) => (hi[k] - v || 1e-6) / 65535)
      for (let k = 0; k < 3; k++) put16(V.map((v) => Math.round((v[0][k] - lo[k]) / sc[k])))
      const o = V.map((v) => { const l = Math.hypot(...v[1]) || 1; return oct(v[1].map((x) => x / l)) }); put16(o.map((q) => q[0])); put16(o.map((q) => q[1]))
      const grey = V.every((v) => v[2][0] === v[2][1] && v[2][1] === v[2][2]); for (let k = 0; k < (grey ? 1 : 3); k++) bytes.push(Buffer.from(V.map((v) => Math.round(v[2][k] * 63))))
      const uv = !!V[0][3]; if (uv) for (let k = 0; k < 2; k++) put16(V.map((v) => Math.round(v[3][k] * 65535)))
      const shapes = []; (b.meta.shapes ?? []).forEach((s, j) => { const big = Math.max(...V.map((v) => Math.max(Math.abs(v[4][j * 3]), Math.abs(v[4][j * 3 + 1]), Math.abs(v[4][j * 3 + 2])))); if (big < .0004) return; shapes.push([s, +(big / 127).toPrecision(6)]); for (let k = 0; k < 3; k++) bytes.push(Buffer.from(V.map((v) => Math.round(v[4][j * 3 + k] / big * 127) + 128))) })
      let top = 0; put16(Array.from(idx, (i) => { const c = top - i; if (c === 0) top++; return c })); tris += idx.length / 3; verts += n
      const r6 = (a) => a.map((x) => +x.toPrecision(7)), m = b.meta; meta.push({ p: m.part, g: m.group, s: m.side, f: m.fin, n, t: idx.length / 3, o: r6(lo), k: r6(sc), v: r6(m.pv), c: grey ? 1 : 3, ...(uv ? { u: 1 } : {}), ...(shapes.length ? { q: shapes } : {}) })
    }
  }
  return { meta, raw: Buffer.concat(bytes), tris, verts }
}

const CATS = ['nose', 'front_wing', 'front_suspension', 'sidepods', 'engine_cover', 'floor', 'diffuser', 'rear_wing', 'rear_suspension'], TEAMS = Object.keys(GEO), WHEELS = ['twin', 'broad', 'six', 'five', 'ten', 'cover', 'disc']
const pivotFor = (team) => (node) => { const m = /^([fr]w)_(flap[12])$/.exec(node); if (!m) return [0, 0, 0]; const p = GEO[team][m[1] === 'fw' ? 'front_wing' : 'rear_wing'].pivots[m[2]]; return [p[0], p[2], -p[1]] }
const full = (part, group, side, fin) => `${part}|${group}|${side}|${fin}`, lod = (part, group, side, fin) => `${group}|${fin}`
const INNER = /^(pu_|radiators|fs_inboard|rs_inboard|ck_seat)/
/** largest deviation in metres: whole parts close up, small hardware, the driving version */
const ERR = { body: .0004, hd: .0008, inner: .0014, innerHd: .0028, wheel: .0008, wheelHd: .0015, far: .0030, farWheel: .0024 }
const total = { bytes: 0 }
const report = (name, p, n) => { total.bytes += n; console.log(name.padEnd(28), `${p.meta.length} meshes`.padEnd(12), `${p.tris} triangles`.padEnd(18), `${(n / 1024).toFixed(0)} KB`) }

const want = process.argv.slice(2), on = (n) => !want.length || want.includes(n)
const far = (q) => { const w = q.node.startsWith('w'); return simplify(q, w ? ERR.farWheel : /^ck_(steering|driver)|^halo/.test(q.node) ? .0028 : ERR.far) }
for (const team of TEAMS) if (on(team)) {
  const L1 = new Map(), piv = pivotFor(team)
  for (const cat of CATS) { const B = new Map(), all = [...primitives(await io.read(join(CARS, `${team}_${cat}.glb`)))], shapes = [...new Set(all.flatMap((q) => Object.keys(q.D)))]; for (const q0 of all) for (const q1 of small(q0)) for (const q2 of masked(q1)) { const q = proud(q2), hd = q.node.endsWith('_hd'); add(B, simplify(q, hd ? ERR.hd : ERR.body), full, piv, true, shapes.length ? shapes : null); if (!hd && !INNER.test(q.node)) add(L1, far(q), lod, piv, false) } const p = pack(B); report(`${team}_${cat}`, p, save(`${team}_${cat}`, { m: p.meta }, p.raw)) }
  const p = pack(L1); report(`${team}_far`, p, save(`${team}_far`, { m: p.meta }, p.raw))
}
if (on('common')) {
  const B = new Map(), L1 = new Map(), all = [...primitives(await io.read(join(CARS, 'common.glb')))]; { const h = all.find((q) => q.mat === 'helmet').P, k = (a) => h.filter((_, i) => i % 3 === a), lo = (a) => a.reduce((x, y) => Math.min(x, y)), hi = (a) => a.reduce((x, y) => Math.max(x, y)); HEAD = [(lo(k(0)) + hi(k(0))) / 2, lo(k(1)), hi(k(1))] }
  for (const q0 of all) for (const q1 of small(q0)) { const q = proud(q1); const hd = q.node.endsWith('_hd'), inner = INNER.test(q.node); add(B, simplify(q, inner ? (hd ? ERR.innerHd : ERR.inner) : hd ? ERR.hd : ERR.body), full, () => [0, 0, 0], true); if ((!hd || q.node === 'ck_steering_hd') && !INNER.test(q.node)) add(L1, far(q), lod, () => [0, 0, 0], false) }
  let p = pack(B); report('common', p, save('common', { m: p.meta }, p.raw)); p = pack(L1); report('common_far', p, save('common_far', { m: p.meta }, p.raw))
}
if (on('wheels')) for (const w of WHEELS) {
  const B = new Map(), L1 = new Map(); for (const q0 of primitives(await io.read(join(CARS, `wheels_${w}.glb`)))) { const q = proud(q0); const hd = q.node.endsWith('_hd'); add(B, simplify(q, hd ? ERR.wheelHd : /_(rim|caliper)$/.test(q.node) ? .0005 : ERR.wheel), full, () => [0, 0, 0], false); if (!hd && !/(caliper|upright)$/.test(q.node)) if (!(/disc$/.test(q.node) && q.mat === 'titanium')) add(L1, far(q), lod, () => [0, 0, 0], false) }
  let p = pack(B); report(`wheels_${w}`, p, save(`wheels_${w}`, { m: p.meta }, p.raw)); p = pack(L1); report(`wheels_${w}_far`, p, save(`wheels_${w}_far`, { m: p.meta }, p.raw))
}
console.log(`total ${(total.bytes / 1048576).toFixed(1)} MB of text`)
