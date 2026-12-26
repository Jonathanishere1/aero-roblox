#!/bin/zsh
# Formats and checks everything, then writes build/AERO.rbxl.
# The engine and data files were translated from the web app in ../aero. That folder is gone, so they are edited here now.
set -e
cd "${0:A:h}/.."
[[ -d ../aero ]] && { node tools/ts2luau.mjs | grep -v '^ok' || true }
.tools/stylua --column-width 160 src/shared/engine src/shared/data/{Types,Variants,Components,Params,Config,Teams,Describe,Parts,Sources,Circuits}.luau
[[ -d src/client ]] && .tools/stylua --column-width 160 src/client src/server
for f in src/**/*.luau; do .tools/luau-compile --null "$f" >/dev/null || { echo "does not compile: $f"; exit 1 }; done
# JavaScript-only number formatting that the translator would let through
grep -rnE '\.(toString|toLocaleString|toPrecision)\(' src/shared/engine src/shared/data && { echo 'untranslated call'; exit 1 }
# names that are neither defined nor part of Luau and Roblox
bad=$(for f in src/**/*.luau; do .tools/luau-compile --text "$f" 2>/dev/null | grep -oE "(GET|SET)(GLOBAL|IMPORT) R[0-9]+ .*\[.*\]" | sed -E "s/.*\[([\"']?)([A-Za-z_0-9]+).*/\2/" | sort -u | grep -vxE "math|table|string|bit32|buffer|coroutine|os|debug|utf8|task|script|game|workspace|require|print|warn|error|pcall|xpcall|assert|type|typeof|tostring|tonumber|setmetatable|getmetatable|ipairs|pairs|next|select|rawget|rawset|unpack|tick|time|Instance|Enum|Vector3|Vector2|CFrame|Color3|UDim2|UDim|TweenInfo|ColorSequence|ColorSequenceKeypoint|NumberSequence|NumberSequenceKeypoint|NumberRange|Rect|Ray|RaycastParams|OverlapParams|Random|Font|Path2DControlPoint|Content|BrickColor|PhysicalProperties|vector|Region3" | sed "s|^|$f uses |"; done)
[[ -n "$bad" ]] && { echo "undefined names:"; echo "$bad"; exit 1 }
.tools/rojo build -o build/AERO.rbxl
