// Quantise and meshopt-compress the exported GLBs, then write a manifest. usage: node tools/cars/optimize.mjs [name filter]
// With a filter only matching files are rebuilt and the manifest keeps the rest. Reads build/cars, writes build/cars/web and the measured sizes.
import { createRequire } from 'node:module'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { readdirSync, mkdirSync, statSync, writeFileSync, readFileSync } from 'node:fs'
const ROOT = resolve(import.meta.dirname, '../..'), req = createRequire(join(ROOT, '../aero/package.json')), load = (m) => import(pathToFileURL(req.resolve(m)).href)
const [{ NodeIO }, { ALL_EXTENSIONS }, { dedup, prune, weld, meshopt }, { MeshoptEncoder, MeshoptDecoder }] = await Promise.all(['@gltf-transform/core', '@gltf-transform/extensions', '@gltf-transform/functions', 'meshoptimizer'].map(load))
const SRC = join(ROOT, 'build/cars'), OUT = join(SRC, 'web'), SIZES = join(import.meta.dirname, 'data/sizes.json'); mkdirSync(join(import.meta.dirname, 'data'), { recursive: true })
mkdirSync(OUT, { recursive: true })
await MeshoptEncoder.ready
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.encoder': MeshoptEncoder, 'meshopt.decoder': MeshoptDecoder })
const only = process.argv[2]
const old = (() => { try { return JSON.parse(readFileSync(`${OUT}/manifest.json`, 'utf8')).files } catch { return {} } })()
const files = only ? old : {}
let a = 0, b = 0
for (const f of readdirSync(SRC).filter((f) => f.endsWith('.glb') && (!only || new RegExp(only).test(f))).sort()) {
  const doc = await io.read(`${SRC}/${f}`)
  // position precision matters more than size here: 16 bit positions, 10 bit normals, 8 bit occlusion
  await doc.transform(dedup(), prune(), weld(), meshopt({ encoder: MeshoptEncoder, level: 'medium', quantizePosition: 16, quantizeNormal: 10, quantizeColor: 8 }))
  await io.write(`${OUT}/${f}`, doc)
  const nodes = doc.getRoot().listNodes().filter((n) => n.getMesh())
  const tris = nodes.reduce((s, n) => s + n.getMesh().listPrimitives().reduce((q, p) => q + (p.getIndices()?.getCount() ?? 0) / 3, 0), 0)
  const size = statSync(`${OUT}/${f}`).size
  a += statSync(`${SRC}/${f}`).size; b += size
  files[f.replace('.glb', '')] = { bytes: size, tris, nodes: nodes.map((n) => n.getName()) }
}
const metrics = only ? JSON.parse(readFileSync(SIZES, 'utf8')) : {}
for (const f of readdirSync(SRC).filter((f) => f.startsWith('metrics_'))) Object.assign(metrics, JSON.parse(readFileSync(`${SRC}/${f}`, 'utf8')))
writeFileSync(`${OUT}/manifest.json`, JSON.stringify({ version: 1, files }))
writeFileSync(SIZES, JSON.stringify(metrics))
console.log(`${Object.keys(files).length} files, ${(a / 1e6).toFixed(1)} MB -> ${(b / 1e6).toFixed(1)} MB`)
