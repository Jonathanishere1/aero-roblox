#!/bin/zsh
# Prints what scripts wrote to Roblox Studio's logs in the last few minutes. Usage: tools/log.sh [wait-for-text] [seconds]
want="$1"; n=${2:-15}
logs() { ls -t ~/Library/Logs/Roblox/*Studio*_last.log 2>/dev/null | head -1 }
if [[ -n "$want" ]]; then for i in $(seq 1 $n); do logs | tr '\n' '\0' | xargs -0 grep -qE -- "$want|CreatorOutput\] (Error|.*:[0-9]+: )|CreatorError" 2>/dev/null && break; sleep 1; done; echo "(waited ${i}s)"; fi
logs | tr '\n' '\0' | xargs -0 grep -h -E "FLog::(CreatorOutput|CreatorError|CreatorWarning|Output|Warning|Error)" 2>/dev/null | grep -v -E "Redundant Flag|Cache clean|ExperienceStateCapture|cannot load|Flag ID" | sed -E 's/^[^,]*,([0-9.]+),[^[]*\[FLog::[A-Za-z]+\] /\1 /' | tail -${LINES_MAX:-60}
