/**
 * Runs the ORIGINAL TypeScript engine on a fixed list of inputs and writes the answers to build/test/expected.json.
 * tests/parity.luau runs the translated engine on the same inputs and compares.
 *
 *   node tests/cases.mjs
 */
import { createRequire } from 'node:module'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

import { REWRITE, fixGeometry } from '../tools/corrections.mjs'
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..'), AERO = resolve(ROOT, '../aero'), OUT = join(ROOT, 'build/test')
const home = ['noonmark', 'comparc', 'kinbridge', 'sciolyarc'].map((d) => resolve(ROOT, '..', d)).find((d) => existsSync(join(d, 'node_modules/esbuild')))
const esbuild = createRequire(join(home, 'package.json'))('esbuild')
mkdirSync(OUT, { recursive: true })
const entry = `
export * as lap from '@/engine/lap'; export * as vehicle from '@/engine/vehicle'; export * as aero from '@/engine/aero'; export * as drive from '@/engine/drive'; export * as dyn from '@/engine/dynamics'
export * as race from '@/engine/race'; export * as opt from '@/engine/optimize'; export * as cmp from '@/engine/compare'; export * as hand from '@/engine/handling'; export * as wav from '@/engine/wavelet'; export * as math from '@/engine/math'
export * as config from '@/data/config'; export * as circuits from '@/data/circuits'; export * as teams from '@/data/teams'; export * as describe from '@/data/describe'; export * as parts from '@/data/parts'; export * as params from '@/data/params'; export * as variants from '@/data/variants'
export { TEAM_IDS, CATEGORIES } from '@/data/types'; export { Path, lookOf, roadOf } from 'aero-path'
`
// the same cut-out of the scene builder that the translator uses
const tool = readFileSync(join(ROOT, 'tools/ts2luau.mjs'), 'utf8'), a = tool.indexOf('const VIRTUAL = {'), b = tool.indexOf('const VTEXT')
const VIRTUAL = new Function('readFileSync', 'join', 'AERO', tool.slice(a, b) + 'return VIRTUAL')(readFileSync, join, AERO)
await esbuild.build({ stdin: { contents: entry, resolveDir: AERO, loader: 'ts' }, bundle: true, format: 'esm', platform: 'node', outfile: join(OUT, 'engine.mjs'), alias: { '@': join(AERO, 'src') }, define: { 'import.meta.env': '{}' }, logLevel: 'error', plugins: [{ name: 'path', setup(q) { q.onLoad({ filter: /src\/data\/geometry\.json$/ }, (a) => ({ contents: JSON.stringify(fixGeometry(JSON.parse(readFileSync(a.path, 'utf8')), ROOT)), loader: 'json' })); q.onLoad({ filter: /src\/engine\/.*\.ts$/ }, (a) => { const f = a.path.slice(AERO.length + 1), l = REWRITE[f]; if (!l) return; let t = readFileSync(a.path, 'utf8'); for (const [x, y] of l) { if (t.split(x).length !== 2) throw new Error(`${f}: ${x}`); t = t.replace(x, () => y) } return { contents: t, loader: 'ts' } }); q.onResolve({ filter: /^aero-path$/ }, () => ({ path: 'path.ts', namespace: 'v' })); q.onLoad({ filter: /.*/, namespace: 'v' }, () => ({ contents: VIRTUAL['src/three/path.ts'](), loader: 'ts', resolveDir: AERO })) } }] })
const E = await import(pathToFileURL(join(OUT, 'engine.mjs')).href + `?${Date.now()}`)

const { circuits: CI, config: CF, vehicle: V, lap: L } = E, out = {}, file = (id) => JSON.parse(readFileSync(join(AERO, `public/circuits/${id}.json`), 'utf8'))
const base = CF.baseline(), wx = (f) => CI.defaultWeather(f.id, f.zMin), T = (f, step = 1) => L.buildTrack(f, CI.CIRCUIT[f.id], CI.traitsOf(f.id), step)
const lapSum = (r) => ({ time: r.time, sectors: r.sectors, vMax: r.vMax, vMin: r.vMin, vMean: r.vMean })
const pick = (c, n = 12) => Object.fromEntries(Object.entries(c).map(([k, v]) => [k, Array.from({ length: n }, (_, i) => v[Math.floor((i + .5) / n * v.length)])]))

