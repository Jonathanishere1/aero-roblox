import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
const AERO = resolve(import.meta.dirname, '../../aero'), req = createRequire(join(AERO, 'package.json'))
const { NodeIO } = await import(req.resolve('@gltf-transform/core')), { ALL_EXTENSIONS } = await import(req.resolve('@gltf-transform/extensions')), { MeshoptDecoder } = await import(req.resolve('meshoptimizer'))
await MeshoptDecoder.ready; const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder })
for (const f of process.argv.slice(2)) { const d = await io.read(join(AERO, 'public/models', f)); console.log('==', f, 'textures', d.getRoot().listTextures().length)
  for (const n of d.getRoot().listNodes()) { const m = n.getMesh(); if (!m) continue; let bb = [1e9, 1e9, 1e9, -1e9, -1e9, -1e9]; const parts = m.listPrimitives().map((p) => { const a = p.getAttribute('POSITION'), v = []; const M = n.getWorldMatrix(); for (let i = 0; i < a.getCount(); i += 7) { a.getElement(i, v); for (let k = 0; k < 3; k++) { const q = M[k] * v[0] + M[4 + k] * v[1] + M[8 + k] * v[2] + M[12 + k]; bb[k] = Math.min(bb[k], q); bb[k + 3] = Math.max(bb[k + 3], q) } } return `${p.getMaterial()?.getName()}:${(p.getIndices()?.getCount() ?? a.getCount()) / 3}${p.listSemantics().filter((s) => !/POSITION|NORMAL/.test(s)).length ? '+' + p.listSemantics().filter((s) => !/POSITION|NORMAL/.test(s)) : ''}` }); console.log(n.getName().padEnd(18), parts.join(' '), '|', bb.map((q) => q.toFixed(2)).join(' ')) } }
