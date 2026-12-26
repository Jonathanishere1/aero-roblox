--!native
-- The circuit around the car: builds the track when it is needed, places the cars on it, and holds the replay's cameras,
-- the spray and sparks, and the display on the steering wheel. Used by the replay and by the drive mode.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local EMath = require(Shared.engine.Math)
local Circuits = require(Shared.data.Circuits)
local Client = script.Parent
local Assets = require(Client.Assets)
local Canvas = require(Client.Canvas)
local Car = require(Client.Car)
local Rig = require(Client.Rig)
local Sky = require(script.Parent.Sky)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local Track = require(Client.Track)
local UI = require(Client.UI)
local S = Store.S
local STUD = Assets.STUD
local clamp, lerp, smooth = math.clamp, EMath.lerp, EMath.smooth
local V3 = Vector3.new

local Circuit: any = { REF = 1.75, track = nil, active = false }
local REF = Circuit.REF

-- ---- the track --------------------------------------------------------------------------------------------------------------
function Circuit.wetOf(w)
	return if w > 0.45 then 0.65 elseif w > 0.1 then 0.3 else 0
end
local job = 0
local building -- what is being built: { id, wet, job, tell }
--- Makes sure the chosen circuit is built for the chosen weather. progress(share). Returns the track, or nil when another was asked for.
function Circuit.load(progress)
	local id, wet = S.circuit, Circuit.wetOf(S.cond.wetness)
	local t = Circuit.track
	if t and t.file.id == id and t.wet == wet then
		return t
	end
	if building and building.job == job and building.id == id and building.wet == wet then
		-- the same one is being built for an earlier request, so this one waits for it
		local b = building
		b.tell = progress or b.tell
		while building == b and b.job == job do
			task.wait()
		end
		t = Circuit.track
		return if t and t.file.id == id and t.wet == wet then t else nil
	end
	job += 1
	local mine = job
	local b = { id = id, wet = wet, job = mine, tell = progress }
	building = b
	local half
	if t then
		Circuit.track = nil
		Sky.drop(t)
		t:destroy()
	end
	Assets.eager = true
	local ok, made = xpcall(function()
		local file = Circuits.load(id)
		return Track.new(file, wet, function(k, part)
			half = part
			if mine ~= job then
				error("another circuit", 0)
			end
			if b.tell then
				b.tell(k)
			end
		end)
	end, function(e)
		return if e == "another circuit" then e else `{e}\n{debug.traceback()}`
	end)
	if mine == job then
		Assets.eager = false
	end
	if building == b then
		building = nil
	end
	if mine ~= job then
		if half then
			half:destroy()
		end
		return nil
	end
	if not ok then
		if half then
			half:destroy()
		end
		warn("AERO circuit:", made)
		UI.toast("The circuit could not be built.", true)
		return nil
	end
	Circuit.track = made
	if Circuit.active then
		made.model.Parent = Stage.world
		Sky.show(made)
		task.spawn(made.flood, made, true)
	end
	return made
end
function Circuit.show()
	Circuit.active = true
	local t = Circuit.track
	if t then
		t.model.Parent = Stage.world
		Sky.show(t)
		task.spawn(t.flood, t, true)
	end
end
function Circuit.hide()
	Circuit.active = false
	Sky.hide()
	job += 1
	Assets.eager = false -- a circuit that was being built is given up
	if Circuit.track then
		Circuit.track.model.Parent = nil
		Circuit.track.labels.Parent = nil
		Circuit.track:flood(false)
	end
	for _, o in { Circuit.fx, Circuit.dash, Circuit.dot } do
		o.Parent = nil
	end
	if Circuit.ghostCar then
		Circuit.ghostCar.model.Parent = nil
	end
	Stage.enabled = true
end

-- ---- cars -------------------------------------------------------------------------------------------------------------------
--- The full car, ready for the road.
function Circuit.car()
	local c = Rig.make(1)
	c.apart, c.xray, c.only, c.open, c.dim, c.mark, c.hint, c.fade = 0, nil, nil, nil, nil, nil, nil, nil
	c.model.Parent = Stage.world
	return c
