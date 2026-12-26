/**
 * Packs AERO's two stored airflow fields (corner mode and straight mode) for Roblox. Usage: node tools/flow.mjs
 * Each value becomes one byte. Half of the tunnel is kept, because the stored car is symmetric. Order in the file, for every cell
 * x fastest, then y from the middle outwards, then z upwards, each row stored as differences:
 *   u, v, w (share of wind speed), pressure coefficient, turbulence (0.5 = 255), solid (0 or 1).
 * Cells inside the car that touch air carry the average of that air, so that colours on the bodywork do not fade to nothing.
 */
import { readFileSync } from 'node:fs'
import { save } from './save.mjs'
const CODE = [[108, 106], [128, 124], [128, 124], [136, 95]] // byte = first + second * value
for (const mode of ['corner', 'straight']) {
  const f = readFileSync(new URL(`../../aero/public/flow/baseline_${mode}.bin`, import.meta.url)), hl = f.readUInt32LE(0), H = JSON.parse(f.subarray(4, 4 + hl).toString()), g = H.grid, nx = g.nx, ny = g.ny / 2, nz = g.nz, n = nx * ny * nz, at = 4 + hl
  const v = CODE.map((_, c) => Float32Array.from({ length: n }, (_, i) => f.readInt16LE(at + (c * n + i) * 2) / (c === 3 ? 4096 : 8192))), k = f.subarray(at + n * 8, at + n * 9), solid = f.subarray(at + n * 9, at + n * 10), near = [1, -1, nx, -nx, nx * ny, -nx * ny]
  let touch = 0
  for (let i = nx * ny; i < n - nx * ny; i++) if (solid[i]) { let m = 0; const t = [0, 0, 0, 0]; for (const o of near) if (!solid[i + o]) { for (let c = 0; c < 4; c++) t[c] += v[c][i + o]; m++ } if (m) { touch++; for (let c = 0; c < 4; c++) v[c][i] = t[c] / m } else for (let c = 0; c < 4; c++) v[c][i] = 0 }
  const raw = Buffer.alloc(n * 6); let o = 0
  const put = (at) => { for (let r = 0; r < n; r += nx) { let p = 0; for (let i = 0; i < nx; i++) { const b = at(r + i); raw[o++] = (b - p) & 255; p = b } } }
  CODE.forEach(([a, s], c) => put((i) => Math.max(0, Math.min(255, Math.round(a + s * v[c][i]))))); put((i) => k[i]); put((i) => solid[i])
  console.log(mode, `${n} cells, ${touch} at the surface,`, (save(`flow_${mode}`, { nx, ny, nz, dx: g.dx, x0: g.x0, code: CODE }, raw) / 1e6).toFixed(2), 'MB')
}
