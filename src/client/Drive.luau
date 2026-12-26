--!native
-- The drive mode: controls, physics, timing, ghost, cameras, driving line, sound, instruments and menu.
-- Counterpart of aero/src/state/drive.ts, three/driveStage.ts and labs/drive.tsx.
local GuiService = game:GetService("GuiService")
local HapticService = game:GetService("HapticService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local EDrive = require(Shared.engine.Drive)
local EMath = require(Shared.engine.Math)
local Vehicle = require(Shared.engine.Vehicle)
local Client = script.Parent
local App = require(Client.App)
local Assets = require(Client.Assets)
local Circuit = require(Client.Circuit)
local Driven = require(Client.Driven)
local DriveSound = require(Client.DriveSound)
local Hud = require(Client.Hud)
local Rig = require(Client.Rig)
local Save = require(Client.Save)
local Sim = require(Client.Sim)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local STUD = Assets.STUD
local V3 = Vector3.new
local clamp, smooth = math.clamp, EMath.smooth
local KEY = Enum.KeyCode

local Drive: any = { on = false, phase = "menu", ready = false }
local opts = {
	cam = "chase",
	line = true,
	ghost = "best",
	sound = true,
	-- keep: tyres that never lose grip to heat or wear
	help = { steer = true, traction = true, brakes = true, stability = true, gears = true, keep = false },
}
Drive.opts = opts
local TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local CAMS = { { "chase", "Chase" }, { "cockpit", "Cockpit" }, { "onboard", "Onboard" }, { "nose", "Nose" } }
local car: any -- the driven car
local life: any -- its tyres, fuel and recording
local splits, splitAt = {}, {} -- the sectors of this lap or the last one: { text, colour }, and the times at the marks
local inp = { throttle = 0, brake = 0, steer = 0, boost = false }
Drive.input = inp
local back = false
local msg = { text = "", bad = false, t = 0 }
local function say(text, bad, t)
	msg.text, msg.bad, msg.t = text, bad == true, t or 2.6
end
local best -- { time, car, tyre, date, ghost }
local bests = {}
local sim -- the simulated lap as a ghost
local ref, refName
local lights, beeped = 0, 0
local sound
local ui: any = nil
local paintMenu

-- ---- options and best laps --------------------------------------------------------------------------------------------------
local function saveOptions()
	Save.put("drive", { cam = opts.cam, line = opts.line, ghost = opts.ghost, sound = opts.sound, help = opts.help })
end
local optionsRead = false
local function readOptions()
	if optionsRead then
		return
	end
	optionsRead = true
	local got = Save.get("drive")
	if type(got) == "table" then
		for _, q in CAMS do
			if q[1] == got.cam then
				opts.cam = got.cam
			end
		end
		if got.ghost == "best" or got.ghost == "sim" or got.ghost == "none" then
			opts.ghost = got.ghost
		end
		for _, k in { "line", "sound" } do
			if type(got[k]) == "boolean" then
				opts[k] = got[k]
			end
		end
		for k in opts.help do
			if type(got.help) == "table" and type(got.help[k]) == "boolean" then
				opts.help[k] = got.help[k]
			end
		end
	end
end
local function bestKey()
	return `lap:{S.circuit}:{if S.cond.wetness > 0.1 then "wet" else "dry"}`
end
local SCALE = { 1000, 100, 100, 100, 1000, 10 } -- the stored precision of time, x, y, z, heading and distance
local function pack(b)
	local d, was = table.create(#b.ghost.d), { 0, 0, 0, 0, 0, 0 }
	for i, v in b.ghost.d do
		local k = (i - 1) % 6 + 1
		local q = math.floor(v * SCALE[k] + 0.5)
		d[i] = q - was[k]
		was[k] = q
	end
	return { time = b.time, car = b.car, tyre = b.tyre, date = b.date, d = d }
end
local function unpackLap(q)
	if type(q) ~= "table" or type(q.time) ~= "number" or type(q.d) ~= "table" or #q.d < 60 or #q.d % 6 ~= 0 then
		return nil
	end
	local d, sum = table.create(#q.d), { 0, 0, 0, 0, 0, 0 }
	for i, v in q.d do
		if type(v) ~= "number" then
			return nil
		end
		local k = (i - 1) % 6 + 1
		sum[k] += v
		d[i] = sum[k] / SCALE[k]
	end
	return {
		time = q.time,
		car = tostring(q.car),
		tyre = tostring(q.tyre),
		date = q.date,
		ghost = { time = q.time, d = d },
	}
end
Drive.pack, Drive.unpack = pack, unpackLap

-- ---- controls ---------------------------------------------------------------------------------------------------------------
local held = {}
local pad = { x = 0, rt = 0, lt = 0, a = false, back = false, used = false }
local fingers = { left = {}, right = {}, go = {}, stop = {}, boost = {} } -- the touches on each button
local touch = { left = false, right = false, go = false, stop = false, boost = false }
--- Forgets every key, stick and finger, so that nothing stays pressed after a pause.
local function letGo()
	table.clear(held)
	for k in touch do
		touch[k] = false
		table.clear(fingers[k])
	end
	pad.x, pad.rt, pad.lt, pad.a, pad.back = 0, 0, 0, false, false
end
local function setPhase(p)
	Drive.phase = p
	if ui then
		ui.show()
	end
end
function Drive.pause()
	letGo()
	if Drive.phase == "run" or Drive.phase == "lights" then
		setPhase("pause")
	end
end
function Drive.resume()
	setPhase(if lights > 0 then "lights" else "run")
end
function Drive.nextCam()
	for i, q in CAMS do
		if q[1] == opts.cam then
			opts.cam = CAMS[i % #CAMS + 1][1]
			break
		end
	end
	saveOptions()
	if Drive.phase == "pause" and paintMenu then
		paintMenu() -- a press that lands just as the window loses the focus changes the camera under the open menu
	end
end
local function gears(d)
	if car and not opts.help.gears then
		car:shift(d)
	end
end
function Drive.reset()
	if car and Drive.phase == "run" then
		car:reset()
		say("Back on the road. This lap will not count.", true)
	end
end
local function setSound(on)
	opts.sound = on
	if not on and sound then
		sound:quiet()
	end
	saveOptions()
end
function Drive.go()
	if not car or not Drive.ready then
		return
	end
	car:roll()
	life:fresh()
	table.clear(splits)
	table.clear(splitAt)
	car.u, car.gear, car.help = 0, 1, opts.help
	lights, beeped = 3.2, 0
	msg.t = 0
	if opts.sound then
		sound:start()
	end
	setPhase("lights")
end
local function forward()
	-- the main button of the menu
	if Drive.phase == "pause" then
		Drive.resume()
	elseif Drive.phase == "menu" then
		Drive.go()
	end
end
local PRESS = {
	[KEY.P] = Drive.pause,
	[KEY.C] = Drive.nextCam,
	[KEY.R] = Drive.reset,
	[KEY.M] = function()
		setSound(not opts.sound)
	end,
	[KEY.E] = function()
		gears(1)
	end,
	[KEY.Q] = function()
		gears(-1)
	end,
	[KEY.ButtonY] = Drive.nextCam,
	[KEY.ButtonR1] = function()
		gears(1)
	end,
	[KEY.ButtonL1] = function()
		gears(-1)
	end,
	[KEY.DPadDown] = Drive.reset,
	[KEY.DPadUp] = Drive.pause,
	[KEY.ButtonSelect] = Drive.pause,
}
local links = {}
local function listen()
	local function on(signal, fn)
		table.insert(links, signal:Connect(fn))
	end
	on(UserInputService.InputBegan, function(input)
		local k = input.KeyCode
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if k == KEY.ButtonA then
			pad.a = true
		elseif k == KEY.ButtonX then
			pad.back = true
		end
		local playing = Drive.phase == "run" or Drive.phase == "lights"
		if not playing then
			if (k == KEY.P or k == KEY.DPadUp or k == KEY.ButtonSelect) and Drive.phase == "pause" then
				Drive.resume()
			elseif k == KEY.Return or k == KEY.KeypadEnter or (k == KEY.ButtonA and not GuiService.SelectedObject) then
				forward()
			elseif k == KEY.ButtonB and Drive.phase == "pause" then
				Drive.resume()
			end
			return
		end
		held[k] = true
		if PRESS[k] then
			PRESS[k]()
		end
	end)
	on(UserInputService.InputEnded, function(input)
		held[input.KeyCode] = nil
		if input.KeyCode == KEY.ButtonA then
			pad.a = false
		elseif input.KeyCode == KEY.ButtonX then
			pad.back = false
		elseif input.KeyCode == KEY.ButtonR2 then
			pad.rt = 0
		elseif input.KeyCode == KEY.ButtonL2 then
			pad.lt = 0
		elseif input.KeyCode == KEY.Thumbstick1 then
			pad.x = 0
		end
	end)
	on(UserInputService.InputChanged, function(input)
		local k = input.KeyCode
		if k == KEY.Thumbstick1 then
			pad.x = input.Position.X
		elseif k == KEY.ButtonR2 then
			pad.rt = input.Position.Z
		elseif k == KEY.ButtonL2 then
			pad.lt = input.Position.Z
		end
	end)
	on(UserInputService.WindowFocusReleased, Drive.pause)
	on(GuiService.MenuOpened, Drive.pause)
end
local function ease(v, to, up, down, dt)
	local r = (if math.abs(to) > math.abs(v) and to * v >= 0 then up else down) * dt
	return v + clamp(to - v, -r, r)
end
local function readInput(dt, speed)
	local run = Drive.phase == "run"
	local function any(...)
		for _, k in { ... } do
			if held[k] then
				return true
			end
		end
		return false
	end
	local st = (if any(KEY.Left, KEY.A) or touch.left then 1 else 0) - (if any(KEY.Right, KEY.D) or touch.right then 1 else 0)
	local th = if any(KEY.Up, KEY.W) or touch.go then 1 else 0
	local br = if any(KEY.Down, KEY.S, KEY.Space) or touch.stop then 1 else 0
	local boost = any(KEY.LeftShift, KEY.RightShift) or touch.boost or pad.a
	back = held[KEY.B] or pad.back
	-- keys are eased so that the car can be placed with taps
	local steer = ease(inp.steer, st, 4.6 - 2.4 * clamp(speed / 85, 0, 1), 7, dt)
	local t, b = ease(inp.throttle, th, 6, 9, dt), ease(inp.brake, br, 7, 10, dt)
	local sx = -math.sign(pad.x) * (math.max(0, math.abs(pad.x) - 0.07) / 0.93) ^ 1.5
	if math.abs(sx) > 0.01 or pad.rt > 0.02 or pad.lt > 0.02 then
		pad.used = true
	end
	if st ~= 0 or th + br > 0 then
		pad.used = false
	end
	if pad.used then
		steer, t, b = sx, pad.rt, pad.lt
	end
	inp.steer, inp.throttle, inp.brake, inp.boost = steer, if run then t else 0, if run then b else 0, boost and run
	return inp
end
local rumbling = 0
local function rumble(strong, weak, seconds)
	if not pad.used then
		return
	end
	rumbling = seconds
	pcall(function()
		HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Large, clamp(strong, 0, 1))
		HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, clamp(weak, 0, 1))
	end)
end

-- ---- getting ready ----------------------------------------------------------------------------------------------------------
local job = 0
local function reference()
	if opts.ghost == "none" or not car then
		ref, refName = nil, ""
	elseif opts.ghost == "best" and car.ghost then
		ref, refName = car.ghost, "your best"
	else
		ref, refName = sim, "the simulated lap"
	end
end
local function build()
	local cfg, tr = Store.active(), Circuit.track
	local rho = Vehicle.airDensity(S.cond)
	local lap = S.a
	local spec =
		EDrive.driveSpec(Sim.vehicle(cfg, rho), rho, tr.file, Circuits.CIRCUIT[S.circuit], Circuits.traitsOf(S.circuit), S.cond, S.compound, lap, S.fuel)
	car = EDrive.DriveCar.new(tr.road, spec, opts.help, tr.file.sectors)
	car:roll()
	car.u = 0
	car.best, car.ghost = best and best.time, best and best.ghost
	life = Driven.new(car, { compound = S.compound, cond = S.cond, mode = S.mode, track = Sim.track(S.circuit, 1), path = tr.path })
	life.opts, life.carId, life.carName = Store.lapOptions(), S.activeId, cfg.name
	Drive.life = life
	-- the simulated lap, ten times a second
	local d, c, j, h0 = {}, lap.ch, 1, nil
	local p: any = {}
	for k = 0, math.floor(lap.time * 10) do
		local t = k / 10
		while j < #c.t - 1 and c.t[j + 1] < t do
			j += 1
		end
		local f = clamp((t - c.t[j]) / math.max(1e-6, c.t[j + 1] - c.t[j]), 0, 1)
		local q = c.s[j] + (c.s[j + 1] - c.s[j]) * f
		tr.path:at(q, p)
		local h = p.h
		if h0 then
			h += math.floor((h0 - h) / (2 * math.pi) + 0.5) * 2 * math.pi
		end
		h0 = h
		for _, v in { t, p.x, p.y, p.z, h, q } do
			table.insert(d, v)
		end
	end
	sim = { time = lap.time, d = d }
	Drive.car = car
	reference()
end
--- Loads the road, the lap and the cars for the present choices. Start is offered when all of it is there.
function Drive.prepare()
	job += 1
	local mine = job
	Drive.ready = false
	car, Drive.car, best = nil, nil, nil
	if paintMenu then
		paintMenu() -- the best lap and the list of laps belong to the choice before
	end
	local function state(text, k)
		if ui and mine == job then
			ui.loading(text, k)
		end
	end
	local venue = Circuits.CIRCUIT[S.circuit].venue
	state(`Building {venue}`, 0)
	local track = Circuit.load(function(k)
		state(`Building {venue}`, k * 0.8)
	end)
	if mine ~= job then
		return
	end
	if not track then
		state("The circuit could not be built. Choose another one.", 0)
		return
	end
	state("Simulating the lap", 0.82)
	task.wait()
	Store.runLap()
	while mine == job and (S.busy or not S.a or not S.file or S.file.id ~= S.circuit) do
		if S.simError then
			state("This car could not complete a simulated lap. Change the car or the setup.", 0)
			return
		end
		task.wait()
	end
	local key = bestKey()
	if bests[key] == nil then
		bests[key] = unpackLap(Save.get(key)) or false
	end
	if mine ~= job then
		return
	end
	best = bests[key] or nil
	state("Preparing the car", 0.88)
	local shown = Circuit.car()
	local ok, err = pcall(shown.setConfig, shown, Store.active(), S.compound, function(k)
		state("Preparing the car", 0.88 + 0.08 * k)
	end)
	if not ok then
		warn("AERO car:", err)
	end
	if mine ~= job then
		return
	end
	shown:show()
	Circuit.ghost(Store.active())
	if mine ~= job then
		return
	end
	build()
	Drive.ready = true
	state(nil)
	if paintMenu then
		paintMenu()
	end
end

-- ---- marks on the road ------------------------------------------------------------------------------------------------------
local marks = { parts = {}, k = 0, last = {} }
local marksFolder = Instance.new("Folder")
marksFolder.Name = "TyreMarks"
local function lay(w, x, y, z, a)
	local l = marks.last[w]
	if not l then
		marks.last[w] = { x, y, z }
		return
	end
	local dx, dz = x - l[1], z - l[3]
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 0.5 then
		return
	end
	if d < 6 and a > 0.03 then
		marks.k = marks.k % 260 + 1
		local p = marks.parts[marks.k]
		if not p then
			p = Instance.new("Part")
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material, p.Color = Enum.Material.SmoothPlastic, Color3.fromRGB(14, 14, 15)
			marks.parts[marks.k] = p
			p.Parent = marksFolder
		end
		p.Size = V3(0.34 * STUD, 0.02, d * STUD * 1.02)
		p.CFrame = CFrame.lookAt(V3(l[1] + dx / 2, (l[2] + y) / 2 + 0.006, l[3] + dz / 2) * STUD, V3(x, y + 0.006, z) * STUD)
		p.Transparency = 1 - a
	end
	l[1], l[2], l[3] = x, y, z
end
local function clearMarks()
	marksFolder:ClearAllChildren()
	marks = { parts = {}, k = 0, last = {} }
end

-- ---- the driving line -------------------------------------------------------------------------------------------------------
local GREEN, AMBER, RED = Color3.new(0.13, 0.62, 0.25), Color3.new(0.93, 0.63, 0.13), Color3.new(0.9, 0.12, 0.1)
local need = {}
--- Colours the racing line for the speed the car has now: green to stay on the power, amber to lift, red to brake.
local function drawLine()
	local tr = Circuit.track
	local v = S.a.ch.v
	local n, long = #v, tr.path.length
	local function at(s)
		return v[math.floor(s % long / long * n) % n + 1]
	end
	local u2, far, st = math.max(car.u, 12) ^ 2, 60 + car.u * 3.4, long / 2048
	local m = math.ceil((far + 30) / st)
	local run, worst = 0, 0
	for i = m, 0, -1 do
		local d = i * st
		local w = math.min(at(car.s + d), at(car.s + d + 4)) * 0.97
		if d > 1 then
			run = (u2 - w * w) / (2 * d)
		end
		need[i] = run
	end
	for i = 1, m do
		worst = math.max(worst, need[i])
	end
	local base = car.s
	tr:guide(base, function(s)
		local d = s - base
		if d < -30 then
			d += long
		end
		if d > far or d < -12 then
			return nil
		end
		local i = clamp(math.floor(d / st + 0.5), 0, m)
		local w = at(s) * 0.97
		local slow = at(s + 12) < at(s) - 0.15 and w < car.u + 14
		local k = if slow then smooth(5, 22, math.max(need[i], 0, worst * 0.8)) else 0
		local fade = smooth(far, far * 0.7, d) * 0.62
		if k < 0.02 then
			return GREEN, 1 - fade * 0.5
		elseif k < 0.55 then
			return AMBER, 1 - fade
		end
		return RED, 1 - fade
	end)
end

-- ---- one frame --------------------------------------------------------------------------------------------------------------
local K = { h = 0, key = "", fov = 50, shake = 0, orbit = 0, clock = 0 }
local g: any, stuck, paintT, rumT, spin2, gap = {}, 0, 0, 0, 0, nil
local EYE = { cockpit = V3(1.30, 0.762, 0), nose = V3(-1.02, 0.42, 0), onboard = V3(1.75, 1.10, 0) }
local function camera(dt, px_, pz, jolt)
	local phase = Drive.phase
	local menu = phase == "menu"
	local key = if menu then "menu" else opts.cam .. (if back then "b" else "")
	local cut = K.key ~= key
	K.key = key
	local V = math.abs(car.u)
	K.shake = math.max(0, K.shake - dt * 2.5)
	K.clock += dt
	local j = (jolt * 0.012 + K.shake * 0.05) * math.sin(K.clock * 71)
	local j2 = (jolt * 0.010 + K.shake * 0.04) * math.sin(K.clock * 93 + 1)
	local way = if back then -1 else 1
	local up, eye, at, fov = Vector3.yAxis, nil, nil, 46
	local path = Circuit.track.path
	if menu then
		K.orbit += dt * 0.10
		local a = car.h + (if car.l > 0 then 1 else -1) * (0.62 + math.sin(K.orbit) * 0.22)
		eye = V3(px_ + math.cos(a) * 6.4, car.y + 1.35, pz - math.sin(a) * 6.4)
		at = V3(px_, car.y + 0.5, pz)
		fov = 34
	elseif opts.cam == "chase" then
		local dir = if V > 6 then car.h + clamp(math.atan2(car.v, math.max(V, 6)), -0.5, 0.5) * 0.6 else car.h
		local e = (dir - K.h + math.pi) % (2 * math.pi) - math.pi
		K.h = if cut then dir else K.h + e * (1 - math.exp(-dt * 8.5))
		local X, Z = math.cos(K.h) * way, -math.sin(K.h) * way
		local dist = 5.7 + 1.1 * smooth(0, 90, V) + clamp(car.ax, -40, 14) * 0.012
		local i = path:idx(car.s - dist * way) + 1
		local y = math.max(path.cy[i] - car.l * math.tan(path.bank[i]) + 1.3, car.y + 1.72 - dist * math.tan(car.pitch) * way)
		eye = V3(px_ + X * dist, y + j, pz + Z * dist)
		at = V3(px_ - X * 6, car.y + 0.8 + 5 * math.tan(car.pitch) * way, pz - Z * 6)
		fov = 48 + 16 * smooth(20, 95, V)
	else
		local E = EYE[opts.cam]
		local q = E.X - Circuit.REF
		eye = V3(px_ + q * math.cos(car.h), car.y + E.Y - q * math.tan(car.pitch) + j * 0.6, pz - q * math.sin(car.h))
		local a = car.h + car.delta * (if opts.cam == "cockpit" then 0.55 else 0.2)
		local R = 20
		local ty = if back
			then eye.Y - 0.8
			else eye.Y + R * math.tan(car.pitch) - (if opts.cam == "cockpit" then 0.5 elseif opts.cam == "nose" then 0.3 else 1.5)
		up = CFrame.fromAxisAngle(V3(-math.cos(car.h), 0, math.sin(car.h)), -car.bank * 0.8 + car.ay / 9.81 * 0.004) * up
		at = V3(eye.X - math.cos(a) * R * way + j2, ty + j2 * 4, eye.Z + math.sin(a) * R * way)
		fov = (if opts.cam == "cockpit" then 66 else 64) + 7 * smooth(30, 95, V)
	end
	fov = if cut then fov else K.fov + (fov - K.fov) * (1 - math.exp(-dt * 6))
	K.fov = fov
	local w, h = Stage.free()
	Stage.aim(CFrame.lookAt(eye * STUD, at * STUD, up), if w / h < 1.2 then math.min(88, fov * 1.2) else fov)
end
local FAST, SLOW = Color3.fromHex("#62d48a"), Color3.fromHex("#ff7a6b")
--- Notes the time of one sector and how it compares with the lap being raced.
local function split(n, t)
	if n == 1 then
		table.clear(splits)
		table.clear(splitAt)
	end
	local own = t - (splitAt[n - 1] or 0)
	splitAt[n] = t
	local color = C.ink
	if ref then
		local mark = Circuit.track.file.sectors
		local from = if n > 1 then EDrive.ghostTime(ref, mark[n - 1]) else 0
		local to = if n < 3 then EDrive.ghostTime(ref, mark[n]) else ref.time
		color = if own <= to - from then FAST else SLOW
	end
	splits[n] = { string.format("%.2f", own), color }
end
--- Keeps a finished lap for the telemetry lab and looks for the corners that cost most.
local function keepLap(e)
	local lap = life:finish({ time = e.time, sectors = splitAt, valid = e.valid, like = S.a })
	if not lap then
		return
	end
	local number = 1
	for _, q in Driven.laps(S.circuit) do
		number = math.max(number, q.number + 1)
	end
	local entry = Driven.keep({
		circuit = S.circuit,
		number = number,
		lap = lap,
		carId = life.carId,
		name = life.carName,
		opts = life.opts,
	})
	local file, like = Circuit.track.file, S.a
	task.defer(function()
		entry.losses = Driven.losses(file, lap, like, 3)
	end)
end
local function frame(dt)
	local tr = Circuit.track
	local shown = Rig.car()
	if not tr or not car or not shown or #shown.items == 0 then
		return
	end
	Stage.enabled = false
	local run = Drive.phase == "run"
	readInput(dt, car.u)
	if Drive.pilot and run then
		Drive.pilot(car, inp)
	end
	car.help = opts.help
	if Drive.phase == "lights" then
		lights = math.max(0, lights - dt)
		local k = math.min(5, math.floor((3.2 - lights) / 0.5))
		if k > beeped then
			beeped = k
			if opts.sound then
				sound:beep(420)
			end
		end
		tr:setLights(k)
		car.rpm += (9200 - car.rpm) * math.min(1, dt * 2)
		if lights == 0 then
			tr:setLights(0)
			if opts.sound then
				sound:beep(840, 0.3)
			end
			setPhase("run")
		end
	end
	local before, crossed = car.lap, false
	if run then
		life.constant = opts.help.keep
		car:step(dt, inp)
	end
	for _, e in car.events do
		if e.kind == "hit" then
			if opts.sound then
				sound:hit(e.force)
			end
			K.shake = math.min(1, e.force / 10)
			rumble(e.force / 12, 0.5, 0.22)
		elseif e.kind == "lap" then
			local t = UI.lapText(e.time)
			crossed = true
			split(3, e.time)
			keepLap(e)
			if e.best then
				best = { time = e.time, car = Store.active().name, tyre = S.compound, date = os.time(), ghost = car.ghost }
				bests[bestKey()] = best
				Save.put(bestKey(), pack(best))
				say(`{t}. Your best lap here.`, false, 5)
			else
				say(if e.valid then t else `{t}. Not counted: the car left the road.`, not e.valid, 5)
			end
		elseif e.kind == "sector" then
			split(e.n, e.time)
			if not ref then
				continue
			end
			local d = e.time - EDrive.ghostTime(ref, tr.file.sectors[e.n])
			say(`Sector {e.n}: {if d >= 0 then "+" else "\u{2212}"}{string.format("%.2f", math.abs(d))} s to {refName}`, d > 0)
		end
	end
	table.clear(car.events)
	if run then
		if car.lap ~= before and not crossed then
			life:forget() -- the line was crossed without a whole lap
		end
		life:update(dt, inp)
		if car.wrong and math.abs(car.u) > 4 and msg.t < 0.3 then
			say("Wrong way", true, 0.6)
		end
		stuck = if math.abs(car.u) < 2.5 and inp.throttle > 0.5 and car.off then stuck + dt else 0
		if stuck > 1.6 and msg.t < 0.3 then
			say(
				if pad.used
					then "D-pad down takes you back to the road"
					elseif TOUCH then "Reset takes you back to the road"
					else "Press R to go back to the road",
				true,
				1
			)
		end
	end
	msg.t = math.max(0, msg.t - dt)
	reference()
	gap = if ref and car.running then car.lapT - EDrive.ghostTime(ref, car.s) else nil
	local live = run or Drive.phase == "lights"
	if opts.sound then
		if live then
			sound:start()
		end
		sound:update(car, if run then inp.throttle elseif live then 0.25 else 0, S.cond.wetness, live, dt)
	end
	rumbling -= dt
	rumT -= dt
	if run and rumT < 0 and (car.rough > 0.3 or car.slip > 0.5) then
		rumT = 0.1
		rumble(car.rough * 0.5, car.slip * 0.35, 0.11)
	elseif rumbling < 0 and rumbling > -1 then
		rumbling = -2
		if pad.used then
			pcall(function()
				HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Large, 0)
				HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, 0)
			end)
		end
	end
	paintT -= dt
	if paintT < 0 then
		paintT = 0.08
		if opts.line then
			drawLine()
		else
			tr:guide(0, nil)
		end
	end
	-- the car
	local sh = car.a - Circuit.REF
	local fx, fz = -math.cos(car.h), math.sin(car.h)
	local x, z = car.x + fx * sh, car.z + fz * sh
	local heights = car:heights()
	local jolt = car.rough * math.min(1, math.abs(car.u) / 30)
	Circuit.place(shown, x, car.y, z, car.h, car.pitch, car.bank)
	shown.hF = heights[1] + jolt * 0.004 * math.sin(car.s * 3.9)
	shown.hR = heights[2] + jolt * 0.004 * math.sin(car.s * 3.9 + 1)
	shown.roll = -car.ay / 9.81 * 0.0021
	shown.steer, shown.spin, shown.front, shown.rear = car.delta, car.spin, car.mode, car.mode
	shown:setBrakeGlow(car.bF, car.bR)
	local head = opts.cam == "cockpit" and Drive.phase ~= "menu"
	if shown.headless ~= head then
		shown.headless = head
		shown:show()
	end
	shown:place()
	if head then
		Circuit.drawDash(shown, {
			rpm = car.rpm,
			gear = if car.u < -0.3 then 0 else car.gear,
			v = math.abs(car.u),
			soc = car.soc / 1e6,
			ers = car.ers / 1000,
			mode = car.mode,
			t = car.lapT,
		})
	else
		Circuit.dash.Parent = nil
	end
	for w = 1, 2 do
		local sd = if w == 1 then 1 else -1
		lay(
			w,
			car.x - fx * 1.65 + math.sin(car.h) * 0.62 * sd,
			car.y,
			car.z - fz * 1.65 + math.cos(car.h) * 0.62 * sd,
			if run and car.rough < 0.4 then car.slip * 0.5 else 0
		)
	end
	-- the ghost
	local other = Circuit.ghostCar
	if other then
		local on = ref ~= nil and car.running and car.lapT < ref.time
		if on then
			EDrive.ghostAt(ref, car.lapT, g)
			local i = tr.path:idx(g.s) + 1
			local away = math.sqrt((g.x - x) ^ 2 + (g.z - z) ^ 2)
			local eye = Stage.camera.CFrame.Position / STUD
			on = away >= 1 and math.sqrt((g.x - eye.X) ^ 2 + (g.z - eye.Z) ^ 2) >= 2.6
			if on then
				spin2 += math.abs(car.u) * dt / 0.355
				other.spin = spin2
				Circuit.place(other, g.x, g.y, g.z, g.h, tr.path.pitch[i], tr.path.bank[i])
				other:place()
				Circuit.fadeGhost(1 - 0.45 * math.min(1, away / 9))
			end
		end
		other.model.Parent = if on then Stage.world else nil
	end
	camera(dt, x, z, jolt)
	Circuit.trail(shown, math.abs(car.u), S.cond.wetness, heights[1] * 1000, run, if run and car.rough < 0.4 then car.slip else 0)
	if ui then
		ui.frame(dt)
	end
