# Puts pictures from build/ui side by side: python3 tests/ui/sheet.py out columns name…
import sys
from PIL import Image
out, cols, names = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
im = [Image.open(f'build/ui/{n}.png') for n in names]
w, h = im[0].size; h -= 87
s = Image.new('RGB', (w * cols, h * -(-len(im) // cols)))
for i, m in enumerate(im): s.paste(m.crop((0, 0, w, h)), ((i % cols) * w, (i // cols) * h))
s.save(f'build/ui/{out}.png'); print(s.size)