end
--- A see-through car for comparison. Loaded once and changed when the configuration changes.
function Circuit.ghost(config)
	local g = Circuit.ghostCar
	if not g then
		g = Car.new(Stage.world, "far")
		Circuit.ghostCar = g
	end
	local ok, err = pcall(function()
		g:setConfig(config, S.compound)
		g:setGhost(Color3.fromHex("#7fd6ee"), 0.55)
	end)
	if not ok then
		warn("AERO ghost:", err)
	end
	return g
end
function Circuit.fadeGhost(t)
	local g = Circuit.ghostCar
	if g and math.abs((g.fade or 0) - t) > 0.04 then
		g.fade = t
		g:show()
	end
end
--- Puts a car on the road. Angles as in AERO: h heading, pitch up at the front, bank down on the left.
function Circuit.place(car, x, y, z, h, pitch, bank)
	car.at = CFrame.new(x * STUD, y * STUD, z * STUD) * CFrame.Angles(0, h, 0) * CFrame.Angles(bank, 0, -pitch) * CFrame.new(-REF * STUD, 0, 0)
	return car.at
end

-- ---- spray and sparks -------------------------------------------------------------------------------------------------------
local fx = Instance.new("Part")
fx.Name, fx.Anchored, fx.CanCollide, fx.CanQuery, fx.CanTouch, fx.Transparency, fx.CastShadow = "Trail", true, false, false, false, 1, false
fx.Size = V3(0.2, 0.2, 0.2)
Circuit.fx = fx
local spray, sparks, smoke = {}, nil, {}
do
	local function emitter(x, y, z, props)
		local a = Instance.new("Attachment")
		a.Position = V3(x, y, z) * STUD
		a.Parent = fx
		local e = Instance.new("ParticleEmitter")
		e.Rate = 0
		for k, v in props do
			(e :: any)[k] = v
		end
		e.Parent = a
		return e
	end
	local grey = ColorSequence.new(Color3.fromRGB(190, 198, 206))
	for _, q in { { 3.6, 0.75, 1 }, { 3.6, -0.75, 1 }, { 0.2, 0.8, 0.45 }, { 0.2, -0.8, 0.45 } } do
		table.insert(spray, {
			emitter(q[1], 0.3, q[2], {
				Texture = "rbxasset://textures/particles/smoke_main.dds",
				Color = grey,
				LightInfluence = 1,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 13) }),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.78),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Lifetime = NumberRange.new(0.7, 1.3),
				Speed = NumberRange.new(6, 14),
				SpreadAngle = Vector2.new(35, 35),
				Rotation = NumberRange.new(0, 360),
				Drag = 1.5,
			}),
			q[3],
		})
	end
	for _, z in { 0.62, -0.62 } do
		table.insert(
			smoke,
			emitter(3.5, 0.1, z, {
				Texture = "rbxasset://textures/particles/smoke_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(226, 228, 230)),
				LightInfluence = 1,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 9) }),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.7),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Lifetime = NumberRange.new(0.5, 1),
				Speed = NumberRange.new(2, 6),
				SpreadAngle = Vector2.new(50, 50),
				Rotation = NumberRange.new(0, 360),
			})
		)
	end
	sparks = emitter(2.6, 0.03, 0, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 190, 90)),
		LightEmission = 1,
		LightInfluence = 0,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.05) }),
		Lifetime = NumberRange.new(0.2, 0.5),
		Speed = NumberRange.new(10, 26),
		SpreadAngle = Vector2.new(40, 40),
		Acceleration = V3(0, -35, 0),
	})