end

-- ---- the screen -------------------------------------------------------------------------------------------------------------
local KEYS = {
	{ "Steer", "A and D, or left and right", "Left stick" },
	{ "Throttle", "W or up", "Right trigger" },
	{ "Brake, reverse", "S, down or space", "Left trigger" },
	{ "Boost", "Shift", "A" },
	{ "Gears", "Q and E", "Bumpers" },
	{ "Camera, look back", "C, B", "Y, X" },
	{ "Back on the road", "R", "D-pad down" },
	{ "Pause, sound", "P, M", "D-pad up" },
}
local function screen()
	local root = new("Frame", { Name = "Drive", Size = UDim2.fromScale(1, 1), Parent = UI.root })
	local self = { root = root }
	local hud = new("Frame", { Size = UDim2.fromScale(1, 1), Visible = false, Parent = root })
	-- instruments
	local mid = new("Frame", { Size = px(452, 88), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Parent = hud })
	local instruments = Hud.instruments(mid)
	-- g-force and pedals
	local right = new("Frame", { Size = px(212, 170), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14), Parent = hud })
	local ballHost = new("Frame", { Size = px(92, 92), AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = right })
	local ball = Hud.ball(ballHost, 46, 5)
	local box = Hud.frame(right, 212, 66)
	box.AnchorPoint, box.Position = Vector2.new(0, 1), UDim2.fromScale(0, 1)
	local trace = Hud.pedalTrace(box, 212, 66)
	local ring, ringAt, ringT = {}, 0, 0
	for i = 0, 105 do
		ring[i] = { 0, 0 }
	end
	-- map
	local mapHost = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#171716"),
		BackgroundTransparency = 0.25,
		Size = px(186, 146),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Parent = hud,
	})
	UI.stroke(mapHost, C.line)
	local map, mapOf
	-- timing
	local time = Hud.frame(hud, 226, 142)
	time.AnchorPoint, time.Position = Vector2.new(1, 0), UDim2.new(1, -14, 0, 60)
	local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local now = Hud.text(time, 12, 24, 200, LEFT, 27, C.white, F.num)
	local off = Hud.text(time, 214, 54, 200, RIGHT, 16, C.ink, F.num)
	local offName = Hud.text(time, 12, 54, 140, LEFT, 13.5, C.ink3, F.text)
	local thirds = {}
	for n = 1, 3 do
		new("Frame", {
			BackgroundColor3 = C.line2,
			Size = px(62, 2),
			Position = px(12 + (n - 1) * 70, 68),
			Parent = time,
		})
		thirds[n] = Hud.text(time, 12 + (n - 1) * 70, 80, 64, LEFT, 14.5, C.ink3, F.num)
	end
	Hud.text(time, 12, 104, 60, LEFT, 13.5, C.ink3, F.text).Text = "Last"
	local last = Hud.text(time, 214, 104, 130, RIGHT, 14.5, C.ink, F.num)
	Hud.text(time, 12, 125, 60, LEFT, 13.5, C.ink3, F.text).Text = "Best"
	local top = Hud.text(time, 214, 125, 130, RIGHT, 14.5, C.ink, F.num)
	-- tyres
	local rubber, setRubber = Hud.tyres(hud)
	rubber.AnchorPoint, rubber.Position = Vector2.new(0, 1), UDim2.new(0, 208, 1, -14)
	-- lamps and messages
	local lamps, lampRow =
		{}, new("Frame", {
			BackgroundColor3 = Color3.fromHex("#121211"),
			Size = px(286, 62),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 84),
			Visible = false,
			Parent = hud,
		})
	UI.stroke(lampRow, C.line2)
	for k = 1, 5 do
		lamps[k] = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#32322f"),
			Size = px(42, 42),
			Position = px(12 + (k - 1) * 55, 10),
			Parent = lampRow,
		}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	end
	local word = new("TextLabel", {
		Text = "",
		TextSize = 21,
		FontFace = F.head,
		TextColor3 = C.white,
		BackgroundColor3 = Color3.fromHex("#121211"),
		BackgroundTransparency = 0.2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = px(0, 40),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 158),
		Visible = false,
		Parent = hud,
	})
	UI.pad(word, 16, 0)
	-- buttons that stay on the screen
	local _, bar = UI.topbar()
	local down = math.max(62, bar + 8) -- below Roblox's own buttons
	local row = new("Frame", { Size = px(300, 27), Position = UDim2.new(0, 14, 0, down), Parent = hud })
	UI.list(row, 6, true)
	UI.button(row, "Pause", Drive.pause, { small = true })
	UI.button(row, "Camera", Drive.nextCam, { small = true })
	UI.button(row, "Reset", Drive.reset, { small = true })
	-- touch controls
	local shifters, pads = {}, new("Frame", { Size = UDim2.fromScale(1, 1), Parent = hud })
	if TOUCH then
		mapHost.Position = UDim2.new(0, 14, 0, down + 34)
		mapHost.AnchorPoint = Vector2.zero
		right.Visible = false
		for _, q in
			{
				{ "left", "Left", 0, 18, 104, 104 },
				{ "right", "Right", 0, 132, 104, 104 },
				{ "go", "Go", 1, -122, 104, 128 },
				{ "stop", "Brake", 1, -236, 104, 104 },
				{ "boost", "Boost", 1, -122, 104, 52 },
				{ "down", "\u{2212}", 1, -236, 49, 52 },
				{ "up", "+", 1, -181, 49, 52 },
			}
		do
			local gear = if q[1] == "up" then 1 elseif q[1] == "down" then -1 else nil
			local up = if q[1] == "boost" then -154 elseif gear then -130 else -18
			local b = new("TextButton", {
				Text = q[2],
				TextSize = 18,
				FontFace = F.head,
				TextColor3 = C.white,
				BackgroundColor3 = C.lift,
				BackgroundTransparency = 0.45,
				Size = px(q[5], q[6]),
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(q[3], q[4], 1, up),
				Parent = pads,
			})
			UI.stroke(b, C.line2)
			if gear then
				b.TextSize = 24
				table.insert(shifters, b)
				b.Activated:Connect(function()
					gears(gear)
				end)
				continue
			end
			local on = fingers[q[1]]
			b.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					on[input] = true
					touch[q[1]] = true
				end
			end)
			b.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					on[input] = nil
					touch[q[1]] = next(on) ~= nil
				end
			end)
		end
	end

	-- the menu
	local veil = new("Frame", { BackgroundColor3 = C.obsidian, Size = UDim2.fromScale(1, 1), Active = true, ZIndex = 5, Parent = root })
	local shade = new("Frame", {
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 0.6,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 5,
		Parent = root,
	})
	local card = new("Frame", { BackgroundColor3 = Color3.fromHex("#1e1e1d"), Active = true, ZIndex = 6, Parent = root })
	UI.stroke(card, C.line2)
	local title = new("TextLabel", {
		Text = "Drive",
		TextSize = 24,
		FontFace = F.bold,
		TextColor3 = C.white,
		TextXAlignment = LEFT,
		Size = UDim2.new(1, -32, 0, 44),
		Position = px(16, 6),
		ZIndex = 7,
		Parent = card,
	})
	local load = new("Frame", { Size = UDim2.new(1, -32, 0, 34), Position = UDim2.new(0, 16, 1, -92), ZIndex = 7, Parent = card })
	local loadWord = new("TextLabel", {
		Text = "",
		TextSize = 14.5,
		FontFace = F.text,
		TextColor3 = C.ink2,
		TextXAlignment = LEFT,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, 0, 0, 20),
		ZIndex = 7,
		Parent = load,
	})
	local loadBar = new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 3), Position = px(0, 24), ZIndex = 7, Parent = load })
	local loadFill = new("Frame", { BackgroundColor3 = C.scarlet, Size = UDim2.fromScale(0, 1), ZIndex = 8, Parent = loadBar })
	local foot = new("Frame", { Size = UDim2.new(1, -32, 0, 32), Position = UDim2.new(0, 16, 1, -48), ZIndex = 7, Parent = card })
	UI.list(foot, 8, true)
	local start = UI.button(foot, "Start", forward, { go = true, width = 118 })
	local again = UI.button(foot, "Start again", Drive.go)
	local change = UI.button(foot, "Change car", function()
		setPhase("menu")
		K.key = ""
		if sound then
			sound:stop()
		end
	end)
	UI.button(foot, "Leave", function()
		Drive.leave()
	end)
	local list = UI.scroll(card, UDim2.new(1, 0, 1, -150), px(0, 50))
	list.ZIndex = 7
	local function line(name)
		local f = new("Frame", { Size = UDim2.new(1, 0, 0, 34), LayoutOrder = UI.order(list), Parent = list })
		new("TextLabel", {
			Text = name,
			TextSize = 15,
			FontFace = F.text,
			TextColor3 = C.ink2,
			TextXAlignment = LEFT,
			Size = px(104, 34),
			Position = px(16, 0),
			Parent = f,
		})
		local h = new("Frame", { Size = UDim2.new(1, -136, 0, 27), Position = px(120, 3), Parent = f })
		UI.list(h, 6, true)
		return h
	end
	paintMenu = function()
		if not root.Parent then
			return
		end
		UI.clear(list)
		local menu = Drive.phase == "menu"
		title.Text = if menu then "Drive" else "Paused"
		if menu then
			UI.select(line("Circuit"), App.circuitOptions, S.circuit, function(v)
				Store.setCircuit(v)
				task.spawn(Drive.prepare)
			end)
			UI.select(
				line("Car"),
				function()
					local o = {}
					for i, c in S.configs do
						o[i] = { c.id, c.name }
					end
					return o
				end,
				S.activeId,
				function(v)
					Store.set({ activeId = v })
					task.spawn(Drive.prepare)
				end
			)
			local w = if S.cond.wetness > 0.45 then 0.65 elseif S.cond.wetness > 0.1 then 0.3 else 0
			UI.seg(line("Weather"), { { 0, "Dry" }, { 0.3, "Damp" }, { 0.65, "Wet" } }, w, function(v)
				local c = table.clone(S.cond)
				c.wetness = v
				-- the worn tyres of a race lap do not go along
				Store.set({ cond = c, compound = if v == 0 then "soft" elseif v == 0.3 then "intermediate" else "wet", tyre = false, lapNote = false })
				task.spawn(Drive.prepare)
			end, { width = "fill" })
			local tyres = {}
			for i, c in { "soft", "medium", "hard", "intermediate", "wet" } do
				tyres[i] = { c, Vehicle.COMPOUNDS[c].label }
			end
			UI.select(line("Tyres"), tyres, S.compound, function(v)
				Store.set({ compound = v, tyre = false, lapNote = false })
				task.spawn(Drive.prepare)
			end)
			local fuels, listed = {}, false
			for _, v in { 5, 12, 30, 60 } do
				listed = listed or v == S.fuel
				table.insert(fuels, { v, `{v} kg` })
			end
			if not listed then
				table.insert(fuels, 1, { S.fuel, string.format("%.0f kg", S.fuel) })
			end
			UI.select(line("Fuel"), fuels, S.fuel, function(v)
				Store.set({ fuel = v, tyre = false, lapNote = false })
				task.spawn(Drive.prepare)
			end)
		end
		UI.seg(line("Camera"), CAMS, opts.cam, function(v)
			opts.cam = v
			saveOptions()
		end, { width = "fill" })
		UI.seg(line("Race against"), { { "best", "My best" }, { "sim", "Simulation" }, { "none", "Nobody" } }, opts.ghost, function(v)
			opts.ghost = v
			saveOptions()
		end, { width = "fill" })
		if best and menu and Drive.ready then
			local n = new("TextLabel", {
				Text = `Your best here is {UI.lapText(best.time)}, {best.car}, {string.lower((Vehicle.COMPOUNDS[best.tyre] or { label = "" }).label)} tyres.`,
				TextSize = 14,
				FontFace = F.text,
				TextColor3 = C.ink3,
				TextWrapped = true,
				TextXAlignment = LEFT,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = UI.order(list),
				Parent = list,
			})
			UI.pad(n, 120, 4, 16, 4)
		end
		local laps = Driven.laps(S.circuit)
		if #laps > 0 then
			local box = UI.box(list, { pad = { 16, 8, 16, 6 }, gap = 5 })
			UI.text(box, "Your laps", { size = 16.5, font = F.bold })
			local rows = {}
			for i, q in laps do
				local r = q.lap.sectors
				rows[i] = {
					tostring(q.number),
					{ UI.lapText(q.lap.time), if q.lap.valid then C.ink else C.bad },
					string.format("%.2f", r[1]),
					string.format("%.2f", r[2]),
					string.format("%.2f", r[3]),
				}
			end
			UI.table(box, { { "Lap", 0.8, true }, { "Time", 1.9 }, { "1", 1.4 }, { "2", 1.4 }, { "3", 1.4 } }, rows, {
				onClick = function(i)
					Drive.leave(laps[i])
				end,
			})
			UI.note(box, UI.words("Click a lap to open it in Telemetry, beside the simulated lap. Red laps left the road."))
			local worst = laps[1].losses
			if worst and #worst > 0 then
				UI.text(box, `Where lap {laps[1].number} lost time to the simulation`, { size = 14.5, color = C.ink2 })
				for _, q in worst do
					UI.text(
						box,
						`Turn {q.n}{if q.name then `, {q.name}` else ""}: {string.format("%.2f", q.dt)} s. {UI.why(q.why[1] or "")}`,
						{ size = 14, color = C.ink3 }
					)
				end
			end
			if not menu then
				UI.button(box, "Fresh tyres and fuel", function()
					life:fresh()
					say("Fresh tyres and fuel", false, 3)
					Drive.resume()
				end, { small = true })
			end
		end
		local help = UI.box(list, { pad = { 16, 8, 16, 6 }, gap = 0 })
		UI.text(help, "Help", { size = 16.5, font = F.bold })
		for _, q in
			{
				{ "line", "Racing line with braking colours" },
				{ "steer", "Steering that stays within the grip" },
				{ "stability", "Slide recovery" },
				{ "traction", "Traction control" },
				{ "brakes", "Brakes that do not lock" },
				{ "gears", "Automatic gears" },
				{ "keep", "Tyres that keep their grip" },
				{ "sound", "Sound" },
			}
		do
			UI.check(help, q[2], if q[1] == "line" or q[1] == "sound" then opts[q[1]] else opts.help[q[1]], function(on)
				if q[1] == "line" then
					opts.line = on
				elseif q[1] == "sound" then
					setSound(on)
				else
					opts.help[q[1]] = on
				end
				saveOptions()
			end)
		end
		local keys = UI.box(list, { pad = { 16, 6, 16, 10 }, gap = 0 })
		if TOUCH then
			UI.text(keys, "Controls", { size = 16.5, font = F.bold })
			UI.note(
				keys,
				"Steer with the buttons on the left. Go, brake and boost are on the right. Holding Brake at a standstill reverses. Shift buttons appear when automatic gears are off."
			)
		else
			UI.table(keys, { { "Controls", 2.4, true }, { "Keyboard", 3.4, true }, { "Controller", 2, true } }, KEYS)
		end
		if S.lapsOff then
			UI.note(keys, "Best laps here last until you leave, because Roblox did not load your saved data.")
		end
		start:set({ text = if menu then "Start" else "Continue", enabled = Drive.ready })
		again.gui.Visible, change.gui.Visible = not menu, not menu
	end
	function self.loading(text, k)
		load.Visible = text ~= nil
		list.Size = UDim2.new(1, 0, 1, if text then -150 else -110) -- the room of the loading bar goes to the choices
		veil.Visible = text ~= nil and car == nil
		if text then
			loadWord.Text = text
			loadFill.Size = UDim2.fromScale(clamp(k or 0, 0, 1), 1)
		end
		start:set({ enabled = Drive.ready })
	end
	function self.fit()
		local W, H = UI.size.X, UI.size.Y
		card.Size = px(math.min(432, W - 24), math.min(640, H - 80))
		card.Position = px(math.min(56, (W - 432) / 2), math.max(60, (H - math.min(640, H - 80)) / 2 + 10))
		Stage.setView(0, 0, W * UI.scale, H * UI.scale)
		if Drive.phase == "menu" and W > 900 then
			-- the car stands in the part the menu leaves free
			Stage.setView(480 * UI.scale, 0, W * UI.scale, H * UI.scale)
		end
	end
	function self.show()
		local p = Drive.phase
		card.Visible = p == "menu" or p == "pause"
		shade.Visible = p == "pause"
		hud.Visible = p ~= "menu"
		-- the menu lies over these
		row.Visible, pads.Visible, mapHost.Visible = p ~= "pause", p ~= "pause", p ~= "pause"
		for _, b in shifters do
			b.Visible = not opts.help.gears
		end
		lampRow.Visible = p == "lights"
		self.fit()
		if card.Visible then
			paintMenu()
		end
	end
	local slow = 0
	function self.frame(dt)
		if not hud.Visible or not car then
			return
		end
		ringT += dt
		if ringT >= 8 / 105 then
			ringT = 0
			ringAt = (ringAt + 1) % 106
			ring[ringAt] = { inp.throttle, inp.brake }
			trace.paint(function(k)
				local q = ring[(ringAt + 1 + math.floor(k * 105)) % 106]
				return q[1], q[2]
			end)
		end
		word.Visible = msg.t > 0
		if word.Visible then
			word.Text = msg.text
			word.TextColor3 = if msg.bad then Color3.fromHex("#ffb3a8") else C.white
		end
		if Drive.phase == "lights" then
			local k = math.min(5, math.floor((3.2 - lights) / 0.5))
			for i, l in lamps do
				l.BackgroundColor3 = if i <= k then Color3.fromHex("#ff2a1c") else Color3.fromHex("#32322f")
			end
		end
		slow += dt
		if slow < 0.033 then
			return
		end
		slow = 0
		mid.Visible = opts.cam ~= "cockpit" or TOUCH -- it would cover the wheel's display, which shows the same; on a phone that is too small to read
		rubber.Visible = UI.size.X > 1080 and Drive.phase ~= "pause"
		if rubber.Visible then
			setRubber(life.surf, life.C, (life.wearF + life.wearR) / 2, life:fuelLeft(), car.bF)
		end
		for n = 1, 3 do
			local q = splits[n]
			Hud.write(thirds[n], if q then q[1] else "")
			thirds[n].TextColor3 = if q then q[2] else C.ink3
		end
		instruments({
			v = math.abs(car.u),
			rpm = car.rpm,
			gear = if car.u < -0.3 then -1 else car.gear,
			throttle = inp.throttle,
			brake = inp.brake,
			ers = car.ers / 1000,
			soc = car.soc / 1e6,
			percent = true,
			boost = inp.boost and car.ers > 0,
			left = if car.mode > 0.5 then "Straight mode" else "Corner mode",
			right = if not car.running then "Out lap" elseif car.valid then `Lap {car.lap}` else "Lap not counted",
			rightColor = if car.running and not car.valid then C.bad else C.ink,
		})
		ball(car.ax / 9.81, car.ay / 9.81)
		Hud.write(now, if car.running then UI.lapText(car.lapT, 2) else "Out lap")
		now.TextColor3 = if car.running and not car.valid then C.bad else C.white
		Hud.write(offName, if ref then `to {refName}` else "")
		Hud.write(off, if gap then UI.signed(gap, 2) else "")
		off.TextColor3 = if gap and gap > 0 then SLOW else FAST
		Hud.write(last, UI.lapText(car.last))
		Hud.write(top, UI.lapText(car.best))
		if mapOf ~= S.circuit then
			mapOf = S.circuit
			mapHost:ClearAllChildren()
			UI.stroke(mapHost, C.line)
			map = Hud.map(mapHost, Circuit.track.file, { dots = 2 })
		end
		map.set(1, car.s)
		map.set(2, if ref and car.running and car.lapT < ref.time and g.s then g.s else nil)
	end
	return self
