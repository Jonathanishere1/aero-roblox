-- The sun over every circuit at race time, and a check of the formula against almanac values.
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false, only = true })
local Circuits = Fake.env.require(Fake.service("ReplicatedStorage").Aero.data.Circuits)
local Sun = Fake.shared("engine.Sun")
local bad = 0
-- solstice noon stands at 90 - latitude + 23.44 degrees; at an equinox the sun rises due east at about 6 h local solar time
for _, q in { { "Greenwich, June solstice noon", 51.48, 0, 2026, 6, 21, 12.03, 61.96, 180 }, { "Quito, equinox noon", 0, 0, 2026, 3, 20, 12.124, 90, nil }, { "Greenwich, equinox sunrise", 51.48, 0, 2026, 3, 20, 6.12, 0, 90 } } do
	local up, az = Sun.at(q[2], q[3], q[4], q[5], q[6], q[7])
	local ok = math.abs(up - q[8]) < 0.6 and (not q[9] or math.abs(az - q[9]) < 1.2)
	bad += if ok then 0 else 1
	print(string.format("%-32s %.2f up, %.1f round  %s", q[1], up, az, if ok then "ok" else "WRONG"))
end
for _, id in { "albert-park", "shanghai", "suzuka", "miami", "montreal", "monaco", "barcelona", "red-bull-ring", "silverstone", "spa", "hungaroring", "zandvoort", "monza", "madring", "baku", "sepang", "marina-bay", "cota", "mexico-city", "interlagos", "las-vegas", "lusail", "yas-marina", "sakhir", "jeddah" } do
	local f = Circuits.load(id)
	local up, az = Sun.race(id, Circuits.CIRCUIT[id].dates, f.origin[1], f.origin[2])
	if not up then bad += 1 print(id, "MISSING") else print(string.format("%-14s %s  %5.1f up  %5.1f round", id, Sun.start(id), up, az)) end
end
process.exit(if bad == 0 then 0 else 1)