end
--- v in m/s, hF front ride height in mm, slip 0 to 1, on: the car is moving now.
function Circuit.trail(car, v, wet, hF, on, slip)
	fx.CFrame = car.at
	if fx.Parent == nil then
		fx.Parent = Stage.world
	end
	local k = if on and wet > 0.08 and v > 14 then math.min(90, wet * v * 1.6) else 0
	for _, q in spray do
		q[1].Rate = k * q[2]
	end
	sparks.Rate = if on and wet < 0.05 and v > 66 and hF < 15.5 then 90 else 0
	local s = if on and slip and slip > 0.3 and wet < 0.3 then slip * 45 else 0
	for _, e in smoke do
		e.Rate = s
	end
end

-- ---- the display on the steering wheel --------------------------------------------------------------------------------------
local dash = Instance.new("Part")
dash.Name, dash.Anchored, dash.CanCollide, dash.CanQuery, dash.CanTouch, dash.CastShadow = "Dash", true, false, false, false, false
dash.Size = V3(0.098 * STUD, 0.045 * STUD, 0.01)
dash.Color = Color3.fromHex("#05070a")
Circuit.dash = dash
local D = {}
do
	local g = Instance.new("SurfaceGui")
	g.Face, g.SizingMode, g.CanvasSize, g.LightInfluence, g.Brightness = Enum.NormalId.Back, Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(384, 176), 0, 1.3
	local bg = UI.new("Frame", { BackgroundColor3 = Color3.fromHex("#05070a"), Size = UDim2.fromScale(1, 1), Parent = g })
	D.leds = {}
	for k = 0, 14 do
		D.leds[k + 1] = UI.new("Frame", {
			BackgroundColor3 = Color3.fromHex("#161b22"),
			Size = UI.px(20, 14),
			Position = UI.px(8 + k * 24.7, 6),
			Parent = bg,
		})
	end
	local function label(name, x, y, w, size, color, align)
		D[name] = UI.new("TextLabel", {
			Text = "",
			TextSize = size,
			FontFace = UI.F.bold,
			TextColor3 = Color3.fromHex(color),
			TextXAlignment = align or Enum.TextXAlignment.Center,
			Size = UI.px(w, size * 1.2),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UI.px(x, y),
			Parent = bg,
		})
		return D[name]
	end
	label("gear", 192, 86, 120, 84, "#ffffff")
	label("speed", 66, 62, 130, 40, "#ffffff")
	label("soc", 318, 62, 130, 40, "#45d0f2")
	label("u1", 66, 98, 130, 22, "#9aa4af").Text = "km/h"
	label("u2", 318, 98, 130, 22, "#9aa4af").Text = "battery"
	label("time", 66, 152, 130, 24, "#ffffff")
	label("mode", 192, 152, 120, 22, "#d6a21e")
	label("ers", 314, 152, 140, 22, "#45d0f2")
	g.Parent = dash
