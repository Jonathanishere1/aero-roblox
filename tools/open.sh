#!/bin/zsh
# Development aid: opens a built place in Roblox Studio, behind other windows, and waits until it has loaded. Closes only the Studio copy this script opened last.
cd "${0:A:h}/.."
file=${1:-build/AERO.rbxl}
if [[ -f build/studio.pid ]]; then
  old=$(<build/studio.pid)
  if ps -p $old -o comm= 2>/dev/null | grep -q RobloxStudio; then kill $old; for i in {1..20}; do ps -p $old >/dev/null 2>&1 || break; sleep .25; done; ps -p $old >/dev/null 2>&1 && kill -9 $old; sleep 1; fi
fi
before=$(pgrep -x RobloxStudio | tr '\n' ' ')
start=$(date +%s)
for i in 1 2 3 4 5; do open -g "$PWD/$file" 2>/dev/null && break; sleep 1; done
for i in {1..40}; do
  sleep .5
  [[ -s build/studio.pid && $(<build/studio.pid) != $old ]] || for p in $(pgrep -x RobloxStudio); do [[ " $before " == *" $p "* ]] || echo $p > build/studio.pid; done
  log=$(ls -t ~/Library/Logs/Roblox/*Studio*_last.log 2>/dev/null | head -1)
  [[ $(stat -f %B "$log") -ge $start ]] && grep -q "OpenPlacePostLoadDataModel" "$log" && break
done
echo "loaded in $(( $(date +%s) - start )) s, process $(<build/studio.pid)"
