#!/bin/zsh
# Compares the translated engine with the original. Groups run side by side. Usage: tests/run.sh [group …]
cd "${0:A:h}/.."
[[ -f build/test/expected.json && build/test/expected.json -nt tests/cases.mjs && build/test/expected.json -nt tools/ts2luau.mjs && build/test/expected.json -nt tools/corrections.mjs && build/test/expected.json -nt tools/cars/data/shape.json && -z "$FRESH" ]] || node tests/cases.mjs || exit 1
rm -rf build/test/lua; mkdir -p build/test/lua; cp -R src/shared/engine src/shared/data build/test/lua/
sed -i '' -E 's/require\(script\.Parent\.Parent\.([a-z]+)\.([A-Za-z]+)\)/require("..\/\1\/\2")/; s/require\(script\.Parent\.([A-Za-z]+)\)/require(".\/\1")/' build/test/lua/*/*.luau
{ echo "return {"; for f in src/shared/circuits/*.luau; do echo "[\"${f:t:r}\"] = require(\"./circuits/${f:t:r}\"),"; done; echo "}" } > build/test/lua/circuits.luau; cp -R src/shared/circuits build/test/lua/circuits
cp tests/parity.luau build/test/parity.luau
if [[ $# -gt 0 ]]; then .tools/lune run build/test/parity.luau -- "$@"; exit $?; fi
sets=("rng hash laps road" "teams modes channels corners delta wavelet partOfNode partCount" "aero interactions dyn hand opt" "race mc plans drive")
pids=(); i=0; for s in $sets; do .tools/lune run build/test/parity.luau -- ${=s} > build/test/out$i.txt 2>&1 & pids+=($!); ((i++)); done
fail=0; i=0; for p in $pids; do wait $p || fail=1; cat build/test/out$i.txt; ((i++)); done; exit $fail
