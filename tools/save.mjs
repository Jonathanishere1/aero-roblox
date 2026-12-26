/** Writes one packed asset: a line of JSON, then the bytes compressed with zstd as base64, cut into pieces that fit in a Roblox text value. */
import { mkdirSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { constants, zstdCompressSync } from 'node:zlib'
const OUT = resolve(import.meta.dirname, '../src/assets')
export function save(name, head, raw) {
  mkdirSync(OUT, { recursive: true }); for (const f of readdirSync(OUT)) if (f === `${name}.txt` || f.startsWith(`${name}~`)) rmSync(join(OUT, f))
  const z = zstdCompressSync(raw, { params: { [constants.ZSTD_c_compressionLevel]: 19 } }), text = JSON.stringify({ ...head, size: raw.length }) + '\n' + z.toString('base64'); const n = Math.ceil(text.length / 190000)
  for (let i = 0; i < n; i++) writeFileSync(join(OUT, i ? `${name}~${i + 1}.txt` : `${name}.txt`), text.slice(i * 190000, (i + 1) * 190000)); return text.length
}