{ const r = E.math.rng(12345), q = E.math.rng(4000000000); out.rng = [...Array.from({ length: 12 }, () => r.u()), ...Array.from({ length: 6 }, () => q.n()), ...Array.from({ length: 6 }, () => q.int(1000))] }
out.hash = Object.fromEntries(E.TEAM_IDS.map((t) => [t, CF.configHash(CF.teamConfig(t, t, t))]))
out.laps = {}; for (const c of CI.CIRCUITS) { const f = file(c.id), w = wx(f); out.laps[c.id] = lapSum(L.simulateLap(V.buildVehicle(base, V.airDensity(w)), T(f), { mode: 'qualifying', compound: 'soft', fuel: 5, cond: w })) }
{ const f = file('silverstone'), w = wx(f), rho = V.airDensity(w), tr = T(f); out.teams = {}; for (const t of E.TEAM_IDS) { const v = V.buildVehicle(CF.teamConfig(t, t, t), rho); out.teams[t] = { ...lapSum(L.simulateLap(v, tr, { mode: 'race', compound: 'medium', fuel: 60, cond: w })), mass: v.mass } }
  const v = V.buildVehicle(base, rho), wet = { ...w, wetness: .5, wind: 6, windDir: 40 }; out.modes = { flying: lapSum(L.simulateLap(v, tr, { mode: 'flying', compound: 'hard', fuel: 12, cond: w })), wet: lapSum(L.simulateLap(V.buildVehicle(base, V.airDensity(wet)), tr, { mode: 'qualifying', compound: 'intermediate', fuel: 5, cond: wet })) }
  const A = L.simulateLap(v, tr, { mode: 'qualifying', compound: 'soft', fuel: 5, cond: w, detail: true }), v2 = V.buildVehicle(CF.teamConfig('mclaren', 'm', 'm'), rho), B = L.simulateLap(v2, tr, { mode: 'qualifying', compound: 'soft', fuel: 5, cond: w, detail: true })
  out.channels = pick(A.ch); out.corners = E.cmp.cornerDeltas(f, A, B).map((c) => ({ n: c.n, dt: c.dt, vA: c.vA, vB: c.vB, text: JSON.stringify(Object.values(c).filter((q) => Array.isArray(q)).flat()) })); out.delta = Array.from(E.cmp.deltaTrace(A.ch, B.ch)).filter((_, i) => i % 400 === 0) }
