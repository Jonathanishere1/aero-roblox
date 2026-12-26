/**
 * Paints the liveries, tyre markings and the steering wheel face with AERO's own painter in headless Chrome and packs them for Roblox.
 * A livery sheet of 4096 x 3072 is cut into sixteen tiles of 1024 x 768 for the car close up (<team>_paint0 to 15), and a half-size sheet
 * into four for the ghost (<team>_pfar0 to 3).
 * Colours are reduced to at most 256 per tile; the reader looks them up again. Near-black areas are raised to what a photograph shows,
 * since Roblox adds no light of its own to them, and no colour is left completely pure.
 *
 *   node tools/textures.mjs [team…] [--sheet]     --sheet also writes PNG previews to build/shots
 */
import { createRequire } from 'node:module'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { constants, zstdCompressSync } from 'node:zlib'
const ROOT = resolve(import.meta.dirname, '..'), AERO = resolve(ROOT, '../aero'), OUT = join(ROOT, 'src/assets'), req = createRequire(join(AERO, 'package.json'))
const home = ['noonmark', 'comparc', 'kinbridge', 'sciolyarc'].map((d) => resolve(ROOT, '..', d)).find((d) => existsSync(join(d, 'node_modules/esbuild'))), esbuild = createRequire(join(home, 'package.json'))('esbuild'), { chromium } = req('playwright-core')
// The app carries no casino names: two of the original's partners run them.
const plain = (s) => { for (const [a, b] of [["s('Hard Rock', 'serif', '#ffffff')", "s('Ford', 'heavy', '#ffffff')"], ["s('MGM', 'serif', '#ffffff')", "s('HAAS', 'wide', '#ffffff')"]]) { if (s.split(a).length !== 2) throw new Error(`teams.ts no longer holds ${a}`); s = s.replace(a, b) } return s }
const marks = { name: 'marks', setup: (b) => { b.onLoad({ filter: /data\/teams\.ts$/ }, (q) => ({ contents: plain(readFileSync(q.path, 'utf8')), loader: 'ts' })); } }
const js = (await esbuild.build({ plugins: [marks], stdin: { contents: `import { liveryTexture, tyreTexture, wheelPanelTexture } from '@/three/livery'; import { TEAM_IDS } from '@/data/types'; window.K = { liveryTexture, tyreTexture, wheelPanelTexture, TEAM_IDS }`, resolveDir: AERO, loader: 'ts' }, bundle: true, write: false, format: 'iife', alias: { '@': join(AERO, 'src') }, define: { 'import.meta.env.BASE_URL': '"/"' }, logLevel: 'error' })).outputFiles[0].text
const face = (w) => { const p = ['@fontsource/barlow-condensed', '@fontsource-variable/barlow-condensed'].map((k) => join(AERO, `node_modules/${k}/files/barlow-condensed-latin-${w}-normal.woff2`)).find(existsSync); if (!p) throw new Error(`Barlow Condensed ${w} is missing`); return `@font-face{font-family:'Barlow Condensed';font-weight:${w};src:url(data:font/woff2;base64,${readFileSync(p).toString('base64')})}` }
const b = await chromium.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true })
try {
  const page = await b.newPage(); await page.setContent(`<style>${face(600)}${face(700)}</style><p style="font:600 20px 'Barlow Condensed'">a</p><p style="font:700 20px 'Barlow Condensed'">a</p>`); await page.evaluate(() => document.fonts.ready); await page.addScriptTag({ content: js }); await page.addScriptTag({ content: readFileSync(join(import.meta.dirname, 'livery.js'), 'utf8') })
  const named = process.argv.slice(2).filter((q) => !q.startsWith('--')), ids = (await page.evaluate(() => window.K.TEAM_IDS)).filter((t) => !named.length || named.includes(t)), sheet = process.argv.includes('--sheet'); mkdirSync(OUT, { recursive: true }); mkdirSync(join(ROOT, 'build/shots'), { recursive: true })
  /** pixels of a canvas region, resized */
  const grab = async (make, W, H, tiles) => Buffer.from(await page.evaluate(({ make, W, H, tiles }) => { const src = eval(make).image, cv = document.createElement('canvas'); cv.width = W; cv.height = H; const g = cv.getContext('2d', { willReadFrequently: true }); g.imageSmoothingQuality = 'high'; g.drawImage(src, 0, 0, W, H); let s = ''; for (const [x, y, w, h] of tiles) { const d = g.getImageData(x, y, w, h).data; for (let i = 0; i < d.length; i += 24576) s += String.fromCharCode(...d.subarray(i, i + 24576)) } return btoa(s) }, { make, W, H, tiles }), 'base64')
  /** at most 256 colours by repeated halving of the widest box */
  const photo = (c) => { const m = (c[0] + c[1] + c[2]) / 3; if (Math.max(...c) < 60 && Math.max(...c) - Math.min(...c) < 7) c = [m, m, m] /* rounding must not tint black */; const top = Math.max(...c) / 255, up = 34 * (1 - Math.min(1, top / .42)) ** 2; return c.map((v) => Math.round(Math.max(v, top * 255 * .085) + up)) }
  const palette = (px) => {
    const count = new Map(); for (let i = 0; i < px.length; i += 4) { const k = (px[i] >> 2) << 12 | (px[i + 1] >> 2) << 6 | px[i + 2] >> 2; count.set(k, (count.get(k) ?? 0) + 1) }
    let boxes = [[...count].map(([k, n]) => [k >> 12 & 63, k >> 6 & 63, k & 63, n, k])]
    const spread = (q) => { let best = [0, 0]; for (let c = 0; c < 3; c++) { let lo = 64, hi = -1; for (const e of q) { lo = Math.min(lo, e[c]); hi = Math.max(hi, e[c]) } if (hi - lo > best[0]) best = [hi - lo, c] } return best }
    while (boxes.length < 256) { let at = -1, top = 0, axis = 0; boxes.forEach((q, i) => { if (q.length < 2) return; const [r, c] = spread(q), s = r * Math.log(2 + q.reduce((a, e) => a + e[3], 0)); if (s > top) { top = s; at = i; axis = c } }); if (at < 0) break; const q = boxes[at].sort((a, c) => a[axis] - c[axis]), half = q.reduce((a, e) => a + e[3], 0) / 2; let n = 0, k = 0; while (k < q.length - 1 && n + q[k][3] <= half) n += q[k++][3]; k = Math.max(1, k); boxes.splice(at, 1, q.slice(0, k), q.slice(k)) }
    const pal = Buffer.alloc(768), look = new Map(); boxes.forEach((q, i) => { const n = q.reduce((a, e) => a + e[3], 0); photo([0, 1, 2].map((c) => q.reduce((a, e) => a + e[c] * e[3], 0) / n * 255 / 63)).forEach((v, c) => { pal[i * 3 + c] = v }); for (const e of q) look.set(e[4], i) })
    const idx = Buffer.alloc(px.length / 4); for (let i = 0; i < idx.length; i++) idx[i] = look.get((px[i * 4] >> 2) << 12 | (px[i * 4 + 1] >> 2) << 6 | px[i * 4 + 2] >> 2); return Buffer.concat([pal, idx])
  }
  let total = 0; const save = (name, w, h, px) => { const raw = palette(px), z = zstdCompressSync(raw, { params: { [constants.ZSTD_c_compressionLevel]: 19 } }), text = JSON.stringify({ w, h, size: raw.length }) + '\n' + z.toString('base64'); if (text.length > 190000) throw new Error(`${name} is ${text.length} characters`); writeFileSync(join(OUT, `${name}.txt`), text); total += text.length }
  const T = [[0, 0, 1024, 768], [1024, 0, 1024, 768], [0, 768, 1024, 768], [1024, 768, 1024, 768]]
  /** the livery sheet at a given width; the page keeps the last one */
  const skin = (id) => readFileSync(join(ROOT, `build/cars/top_${id}.bin`)).toString('base64'), log = {}
  await page.evaluate(() => { window.paint = (id, w) => (window.S?.[0] === `${id}${w}` ? window.S : (window.S = [`${id}${w}`, window.LIVERY.sheet(id, w, Uint8Array.from(atob(window.H[id]), (c) => c.charCodeAt(0)))]))[1] }); await page.evaluate((h) => { window.H = h }, Object.fromEntries(ids.map((id) => [id, skin(id)])))
  for (const id of process.argv.includes('--small') ? [] : ids) { // --small: only the tyres and the steering wheel
    const n = 1024 * 768 * 4, sheetOf = `window.paint('${id}', 4096)`
    for (let r = 0; r < 4; r++) { const px = await grab(sheetOf, 4096, 3072, [0, 1, 2, 3].map((k) => [k * 1024, r * 768, 1024, 768])); for (let k = 0; k < 4; k++) save(`${id}_paint${r * 4 + k}`, 1024, 768, px.subarray(k * n, k * n + n)) }
    log[id] = await page.evaluate((id) => window.paint(id, 4096).log, id); writeFileSync(join(ROOT, `build/shots/names_${id}.json`), JSON.stringify(log[id]))
    const px = await grab(sheetOf, 2048, 1536, T); for (let k = 0; k < 4; k++) save(`${id}_pfar${k}`, 1024, 768, px.subarray(k * n, k * n + n))
  }
  for (const [k, c, l] of [['soft', '#e3241c', 'SOFT'], ['medium', '#f2c511', 'MEDIUM'], ['hard', '#e9e9e6', 'HARD'], ['intermediate', '#37a447', 'INTER'], ['wet', '#2a6fd6', 'WET']]) save(`tyre_${k}`, 1024, 512, await grab(`window.K.tyreTexture('${c}', '${l}')`, 4096, 128, [0, 1, 2, 3].map((q) => [q * 1024, 0, 1024, 128])))
  save('wheel_face', 1024, 768, await grab('window.K.wheelPanelTexture()', 1024, 768, [[0, 0, 1024, 768]]))
  if (sheet) { await page.setViewportSize({ width: 1024, height: 768 }); for (const id of ids) { await page.evaluate((id) => { const c = window.paint(id, 2048).image; document.body.innerHTML = ''; document.body.style.margin = 0; c.style.width = '1024px'; document.body.append(c) }, id); await page.screenshot({ path: join(ROOT, `build/shots/livery_${id}.png`) }) } }
  console.log(`${process.argv.includes('--small') ? 6 : ids.length * 20 + 6} images, ${(total / 1024).toFixed(0)} KB of text`)
} finally { await b.close() }
