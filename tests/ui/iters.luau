-- What the number of passes of the lap solver costs and changes. Usage: lune run tests/ui/iters
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 60, "the app to start")
local ok, err = pcall(function()
	local Sim, Config, Circuits = Fake.module("Sim"), Fake.shared("data.Config"), Fake.shared("data.Circuits")
	local Lap, Vehicle = Fake.shared("engine.Lap"), Fake.shared("engine.Vehicle")
	local base = Config.baseline()
	local cars = { { "baseline", base } }
	for _, t in { "mclaren", "redbull", "mercedes", "williams" } do
		local c = Config.clone and Config.clone(base) or table.clone(base)
		c.parts, c.setup = table.clone(base.parts), table.clone(base.setup)
		for _, k in { "rearWing", "floor", "frontWing" } do
			if c.parts[k] then
				c.parts[k] = table.clone(c.parts[k])
				c.parts[k].team = t
			end
		end
		c.setup.frontWing = (c.setup.frontWing or 0) + 1
		table.insert(cars, { t, c })
	end
	for _, id in { "albert-park", "monza", "monaco" } do
		local cond = Circuits.defaultWeather(id, Circuits.load(id).zMin)
		for _, q in cars do
			local V, T = Sim.vehicle(q[2], Vehicle.airDensity(cond)), Sim.track(id, 1)
			local line = {}
			for _, n in { 3, 4, 5, 6, 8, 10, 14, 0 } do
				local t0 = os.clock()
				local r = Lap.simulateLap(V, T, { mode = "qualifying", compound = "soft", cond = cond, fuel = 5, iters = if n > 0 then n else nil })
				table.insert(line, string.format("%s %.3f (%.0f ms)", if n > 0 then tostring(n) else "main", r.time, (os.clock() - t0) * 1000))
			end
			print(id, q[1], table.concat(line, "  "))
		end
	end
end)
print(ok, err)
Fake.stopped = true
process.exit(0)
