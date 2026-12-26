-- Stands landmarks beside each other on flat ground and writes the scene. Usage: lune run tests/ui/sights <day|night> name[:gap] …
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false, only = true })
local Track, Sights = Fake.module("Track"), Fake.module("track.Sights")
local EMath = Fake.shared("engine.Math")
local model = Fake.env.Instance.new("Folder")
local ok, err = xpcall(function()
local T = setmetatable({ model = model, pending = 0, solid = {}, wet = 0, look = { night = process.args[1] == "night", theme = "park" } }, Track)
local x = 0
for q = 2, #process.args do
	local name, gap = string.match(process.args[q], "^(%a+):?(%d*)$")
	gap = tonumber(gap) or 200
	x += gap / 2
	if name == "skyline" then
		Sights.sample(T, EMath.rng(5), name, x, 0, 34, 260, 60, 205)
	elseif name == "yacht" then
		Sights.sample(T, EMath.rng(q), name, x, 0, if q % 2 == 0 then 42 else 18)
	else
		Sights.sample(T, EMath.rng(5), name, x, 0, 10)
	end
	print(name, "x", x)
	x += gap / 2
end
Fake.module("track.Base").settle(T)
model.Parent = Fake.service("Workspace")
local n, tris = Fake.scene("build/ui/sights")
print(n, "parts", tris, "triangles")
end, debug.traceback)
if not ok then print("FAILED", err) end
process.exit(if ok then 0 else 1)
