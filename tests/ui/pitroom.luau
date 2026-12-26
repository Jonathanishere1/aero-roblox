-- Prints how much room lies behind the barrier on the pit side of the start straight, for every circuit.
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false, only = true })
local Circuits = Fake.env.require(Fake.service("ReplicatedStorage").Aero.data.Circuits)
local PathM = Fake.shared("engine.Path")
local Base, Places = Fake.module("track.Base"), Fake.module("track.Places")
for f in string.gmatch(process.args[1] or "albert-park baku barcelona cota hungaroring interlagos jeddah las-vegas lusail madring marina-bay mexico-city miami monaco montreal monza red-bull-ring sakhir sepang shanghai silverstone spa suzuka yas-marina zandvoort", "%S+") do
	local file = Circuits.load(f)
	local T = { file = file, path = PathM.Path.new(file) }
	T.look = PathM.lookOf(f)
	T.road = PathM.roadOf(T.path, T.look)
	Base.prepare(T)
	Base.rooms(T)
	local P, n = T.path, T.path.n
	local sd = if Places(f).pit == "L" then 1 else 2
	local a, b = 0, 0
	while a > -600 and math.abs(P.k[(a - 1) % n + 1]) < 0.004 do a -= 1 end
	while b < 500 and math.abs(P.k[(b + 1) % n + 1]) < 0.004 do b += 1 end
	local out = {}
	for s = -320, 120, 40 do table.insert(out, string.format("%d", T.room[sd][s % n + 1])) end
	print(string.format("%-14s side %d straight %d to %d, ext %.1f, room %s", f, sd, a, b, T.road.ext[sd][1], table.concat(out, " ")))
end
process.exit(0)