out.aero = {}; for (const t of E.TEAM_IDS) { const m = E.aero.buildAero(CF.teamConfig(t, t, t)); out.aero[t] = [[22, 55, 0, 0], [30, 80, 0, 3], [28, 70, 1, 0]].map(([hF, hR, mode, yaw]) => { const r = E.aero.evalAero(m, { hF, hR, mode, yaw, detail: true }); return { cl: r.l ?? r.cl, cd: r.d ?? r.cd, comps: Object.fromEntries(Object.entries(r.comp ?? r.comps ?? r.parts ?? {}).map(([k, q]) => [k, [q.l, q.d, q.f]])) } }) }
out.interactions = E.aero.interactions(E.aero.buildAero(base), { hF: 25, hR: 60 })
{ const w = CI.defaultWeather('silverstone', 0), v = V.buildVehicle(base, V.airDensity(w)); out.dyn = {}; for (const [k, s] of Object.entries(E.dyn.SCENARIOS)) { const r = E.dyn.simulateDynamics(v, k, s.def, w, 'soft', 20); out.dyn[k] = { metrics: r.metrics.map((m) => [m.label, m.value]), ch: pick(r.ch, 6) } }
  const st = { cond: w, compound: 'soft', fuel: 20 }; out.hand = { lat: [30, 60, 90].map((q) => E.hand.lateralLimit(v, q, st)), env: E.hand.envelope(v, 60, st, 19) } }
{ const f = file('monza'), w = wx(f), v = V.buildVehicle(base, V.airDensity(w)), tr = T(f, 4), c = CI.CIRCUIT.monza; const r = E.race.simulateRace(v, tr, w, { laps: 12, start: 'medium', stops: [{ lap: 6, compound: 'hard' }], pitLoss: 21, weather: [], fuelMargin: .5, seed: 7, noise: .08 }); out.race = { total: r.total, best: r.best, fuelUsed: r.fuelUsed, laps: r.laps.map((q) => q.time) }
  out.mc = (({ mean, sd, p5, p95, drivers }) => ({ mean, sd, p5, p95, drivers }))(E.race.monteCarlo(v, tr, w, 'soft', 6, 11, { lift: .05, drag: .04 })); out.plans = E.race.planStrategies(v, tr, w, c.laps, 21).slice(0, 4).map((p) => ({ start: p.start, stops: p.stops, total: p.total })) }
{ const sp = { n: 4, cats: [3, 5] }, goal = (p) => [p.x.reduce((a, x, i) => a + (x - .2 - .15 * i) ** 2, 0) + .1 * Math.abs((p.c[0] ?? 0) - 1) + .05 * Math.abs((p.c[1] ?? 0) - 3), p.x[0] + .2 * p.x[1]]; out.opt = {}
  const start = { x: [.5, .5, .5, .5], c: [0, 0] }, mk = { grid: () => E.opt.gridSearch({ n: 2, cats: [] }, 5), latin: () => E.opt.latin(sp, 40, 3), cma: () => E.opt.cmaes({ n: 4, cats: [] }, start.x, 240, 5), de: () => E.opt.evolution(sp, start, 320, 9), nsga: () => E.opt.nsga2(sp, start, 320, 13) }
  for (const [k, f] of Object.entries(mk)) { const o = f(), all = []; let guard = 0; while (!o.done() && guard++ < 60) { const q = o.ask(); if (!q.length) break; const s = q.map(goal); all.push(...q.map((p, i) => ({ p, s: s[i] }))); o.tell(s) } const b = all.reduce((a, q) => (q.s[0] < a.s[0] ? q : a)); out.opt[k] = { n: all.length, best: b.s[0], x: b.p.x, last: all[all.length - 1].p.x } } }
out.road = {}; for (const id of ['monaco', 'spa', 'suzuka']) { const f = file(id), P = new E.Path(f), R = E.roadOf(P, E.lookOf(id)), s = (a) => Array.from({ length: 24 }, (_, i) => a[Math.floor((i + .5) / 24 * a.length)]); out.road[id] = { n: P.n, x: s(P.x), y: s(P.y), h: s(P.h), hw: s(P.hw), bank: s(P.bank), extL: s(R.ext[0]), extR: s(R.ext[1]), kerbL: s(R.kerb[0]), gravelR: s(R.gravel[1]) } }
out.drive = {}; for (const id of ['albert-park', 'monaco', 'spa']) { const f = file(id), w = wx(f), rho = V.airDensity(w), v = V.buildVehicle(base, rho), P = new E.Path(f), road = E.roadOf(P, E.lookOf(id)), lp = L.simulateLap(v, T(f), { mode: 'qualifying', compound: 'soft', fuel: 5, cond: w, detail: true }), c = new E.drive.DriveCar(road, E.drive.driveSpec(v, rho, f, CI.CIRCUIT[id], CI.traitsOf(id), w, 'soft', lp), E.drive.HELP_ALL, f.sectors); c.roll(); let t = 0; const at = []; while (c.last === null && t < 200) { c.step(1 / 60, E.drive.autopilot(c, lp, .96)); t += 1 / 60; if (at.length < 8 && t >= (at.length + 1) * 5) at.push([c.s, c.u, c.l, c.gear]) } out.drive[id] = { last: c.last, best: c.best, sim: lp.time, socMJ: c.soc / 1e6, at } }
{ const y = Float64Array.from({ length: 512 }, (_, i) => Math.sin(i * .3) + .5 * Math.sin(i * .05)); out.wavelet = Array.from(E.wav.scalogram(y, .01, [1, 2, 4, 8], 16)).map((r) => Array.from(r)) }
out.partOfNode = E.parts.PART_OF_NODE; out.partCount = E.parts.PARTS.length
writeFileSync(join(OUT, 'expected.json'), JSON.stringify(out)); console.log(`expected.json: ${Object.keys(out).length} groups, ${(JSON.stringify(out).length / 1024).toFixed(0)} KB`)
