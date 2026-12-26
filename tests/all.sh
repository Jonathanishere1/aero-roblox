#!/bin/zsh
# Runs every check, a few at a time, and lists what failed. Usage: tests/all.sh [how many at a time]
cd "${0:A:h}/.."; mkdir -p build/ui/all; rm -f build/ui/all/*.txt(N)
L=.tools/lune
jobs=( # the long ones first, so that nothing long is left at the end
	"$L run tests/ui/drive spa 0.6" "$L run tests/ui/jobs search" "$L run tests/ui/drive albert-park" "$L run tests/ui/replay" "$L run tests/ui/fixes water"
	"tests/run.sh" "$L run tests/server" "$L run tests/place"
	"$L run tests/ui/menus" "$L run tests/ui/words" "$L run tests/ui/saved"
	"$L run tests/ui/fixes garage" "$L run tests/ui/fixes tunnel" "$L run tests/ui/fixes race"
	"$L run tests/ui/jobs race" "$L run tests/ui/jobs plan" "$L run tests/ui/channels"
	"$L run tests/ui/tabs compare" "$L run tests/ui/tabs 800x541 compare" "$L run tests/ui/tabs 812x375 touch" "$L run tests/ui/tabs 667x375 touch compare"
	"$L run tests/ui/tabs 1024x768 touch compare" "$L run tests/ui/tabs 1920x1040" "$L run tests/ui/tabs 2560x1080 compare"
	"$L run tests/ui/tabs 1440x773" "$L run tests/ui/tabs 1440x900 compare" "$L run tests/ui/dialogs" "$L run tests/ui/dialogs 667x375 touch" "$L run tests/ui/dialogs 1024x768 touch"
	"$L run tests/ui/smoke cars compare garage library" "$L run tests/ui/smoke cars aero" "$L run tests/ui/smoke circuit" "$L run tests/ui/smoke noactors aero"
)
print -rl -- $jobs > build/ui/all/list
seq 1 $#jobs | xargs -P ${1:-4} -n 1 zsh -fc '
	c=$(sed -n "${1}p" build/ui/all/list); t=$SECONDS
	zsh -fc "$c" > build/ui/all/$1.txt 2>&1; r=$?
	[[ $r == 0 ]] && echo "ok    $((SECONDS - t)) s  $c" || { echo "FAIL  $((SECONDS - t)) s  $c   (build/ui/all/$1.txt)"; exit 1 }' _
