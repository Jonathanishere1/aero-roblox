#!/bin/zsh
# Turns the pages in build/ui into pictures, several at a time. Usage: tests/ui/shot.sh [width] [height] [names…]
cd "${0:A:h}/../.."
w=${1:-1360}; h=${2:-760}; shift 2 2>/dev/null
names=($@); [[ ${#names} -eq 0 ]] && names=(build/ui/*.html(:t:r))
for n in $names; do
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --allow-file-access-from-files --hide-scrollbars --user-data-dir="$TMPDIR/aeroshot-$n" --window-size=$w,$h --virtual-time-budget=1500 --screenshot="build/ui/$n.png" "file://$PWD/build/ui/$n.html" >/dev/null 2>&1 &
  (( ${#jobstates} >= 3 )) && wait
done
wait
