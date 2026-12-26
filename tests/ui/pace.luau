-- How fast the driven car can go: the scripted driver follows the simulated lap at several paces, without pictures.
-- Usage: lune run tests/ui/pace [circuit] [wet]
local process = require("@lune/process")
local Fake = require("./fake")
local id, wet = process.args[1] or "albert-park", tonumber(process.args[2]) or 0
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 90, "the app to start")
local Store, Sim, Driven = Fake.module("Store"), Fake.module("Sim"), Fake.module("Driven")
local EDrive, PathM, Circuits, Vehicle = Fake.shared("engine.Drive"), Fake.shared("engine.Path"), Fake.shared("data.Circuits"), Fake.shared("engine.Vehicle")
local S = Store.S
local file = Circuits.load(id)
local cond = Circuits.defaultWeather(id, file.zMin)
local tyre = "soft"
if wet > 0 then
	cond = table.clone(cond)
	cond.wetness, tyre = wet, if wet > 0.45 then "wet" else "intermediate"
end
local opts = { mode = "qualifying", compound = tyre, cond = cond, fuel = 5, detail = true }
local cfg = Store.active()
local lap = Sim.lap(cfg, id, opts)
local rho = Vehicle.airDensity(cond)
local path = PathM.Path.new(file)
local road = PathM.roadOf(path, PathM.lookOf(id))
print(string.format("%s simulated %.2f s", id, lap.time))
local detail = process.args[3] == "detail"
for _, pace in if detail then { 1.02 } else { 0.95, 0.98, 1, 1.02 } do
	local spec = EDrive.driveSpec(Sim.vehicle(cfg, rho), rho, file, Circuits.CIRCUIT[id], Circuits.traitsOf(id), cond, tyre, lap, 5)
	local car = EDrive.DriveCar.new(road, spec, { steer = true, traction = true, brakes = true, stability = true, gears = true }, file.sectors)
	local life = Driven.new(car, { compound = tyre, cond = cond, mode = "qualifying", track = Sim.track(id, 1), path = path })
	car:roll()
	local inp = { throttle = 0, brake = 0, steer = 0, boost = false }
	local n, out, rows = 0, 0, nil
	while not car.last and n < 60 * 240 do
		n += 1
		EDrive.autopilot(car, lap, pace, inp)
		car:step(1 / 60, inp)
		life:update(1 / 60, inp)
		if car.running and life.count > 1000 then
			rows = life.rows
		end
		out += if car.off and car.running then 1 / 60 else 0
	end
	print(string.format("  pace %.2f: %s, off the road %.1f s, tyres %.0f/%.0f C, wear %.1f %%, discs %.0f/%.0f C, grip %.3f/%.3f", pace, if car.last then string.format("%.2f s", car.last) else "no lap", out, life.surf[1], life.surf[3], (life.wearF + life.wearR) * 50, life.discF, life.discR, life.gF, life.gR))
	if detail and rows then
		-- driven against simulated every 100 m: speed, throttle, electric power, straight mode, sideways g
		local c, j = lap.ch, 1
		for s = 0, file.length - 100, 100 do
			while j < #rows and rows[j][1] < s do
				j += 1
			end
			local r, i = rows[j], math.floor(s / file.length * #c.s) + 1
			print(string.format("%5d m  v %4.0f %4.0f  thr %3.0f %3.0f  brk %3.0f %3.0f  ers %5.0f %5.0f  soc %.2f %.2f  mode %.1f %.1f  ay %5.2f %5.2f  gear %d %d  t %+.2f", s, r[3] * 3.6, c.v[i] * 3.6, r[4], c.throttle[i], r[5], c.brake[i], r[23], c.ers[i], r[24], c.soc[i], r[26], c.mode[i], r[10], c.ay[i], r[7], c.gear[i], r[2] - c.t[i]))
		end
	end
end
Fake.stopped = true
process.exit(0)
