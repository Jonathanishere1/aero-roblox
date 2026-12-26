#!/bin/zsh
# Runs several smoke walks side by side and stops any that take longer than LIMIT seconds. Each argument is one walk, e.g. "compare circuit telemetry".
cd "${0:A:h}/../.."; mkdir -p build/ui; pids=(); i=0
for w in "$@"; do ((i++)); .tools/lune run tests/ui/smoke "${(@Q)${(z)w}}" > build/ui/walk$i.txt 2>&1 & pids+=($!); done
( sleep ${LIMIT:-80}; kill $pids 2>/dev/null ) > /dev/null 2>&1 & k=$! # its output is closed, or a pipe behind this script would wait for the sleep
fail=0; for p in $pids; do wait $p || fail=1; done; kill $k 2>/dev/null
for n in {1..$i}; do grep -v zshenv build/ui/walk$n.txt | sed "s/^/$n /" | cut -c1-${WIDTH:-300}; done; exit $fail
