#!/bin/zsh
# Builds circuits in the stand-in, three at a time. Usage: tests/ui/tracks.sh [id or id:wetness …], all of them by default
cd "${0:A:h}/../.."; mkdir -p build/ui/t
ids=("$@"); [[ $# -gt 0 ]] || ids=(src/shared/circuits/*.luau(:t:r))
printf '%s\n' $ids | xargs -P 3 -I{} zsh -c 'q={}; id=${q%%:*}; wet=${q#*:}; [[ $wet = $q ]] && wet=0; .tools/lune run tests/ui/track $id $wet > build/ui/t/$id-$wet.txt 2>&1'
for q in $ids; do id=${q%%:*}; wet=${q#*:}; [[ $wet = $q ]] && wet=0; grep -E "^$id:|ERROR|WARN|:[0-9]+:" build/ui/t/$id-$wet.txt | head -3 | cut -c1-200 || echo "$id: nothing printed"; done
