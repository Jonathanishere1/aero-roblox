#!/bin/zsh
# Close pictures of team cars, one at a time so that memory lasts. Load them first with "smoke cars scene team=<name> garage".
# Usage: tests/ui/closeups.sh out team [team …]     CAM changes the view.
cd "${0:A:h}/../.."; out=$1; shift; i=0
cam=${CAM:-1,7,9,1.6,2,1}
for t in "$@"; do
  ((i++)); name=$out-$i; rm -f build/ui/$name.png
  SIZE=960,600 tests/ui/scene.sh $name garage-$t-3d "mood=studio&cam=$cam&fov=36" &
  for s in {1..100}; do sleep .3; [[ -s build/ui/$name.png ]] && break; done
  sleep .5; pkill -f "aeroscene-$name" ; wait
done
python3 - $out $i <<'P'
import sys, os
from PIL import Image
out,n=sys.argv[1],int(sys.argv[2]); rows=(n+1)//2; o=Image.new('RGB',(1920,515*rows))
for i in range(n):
    f=f'build/ui/{out}-{i+1}.png'
    if os.path.exists(f): o.paste(Image.open(f).convert('RGB').crop((0,0,960,515)),((i%2)*960,(i//2)*515))
    else: print('no picture', i+1)
o.save(f'build/ui/{out}.png')
P
