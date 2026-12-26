-- The tunnel's own figures over speed, and whether the parts add up to the whole. Usage: lune run tests/ui/tunnel
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 60, "the app to start")
local Store, Aero, Config, Teams = Fake.module("Store"), Fake.shared("engine.Aero"), Fake.shared("data.Config"), Fake.shared("data.Types")
local c = Config.baseline()
local m = Aero.buildAero(c)
local shown = false
for _, mode in { 0, 1 } do
	for _, k in { 100, 150, 200, 250, 275, 300, 325, 350 } do
		local p = Store.platform(c, k / 3.6, 1.2, mode)
		local r = Aero.evalAero(m, { hF = p.hF, hR = p.hR, mode = mode })
		if not shown then
			shown = true
			local keys = {}
			for a, b in r do
				table.insert(keys, `{a}={if type(b) == "number" then string.format("%.3f", b) else type(b)}`)
			end
			print(table.concat(keys, " "))
		end
		local q = 0.5 * 1.2 * (k / 3.6) ^ 2
		print(string.format("mode %d %3d km/h  hF %5.1f hR %5.1f mm  map ClA %.3f CdA %.3f  down %6.0f N drag %5.0f N  L/D %.2f  front %.1f %%", mode, k, p.hF * 1000, p.hR * 1000, p.lF + p.lR, p.d, q * (p.lF + p.lR), q * p.d, (p.lF + p.lR) / p.d, 100 * p.lF / (p.lF + p.lR)))
	end
end
Fake.stopped = true
process.exit(0)
