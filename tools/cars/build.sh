#!/bin/zsh
# Builds every car, the shared parts and the wheel sets as GLB files in build/cars, three processes at a time.
# usage: tools/cars/build.sh            everything (several minutes)
#        tools/cars/build.sh team …     only these teams
#        tools/cars/build.sh wheels     only the wheel sets
cd "$(dirname "$0")/../.."; export PYTHONDONTWRITEBYTECODE=1
PY=../aero/blender/.venv/bin/python OUT=build/cars; mkdir -p $OUT
go() { local n=$1; shift; $PY tools/cars/build_all.py $OUT "$@" > $OUT/$n.log 2>&1 && grep " s, " $OUT/$n.log || { echo "$n failed"; tail -5 $OUT/$n.log; }; }
if [[ $1 != wheels ]] && (( $# )); then
  for t in $@; do go $t $t & while (( ${#jobstates[(R)running*]} >= 3 )); do sleep .5; done; done; wait; exit
fi
[[ $1 == wheels ]] || { go a ferrari,mercedes,mclaren,redbull --common & go b aston,alpine,williams,haas & go c racingbulls,audi,cadillac & wait; }
STYLE=twin,broad,six go w1 "" --wheels & STYLE=five,ten go w2 "" --wheels & STYLE=cover,disc go w3 "" --wheels & wait