end

-- ---- in and out -------------------------------------------------------------------------------------------------------------
local resized, came
function Drive.enter()
	if Drive.on then
		return
	end
	Drive.on = true
	App.driving = true
	came = S.lab
	Store.showLap(false)
	App.close()
	App.hide(true)
	sound = sound or DriveSound.new()
	marksFolder.Parent = Stage.world
	K.key, msg.t = "", 0
	Drive.phase = "menu"
	ui = screen()
	resized = UI.resized:Connect(function()
		if ui then
			ui.fit()
		end
	end)
	ui.show()
	listen()
	Circuit.show()
	if Circuit.track then
		Circuit.track:paint(nil)
		Circuit.track.labels.Parent = nil
	end
	Stage.enabled = false
	Stage.onFrame = frame
	task.spawn(function()
		readOptions()
		if Drive.on and Drive.phase == "menu" and ui then
			paintMenu()
		end
	end)
	task.spawn(Drive.prepare)
end
--- show: a driven lap to open in the telemetry lab.
function Drive.leave(show)
	if not Drive.on then
		return
	end
	Drive.on, App.driving = false, false
	Stage.onFrame = nil
	job += 1
	for _, l in links do
		l:Disconnect()
	end
	table.clear(links)
	letGo()
	resized:Disconnect()
	if sound then
		sound:destroy()
		sound = nil
	end
	clearMarks()
	marksFolder.Parent = nil
	if Circuit.track then
		Circuit.track:guide(0, nil)
		Circuit.track:setLights(0)
	end
	local shown = Rig.car()
	if shown then
		shown.headless = false
		shown.model.Parent = nil
		shown.steer, shown.roll = 0, 0
	end
	Circuit.hide()
	car, Drive.car, Drive.ready = nil, nil, false
	life, Drive.life = nil, nil
	ui.root:Destroy()
	ui, paintMenu = nil, nil
	App.hide(false)
	App.open(if show then "telemetry" else came)
	if show then
		Store.showLap(show)
	end
end
App.startDrive = Drive.enter
return Drive