end
local LED = { Color3.fromHex("#35d04a"), Color3.fromHex("#ff3626"), Color3.fromHex("#7a6bff"), Color3.fromHex("#161b22") }
local dashAt = 0
--- q: rpm, gear, v (m/s), soc (MJ), ers (kW), mode, t
function Circuit.drawDash(car, q)
	local body = car.at * CFrame.new(0, car.hF * STUD, 0) * CFrame.Angles(car.roll, 0, math.atan2(car.hR - car.hF, 3.4))
	dash.CFrame = body * CFrame.new(1.0506 * STUD, 0.6218 * STUD, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(-0.384, 0, 0)
	if dash.Parent == nil then
		dash.Parent = Stage.world
	end
	if os.clock() - dashAt < 0.066 then
		return
	end
	dashAt = os.clock()
	local n = math.floor(clamp((q.rpm - 9200) / 3900, 0, 1) * 15 + 0.5)
	for k, f in D.leds do
		f.BackgroundColor3 = if k <= n then LED[(k - 1) // 5 + 1] else LED[4]
	end
	D.gear.Text = if q.gear < 1 then "R" else tostring(math.floor(q.gear + 0.5))
	D.speed.Text = string.format("%.0f", q.v * 3.6)
	D.soc.Text = string.format("%.0f%%", q.soc / 4 * 100)
	D.ers.Text = `{if q.ers < -2 then "recover" else "deploy"} {math.floor(math.abs(q.ers) + 0.5)} kW`
	D.ers.TextColor3 = Color3.fromHex(if q.ers < -2 then "#5fd17c" else "#45d0f2")
	local tenths = math.floor(q.t * 10 + 0.5)
	D.time.Text = string.format("%d:%04.1f", tenths // 600, tenths % 600 / 10)
	D.mode.Text = if q.mode > 0.5 then "straight" else ""
end

-- the car as a dot, for the view of the whole circuit
local dot = Instance.new("Part")
dot.Name, dot.Anchored, dot.CanCollide, dot.CanQuery, dot.CanTouch, dot.Transparency, dot.Size = "Dot", true, false, false, false, 1, V3(0.2, 0.2, 0.2)
Circuit.dot = dot
do
	local b = Instance.new("BillboardGui")
	b.Size, b.AlwaysOnTop, b.MaxDistance, b.LightInfluence = UDim2.fromOffset(17, 17), true, math.huge, 0
	local a = UI.new(
		"Frame",
		{ BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), Parent = b },
		{ UI.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) }
	)
	UI.new("Frame", {
		BackgroundColor3 = Color3.fromHex("#e5383b"),
		Size = UDim2.new(1, -5, 1, -5),
		Position = UI.px(2.5, 2.5),
		Parent = a,
	}, { UI.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	b.Parent = dot
end

-- ---- colours on the road ----------------------------------------------------------------------------------------------------
Circuit.LIMIT_COL = { "#2fa8cc", "#d08c0a", "#e5383b", "#d55181", "#9085e9", "#55a630", "#8e959e" }
for i, h in Circuit.LIMIT_COL do
	Circuit.LIMIT_COL[i] = Color3.fromHex(h)
end
local LIM = Circuit.LIMIT_COL
local function seq(t)
	return Canvas.color(Canvas.seq, t)
end
local function div(t)
	return Canvas.color(Canvas.div, t)
end
--- The change over a short piece of road that gets the full colour: larger when the laps are far apart, so that the map still tells
--- the bad corners from the good ones.
local scales = setmetatable({}, { __mode = "k" })
function Circuit.deltaScale(delta)
	if not scales[delta] then
		local n, all = #delta, {}
		local q = math.max(4, math.floor(n / 90 + 0.5))
		for i = 1, n, 4 do
			table.insert(all, math.abs(delta[math.min(n, i + q)] - delta[math.max(1, i - q)]))
		end
		table.sort(all)
		scales[delta] = math.max(0.035, all[math.ceil(#all * 0.96)])
	end
	return scales[delta]
end
--- Colour of one sample of the lap, shared by the road and the flat maps.
function Circuit.overlayColor(o, a, delta, i)
	local c, n = a.ch, #a.ch.s
	if o == "speed" then
		return seq((c.v[i] * 3.6 - 60) / 280)
	elseif o == "pedals" then
		local k = c.throttle[i] / 100
		return if c.brake[i] > 0.5 then LIM[3] else Color3.fromRGB(lerp(38, 85, k), lerp(48, 190, k), lerp(50, 70, k))
	elseif o == "delta" then
		if not delta then
			return Color3.fromRGB(51, 56, 62)
		end
		local q = math.max(4, math.floor(n / 90 + 0.5))
		local g = delta[math.min(n, i + q)] - delta[math.max(1, i - q)]
		return div(0.5 + clamp(g / Circuit.deltaScale(delta), -1, 1) / 2)
	elseif o == "energy" then
		return div(0.5 - clamp(c.ers[i] / 350, -1, 1) / 2)
	elseif o == "lateral" then
		return seq(math.abs(c.ay[i]) / 5)
	elseif o == "gforce" then
		return seq(math.sqrt(c.ax[i] ^ 2 + c.ay[i] ^ 2) / 6)
	elseif o == "limit" then
		return LIM[c.lim[i] + 1] or LIM[7]
	end
	return if c.mode[i] > 0.5 then Color3.fromRGB(76, 195, 224) else Color3.fromRGB(43, 48, 54)
end

-- ---- replay -----------------------------------------------------------------------------------------------------------------
local R = {
	key = "",
	t = 0,
	s = 0,
	h = 0,
	fov = 40,
	aim = Vector3.zero,
	seen = Vector3.zero,
	prev = Vector3.zero,
	shot = -1,
	spin = 0,
	spin2 = 0,
}
local pose: any, pose2: any, ahead: any = {}, {}, {}
local function runner(car, r, t, moved, spin, p)
	local tr = Circuit.track
	local i, f = Store.indexAt(r, math.min(t, r.time))
	local function L(k)
		return Store.at(r, k, i, f)
	end
	local s = L("s")
	tr.path:at(s, p)
	if r.driven then
		-- a driven lap: beside the racing line, and turned the way the car was
		local P = tr.path
		local q = s / P.length * P.n
		local j = math.floor(q) % P.n
		local x = P.off[j + 1] + (P.off[(j + 1) % P.n + 1] - P.off[j + 1]) * (q - math.floor(q))
		local d = L("off") - x
		p.x += P.lx[j + 1] * d
		p.y -= math.tan(P.bank[j + 1]) * d
		p.z += P.lz[j + 1] * d
		p.h += L("turn")
	end
	Circuit.place(car, p.x, p.y, p.z, p.h, p.pitch, p.bank)
	car.hF, car.hR = L("hF") / 1000, L("hR") / 1000
	car.roll = -L("ay") * 0.0021
	car.steer = math.rad(L("steer") / 13.5)
	spin += moved / 0.355
	car.spin = spin
	local mode = L("mode")
	car.front, car.rear = mode, mode
	car:setBrakeGlow(L("bF"), L("bR"))
	car:place()
	return s, L("v"), L("hF"), i, spin, L
end
local BIG = { map = true, overhead = true }
--- One frame of the replay: cars, camera, effects. Returns false while something is still missing.
function Circuit.replay(dt)
	local tr, r = Circuit.track, S.a
	local car = Rig.car()
	if not tr or not r or not car or not S.file or S.file.id ~= tr.file.id then
		return false
	end
	local cam = S.cam
	local jump = math.abs(S.t - R.t) > 0.6
	local s, v, hF, i, _, L
	local d = S.s - R.s
	s, v, hF, i, R.spin, L = runner(car, r, S.t, if jump then 0 else clamp(d, -3, 9), R.spin, pose)
	if jump then
		R.key = ""
	end
	local p = V3(pose.x, pose.y, pose.z)
	-- the comparison car
	local g, b = Circuit.ghostCar, S.b
	if g then
		local on = S.ghost and b and b ~= r and S.t < b.time
		if on then
			local _
			_, _, _, _, R.spin2 = runner(g, b, S.t, v * dt * (if S.playing then S.rate else 0), R.spin2, pose2)
			local gap = (V3(pose2.x, pose2.y, pose2.z) - p).Magnitude
			local near = (V3(pose2.x, pose2.y, pose2.z) - Stage.camera.CFrame.Position / STUD).Magnitude
			on = gap >= 0.8 and near > 2.4
			Circuit.fadeGhost(1 - 0.45 * math.min(1, gap / 6))
		end
		g.model.Parent = if on then Stage.world else nil
	end
	local ch, sh = math.cos(pose.h), math.sin(pose.h)
	local fx_, fz = -ch, sh
	local path = tr.path
	local big = BIG[cam]
	tr.labels.Parent = if big then tr.model else nil
	dot.Parent = if cam == "map" then Stage.world else nil
	dot.Position = V3(p.X, p.Y + 4, p.Z) * STUD
	local head = cam == "cockpit"
	if car.headless ~= head then
		car.headless = head
		car:show()
	end
	if head then
		Circuit.drawDash(car, { rpm = L("rpm"), gear = r.ch.gear[i], v = v, soc = L("soc"), ers = L("ers"), mode = r.ch.mode[i], t = S.t })
	else
		dash.Parent = nil
	end
	-- the views
	local cut = R.key ~= cam
	R.key = cam
	local free = cam == "free" or cam == "map"
	Stage.enabled = free
	local target = V3(p.X + fx_ * 0.2, p.Y + 0.55, p.Z + fz * 0.2)
	local quick = if S.playing then 1 else 9
	local fov, eye, at = 40, nil, nil
	local up = Vector3.yAxis
	if cam == "chase" then
		local e = (pose.h - R.h + math.pi) % (2 * math.pi) - math.pi
		R.h = if cut or math.abs(e) > 1 then pose.h else R.h + e * (1 - math.exp(-dt * (if S.playing then 7 * math.max(0.3, S.rate) else 60)))
		local X, Z = math.cos(R.h), -math.sin(R.h)
		local back = path:idx(s - 6.1) + 1
		eye = V3(p.X + X * 6.1, math.max(path.cy[back] + 1.35, p.Y + 1.75 - 6.1 * math.tan(path.pitch[back])), p.Z + Z * 6.1)
		at = V3(p.X + fx_ * 5, p.Y + 0.75 + 5 * math.tan(path.pitch[path:idx(s) + 1]) * 0.7, p.Z + fz * 5)
		fov = 44 + 12 * smooth(20, 95, v)
	elseif cam == "cockpit" or cam == "onboard" then
		local M = car.at
		local e, q = if head then V3(1.30, 0.762, 0) else V3(1.75, 1.10, 0), if head then V3(-20.25, 0.25, 0) else V3(-12.25, -0.35, 0)
		eye = M * (e * STUD) / STUD
		path:at(s + 9 + v * 0.28, ahead)
		at = (M * (q * STUD) / STUD):Lerp(V3(ahead.x, ahead.y + 0.7, ahead.z), if head then 0.5 else 0.12)
		up = CFrame.fromAxisAngle(V3(fx_, 0, fz), -pose.bank * 0.8) * up
		fov = if head then 66 else 62
	elseif cam == "tv" or cam == "trackside" then
		local list = if cam == "tv" then tr.tv else tr.low
		local best = tr:shotAt(cam, s)
		local hard = cut or best ~= R.shot
		R.shot = best
		eye = list[best]
		local D_ = (eye - target).Magnitude
		-- the aim travels with the car and only a little of its speed is left to catch up, or a fast car would leave the picture
		R.aim = if hard then target else (R.aim + (target - R.seen) * 0.88):Lerp(target, 1 - math.exp(-dt * 9 * quick))
		R.seen = target
		at = R.aim
		fov = clamp(math.deg(2 * math.atan((if cam == "tv" then 5.4 else 4.6) / math.max(4, D_))), 3.2, if cam == "tv" then 38 else 62)
		if not hard then
			fov = lerp(R.fov, fov, 1 - math.exp(-dt * 5 * quick))
		end
	elseif cam == "overhead" then
		local to = V3(p.X + fx_ * v * 0.25, p.Y, p.Z + fz * v * 0.25)
		R.aim = if cut then target else R.aim:Lerp(to, 1 - math.exp(-dt * 4 * quick))
		at = R.aim
		eye = at + V3(0, 42 + v * 0.35, 0.01)
		up = V3(0, 0, -1)
	elseif cam == "free" then
		local o = Stage.orbit
		if cut then
			Stage.fov = 36
			Stage.look(V3(p.X + 4.2 * fx_ + 4 * fz, p.Y + 1.7, p.Z + 4.2 * fz - 4 * fx_), target, { now = true, floor = false, min = 1.5, max = 140 })
		else
			o.at += p - R.prev
		end
	else
		if cut then
			Stage.fov = 34
			local c, r_ = tr.centre, tr.radius
			local w, h = Stage.free()
			local k = math.max(1, 1.45 / (w / h))
			Stage.look(c + V3(0, r_ * 2.6 * k, r_ * 1.3 * k), c, { now = true, fitted = true, floor = true, min = 60, max = r_ * 5 })
		end
	end
	if not free then
		Stage.aim(CFrame.lookAt(eye * STUD, at * STUD, up), fov)
	end
	-- haze would hide the circuit from far away
	Stage.air.Parent = if big then nil else Lighting
	Circuit.trail(car, v, S.cond.wetness, hF, S.playing and not big, 0)
	R.prev, R.fov, R.s, R.t = p, fov, s, S.t
	return true
end
--- Paints the chosen overlay on the road. Call when the lap, the overlay or the view changes.
function Circuit.paint()
	local tr, a = Circuit.track, S.a
	if not tr then
		return
	end
	if S.overlay == "none" or not a or not S.file or S.file.id ~= tr.file.id then
		if S.cam == "map" and a then
			tr:paint(function()
				return Color3.fromRGB(176, 182, 190)
			end, true)
		else
			tr:paint(nil)
		end
		return
	end
	local n, o, delta = #a.ch.s, S.overlay, S.delta
	tr:paint(function(k)
		return Circuit.overlayColor(o, a, delta, clamp(math.floor(k * n + 0.5) + 1, 1, n))
	end, S.cam == "map")
end
function Circuit.reset()
	R.key = ""
end

-- ---- the replay as something a lab can show ---------------------------------------------------------------------------------
Circuit.changed = Instance.new("BindableEvent") -- fires while the scene is being prepared: text, share
local function tell(text, k)
	Circuit.state = text
	Circuit.changed:Fire(text, k)
end
local want = 0
--- Loads whatever the current session needs: road, car, comparison car.
function Circuit.prepare()
	if not Circuit.active then
		return
	end
	want += 1
	local mine = want
	task.defer(function()
		if mine ~= want or not Circuit.active then
			return
		end
		local t = Circuit.track
		local ready = t and t.file.id == S.circuit and t.wet == Circuit.wetOf(S.cond.wetness)
		if not ready then
			tell(`Building {Circuits.CIRCUIT[S.circuit].venue}`, 0)
			Circuit.load(function(k)
				tell(`Building {Circuits.CIRCUIT[S.circuit].venue}`, k)
			end)
			if mine ~= want or not Circuit.active then
				return
			end
		end
		local car = Circuit.car()
		if #car.items == 0 then
			tell("Building the car", 0)
		end
		local ok, err = pcall(car.setConfig, car, Store.active(), S.compound, function(k)
			if mine == want and k < 1 and #car.items == 0 then
				tell("Building the car", k)
			end
		end)
		if not ok then
			warn("AERO car:", err)
		end
		car:show()
		if mine ~= want then
			return
		end
		tell(nil)
		Circuit.reset()
		Circuit.paint()
		if S.b and S.a ~= S.b then
			Circuit.ghost(Store.other())
		elseif Circuit.ghostCar then
			Circuit.ghostCar.model.Parent = nil
		end
	end)
end
--- Shows the replay in the 3D view until the returned function is called.
function Circuit.open()
	Circuit.show()
	Stage.onFrame = function(dt)
		if Circuit.replay(dt) == false then
			Stage.enabled = false
		end
	end
	Circuit.prepare()
	local a = Store.on({ "circuit", "cond", "configs", "activeId", "compareId", "compound", "b" }, Circuit.prepare)
	local b = Store.on({ "a", "overlay", "cam", "delta" }, Circuit.paint)
	return function()
		a()
		b()
		want += 1
		Stage.onFrame = nil
		local car = Rig.car()
		if car then
			car.headless = false
			car.model.Parent = nil
			car.steer, car.roll = 0, 0
		end
		Stage.air.Parent = Lighting
		Circuit.hide()
	end
end

return Circuit
