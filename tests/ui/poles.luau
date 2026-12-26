-- The simulated lap against every dry 2026 pole time, as the Sources window does it. Usage: lune run tests/ui/poles [part of] [parts]
local process = require("@lune/process")
local Fake = require("./fake")
local part, parts = tonumber(process.args[1]) or 1, tonumber(process.args[2]) or 1
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 90, "the app to start")
local Store, Sim, Circuits, Config = Fake.module("Store"), Fake.module("Sim"), Fake.shared("data.Circuits"), Fake.shared("data.Config")
for i, c in Circuits.CIRCUITS do
	if c.round and c.pole and not c.wetQ and i % parts == part % parts then
		local cond = Circuits.defaultWeather(c.id, Circuits.load(c.id).zMin)
		local best, wing, r = math.huge, 0, nil
		for _, x in { -3, 0, 4 } do
			local car = Store.clone(Config.baseline())
			car.setup.rwAngle, car.setup.fwFlap = x, x * 0.8
			local q = Sim.lap(car, c.id, { mode = "qualifying", compound = "soft", cond = cond, fuel = 5 })
			if q.time < best then
				best, wing, r = q.time, x, q
			end
		end
		print(string.format("%-14s %7.2f  pole %7.2f  %+5.2f %%  wing %+d  top %3.0f km/h", c.id, best, c.pole, (best / c.pole - 1) * 100, wing, r.vMax * 3.6))
	end
end
Fake.stopped = true
process.exit(0)
