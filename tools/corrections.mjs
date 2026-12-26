/**
 * Where the Roblox version is more up to date than AERO. The translator, the data writer and the comparison test all read this file, so
 * the translated engine is still checked against the original code running on the same corrected input. The aero folder is not changed.
 */
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

/** Rewrites of the TypeScript before it is translated or run. Each must match exactly once. */
export const REWRITE = {
  // the Mercedes nose holds the wing by the second element, as on the Aston Martin: the first flap cannot move
  'src/engine/aero.ts': [["(ref.team === 'aston' ? 0 : ACTIVE.fw1)", "(ref.team === 'aston' || ref.team === 'mercedes' ? 0 : ACTIVE.fw1)"]],
}
/** Rewrites for the translation only: text and sizes shown on screen, which describe the new models in tools/cars. */
export const SHOWN = {
  // the app carries no casino names; tools/textures.mjs paints the same replacements
  'src/data/teams.ts': [["airbox: s('Allwyn', 'geo', '#ffffff')", "airbox: s('McLaren', 'geo', '#ffffff')"], ["accent: '#64c4ff', body: '#0a2fbf'", "accent: '#64c4ff', body: '#1a78d2'"], ["s('Hard Rock', 'serif', '#ffffff')", "s('Ford', 'heavy', '#ffffff')"], ["s('MGM', 'serif', '#ffffff')", "s('HAAS', 'wide', '#ffffff')"]],
  'src/data/describe.ts': [
    ["['Tip height', mm(g.tip_z)])", "['Tip height', mm(g.tip_z)], ['Reach ahead of the axle', mm(-g.tip_x)])"],
    ["g.moves === 'both' || t !== 'aston' ? 'both' : 'last only'", "t !== 'aston' && t !== 'mercedes' ? 'both' : 'last only'"],
    ["['Board slats', `${g.slats}`], ['Board height', mm(g.board_h)]", "['Floor board', `${g.board_style}`]"],
    ["['Winglets', `${g.wlets} a side`])", "['Winglets', `${g.wlets} a side`], ['Mousehole', g.mouse > 0 ? 'yes' : 'no'])"],
    ["g.pylon === 'swan' ? 'swan neck' : 'upright'", "g.pylon === 'swan' ? 'swan neck' : 'from below'"],
    ["['Fin area', `${g.derived.finArea.toFixed(2)} m²`])", "['Fin area', `${g.derived.finArea.toFixed(2)} m²`], ['Steps in the spine', `${g.steps.length}`])"],
    ["rel(g.slots, f.slots, 'more edge slots', 'fewer edge slots'), rel(g.board_h, f.board_h, 'a taller board', 'a lower board')", "rel(g.slots, f.slots, 'more edge slots', 'fewer edge slots')"],
    ["Wheel design is an AERO assumption and does not change performance.", "The design follows photographs of the car and does not change performance."],
  ],
}
/** Changes to the Luau text after translation: these modules pass through src/shared/data/Real.luau, and the facts read the new shapes. */
export const AFTER = {
  'data/Parts': (s) => wrap(s, 'parts'),
  'data/Sources': (s) => wrap(s, 'sources'),
  'data/Describe': (s) => { const n = once(once(once(s, 'require(script.Parent.Geometry)', 'require(script.Parent.Shape)'), 'require(script.Parent.Metrics)', 'require(script.Parent.Sizes)'), '{ "Floor board", "" .. JS.str(g.board_style) }', '{ "Floor board", require(script.Parent.Real).board(g.board_style) }'); return n },
}
const once = (s, a, b) => { if (s.split(a).length !== 2) throw new Error(`not found once: ${a}`); return s.replace(a, () => b) }
const wrap = (s, f) => { const i = s.lastIndexOf('\nreturn {'); if (i < 0) throw new Error('no return'); return s.slice(0, i) + `\nreturn require(script.Parent.Real).${f}({` + s.slice(i + 9).replace(/\}\s*$/, '})\n') }
/** Suspension layouts as published: they set anti-dive and the roll stiffness split in the vehicle model. */
export function fixGeometry(geo, root) {
  const shape = JSON.parse(readFileSync(join(root, 'tools/cars/data/shape.json'), 'utf8'))
  for (const t of Object.keys(geo)) for (const c of ['front_suspension', 'rear_suspension']) geo[t][c] = shape[t][c]
  return geo
}
