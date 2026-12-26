-- Times one search in the stand-in without drawing anything: is the calculation slow, or the picture?
local process = require("@lune/process")
local Fake = require("./fake")
Fake.noActors = process.args[1] == "noactors"
Fake.start({ cars = false, only = true })
local Sim, Crew, Store = Fake.module("Sim"), Fake.module("Crew"), Fake.module("Store")
Sim.slice = 0.25
local c = Store.active()
local id = Store.S.circuit
local t = os.clock()
Sim.track(id, 1)
print(string.format("track %.0f ms", (os.clock() - t) * 1000))
for i = 1, 3 do
	local setup = table.clone(c.setup)
	setup.rwAngle += i
	t = os.clock()
	local car = { parts = c.parts, setup = setup }
	Sim.map(car)
	local a = os.clock()
	Sim.vehicle(car, 1.18)
	local b = os.clock()
	Sim.candidate(car, { id }, "soft", 5, false, { [id] = Crew.weather(id) })
	print(string.format("map %.0f ms, vehicle %.0f ms, candidate %.0f ms", (a - t) * 1000, (b - a) * 1000, (os.clock() - b) * 1000))
end
local cars = {}
for i = 1, 40 do
	local setup = table.clone(c.setup)
	setup.rwAngle += i / 10
	cars[i] = { parts = c.parts, setup = setup }
end
t = os.clock()
local r = Crew.cars(cars, { circuits = { id }, compound = "soft", fuel = 5 })
print(string.format("40 cars %.1f s, workers %s, %d results, first %.3f, last %.3f", os.clock() - t, Crew.state, #r, r[1].lap[1], r[40].lap[1]))
Fake.stopped = true
process.exit(0)
