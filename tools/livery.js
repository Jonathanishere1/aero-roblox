/**
 * Paints the eleven 2026 liveries. Runs in the page that tools/textures.mjs opens.
 *
 * The colour fields and the places of the names were read by eye, on a metre grid, from side-on photographs of the cars at the 2026
 * Austrian Grand Prix (Wikimedia Commons, "FIA F1 Austria 2026"), good to about 2 cm. No picture is copied: every shape is drawn here
 * and every partner name is typeset in a common face, never traced from its logo. Emblems are left out. Names of tobacco, alcohol and
 * betting companies that the real cars carry are left off, so some places stay empty. Every car carries the number 26.
 *
 * The sheet holds a left side, a right side (both x by height) and a view from above (x by width), in car metres.
 */
window.LIVERY = (() => {
  const X0 = -1.35, X1 = 4.25, ZH = 1.05, YH = 1, LEN = X1 - X0, FW = .62 // the front wing is painted 0.62 m higher, in empty space
  const C = 'carbon', FLAT = [10, 10, 11]
  const FACE = {
    sans: ['"Helvetica Neue", Arial, sans-serif', 0, 700], geo: ['"Avenir Next", "Century Gothic", sans-serif', -.01, 700], cond: ['"Barlow Condensed", "Arial Narrow", sans-serif', .02, 700],
    wide: ['"Eurostile", "Avenir Next", Verdana, sans-serif', .07, 800], serif: ['Baskerville, "Times New Roman", serif', .04, 600], didot: ['Didot, "Bodoni 72", serif', 0, 700], slab: ['Rockwell, "Courier New", serif', .03, 700],
    human: ['"Gill Sans", "Trebuchet MS", sans-serif', 0, 600], heavy: ['"Arial Black", "Helvetica Neue", sans-serif', -.03, 900], light: ['"Avenir Next", sans-serif', .01, 500], script: ['"Snell Roundhand", cursive', 0, 700], round: ['"Arial Rounded MT Bold", "Avenir Next", sans-serif', 0, 400],
  }
  const box = (a, b, c, d) => [[a, c], [b, c], [b, d], [a, d]]
  const HALO = [[.66, .66], [.95, .725], [1.6, .745], [1.735, .70], [1.735, 1.05], [.66, 1.05]], MIRROR = box(-.32, -.10, .60, .75), INLET = [[1.66, .70], [1.735, .70], [1.735, 1.05], [1.66, 1.05]]
  const twill = (g) => {
    const cv = document.createElement('canvas'); cv.width = cv.height = 8; const h = cv.getContext('2d')
    // bare carbon: strips 2.7 mm wide, over two and under two, on whole pixels so that the picture still packs small
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const v = weave(x, y); h.fillStyle = `rgb(${v},${v},${v})`; h.fillRect(x, y, 1, 1) }
    return g.createPattern(cv, 'repeat')
  }
  const weave = (x, y) => (((x >> 1) + (y >> 1)) % 4 < 2 ? [28, 20][x & 1] : [8, 0][y & 1])

  /** plain: carbon as one flat colour and no names, for carrying the sides over to the view from above */
  function pen(g, W, y0, side, plain, log) {
    const k = W / LEN, X = (x) => (side === 'R' ? X1 - x : x - X0) * k, Y = (v) => y0 + (side === 'T' ? YH - v : ZH - v) * k, u = side === 'R' ? -1 : 1, cloth = plain ? `rgb(${FLAT})` : twill(g)
    const ink = (c) => (c === C ? cloth : c), path = (p) => { g.beginPath(); p.forEach(([a, b], i) => (i ? g.lineTo(X(a), Y(b)) : g.moveTo(X(a), Y(b)))) }
    const p = {
      side, u, top: side === 'T',
      poly(c, q) { g.fillStyle = ink(c); path(q); g.closePath(); g.fill() },
      /** the same on both halves of the view from above */
      both(c, q) { p.poly(c, q); p.poly(c, q.map(([a, b]) => [a, -b])) },
      line(c, q, w) { g.strokeStyle = ink(c); g.lineWidth = Math.max(w * k, .8); g.lineJoin = 'round'; path(q); g.stroke() },
      /** a stripe between two edges given over the same stations */
      band(c, q) { p.poly(c, [...q.map(([x, a]) => [x, a]), ...q.map(([x, , b]) => [x, b]).reverse()]) },
      fade(c0, c1, a, b, q) { const f = g.createLinearGradient(X(a), 0, X(b), 0); f.addColorStop(0, c0); f.addColorStop(1, c1); g.fillStyle = f; path(q); g.closePath(); g.fill() },
      dot(c, x, z, r) { g.fillStyle = c; g.beginPath(); g.arc(X(x), Y(z), Math.max(r * k, .7), 0, 7); g.fill() },
      /** middle, cap height and greatest width in metres; rot in degrees, positive when the name falls towards the rear; o: i italic, line colour round the letters */
      text(t, f, c, x, z, h, w, rot = 0, o = {}) {
        if (plain) return
        const [fam, tr, wt] = FACE[f], px = h * k / .72; g.save(); g.translate(X(x), Y(z)); g.rotate((side === 'T' ? rot : rot * u) * Math.PI / 180)
        g.font = `${o.i ? 'italic ' : ''}${o.wt ?? wt} ${px}px ${fam}`; g.letterSpacing = `${tr * px}px`; g.textAlign = 'center'; g.textBaseline = 'alphabetic'
        const m = g.measureText(t).width, q = Math.min(1, w * k / m); g.scale(q, q); log?.push({ side, t, x, z, h: h * q, w: m * q / k, rot })
        if (o.line) { g.strokeStyle = o.line; g.lineWidth = px * .16; g.lineJoin = 'round'; g.strokeText(t, 0, h * k / 2) }
        g.fillStyle = c; g.fillText(t, 0, h * k / 2); g.restore()
      },
    }
    return p
  }
  const W = '#ffffff', K = '#0c0d10'
  /** the race number on the cover and the name of the car on the tail plate */
  const number = (p, c, x = 2.98, z = .80, h = .118, o = {}) => p.text('26', 'heavy', c, x, z, h, .26, 0, { i: true, ...o })
  /** names on the nose, read from the front of the car: [name, face, colour, x, height, width] */
  const nose = (p, list) => list.forEach(([t, f, c, x, h, w, o]) => p.text(t, f, c, x, 0, h, w, 90, o))
  const wingTop = (p, main, flaps, rear, tips = flaps) => { p.both(main, box(X0, -.86, .16, 1)); p.both(flaps, box(-.86, -.42, .16, 1)); p.both(tips, box(X0, -.42, .645, 1)); p.poly(rear, box(3.45, X1, -1, 1)) }

  const CAR = {
    ferrari(p) {
      const red = '#c6060b', white = '#f1f0ec'
      if (p.top) {
        p.poly(red, box(X0, .95, -.6, .6)); wingTop(p, C, C, C)
        nose(p, [['CEVA', 'wide', W, -1.10, .026, .15], ['hp', 'geo', W, -.98, .040, .1, { i: true }], ['IBM', 'slab', W, -.87, .030, .14], ['26', 'heavy', W, -.62, .135, .2, { i: true }], ['Shell', 'heavy', '#ffc915', -.36, .036, .16], ['UniCredit', 'sans', W, .28, .034, .20, { i: true }]])
        p.text('hp', 'geo', W, 3.69, 0, .085, .4, 90, { i: true }); return
      }
      p.poly(red, [[-1.35, .17], [-1.15, .205], [-.9, .255], [-.6, .325], [-.3, .42], [.1, .475], [.5, .50], [.97, .505], [1.06, .53], [1.12, .50], [1.2, .45], [1.38, .33], [1.56, .25], [1.83, .20], [2.56, .20], [2.74, .28], [2.88, .38], [2.97, .47], [3.4, .48], [3.45, 1.05], [2.0, 1.05], [1.0, .70], [.1, .62], [-.2, .60], [-1.35, .60]])
      const e = [[.97, .632], [1.3, .634], [1.6, .620], [1.9, .606], [2.22, .606], [2.40, .635], [2.54, .725], [2.68, .855], [2.80, 1.05]]
      p.poly(white, [...e, [.97, 1.05]]); p.line(red, e.map(([x, z], i) => [x - (i > 4 ? .030 : 0), z + (i > 4 ? .006 : .016)]), .008)
      p.poly(C, HALO); p.poly(red, MIRROR); p.poly(C, INLET)
      p.text('UniCredit', 'sans', W, -.60, .354, .038, .28, -13, { i: true }); p.text('RICHARD MILLE', 'sans', W, .44, .558, .026, .42, -3)
      p.text('PUMA', 'sans', W, 1.40, .52, .034, .14, 2); p.text('Shell', 'heavy', '#ffc915', 1.72, .425, .080, .30, 4); p.text('CEVA', 'wide', W, 2.21, .375, .052, .30, 3); p.text('LOGISTICS', 'sans', W, 2.29, .328, .013, .14, 3)
      p.text('IBM', 'slab', '#6b6e73', 1.96, .660, .042, .15, 1); p.text('hp', 'geo', '#0a63c9', 2.36, .835, .135, .26, 0, { i: true }); p.text('UniCredit', 'sans', W, 2.90, .610, .042, .34, 0, { i: true }); number(p, W, 2.97, .80)
      p.text('DXC', 'wide', W, 1.28, .866, .020, .12); p.text('UniCredit', 'sans', W, -.79, .172 + FW, .034, .24, 0, { i: true })
      const flag = (x, z, d, h) => { p.poly('#00853e', box(x, x + d, z, z + h)); p.poly('#f4f4f2', box(x + d, x + 2 * d, z, z + h)); p.poly('#d8121a', box(x + 2 * d, x + 3 * d, z, z + h)) }
      flag(-1.02, .115 + FW, .18, .020); flag(3.60, .855, .165, .012)
      p.text('V-Power', 'heavy', W, 3.86, .765, .048, .30); p.text('Shell', 'heavy', '#ffc915', 3.86, .685, .034, .2); p.text('SF-26', 'cond', W, 3.92, .565, .022, .14)
    },
    mercedes(p) {
      const silver = '#82878d', dark = '#5f656c', teal = '#10c9b9'
      if (p.top) {
        p.fade('#7c8187', '#8f949a', X0, .9, box(X0, .95, -.6, .6)); wingTop(p, C, C, C)
        nose(p, [['PETRONAS', 'sans', K, -1.08, .022, .17], ['INEOS', 'wide', K, -.96, .028, .16], ['UBS', 'serif', K, -.85, .034, .13], ['26', 'heavy', teal, -.62, .135, .2, { i: true }], ['adidas', 'geo', K, -.36, .036, .18], ['AMG', 'heavy', K, .28, .050, .20, { i: true }]])
        p.text('PETRONAS', 'sans', W, 3.69, 0, .070, .86, 90); return
      }
      p.poly(K, box(X0, X1, 0, ZH))
      const s = [[-1.35, .135, .145], [-1.2, .172, .186], [-.8, .297, .315], [-.4, .402, .424], [0, .488, .515], [.3, .528, .562], [.6, .545, .583], [.88, .552, .597]]
      p.poly(silver, [...s.map(([x, , b]) => [x, b]), [.95, .70], [-1.35, .60]]); p.poly('#787e85', [[.22, .515], [.6, .54], [.90, .547], [.93, .42], [.52, .415], [.26, .44]]); p.band(teal, s)
      p.poly(silver, [[1.45, .575], [1.58, .565], [1.78, .48], [2.02, .395], [1.88, .395], [1.72, .415], [1.58, .47]]); p.poly(dark, [[1.70, .505], [1.80, .53], [2.12, .395], [2.02, .395], [1.86, .44]])
      for (const [a, w] of [[2.02, .10], [2.17, .085], [2.30, .065]]) p.poly(silver, [[a, .555], [a + w, .55], [a + w + .20, .372], [a + .16, .376]])
      p.band(teal, [[1.22, .556, .585], [1.40, .47, .56], [1.52, .40, .47], [1.68, .362, .408], [1.95, .348, .388], [2.3, .342, .366], [2.62, .338, .345]])
      p.poly(K, HALO); p.poly(teal, [[.66, .60], [.80, .69], [.98, .905], [.90, .92], [.70, .74]]); p.poly(K, MIRROR); p.poly(teal, box(-.32, -.10, .705, .75))
      p.text('Einhell', 'human', W, -.66, .285, .034, .22, -13); p.text('AMG', 'heavy', K, .60, .505, .030, .26, -2, { i: true }); p.text('Snapdragon', 'geo', W, .60, .385, .028, .28, -1)
      p.text('PETRONAS', 'sans', W, 2.02, .300, .062, .72, 1); p.text('TeamViewer', 'human', W, 1.97, .650, .034, .30, 1); p.text('SOLERA', 'wide', W, 2.33, .735, .030, .30); p.text('Microsoft', 'human', W, 2.13, .865, .044, .32); p.text('AMD', 'heavy', W, 1.55, .650, .026, .12)
      number(p, teal, 2.94, .745, .105); p.text('CrowdStrike', 'human', W, 1.26, .866, .020, .18); p.text('PETRONAS', 'sans', K, 1.12 - 1.26, .728, .010, .07)
      p.text('Microsoft', 'human', W, -.84, .20 + FW, .032, .24); p.text('IWC', 'serif', W, -.69, .32 + FW, .044, .18); p.text('CROWDSTRIKE', 'heavy', W, 3.86, .800, .036, .42, 0, { i: true }); p.text('PETRONAS', 'sans', W, 3.92, .565, .018, .17); p.text('W17', 'cond', teal, 3.92, .53, .020, .1)
    },
    mclaren(p) {
      const orange = '#ff7d00', teal = '#156f7d', purple = '#2b1c66'
      if (p.top) {
        p.poly(orange, box(X0, .95, -.6, .6)); wingTop(p, C, orange, C); p.poly(orange, box(3.84, X1, -1, 1))
        nose(p, [['CISCO', 'geo', K, -1.10, .030, .15], ['mastercard', 'geo', K, -.98, .026, .17], ['OKX', 'wide', K, -.87, .030, .13], ['26', 'heavy', K, -.62, .135, .2, { i: true }], ['Google Gemini', 'geo', K, -.36, .026, .22], ['DELL', 'wide', K, .28, .040, .17]])
        p.text('OKX', 'wide', W, 3.69, 0, .080, .5, 90); return
      }
      p.poly(orange, [[-1.35, .17], [-1.2, .19], [-.9, .265], [-.6, .335], [-.3, .42], [0, .475], [.25, .515], [.95, .545], [1.0, .70], [.1, .62], [-.2, .60], [-1.35, .60]])
      p.poly(purple, [[.22, .505], [.95, .535], [.95, .450], [.55, .445], [.28, .455]])
      p.poly(orange, [[1.14, .585], [1.40, .595], [1.62, .565], [1.66, .53], [1.55, .44], [1.35, .425], [1.20, .47]]) // the front of the pod
      p.poly(orange, [[1.02, .60], [1.42, .612], [1.74, .580], [1.96, .70], [2.16, .87], [1.66, .87], [1.02, .72]]) // below the airbox
      p.poly(teal, [[1.66, .862], [2.22, .862], [2.44, 1.05], [1.66, 1.05]])
      p.poly(orange, [[2.46, .345], [2.98, .87], [3.12, .90], [3.27, .55], [3.1, .47], [2.9, .425]]); p.poly(orange, [[2.13, .205], [2.47, .355], [2.66, .245], [2.55, .19], [2.2, .185]])
      p.poly(C, HALO); p.poly(teal, MIRROR); p.poly(C, INLET)
      p.text('workday', 'geo', K, -.80, .175 + FW, .034, .24); p.text('RICHARD MILLE', 'sans', K, .62, .572, .025, .42, -2); p.text('DP WORLD', 'wide', W, .60, .490, .026, .38, -2)
      p.text('ClubAvolta', 'geo', K, 1.42, .505, .028, .22, 2); p.text('CISCO', 'geo', K, 1.72, .650, .046, .22); p.text('OKX', 'wide', W, 1.77, .420, .062, .28, 4); p.text('mastercard', 'geo', W, 2.10, .340, .040, .30, 3)
      p.text('Gemini', 'light', W, 2.55, .742, .080, .42, 0, { wt: 500 }); p.text('McLaren', 'geo', W, 2.00, .915, .050, .30); p.text('DELL', 'wide', K, 2.97, .610, .044, .18); p.text('Technologies', 'light', K, 2.98, .563, .015, .15)
      number(p, orange, 2.48, .850, .062); p.text('okta', 'geo', W, 1.44, .866, .022, .1, 3); p.text('McLaren', 'geo', W, 1.10 - 1.26, .690, .018, .10)
      p.poly(orange, [[-1.35, .10 + FW], [-.98, .16 + FW], [-.80, .28 + FW], [-.42, .34 + FW], [-.42, .25 + FW], [-.56, .22 + FW], [-.60, .125 + FW], [-1.05, .09 + FW]]); p.text('workday', 'geo', K, -.80, .175 + FW, .034, .24)
      p.poly(orange, [[3.45, .665], [4.25, .665], [4.25, .885], [3.45, .885]]); p.text('Dropbox', 'sans', K, 3.87, .765, .046, .32); p.text('groq', 'geo', W, 3.92, .565, .030, .12)
    },
    redbull(p) {
      const navy = '#101c58', deep = '#0a1138', yellow = '#ffb71b', red = '#e2122e'
      if (p.top) {
        p.poly(navy, box(X0, .95, -.6, .6)); p.poly(yellow, [[X0, -.2], [-.74, -.2], [-.66, -.10], [-.70, 0], [-.66, .10], [-.74, .2], [X0, .2]]); wingTop(p, C, navy, C)
        nose(p, [['Red Bull', 'heavy', red, -.92, .040, .19], ['26', 'heavy', W, -.52, .125, .2, { i: true, line: red }], ['ORACLE', 'wide', W, -.28, .030, .2], ['VISA', 'heavy', W, .20, .036, .15, { i: true }], ['TAG Heuer', 'sans', W, .34, .024, .18]])
        p.text('ORACLE', 'wide', W, 3.69, 0, .070, .7, 90); return
      }
      p.poly(deep, box(X0, 3.45, 0, ZH)); p.poly(navy, [[-1.35, .60], [-1.35, .18], [-.6, .30], [-.2, .42], [.2, .50], [.95, .555], [1.05, .70], [.1, .62], [-.2, .60]]); p.poly(navy, [[1.05, .56], [1.3, .60], [2.3, .54], [3.45, .50], [3.45, 1.05], [1.05, 1.05]])
      p.poly(yellow, [[-1.35, .16], [-1.1, .20], [-.80, .265], [-.62, .33], [-.68, .36], [-.60, .40], [-.70, .42], [-.66, .47], [-.8, .52], [-1.35, .60]]); p.poly(yellow, [[1.66, .735], [1.95, .74], [2.12, .79], [2.06, .85], [2.20, .90], [2.12, .96], [2.24, 1.05], [1.66, 1.05]])
      p.poly(C, [[-1.35, .12], [-.6, .235], [-.3, .33], [.05, .40], [.5, .445], [1.02, .455], [1.22, .42], [1.34, .30], [1.36, 0], [-1.35, .02]])
      p.poly(deep, HALO); p.poly(deep, MIRROR); p.poly(C, INLET)
      p.text('Red Bull', 'heavy', red, -.86, .285, .034, .22, -13); p.text('CARLYLE', 'serif', W, .60, .490, .036, .34, -2); p.text('1Password', 'geo', W, .66, .395, .032, .27, -1); p.text('Mobil 1', 'geo', W, -.80, .188 + FW, .056, .32)
      p.text('ORACLE', 'wide', W, 1.90, .385, .120, .88, 13, { wt: 600 }); p.text('ROKT', 'geo', W, 1.66, .648, .040, .20, 1); p.text('Red Bull', 'heavy', red, 2.62, .235, .074, .38, 3, { line: W }); p.text('Red Bull', 'heavy', red, 2.42, .815, .120, .46, 6, { line: W })
      p.text('Ford', 'script', W, 3.08, .560, .042, .16); number(p, W, 3.00, .720, .086, { line: red }); p.text('VISA', 'heavy', W, 1.34, .866, .022, .1, 0, { i: true }); p.text('VISA', 'heavy', W, 1.10 - 1.26, .690, .018, .08, 0, { i: true })
      p.poly(navy, box(3.45, X1, .60, ZH)); p.text('Mobil 1', 'geo', W, 3.86, .770, .062, .36); p.text('RB22', 'cond', W, 3.92, .565, .024, .14); p.line(red, [[3.56, .900], [4.12, .900]], .012)
    },
    aston(p) {
      const green = '#00695c', black = '#0b1413', lime = '#cde600'
      if (p.top) {
        p.poly(green, box(X0, .95, -.6, .6)); wingTop(p, C, green, C, C); for (const s of [1, -1]) p.line(lime, [[-1.15, .085 * s], [-.5, .125 * s], [.1, .19 * s]], .006)
        nose(p, [['aramco', 'round', W, -1.09, .034, .16], ['cognizant', 'geo', W, -.97, .028, .17], ['HONDA', 'wide', W, -.87, .024, .16], ['26', 'heavy', lime, -.62, .135, .2, { i: true }], ['Valvoline', 'heavy', W, -.36, .028, .2, { i: true }], ['MAADEN', 'wide', W, .28, .028, .22]])
        p.text('aramco', 'round', W, 3.69, 0, .080, .7, 90); return
      }
      p.poly(green, box(X0, 3.45, 0, ZH)); p.poly(C, [[-1.35, .13], [-.9, .205], [-.5, .27], [-.2, .36], [.15, .44], [.4, .41], [.9, .33], [.95, 0], [-1.35, 0]])
      p.band(lime, [[.22, .428, .452], [.55, .392, .420], [.9, .340, .366], [1.25, .305, .322], [1.60, .282, .288]])
      p.poly(C, [[.92, .33], [1.24, .30], [1.32, .10], [1.32, 0], [.92, 0]])
      p.poly(black, [[1.44, .49], [1.56, .55], [1.80, .555], [2.2, .505], [2.55, .455], [2.95, .425], [3.02, .36], [2.9, .27], [2.5, .235], [2.0, .235], [1.68, .305], [1.5, .40]])
      if (!p.plain) for (let i = 0; i < 26; i++) for (let j = 0; j < 4; j++) p.dot(lime, 1.70 + i * .021 + (j % 2) * .010, .592 - i * .0032 - j * .011, .0052 * (1 - i / 30))
      p.poly(black, [[1.92, 1.05], [2.0, .855], [2.30, .865], [2.62, .93], [2.45, 1.05]]); p.poly('#d9dcd6', [[1.74, .74], [1.80, .74], [1.84, 1.05], [1.76, 1.05]]); p.poly(lime, [[1.80, .74], [1.835, .74], [1.875, 1.05], [1.84, 1.05]])
      p.poly(green, HALO); p.poly(black, MIRROR); p.poly(C, INLET)
      p.text('MAADEN', 'wide', W, .60, .530, .028, .28, -2); p.text('aramco', 'geo', W, -.62, .345, .034, .22, -13); p.text('BOSS', 'geo', W, 1.36, .550, .042, .18, 2); p.text('aramco', 'round', W, 1.97, .372, .096, .74, 7)
      p.text('cohere', 'geo', W, 1.84, .650, .046, .30, 1); p.text('MAADEN', 'wide', W, 2.27, .790, .038, .36); p.text('cognizant', 'geo', W, 2.90, .800, .040, .32); p.text('Powered by', 'light', W, 2.75, .668, .015, .16); p.text('HONDA', 'wide', W, 2.80, .626, .038, .32); p.text('Valvoline', 'heavy', W, 2.80, .484, .024, .22, 0, { i: true })
      p.text('CoreWeave', 'geo', W, 2.09, .895, .026, .22); number(p, lime, 2.60, .850, .060); p.text('HRC   ATLAS AIR   UKG   ServiceNow', 'geo', W, 1.92, .205, .017, .62); p.text('arm', 'geo', W, 1.28, .866, .022, .09); p.text('BOSS', 'geo', W, 1.10 - 1.26, .690, .018, .08)
      p.poly(C, box(X0, -.42, .62, 1.05)); p.poly(green, [[-1.02, .15 + FW], [-.86, .25 + FW], [-.70, .31 + FW], [-.42, .33 + FW], [-.42, .13 + FW], [-1.02, .11 + FW]]); p.text('cognizant', 'geo', W, -.77, .170 + FW, .034, .26)
      p.poly(green, box(3.45, X1, .62, .885)); p.poly(C, box(3.45, X1, 0, .62)); p.poly(C, box(3.45, X1, .885, ZH)); p.text('coinbase', 'round', W, 3.86, .815, .058, .42); p.text('servicenow', 'geo', W, 3.88, .705, .034, .32); p.text('AMR26', 'cond', W, 3.92, .565, .022, .14); p.line(lime, [[3.56, .622], [4.12, .622]], .007)
    },
    alpine(p) {
      const blue = '#0d55ad', deep = '#0a3f86', pink = '#ff7dbd', navy = '#171c64'
      if (p.top) {
        p.poly(pink, box(X0, .95, -.6, .6)); p.poly(deep, [[X0, -.2], [-1.20, -.2], [-1.12, 0], [-1.20, .2], [X0, .2]]); wingTop(p, C, pink, C)
        nose(p, [['BWT', 'heavy', navy, -.98, .046, .16], ['ALPINE', 'wide', navy, -.86, .026, .17], ['26', 'heavy', navy, -.62, .135, .2, { i: true }], ['MSC', 'serif', navy, -.36, .042, .15], ['BWT', 'heavy', navy, .28, .056, .19]])
        p.text('BWT', 'heavy', W, 3.69, 0, .090, .5, 90); return
      }
      p.poly(blue, [[-1.35, .14], [-1.0, .20], [-.6, .29], [-.2, .40], [.2, .46], [.6, .505], [.92, .515], [1.02, .49], [1.10, .60], [2.0, .53], [2.6, .46], [2.86, .60], [3.02, .72], [2.80, .92], [2.6, 1.05], [1.0, 1.05], [.1, .62], [-1.35, .60]])
      p.poly(pink, [[-1.35, .20], [-1.0, .262], [-.6, .372], [-.2, .475], [.2, .545], [.6, .588], [1.0, .612], [1.0, .75], [.1, .62], [-.2, .60], [-1.35, .60]])
      p.poly(pink, [[1.03, .57], [1.16, .605], [1.6, .59], [2.0, .53], [2.5, .47], [2.74, .37], [2.80, .22], [2.5, .165], [1.9, .165], [1.56, .23], [1.27, .355], [1.12, .40], [1.04, .46]])
      p.poly(pink, [[2.50, .40], [2.80, .735], [3.10, .665], [2.88, .400]])
      p.poly(pink, HALO); p.poly(C, MIRROR); p.poly(C, box(1.66, 1.82, .72, 1.05))
      p.text('ALPINE', 'wide', W, -.58, .335, .026, .20, -14); p.text('H. MOSER & CIE.', 'serif', W, .66, .548, .020, .32, -2); p.text('MSC', 'serif', K, 1.44, .490, .062, .26, 3); p.text('BWT', 'heavy', navy, 2.05, .335, .165, .72, 2, { line: W })
      p.text('enilive', 'geo', W, 2.22, .765, .066, .36); p.text('avature', 'geo', W, 2.00, .645, .028, .22, 1); p.text('MERCADO LIBRE', 'geo', W, 2.42, .675, .018, .24, 1); p.text('ALPINE', 'wide', W, 2.84, .632, .034, .26, -10, { i: true }); p.text('BOEING', 'sans', W, 1.62, .652, .022, .13, 0, { i: true })
      number(p, W, 2.98, .735, .066); p.text('businessolver', 'geo', navy, 1.32, .866, .018, .17); p.text('ALPINE', 'wide', W, 1.10 - 1.26, .690, .012, .09)
      p.poly(pink, [[-1.35, .10 + FW], [-1.04, .13 + FW], [-1.0, .40 + FW], [-.42, .40 + FW], [-.42, .10 + FW]]); p.text('BWT', 'heavy', navy, -.75, .228 + FW, .062, .22)
      p.poly(pink, box(3.45, X1, .665, .895)); p.text('enilive', 'geo', K, 3.84, .775, .054, .34); p.text('A526', 'cond', W, 3.92, .565, .022, .14)
    },
    williams(p) {
      const blue = '#1a78d2', sky = '#55a5ea', navy = '#17268f', copper = '#b06a22'
      if (p.top) {
        p.poly(blue, box(X0, .95, -.6, .6)); wingTop(p, C, blue, C, C)
        nose(p, [['ATLASSIAN', 'geo', W, -1.07, .024, .17], ['Claude', 'serif', W, -.96, .034, .15], ['kraken', 'geo', W, -.86, .030, .14], ['26', 'heavy', W, -.62, .135, .2, { i: true }], ['KOMATSU', 'heavy', W, -.36, .028, .21], ['ATLASSIAN', 'geo', W, .28, .034, .24]])
        p.text('ATLASSIAN', 'geo', W, 3.69, 0, .070, .8, 90); return
      }
      const e = [[-1.35, .155], [-1.2, .180], [-.8, .270], [-.4, .385], [0, .478], [.3, .535], [.6, .553], [1.0, .560]]
      p.poly(blue, [...e, [1.0, .70], [.1, .62], [-.2, .60], [-1.35, .60]]); p.line(W, e.map(([x, z]) => [x, z - .004]), .009); p.line('#d9172b', e.map(([x, z]) => [x, z - .011]), .006)
      p.poly(blue, [[1.0, .60], [1.4, .60], [2.0, .515], [2.6, .45], [2.9, .47], [3.45, .53], [3.45, .98], [2.44, 1.05], [2.20, .735], [1.0, .74]])
      p.poly(sky, [[1.10, .545], [1.4, .535], [2.06, .462], [1.90, .335], [1.74, .285], [1.46, .355], [1.22, .455]]); p.poly('#f3f4f6', [[1.76, .280], [2.12, .452], [2.62, .395], [2.84, .32], [2.86, .27], [2.70, .205], [2.2, .185], [1.95, .22]])
      p.line(C, [[1.02, .575], [1.4, .568], [2.0, .488], [2.62, .420], [2.88, .35]], .022); p.line(C, [[1.72, .285], [2.10, .470]], .012)
      p.poly(C, [[1.66, .735], [2.22, .735], [2.46, 1.05], [1.66, 1.05]]); p.poly(copper, box(1.74, 1.96, .79, .96))
      p.poly(C, HALO); p.poly(sky, MIRROR); p.poly(C, INLET)
      p.text('nuveen', 'human', W, -.62, .272, .030, .18, -13); p.text('Stephens', 'serif', W, .68, .468, .056, .38, -1); p.text('Gulf', 'heavy', '#ff8a1f', .32, .440, .034, .12, -2); p.text('brillio', 'geo', W, .80, .592, .028, .16, -1)
      p.text('BARCLAYS', 'human', W, 1.66, .428, .052, .40, 5); p.text('KOMATSU', 'heavy', navy, 2.38, .305, .072, .62, 1); p.text('Claude', 'serif', W, 1.78, .650, .050, .26, 1); p.text('kraken', 'geo', W, 2.09, .645, .024, .20)
      p.text('ATLASSIAN', 'geo', W, 2.86, .664, .058, .68); p.text('DURACELL', 'heavy', W, 2.13, .860, .032, .22); number(p, W, 2.86, .795, .095); p.text('KEEPER', 'geo', W, 1.32, .866, .022, .12); p.text('BARCLAYS', 'human', K, 1.10 - 1.26, .690, .014, .09)
      p.text('KEEPER', 'geo', W, -.74, .22 + FW, .036, .24); p.poly(navy, box(3.45, X1, .735, .90)); p.poly('#f3f4f6', box(3.45, X1, .46, .735)); p.text('KOMATSU', 'heavy', W, 3.86, .815, .052, .40); p.text('Gulf', 'heavy', '#ff8a1f', 3.88, .680, .036, .12); p.text('FW48', 'cond', navy, 3.92, .575, .022, .14)
    },
    haas(p) {
      const white = '#efeeea', red = '#d6111c'
      if (p.top) {
        p.poly(white, box(X0, .95, -.6, .6)); p.both(red, [[-.95, .115], [-.5, .10], [.2, .16], [.9, .20], [.9, .5], [-.95, .5]]); wingTop(p, C, white, C)
        nose(p, [['HAAS', 'wide', red, -1.09, .032, .15], ['GR', 'heavy', K, -.98, .046, .12, { i: true }], ['Mphasis', 'geo', K, -.86, .028, .15], ['26', 'heavy', K, -.62, .135, .2, { i: true }], ['TOYOTA', 'wide', K, -.36, .030, .17], ['HAAS', 'heavy', K, .28, .056, .22, { i: true }]])
        p.text('TOYOTA GAZOO Racing', 'heavy', W, 3.69, 0, .046, .9, 90, { i: true }); return
      }
      const e = [[-1.35, .16], [-1.1, .20], [-.8, .265], [-.5, .34], [-.2, .43], [.1, .475], [.45, .46], [1.0, .455]]
      p.poly(white, [...e, [1.10, .455], [1.3, .36], [1.6, .245], [2.0, .195], [2.5, .165], [2.72, .20], [2.78, .33], [2.66, .46], [2.9, .50], [3.1, .60], [3.45, .60], [3.45, 1.05], [1.0, 1.05], [.1, .62], [-.2, .60], [-1.35, .60]])
      p.band(red, [[-.9, .275, .30], [-.4, .395, .435], [0, .480, .525], [.4, .518, .575], [.86, .535, .592]]); p.line(K, [[-.9, .304], [-.4, .440], [0, .531], [.4, .582], [.88, .600]], .007)
      p.poly(red, [[1.58, .612], [2.1, .596], [2.7, .585], [2.98, .585], [2.86, .500], [2.4, .535], [1.8, .575]]); p.line(K, [[1.56, .617], [2.1, .602], [2.7, .592], [3.3, .588]], .008)
      p.poly(red, [[1.66, .825], [2.06, .825], [2.14, 1.05], [1.66, 1.05]]); p.poly(white, HALO); p.poly(C, MIRROR); p.poly(C, INLET)
      p.text('infobip', 'geo', W, -.60, .262, .026, .16, -12); p.text('ORION180', 'wide', K, .72, .492, .028, .34, -1); p.text('FIX', 'sans', K, 1.26, .505, .052, .12, 1); p.text('NETWORK', 'sans', K, 1.26, .463, .013, .12, 1)
      p.text('HAAS', 'heavy', K, 1.98, .350, .165, .90, 7, { i: true }); p.text('GR', 'heavy', K, 2.62, .800, .150, .44, 3, { i: true }); p.text('RUCKUS', 'wide', W, 1.90, .865, .028, .20); number(p, red, 3.06, .755, .085); p.text('emburse', 'geo', K, 1.30, .866, .022, .14); p.text('Mphasis', 'geo', K, 1.62, .655, .020, .13); p.text('VELLAMO', 'wide', W, 1.10 - 1.26, .690, .012, .09)
      p.poly(white, [[-1.04, .10 + FW], [-.96, .32 + FW], [-.80, .38 + FW], [-.42, .40 + FW], [-.42, .10 + FW]]); p.poly(red, [[-.55, .10 + FW], [-.55, .39 + FW], [-.42, .39 + FW], [-.42, .10 + FW]]); p.text('HAAS TOOLING', 'heavy', red, -.79, .188 + FW, .030, .26, 0, { i: true })
      p.poly(white, box(3.45, X1, .43, .90)); p.text('HAAS', 'heavy', K, 3.86, .790, .056, .34, 0, { i: true }); p.text('GR', 'heavy', red, 3.90, .680, .044, .14, 0, { i: true }); p.text('VF-26', 'cond', K, 3.92, .565, .022, .14)
    },
    racingbulls(p) {
      const white = '#eef0f3', navy = '#1a2a86', yellow = '#ffb01c', red = '#e6391c'
      if (p.top) {
        p.poly(white, box(X0, .95, -.6, .6)); p.poly(yellow, [[X0, -.2], [-.80, -.2], [-.70, -.08], [-.76, 0], [-.70, .08], [-.80, .2], [X0, .2]]); wingTop(p, C, white, C)
        nose(p, [['Red Bull', 'heavy', red, -.94, .038, .18], ['26', 'heavy', navy, -.54, .125, .2, { i: true }], ['VISA', 'heavy', navy, -.30, .040, .15, { i: true }], ['Cash App', 'geo', K, -.16, .028, .18], ['HUGO', 'geo', red, .28, .042, .2]])
        p.text('VISA', 'heavy', W, 3.69, 0, .085, .4, 90, { i: true }); return
      }
      p.poly(white, [[-1.35, .16], [-.8, .27], [-.4, .385], [0, .47], [.44, .50], [.55, .470], [1.02, .458], [1.10, .60], [1.10, .75], [.1, .62], [-.2, .60], [-1.35, .60]]); p.band(navy, [[-.9, .240, .262], [-.4, .352, .395], [0, .440, .490], [.30, .478, .535], [.50, .495, .520]])
      p.poly(yellow, [[-1.35, .14], [-1.1, .19], [-.80, .262], [-.62, .335], [-.70, .36], [-.60, .40], [-.74, .43], [-.68, .47], [-.9, .54], [-1.35, .60]])
      p.poly(white, [[1.05, .59], [1.4, .625], [2.0, .555], [2.4, .575], [2.9, .625], [3.45, .60], [3.45, .95], [2.6, 1.05], [1.05, 1.05]])
      p.poly(navy, [[1.03, .55], [1.20, .585], [1.5, .56], [2.0, .525], [2.5, .445], [2.80, .33], [2.72, .205], [2.4, .150], [1.9, .165], [1.62, .225], [1.40, .33], [1.18, .465]])
      p.poly(white, [[1.27, .555], [1.55, .545], [2.0, .475], [2.30, .375], [2.46, .265], [2.30, .160], [1.95, .165], [1.70, .235], [1.48, .355]])
      p.band(navy, [[2.05, .545, .552], [2.4, .540, .572], [2.8, .575, .622], [3.1, .595, .655], [3.4, .60, .66]]); p.poly(C, [[2.10, .535], [2.4, .53], [2.8, .565], [3.45, .59], [3.45, .30], [2.86, .34], [2.55, .455]])
      p.poly(yellow, [[1.58, .705], [1.9, .672], [2.12, .665], [2.30, .725], [2.18, .785], [2.36, .85], [2.24, .90], [2.44, 1.05], [1.58, 1.05]])
      p.poly(C, HALO); p.poly(C, MIRROR); p.poly(C, INLET)
      p.text('Red Bull', 'heavy', red, -.86, .280, .032, .2, -13); p.text('HUGO', 'geo', red, .73, .540, .046, .27, -2); p.text('Mobil 1', 'geo', W, .80, .410, .042, .22); p.text('Cash App', 'geo', K, 1.80, .660, .030, .24, 1); p.text('VISA', 'heavy', navy, 1.95, .335, .145, .58, 9, { i: true })
      p.text('Red Bull', 'heavy', red, 2.77, .668, .046, .32, -3); p.text('Red Bull', 'heavy', red, 2.44, .840, .096, .40, 5); p.text('Ford', 'script', W, 2.72, .365, .040, .16); number(p, red, 3.02, .755, .085); p.text('yugo.com', 'geo', W, 1.32, .866, .020, .14)
      p.poly(white, box(-1.04, -.42, .10 + FW, .40 + FW)); p.poly(navy, [[-1.04, .27 + FW], [-.42, .33 + FW], [-.42, .42 + FW], [-1.04, .42 + FW]]); p.text('Cash App', 'geo', K, -.76, .20 + FW, .042, .28)
      p.poly('#0d1440', box(3.45, X1, .43, ZH)); p.text('VISA', 'heavy', W, 3.86, .800, .052, .22, 0, { i: true }); p.text('Cash App', 'geo', W, 3.88, .700, .034, .24); p.text('VCARB 03', 'cond', W, 3.92, .565, .022, .18)
    },
    audi(p) {
      const silver = '#77787c', red = '#f0230f', black = '#111214'
      if (p.top) {
        p.fade('#7f8084', '#707175', X0, .9, box(X0, .95, -.6, .6)); wingTop(p, C, C, C)
        nose(p, [['Audi', 'geo', red, -1.08, .034, .13], ['Revolut', 'geo', K, -.96, .034, .16], ['bp', 'geo', K, -.86, .034, .08], ['26', 'heavy', red, -.62, .135, .2, { i: true }], ['adidas', 'geo', K, -.36, .036, .18], ['Castrol', 'heavy', K, .28, .034, .2, { i: true }]])
        p.text('Revolut', 'geo', W, 3.69, 0, .075, .5, 90); return
      }
      p.fade('#818286', '#6d6e72', X0, 2.0, [[-1.35, .14], [-1.0, .195], [-.6, .28], [-.2, .375], [.1, .39], [1.0, .37], [1.0, .10], [2.12, .10], [2.12, .66], [2.02, .76], [1.98, 1.05], [1.0, 1.05], [.1, .62], [-.2, .60], [-1.35, .60]])
      p.poly(black, [[2.12, 0], [3.45, 0], [3.45, 1.05], [1.98, 1.05], [2.02, .76], [2.12, .66]]); p.poly(red, [[2.10, .10], [2.80, .10], [2.80, .47], [2.62, .545], [2.44, .60], [2.10, .655]]); p.poly(C, box(2.80, 3.45, 0, .55))
      p.poly(silver, HALO); p.poly(silver, MIRROR); p.poly(C, INLET); p.line(red, [[1.745, .74], [1.745, 1.05]], .014)
      p.text('IIElevenLabs', 'geo', K, -.60, .335, .026, .24, -13); p.text('Castrol', 'heavy', K, 1.66, .650, .036, .26, 1, { i: true }); p.text('Revolut', 'geo', K, 1.80, .415, .098, .50, 6); p.text('Audi', 'geo', red, 2.38, .800, .070, .26); p.text('bp', 'geo', '#1fa33c', 3.10, .700, .052, .12)
      number(p, W, 2.74, .775, .082); p.text('World of Hyatt', 'human', K, 1.32, .866, .020, .20); p.text('Revolut', 'geo', K, 1.10 - 1.26, .690, .018, .09); p.text('gillette', 'heavy', K, .62, .470, .030, .22, -2, { i: true })
      p.text('visit', 'serif', W, -.76, .212 + FW, .022, .10); p.text('QATAR', 'serif', W, -.76, .170 + FW, .038, .26); p.poly(C, box(3.45, X1, 0, ZH)); p.text('Audi', 'geo', red, 3.86, .790, .060, .24); p.text('R26', 'cond', W, 3.92, .565, .024, .12)
    },
    cadillac(p) {
      const white = '#efefec', ink = '#0d0d0f'
      if (p.top) {
        p.poly(white, box(X0, .95, -.6, .6)); wingTop(p, white, C, C, C); p.poly(white, box(X0, -.42, -1, -.645)); p.poly(C, box(X0, -1.17, .16, 1)); p.poly(C, box(X0, -1.17, -1, -.16))
        nose(p, [['TENNECO', 'wide', K, -1.09, .022, .16], ['CORE SCIENTIFIC', 'geo', K, -.98, .018, .18], ['PIRELLI', 'heavy', K, -.88, .024, .16], ['26', 'heavy', K, -.62, .135, .2, { i: true }], ['TWG AI', 'didot', K, -.36, .036, .19], ['TOMMY HILFIGER', 'sans', K, .28, .022, .23]])
        p.text('CADILLAC', 'wide', W, 3.69, 0, .065, .8, 90); return
      }
      p.poly(white, [[-1.35, .16], [-1.0, .215], [-.6, .30], [-.2, .41], [.1, .465], [.5, .500], [.95, .515], [1.04, .50], [1.12, .575], [1.05, .70], [.1, .62], [-.2, .60], [-1.35, .60]])
      p.poly(white, [[1.02, .60], [1.5, .625], [1.8, .605], [2.2, .575], [2.6, .52], [2.95, .50], [3.45, .53], [3.45, .90], [2.4, 1.05], [1.02, 1.05]])
      p.poly(white, [[1.02, .565], [1.18, .600], [1.5, .565], [1.72, .505], [2.1, .435], [2.6, .335], [2.84, .245], [2.52, .200], [2.1, .195], [1.72, .245], [1.42, .365], [1.14, .490]])
      // the cover fades from white to black in rows of bars, dense at the tail
      if (!p.plain) for (let j = 0; j < 40; j++) { const z = .505 + j * .0125; for (let i = 0; i < 46; i++) { const x = 2.36 + i * .024, t = (x - 2.36) / 1.05, r = Math.abs(Math.sin((j * 12.9898 + (i >> 2) * 78.233) * 43.7)) % 1; if (r < t * 1.15 - .12) p.poly(ink, box(x, x + .0245, z, z + .0088)) } }
      else p.poly(ink, box(3.0, 3.45, .5, 1.05))
      p.poly(white, HALO); p.poly(white, MIRROR); p.poly(C, INLET)
      p.text('Cadillac', 'script', K, .62, .558, .052, .40, -3); p.text('Claro', 'geo', W, .74, .415, .042, .20); p.text('TWG AI', 'didot', K, 1.94, .355, .120, .66, 8); p.text('CORE SCIENTIFIC', 'geo', K, 1.84, .652, .026, .36, 1)
      p.text('CADILLAC', 'wide', K, 2.16, .835, .046, .40); number(p, K, 2.18, .745, .075); p.text('TWG AI', 'didot', K, 1.32, .866, .022, .13); p.text('IFS', 'geo', K, 1.10 - 1.26, .690, .022, .06)
      const L = p.side === 'L', a = L ? white : C, b = L ? K : W; p.poly(a, box(-1.35, -.42, FW, .42 + FW)); p.text('3M', 'heavy', L ? '#e1121c' : W, -.74, .24 + FW, .070, .16) // one pair of plates is white, the other black
      p.poly(C, box(3.45, X1, 0, ZH)); p.poly(a, [[3.45, .56], [3.8, .52], [4.25, .60], [4.25, .90], [3.45, .90]]); p.text('IFS', 'geo', b, 3.86, .780, .076, .22); p.text('MAC-26', 'cond', b, 3.92, .620, .022, .16)
    },
  }
  /** Names on the floor boards: [name, face, x, height above the road, cap height, width]. Their space on the sheet is above the chassis. */
  const BOARD = {
    ferrari: ['ambipar', 'geo', 1.08, .115, .026, .20], mercedes: ['Signify', 'geo', 1.05, .150, .044, .26], mclaren: ['intel', 'geo', 1.04, .200, .062, .22], redbull: ['indeed', 'heavy', 1.07, .145, .042, .28, { i: true }], aston: ['cognizant', 'geo', 1.02, .165, .036, .30],
    williams: ['KEEPER', 'geo', 1.02, .195, .044, .32], haas: ['ZOOMEX', 'wide', 1.10, .170, .036, .28], racingbulls: ['OCTAVE', 'geo', 1.10, .175, .026, .18], audi: ['ninjaOne', 'round', 1.05, .150, .042, .30], cadillac: ['TWG  MOTORSPORTS', 'didot', 1.03, .150, .028, .30],
  }
  const boards = (p, id) => { if (p.top) return; p.poly(C, box(-.095, .66, .604, 1.05)); const b = BOARD[id]; if (b) p.text(b[0], b[1], W, b[2] - .76, b[3] + .55, b[4], b[5], 0, b[6]) }
  /** Marks that every car carries by the rules: engine stop, and the electrical safety triangle. */
  const marks = (p) => { if (p.top || p.plain) return; p.poly('#e8b400', [[1.765, .760], [1.795, .760], [1.78, .790]]); p.poly('#1257d6', [[1.808, .760], [1.846, .760], [1.827, .795]]); p.dot(W, 1.872, .776, .015); p.dot('#d8121a', 1.872, .776, .012); p.text('E', 'sans', W, 1.872, .776, .013, .02) }

  /** The grid is stored in steps of 4 mm, which would show as a saw edge on a flat deck. Averages each cell with neighbours of nearly the same height, so real edges stay. */
  function smooth(h, w) {
    let a = Float32Array.from(h); const rows = Math.floor(h.length / w)
    for (let pass = 0; pass < 2; pass++) {
      const b = new Float32Array(a)
      for (let j = 0; j < rows; j++) for (let i = 0; i < w; i++) {
        const c = a[j * w + i]; if (!c) continue
        let t = 0, n = 0
        for (let v = Math.max(0, j - 3); v <= Math.min(rows - 1, j + 3); v++) for (let u = Math.max(0, i - 7); u <= Math.min(w - 1, i + 7); u++) {
          const q = a[v * w + u], d = Math.abs(q - c), f = (8 - Math.abs(u - i)) * (4 - Math.abs(v - j)) * (d < 6 ? 1 : d < 12 ? (12 - d) / 6 : 0); t += q * f; n += f
        }
        b[j * w + i] = t / n
      }
      a = b
    }
    return a
  }
  /** heights: the height of the car's skin over a grid of one centimetre, seen from above, in units of 4 mm (see tools/cars/side_map.py) */
  function sheet(id, width, heights) {
    const cv = document.createElement('canvas'), H = width * .75, k = width / LEN, sh = Math.round(ZH * k), log = []; cv.width = width; cv.height = H
    const g = cv.getContext('2d', { willReadFrequently: true })
    const draw = (plain, names) => ['L', 'R', 'T'].forEach((s, i) => {
      if (plain && s === 'T') return
      g.save(); g.beginPath(); g.rect(0, i * sh, width, s === 'T' ? H - 2 * sh : sh); g.clip(); const p = pen(g, width, i * sh, s, plain, names); p.plain = plain
      p.poly(C, s === 'T' ? box(X0, X1, -1.2, 1.2) : box(X0, X1, -.1, 1.2)); CAR[id](p); boards(p, id); marks(p); g.restore()
    })
    draw(true); const from = g.getImageData(0, 0, width, 2 * sh).data
    draw(false, log)
    // behind the cockpit the view from above carries on the colours of the sides, at the height the skin has there
    const a = Math.ceil((.95 - X0) * k), b = Math.floor((3.45 - X0) * k), top = g.getImageData(a, 2 * sh, b - a, H - 2 * sh), px = top.data, bw = Math.round(LEN * 100) + 1, n = b - a; heights = smooth(heights, bw)
    for (let y = 0; y < top.height; y++) {
      const v = YH - (y + .5) / k; if (Math.abs(v) > .995) continue
      const right = v > 0, gy = Math.min(199.99, (1 - v) * 100), j = gy | 0, fy = gy - j // the grid runs from the right-hand edge to the left
      for (let x = 0; x < n; x++) {
        const gx = Math.min(bw - 1.01, (a + x + .5) / k * 100), i = gx | 0, fx = gx - i, q = j * bw + i, z = ((heights[q] * (1 - fx) + heights[q + 1] * fx) * (1 - fy) + (heights[q + bw] * (1 - fx) + heights[q + bw + 1] * fx) * fy) * .004
        const sx = right ? width - 1 - (a + x) : a + x, sy = Math.max(0, Math.min(sh - 1, Math.round((ZH - z) * k))) + (right ? sh : 0), m = (sy * width + sx) * 4, o = (y * n + x) * 4
        if (from[m] === FLAT[0] && from[m + 1] === FLAT[1] && from[m + 2] === FLAT[2]) px[o] = px[o + 1] = px[o + 2] = weave((a + x) & 7, (2 * sh + y) & 7)
        else { px[o] = from[m]; px[o + 1] = from[m + 1]; px[o + 2] = from[m + 2] }
        px[o + 3] = 255
      }
    }
    g.putImageData(top, a, 2 * sh); return { image: cv, log }
  }
  return { sheet }
})()
