/**
 * Writes AERO's data files as Luau modules: car geometry, measured model sizes, the calendar with circuit traits, track outlines and the
 * 25 circuit files. Circuit files stay as JSON text and are read when a circuit is opened.
 *
 *   node tools/data.mjs
 */
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { fixGeometry } from './corrections.mjs'
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..'), AERO = resolve(ROOT, '../aero'), OUT = join(ROOT, 'src/shared')
const json = (p) => JSON.parse(readFileSync(join(AERO, p), 'utf8')), WORDS = new Set(['and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'if', 'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then', 'true', 'until', 'while'])
const lua = (v) => (v === null ? 'nil' : Array.isArray(v) ? `{${v.map((q) => { if (q === null) throw new Error('null inside a list'); return lua(q) }).join(',')}}` : typeof v === 'object' ? `{${Object.entries(v).filter(([, q]) => q !== null).map(([k, q]) => `${/^[A-Za-z_]\w*$/.test(k) && !WORDS.has(k) ? k : `[${JSON.stringify(k)}]`}=${lua(q)}`).join(',')}}` : typeof v === 'string' ? JSON.stringify(v) : String(v))
const put = (p, from, body) => { const f = join(OUT, p); mkdirSync(dirname(f), { recursive: true }); writeFileSync(f, `--!nocheck\n--!nolint\n-- Made from aero/${from} by tools/data.mjs. Do not edit.\nreturn ${body}\n`) }

put('data/Geometry.luau', 'src/data/geometry.json (suspension layouts from tools/cars)', lua(fixGeometry(json('src/data/geometry.json'), ROOT)))
// the shapes and measured sizes of the models drawn in this version, for the facts shown beside each part
const own = (p) => JSON.parse(readFileSync(join(ROOT, 'tools/cars/data', p), 'utf8')), brief = (m) => Object.fromEntries(Object.entries(m).map(([t, c]) => [t, Object.fromEntries(Object.entries(c).map(([k, v]) => [k, { parts: Object.fromEntries(Object.entries(v.parts ?? {}).map(([n, q]) => [n, { wet: q.wet }])) }]))]))
put('data/Shape.luau', '../aero-roblox/tools/cars/data/shape.json', lua(own('shape.json')))
put('data/Sizes.luau', '../aero-roblox/tools/cars/data/sizes.json', lua(brief(own('sizes.json'))))
put('data/Metrics.luau', 'src/data/modelMetrics.json', lua(json('src/data/modelMetrics.json')))
put('data/Outlines.luau', 'src/data/outlines.json', lua(json('src/data/outlines.json')))
const events = json('tools/circuits/source/events_2026.json'), traits = json('tools/circuits/source/traits.json'); delete traits._note
// The calendar in AERO holds the laps that were run. Two races were shortened on the day, so the scheduled distance is put back and the
// shortened one kept as `ran`. Montreal: 70 laps on the Formula 1 circuit page. Sepang: 56, the fewest laps that pass 305 km.
for (const [id, laps] of [['montreal', 70], ['sepang', 56]]) { const e = events.find((q) => q.id === id); if (e.laps !== laps) { e.ran = e.laps; e.laps = laps } }
for (const e of events) if (Math.floor((e.id === 'monaco' ? 260 : 305) / e.km) + 1 !== e.laps) throw new Error(`${e.id}: ${e.laps} laps do not fit the race distance rule`)
put('data/Calendar.luau', 'tools/circuits/source', `{events=${lua(events)},traits=${lua(traits)}}`)
let total = 0
for (const e of events) { const t = readFileSync(join(AERO, `public/circuits/${e.id}.json`), 'utf8'); const s = JSON.stringify(JSON.parse(t)); if (s.includes(']==]') || s.length > 199000) throw new Error(e.id); total += s.length; put(`circuits/${e.id}.luau`, `public/circuits/${e.id}.json`, `[==[${s}]==]`) }
console.log(`${events.length} circuits, ${(total / 1024).toFixed(0)} KB`)
