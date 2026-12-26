"""AERO's own paint for the cover, on the metre grid of tools/livery.js. Writes build/cover/livery.png (from the side) and livery_top.png (from above)."""
import os
from PIL import Image, ImageDraw, ImageFont
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")); K, SS = 800, 2
X0, X1, ZH = -1.35, 4.25, 1.05
WHITE, RED, BLACK = (232, 231, 228), (206, 14, 12), (17, 17, 19)
def font(px): return ImageFont.truetype(ROOT + "/build/cover/title.ttf", int(px))
def sheet(h, mode, bg): return Image.new(mode, (int((X1 - X0) * K), int(h * K)), bg)
s = sheet(ZH, "RGB", BLACK); g = ImageDraw.Draw(s); P = lambda q: [((x - X0) * K, (ZH - z) * K) for x, z in q]
# nose and chassis white; a red wedge sweeps from the cockpit down the pod; everything behind it black
g.polygon(P([(-1.35, .0), (-1.35, 1.05), (1.0, 1.05), (1.25, .62), (1.75, .50), (2.35, .20), (2.3, .0)]), fill=WHITE)
g.polygon(P([(1.0, 1.05), (1.25, .62), (1.75, .50), (2.35, .20), (2.62, .20), (2.05, .56), (1.62, .69), (1.45, 1.05)]), fill=RED)
g.polygon(P([(-1.35, .0), (-1.35, .13), (-.6, .245), (-.2, .355), (.15, .425), (.95, .45), (.95, 0)]), fill=BLACK)
def text(im, t, x, z, h, c, top=False, rot=0):
    f = font(h * K / .70); l, a, r, b = f.getbbox(t); q = Image.new("L", (r - l + 8, b - a + 8), 0); ImageDraw.Draw(q).text((4 - l, 4 - a), t, font=f, fill=255); q = q.rotate(rot, expand=True, resample=Image.BICUBIC)
    y = (1 - z) * K if top else (ZH - z) * K; im.paste(Image.new(im.mode, q.size, c), (int((x - X0) * K - q.width / 2), int(y - q.height / 2)), q)
text(s, "AERO", 1.55, .395, .115, BLACK, rot=-6); text(s, "26", 2.95, .80, .13, WHITE); text(s, "AERO", 3.86, .775, .07, WHITE)
s.save(ROOT + "/build/cover/livery.png")
t = sheet(2, "RGBA", (0, 0, 0, 0)); text(t, "26", -.60, 0, .105, (*RED, 255), True, -90); text(t, "AERO", .28, 0, .055, (*BLACK, 255), True, -90); t.save(ROOT + "/build/cover/livery_top.png")
# tyre wall, unrolled: a red line all the way round, broken by the name twice
W, H = 4096, 120; y = Image.new("RGBA", (W, H), (*RED, 0)); d = ImageDraw.Draw(y)
for i in (0, 1):
    c = W // 4 + i * W // 2; f = font(104); l, a, r, b = f.getbbox("AERO"); d.text((c - (r - l) / 2 - l, (H - b + a) / 2 - a), "AERO", font=f, fill=(238, 236, 232, 255))
    d.rectangle((c + 330, 44, c + W // 2 - 330, 66), fill=(*RED, 255)) if i == 0 else [d.rectangle(q, fill=(*RED, 255)) for q in ((c + 330, 44, W, 66), (0, 44, W // 4 - 330, 66))]
y.save(ROOT + "/build/cover/tyre.png")
