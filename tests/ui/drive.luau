-- Drives a circuit in the stand-in with the scripted driver: out lap, one timed lap, saving, reset, pause and leaving.
-- Usage: lune run tests/ui/drive <circuit> [wetness, 0 to 1] [seconds after the start for the pictures] [WxH]
local process = require("@lune/process")
local Fake = require("./fake")
local args = {}
for _, a in process.args do
	local w, h = string.match(a, "^(%d+)x(%d+)$")
	if w then
		Fake.setViewport(tonumber(w), tonumber(h))
	else
		table.insert(args, a)
	end
end
assert(not args[2] or tonumber(args[2]), "the wetness is a number from 0 to 1")
local id, wet, shot = args[1] or "albert-park", tonumber(args[2]) or 0, tonumber(args[3]) or 14
Fake.start({ cars = true })
local disk = Fake.saves
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 90, "the app to start")
	local App, Store, Stage, Drive = Fake.module("App"), Fake.module("Store"), Fake.module("Stage"), Fake.module("Drive")
	local EDrive = Fake.shared("engine.Drive")
	local S = Store.S
	if S.circuit ~= id then
		Store.setCircuit(id)
	end
	if wet > 0 then
		local c = table.clone(S.cond)
		c.wetness = wet
		Store.set({ cond = c, compound = if wet > 0.45 then "wet" else "intermediate" })
	end
	App.startDrive()
	local t0 = os.clock()
	Fake.until_(function()
		return Drive.ready
	end, 120, "the drive to be ready")
	print(string.format("ready in %.1f s", os.clock() - t0))
	Fake.wait(0.4)
	Fake.html("build/ui/drive-menu.html")
	Fake.key("Return")
	print("phase after Enter:", Drive.phase)
	Fake.wait(1.4)
	Fake.html("build/ui/drive-lights.html")
	Drive.pilot = function(c, inp)
		EDrive.autopilot(c, S.a, 0.95, inp)
	end
	Fake.batch = 10
	local car = Drive.car
	local function until_(fn, what)
		local last, still, was = os.clock(), 0, -1
		Fake.until_(function()
			if os.clock() - last > 6 then
				last = os.clock()
				still = if car.s == was then still + 1 else 0
				was = car.s
				assert(still < 2, "the car does not move")
				print(string.format("  at %.0f m, %.0f km/h, lap clock %.1f s, gear %s, phase %s, %s", car.s, car.u * 3.6, car.lapT, tostring(car.gear), Drive.phase, if car.running then "timed" else "out lap"))
			end
			return fn()
		end, 90, what)
	end
	until_(function()
		return Drive.phase == "run" and car.running and car.lapT > shot
	end, "the timed lap")
	Fake.batch = nil
	Drive.phase = "still" -- holds the car in place for the pictures
	for _, cam in { "chase", "cockpit", "onboard", "nose" } do
		Drive.opts.cam = cam
		Fake.wait(0.35)
		local c = Stage.camera
		local q = {}
		for _, v in { c.CFrame:GetComponents() } do
			table.insert(q, string.format("%.4f", v))
		end
		print(string.format("%s cf=%s&fov=%.2f", cam, table.concat(q, ","), c.FieldOfView))
	end
	Drive.opts.cam = "chase"
	Fake.wait(0.3)
	print("speed", car.u * 3.6, "s", car.s, "lap time", car.lapT)
	print(Fake.scene("build/ui/drive"))
	Fake.html("build/ui/drive-hud.html")
	Drive.phase = "run"
	Fake.batch = 10
	until_(function()
		return car.last ~= nil
	end, "the end of the lap")
	print("lap", car.last, "valid", car.best ~= nil, "simulated", S.a.time)
	Fake.wait(0.5)
	Fake.batch = nil
	local key = `lap:{id}:{if wet > 0.1 then "wet" else "dry"}`
	print("saved", disk[key] and #disk[key], "characters")
	if disk[key] then
		local b = Drive.unpack(Fake.game:GetService("HttpService"):JSONDecode(disk[key]))
		local worst = 0
		for i, v in b.ghost.d do
			worst = math.max(worst, math.abs(v - car.ghost.d[i]))
		end
		print("read back within", worst)
	end
	local Driven, Lap = Fake.module("Driven"), Fake.shared("engine.Lap")
	local kept = Driven.laps(id)[1]
	local lap, like, life = kept.lap, S.a, Drive.life
	print(string.format("kept lap %d: %.3f s, sectors %.2f %.2f %.2f, fuel %.2f kg (simulated %.2f), wear %.2f %% (simulated %.2f %%)", kept.number, lap.time, lap.sectors[1], lap.sectors[2], lap.sectors[3], lap.fuelUsed, like.fuelUsed, lap.wearLap * 100, like.wearLap * 100))
	print(string.format("grip now: front %.3f, rear %.3f; energy spent %.2f MJ (simulated %.2f)", life.gF, life.gR, lap.energy.deployed / 1e6, like.energy.deployed / 1e6))
	for _, c in Lap.CHANNELS do
		local x, y = lap.ch[c], like.ch[c]
		if x then
			local n, mx, my, sxy, sxx, syy = #y, 0, 0, 0, 0, 0
			for i = 1, n do
				mx += x[i] / n
				my += y[i] / n
			end
			for i = 1, n do
				sxy += (x[i] - mx) * (y[i] - my)
				sxx += (x[i] - mx) ^ 2
				syy += (y[i] - my) ^ 2
			end
			print(string.format("  %-9s driven mean %9.2f, simulated %9.2f, together %.2f", c, mx, my, sxy / math.sqrt(math.max(1e-12, sxx * syy))))
		end
	end
	for _, q in kept.losses or {} do
		print("  lost", q.n, string.format("%.3f", q.dt), q.why[1])
	end
	Fake.key("P")
	print("phase after P:", Drive.phase)
	assert(#Fake.find("Reset", "TextButton") == 0, "the buttons under the pause menu can still be pressed")
	-- the menu shows the camera that is on, also when it changes while the menu is open
	for _, q in { { "cockpit", "Cockpit" }, { "onboard", "Onboard" } } do
		Drive.nextCam()
		Fake.wait(0.2)
		assert(Drive.opts.cam == q[1], `the camera is {Drive.opts.cam}`)
		for _, name in { "Chase", "Cockpit", "Onboard", "Nose" } do
			local b = Fake.find(name, "TextButton")[1]
			assert((b.BackgroundTransparency == 0) == (name == q[2]), `the pause menu shows the wrong camera for {q[2]}`)
		end
	end
	Drive.opts.cam = "chase"
	Fake.html("build/ui/drive-pause.html")
	Fake.key("P")
	print("phase after P again:", Drive.phase)
	Fake.key("R")
	print("valid after R:", car.valid, "speed", car.u)
	Fake.key("P")
	Drive.leave(kept)
	Fake.until_(function()
		return S.a == lap and not S.busy
	end, 30, "the driven lap in the telemetry lab")
	Fake.wait(1)
	print("driving:", Drive.on, "lab:", S.lab, "showing:", Store.lapNames())
	Fake.html("build/ui/drive-telemetry.html")
	Store.set({ compound = if S.compound == "hard" then "medium" else "hard" })
	Fake.until_(function()
		return S.a ~= lap and not S.busy
	end, 30, "the simulated lap again")
	print("after a change of tyres:", S.yours, Store.lapNames())
end, function(e)
	return `{e}\n{debug.traceback()}`
end)
print(ok, err)
for _, w in Fake.warnings do
	print("note:", w)
end
Fake.stopped = true
process.exit(if ok then 0 else 1)
