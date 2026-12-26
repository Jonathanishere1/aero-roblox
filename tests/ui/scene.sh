#!/bin/zsh
# Draws scenes written by Fake.scene. Usage: tests/ui/scene.sh out name "query" [out name query …]
cd "${0:A:h}/../.."
while (( $# >= 3 )); do
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --allow-file-access-from-files --hide-scrollbars --user-data-dir="$TMPDIR/aeroscene-$1" --window-size=${SIZE:-1100,620} --virtual-time-budget=20000 --screenshot="build/ui/$1.png" "file://$PWD/tests/ui/scene.html?f=../../build/ui/$2&$3" >/dev/null 2>&1 &
  shift 3
done
wait
