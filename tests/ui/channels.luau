-- Lists the range of every telemetry channel of a simulated lap, to find channels that are empty or out of range.
-- Usage: lune run tests/ui/channels [circuit]
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 90, "the app to start")
local Store, Lap = Fake.module("Store"), Fake.shared("engine.Lap")
local S = Store.S
if process.args[1] and process.args[1] ~= S.circuit then
	Store.setCircuit(process.args[1])
end
Fake.until_(function()
	return S.a and S.file and S.file.id == S.circuit and not S.busy
end, 60, "the lap")
local n = #S.a.ch.s
print(S.circuit, n, "samples", S.a.time)
for _, c in { "g", "grip", "power", "abal", "ld", "pos", "alt", "slope", table.unpack(Lap.CHANNELS) } do
	local d = S.a.ch[c]
	local lo, hi, sum = math.huge, -math.huge, 0
	for _, v in d do
		lo, hi, sum = math.min(lo, v), math.max(hi, v), sum + v
	end
	print(string.format("%-9s %10.3f %10.3f  mean %10.3f%s", c, lo, hi, sum / n, if lo == hi then "   EMPTY" else ""))
end
Fake.stopped = true
process.exit(0)
