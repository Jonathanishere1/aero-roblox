--!native
-- The vehicle dynamics laboratory: handling tests, tyre loads and forces on the car. Counterpart of aero/src/labs/dynamics.tsx and
-- aero/src/three/DynamicsScene.tsx.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Dyn = require(Shared.engine.Dynamics)
local Handling = require(Shared.engine.Handling)
local Vehicle = require(Shared.engine.Vehicle)
local Client = script.Parent.Parent
local App = require(Client.App)
local Assets = require(Client.Assets)
local Chart = require(Client.Chart)
local L = require(script.Parent.Shared)
local Mesher = require(Client.Mesher)
local Rig = require(Client.Rig)
local Sim = require(Client.Sim)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local Traces = require(Client.Traces)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local SER, OTHER = Chart.SER, Chart.OTHER
local SCENARIOS, COMPOUNDS = Dyn.SCENARIOS, Vehicle.COMPOUNDS
local STUD, CX = Assets.STUD, Rig.CX
local WB, H_CG = 3.4, 0.272
local signed = UI.signed
local fmt = UI.num

-- ---- the manoeuvre ----------------------------------------------------------------------------------------------------------
local ORDER = { "skidpad", "step", "brake", "accelerate", "stability", "kerb" }
S.dyn = { scenario = "skidpad", param = SCENARIOS.skidpad.def, rate = 0.25, amp = 3 }
S.dynA, S.dynB, S.dynT, S.dynPlaying, S.dynError = false, false, 0, false, false
local function put(patch)
	local n = table.clone(S.dyn)
	for k, v in patch do
		n[k] = v
	end
	Store.set({ dyn = n })
end
local function sample()
	local a = S.dynA
	return if a then math.clamp(math.round(S.dynT / a.dt) + 1, 1, #a.ch.t) else nil
end
local token, solving, lastKey = 0, false, ""
local function solve()
	local d, A, B = S.dyn, Store.active(), Store.other()
	local W = S.cond
	local key = table.concat({
		d.scenario,
		d.param,
		Config.configHash(A),
		Config.configHash(B),
		W.airTemp,
		W.trackTemp,
		W.pressure,
		W.humidity,
		W.wetness,
		W.evolution,
		W.wind,
		W.windDir,
		S.compound,
		S.fuel,
	}, "|")
	token += 1
	local mine = token
	if key == lastKey then
		-- this result is already on show; one still being worked out for a change that was taken back is dropped
		Store.set({ dynError = false })
		return
	end
	task.spawn(function()
		task.wait(0.09)
		-- the solver keeps working memory, so one at a time
		while solving do
			task.wait()
		end
		if mine ~= token then
			return
		end
		solving = true
		local ok, a, b = pcall(function()
			local one = Sim.dynamics(A, d.scenario, d.param, W, S.compound, S.fuel)
			local two = if Config.configHash(A) == Config.configHash(B) then one else Sim.dynamics(B, d.scenario, d.param, W, S.compound, S.fuel)
			return one, two
		end)
		solving = false
		if mine ~= token then
			return
		end
		if ok then
			lastKey = key
			Store.set({ dynA = a, dynB = b, dynError = false, dynT = math.min(S.dynT, a.ch.t[#a.ch.t]) })
		else
			warn("AERO dynamics:", a)
			Store.set({ dynError = tostring(a) })
		end
	end)
end
local SRC = {
	get = function()
		return S.dynT
	end,
	seek = function(t)
		Store.set({ dynT = t, dynPlaying = false })
	end,
	keys = { "dynT" },
	tick = function(v, step)
		return string.format(if step < 0.1 then "%.2f s" else "%.1f s", v)
	end,
	steps = { 0.05, 0.1, 0.2, 0.5, 1, 2 },
	least = 0.1,
}
local function length()
	local a = S.dynA
	return if a then a.ch.t[#a.ch.t] else 1
end
local PLAYER = {
	keys = { "dynT", "dynA" },
	states = { "dynPlaying", "dynA" },
	rates = { { 0.05, "0.05x" }, { 0.1, "0.1x" }, { 0.25, "0.25x" }, { 0.5, "0.5x" }, { 1, "1x" } },
	ready = function()
		return S.dynA ~= false
	end,
	length = length,
	at = SRC.get,
	seek = SRC.seek,
	playing = function()
		return S.dynPlaying
	end,
	play = function(on)
		Store.set({ dynPlaying = on })
	end,
	rate = function()
		return S.dyn.rate
	end,
	setRate = function(v)
		put({ rate = v })
	end,
	text = function(t)
		return string.format("%.2f s", t)
	end,
}

-- ---- road and forces --------------------------------------------------------------------------------------------------------
local KN = 0.115 -- metres of arrow per kilonewton
local TONE: any = {
	load = Color3.fromHex("#e6e8ea"),
	lat = Color3.fromHex("#45d0f2"),
	near = Color3.fromHex("#f0a93a"),
	limit = Color3.fromHex("#ff4a3d"),
	aero = Color3.fromHex("#8fa3ff"),
	acc = Color3.fromHex("#6fd58a"),
	drag = Color3.fromHex("#98958e"),
}
local root, road, anchor, kerb, trail
local arrows, rings, cg = {}, {}, nil
local function adorn(class, props)
	local a = Instance.new(class)
	a.Adornee, a.AlwaysOnTop = anchor, true
	for k, v in props do
		a[k] = v
	end
	a.Parent = anchor
	return a
end
--- An arrow with a shaft that stretches and a head that keeps its size, drawn over the car.
local function arrow(color, r)
	return {
		shaft = adorn("CylinderHandleAdornment", { Color3 = color, Radius = r * STUD, ZIndex = 4, Transparency = 0.05 }),
		head = adorn("ConeHandleAdornment", {
			Color3 = color,
			Radius = r * 2.7 * STUD,
			Height = r * 6.4 * STUD,
			ZIndex = 4,
			Transparency = 0.05,
		}),
		set = function(self, from: Vector3, by: Vector3, color2)
			local len = by.Magnitude
			local on = len > 0.03
			self.shaft.Visible, self.head.Visible = on, on
			if not on then
				return
			end
			local up = if math.abs(by.Y) > 0.95 * len then Vector3.xAxis else Vector3.yAxis
			local cf = CFrame.lookAlong(from * STUD, by, up)
			local body = math.max(0.001, len - 0.05) * STUD
			self.shaft.Height = body
			self.shaft.CFrame = cf * CFrame.new(0, 0, -body / 2)
			self.head.CFrame = cf * CFrame.new(0, 0, -math.max(0, len - 0.06) * STUD)
			if color2 and color2 ~= self.color then
				self.color = color2
				self.shaft.Color3, self.head.Color3 = color2, color2
			end
		end,
	}
end
local TILE = 5 -- the road pattern repeats every five metres
local function build()
	root = Instance.new("Folder")
	root.Name = "Dynamics"
	anchor = Stage.block(root, Vector3.one * 0.01, CFrame.identity, Color3.new(), { transparency = 1, shadow = false })
	anchor.Name = "Forces"
	-- the ground stays; its marks move under the car
	Stage.block(root, Vector3.new(120, 0.1, 120), CFrame.new(0, -0.056, 0), Color3.fromRGB(33, 34, 36), { shadow = false })
	local M = Mesher.new()
	local far = 20
	local function flat(x0, z0, x1, z1, r, y)
		local mid = Vector2.new((x0 + x1) / 2, (z0 + z1) / 2).Magnitude
		local k = math.clamp((far - 2 - mid) / (far - 7), 0, 1)
		if k <= 0 then
			return
		end
		-- fades into the ground with distance
		local base = 0.0152
		local v = base + (r - base) * k
		local a = M:v(x0, y, z0, 0, 1, 0, v, v * 1.03, v * 1.08)
		local b = M:v(x1, y, z0, 0, 1, 0, v, v * 1.03, v * 1.08)
		local c = M:v(x0, y, z1, 0, 1, 0, v, v * 1.03, v * 1.08)
		local d = M:v(x1, y, z1, 0, 1, 0, v, v * 1.03, v * 1.08)
		M:quad(a, b, c, d, true)
	end
	for i = -far, far do
		local big = i % TILE == 0
		local w, r = if big then 0.014 else 0.006, if big then 0.13 else 0.05
		for j = -far, far - 1 do
			flat(i - w, j, i + w, j + 1, r, 0.002)
			flat(j, i - w, j + 1, i + w, r, 0.0024)
		end
	end
	local rng = Random.new(7)
	for _ = 1, 26 do
		local x, z = rng:NextNumber(0, TILE), rng:NextNumber(0, TILE)
		local l, w = rng:NextNumber(0.05, 0.5), rng:NextNumber(0.01, 0.05)
		local r = if rng:NextNumber() < 0.5 then 0.009 else 0.026
		for a = -4, 3 do
			for b = -4, 3 do
				flat(a * TILE + x, b * TILE + z, a * TILE + x + l, b * TILE + z + w, r, 0.001)
			end
		end
	end
	road = M:part(root, { name = "Marks" })
	kerb = {}
	for i = 0, 11 do
		kerb[i + 1] = Stage.block(
			root,
			Vector3.new(0.35, 0.045, 0.62),
			CFrame.new(-(i + 0.5) * 0.35, 0.0225, -0.86),
			Color3.fromHex(if i % 2 == 1 then "#d9dadb" else "#b3161a")
		)
	end
	trail = adorn("WireframeHandleAdornment", { Color3 = Color3.fromHex("#c9ced4"), AlwaysOnTop = false, Thickness = 2 })
	arrows = { load = {}, grip = {}, aero = {} }
	for i = 1, 4 do
		rings[i] = {
			adorn("CylinderHandleAdornment", { Color3 = TONE.drag, Height = 0.02, ZIndex = 2, Transparency = 0.2 }),
			adorn("CylinderHandleAdornment", { Color3 = TONE.lat, Height = 0.01, ZIndex = 1, Transparency = 0.9 }),
		}
		arrows.load[i], arrows.grip[i] = arrow(TONE.load, 0.014), arrow(TONE.lat, 0.016)
	end
	arrows.aero[1], arrows.aero[2] = arrow(TONE.aero, 0.02), arrow(TONE.aero, 0.02)
	arrows.acc, arrows.drag = arrow(TONE.acc, 0.02), arrow(TONE.drag, 0.013)
	cg = {
		adorn("SphereHandleAdornment", { Color3 = Color3.new(1, 1, 1), Radius = 0.052 * STUD, ZIndex = 6 }),
		adorn("SphereHandleAdornment", { Color3 = Color3.new(0.03, 0.03, 0.03), Radius = 0.032 * STUD, ZIndex = 7 }),
	}
end
local WX, WZ = { 0, 0, WB, WB }, { 0.81, -0.81, 0.76, -0.76 }
local FLAT_DOWN = CFrame.Angles(math.pi / 2, 0, 0)
local drawn, drawnAt
local function draw()
	local r = S.dynA
	local i = sample()
	if not r or not i then
		return
	end
	-- nothing to do while the cursor rests
	if drawn == r and drawnAt == i then
		return
	end
	drawn, drawnAt = r, i
	local c = r.ch
	local V = Sim.vehicle(Store.active())
	local a = WB * (1 - V.wdF)
	local x0 = a - CX
	local Z = { c.zFL[i], c.zFR[i], c.zRL[i], c.zRR[i] }
	for k = 1, 4 do
		local rear = k > 2
		local z = Z[k]
		local both = math.max(1, if rear then Z[3] + Z[4] else Z[1] + Z[2])
		local used = if rear then c.uR[i] else c.uF[i]
		local fy = (if rear then c.fyR[i] else c.fyF[i]) * z / both
		local fx = (if rear then c.fxR[i] else c.fxF[i]) * z / both
		local x, zz = WX[k] - CX, WZ[k]
		local most = if used > 0.05 then math.sqrt(fx * fx + fy * fy) / used else z * 1.7
		local R = math.max(0.02, most / 1000 * KN) * STUD
		arrows.load[k]:set(Vector3.new(x, 0.02, zz + math.sign(zz) * 0.27), Vector3.new(0, z / 1000 * KN, 0))
		arrows.grip[k]:set(
			Vector3.new(x, 0.02, zz),
			Vector3.new(-fx, 0, fy) / 1000 * KN,
			if used > 0.985 then TONE.limit elseif used > 0.9 then TONE.near else TONE.lat
		)
		local at = CFrame.new(Vector3.new(x, 0.012, zz) * STUD) * FLAT_DOWN
		rings[k][1].Radius, rings[k][1].InnerRadius, rings[k][1].CFrame = R, R * 0.985, at
		rings[k][2].Radius, rings[k][2].CFrame = R, at
	end
	local dF, dR = c.aeroF[i] / 1000 * KN * 0.55, c.aeroR[i] / 1000 * KN * 0.55
	arrows.aero[1]:set(Vector3.new(-CX, 0.62 + dF, 0), Vector3.new(0, -dF, 0))
	arrows.aero[2]:set(Vector3.new(WB - CX, 1.02 + dR, 0), Vector3.new(0, -dR, 0))
	local mid = Vector3.new(x0, H_CG + 0.035, 0)
	cg[1].CFrame, cg[2].CFrame = CFrame.new(mid * STUD), CFrame.new(mid * STUD)
	arrows.acc:set(mid, Vector3.new(-c.ax[i] * 0.3, 0, c.ay[i] * 0.3))
	arrows.drag:set(Vector3.new(WB - CX + 0.55, 0.75, 0), Vector3.new(c.drag[i] / 1000 * KN * 1.4, 0, 0))

	local psi = c.psi[i]
	road.CFrame = CFrame.new(x0 * STUD, 0, 0)
		* CFrame.Angles(0, -psi, 0)
		* CFrame.new(((c.x[i] + TILE / 2) % TILE - TILE / 2) * STUD, 0, -((c.y[i] + TILE / 2) % TILE - TILE / 2) * STUD)
	-- marks where the rear wheels have been, in the car's own frame
	trail:Clear()
	local what = r.scenario
	if (what == "skidpad" or what == "step" or what == "stability") and i > 2 then
		local cs, sn = math.cos(psi), math.sin(psi)
		local step = math.max(1, math.ceil(i / 240))
		for _, side in { 0.76, -0.76 } do
			local list = {}
			for j = i, 1, -step do
				local cj, sj = math.cos(c.psi[j]), math.sin(c.psi[j])
				local wx = a - WB
				local X = c.x[j] + wx * cj - side * sj - c.x[i]
				local Y = c.y[j] + wx * sj + side * cj - c.y[i]
				local q = Vector3.new(x0 - (X * cs + Y * sn), 0.008, -X * sn + Y * cs)
				if q.Magnitude > 60 then
					break
				end
				table.insert(list, q * STUD)
			end
			if #list > 1 then
				trail:AddPath(list, false)
			end
		end
	end
	local on = what == "kerb"
	local s0 = if on then c.x[i] - 0.35 * c.v[1] / 3.6 else 0
	for n, b in kerb do
		b.Transparency = if on then 0 else 1
		if on then
			b.CFrame = CFrame.new(Vector3.new(-CX + s0 - (n - 0.5) * 0.35, 0.0225, -0.86) * STUD)
		end
	end
end
local spin = 0
local function drive(car, dt)
	local r = S.dynA
	if not r then
		return
	end
	if S.dynPlaying then
		local t = S.dynT + math.min(0.1, dt) * S.dyn.rate
		Store.set({ dynT = if t > length() then 0 else t })
	end
	local i = sample()
	local c, s, A = r.ch, Store.active().setup, S.dyn.amp
	local function tall(x, x0)
		return math.max(0.006, (x0 + (x - x0) * A) / 1000)
	end
	car.hF, car.hR = tall(c.hF[i], s.rhF), tall(c.hR[i], s.rhR)
	car.roll, car.steer = -math.rad(c.roll[i] * A), math.rad(c.steer[i])
	car.front, car.rear = 0, 0
	if S.dynPlaying then
		spin = (spin + dt * math.min(26, c.v[i] / 3.6 / 0.355 * S.dyn.rate)) % (2 * math.pi)
	end
	car.spin = spin
	draw()
end
local FORCE = { explode = 0, compare = false, underfloor = false, bounce = false, autoActive = false, active = 0 }
local function look(now)
	local w = S.dyn.scenario
	if w == "accelerate" or w == "brake" or w == "kerb" then
		Stage.look(Vector3.new(-1.4, 1.5, -6.2), Vector3.new(0.2, 0.3, 0), { now = now, long = true, near = 0.86 })
	else
		Stage.look(Vector3.new(-4.4, 2.5, -4.3), Vector3.new(0.25, 0.25, 0), { now = now, long = true, near = 0.86 })
	end
end
local function setScenario(k)
	put({ scenario = k, param = SCENARIOS[k].def })
	Store.set({ dynT = 0, dynPlaying = false })
	look()
end

-- ---- over the 3D view -------------------------------------------------------------------------------------------------------
local stops = {}
local function listen(keys, fn)
	table.insert(stops, Store.on(keys, fn))
end
local function hud(view)
	local bar, W = UI.strip(view, 2), L.wide()
	local cells = {}
	for i, q in { "Speed", "Lateral", "Longitudinal", "Front tyres used", "Rear tyres used" } do
		local t = UI.box(bar, { gap = 0, size = UDim2.new(if W < 640 then 0.2 else 0, if W < 640 then -3 else 118, 0, 0) })
		UI.text(t, q, { size = 13, color = C.ink3, wrap = false })
		cells[i] = UI.text(t, "", { size = 17, font = F.num, wrap = false })
	end
	local foot = new("Frame", {
		Size = UDim2.new(1, -20, 0, 0),
		Position = UDim2.new(0, 10, 1, -10),
		AnchorPoint = Vector2.new(0, 1),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = view,
	})
	UI.list(foot, 7)
	local key = new("Frame", {
		BackgroundColor3 = C.pit,
		BackgroundTransparency = 0.06,
		Size = UDim2.new(1, 0, 0, 26),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = foot,
	})
	UI.pad(key, 9, 2)
	UI.list(key, 12, true, nil, Enum.VerticalAlignment.Center).Wraps = true
	for _, q in
		{
			{ "load", "tyre load" },
			{ "lat", "tyre force" },
			{ "limit", "at the limit" },
			{ "aero", "downforce" },
			{ "acc", "acceleration" },
			{ "drag", "drag" },
		}
	do
		local f = UI.box(key, { row = true, gap = 5, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
		new("Frame", { BackgroundColor3 = TONE[q[1]], Size = px(12, 4), LayoutOrder = UI.order(f), Parent = f })
		UI.text(f, q[2], { size = 14, wrap = false, color = C.ink2 })
	end
	UI.select(key, { { 1, "Body movement: true" }, { 3, "Body movement: 3x" }, { 6, "Body movement: 6x" } }, S.dyn.amp, function(v)
		put({ amp = v })
	end, { width = 172 })
	local room = new("Frame", { Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 2, Parent = foot })
	L.transport(room, {
		on = function(keys, fn)
			fn()
			listen(keys, fn)
		end,
	}, PLAYER)
	local function paint()
		local i = sample()
		if not i then
			return
		end
		local c = S.dynA.ch
		cells[1].Text = `{fmt(c.v[i])} km/h`
		cells[2].Text = `{fmt(c.ay[i], 2)} g`
		cells[3].Text = `{signed(c.ax[i], 2)} g`
		for k, u in { c.uF[i], c.uR[i] } do
			cells[k + 3].Text = `{fmt(u * 100)} %`
			cells[k + 3].TextColor3 = if u > 0.97 then C.amber else C.ink
		end
	end
	paint()
	listen({ "dynT", "dynA" }, paint)
end

-- ---- left: tests and setup --------------------------------------------------------------------------------------------------
local function tests(body, p)
	local D = SCENARIOS[S.dyn.scenario]
	local was = S.dyn.scenario
	p.on({ "dyn" }, function()
		if S.dyn.scenario ~= was then
			was = S.dyn.scenario
			p.rebuild()
		end
	end)
	local s = UI.section(body, "Manoeuvre", { gap = 7 })
	local opts = {}
	for i, k in ORDER do
		opts[i] = { k, SCENARIOS[k].label }
	end
	UI.select(s, opts, S.dyn.scenario, setScenario)
	UI.text(s, D.text, { color = C.ink2, size = 14.5 })
	UI.slider(s, {
		label = D.param,
		min = D.min,
		max = D.max,
		step = D.step,
		unit = D.unit,
		def = D.def,
		value = S.dyn.param,
		onChange = function(v)
			put({ param = v })
		end,
	})
	local bad = UI.text(s, "", { color = C.bad, size = 14 })
	bad.Visible = false
	local r = UI.section(body, "Result", { prov = "calculated" })
	local hold = UI.box(r)
	local function result()
		UI.clear(hold)
		local a, b = S.dynA, S.dynB
		if not a then
			UI.note(hold, "Calculating")
			return
		end
		local rows = {}
		for i, m in a.metrics do
			table.insert(rows, { m.label, m.value })
			local small = {}
			if m.note ~= "" then
				table.insert(small, m.note)
			end
			if a ~= b and b and b.metrics[i] then
				table.insert(small, `comparison car {b.metrics[i].value}`)
			end
			rows[i][3] = nil
			rows[i].small = table.concat(small, ". ")
		end
		for _, q in rows do
			UI.kv(hold, { { q[1], q[2] } })
			if q.small ~= "" then
				UI.note(hold, q.small)
			end
		end
	end
	result()
	p.on({ "dynA", "dynB" }, result)
	p.on({ "dynError", "dynA" }, function()
		bad.Visible = S.dynError ~= false
		bad.Text = `The manoeuvre failed. {S.dynError or ""}`
	end)
	s = UI.section(body, "Conditions", { gap = 1 })
	local sliders = {}
	local function slide(o, get, set)
		o.value, o.onChange = get(), set
		table.insert(sliders, { UI.slider(s, o), get })
	end
	local function cond(k)
		return function()
			return S.cond[k] * 100
		end, function(v)
			local n = table.clone(S.cond)
			n[k] = v / 100
			Store.set({ cond = n })
		end
	end
	slide({ label = "Fuel load", min = 1, max = 105, unit = "kg", def = 5 }, function()
		return S.fuel
	end, function(v)
		Store.set({ fuel = v })
	end)
	slide({ label = "Surface water", min = 0, max = 100, step = 5, unit = "%", def = 0 }, cond("wetness"))
	slide({ label = "Track grip", min = 94, max = 104, step = 0.5, unit = "%", def = 100 }, cond("evolution"))
	local list = {}
	for i, k in { "soft", "medium", "hard", "intermediate", "wet" } do
		list[i] = { k, COMPOUNDS[k].label }
	end
	UI.select(s, list, S.compound, function(v)
		Store.set({ compound = v })
	end, { prefix = "Tyre: " })
	p.on({ "cond", "fuel" }, function()
		for _, q in sliders do
			q[1]:set(q[2]())
		end
	end)
	s = UI.section(body, "Suspension", { gap = 1 })
	for _, k in { "springF", "springR", "arbF", "arbR", "dampF", "dampR" } do
		L.setupSlider(s, p, k)
	end
	s = UI.section(body, "Tyres and balance", { gap = 1 })
	for _, k in { "camberF", "camberR", "toeF", "toeR", "tyrePressF", "tyrePressR", "brakeBias", "massDist" } do
		L.setupSlider(s, p, k)
	end
end

-- ---- right: loads and balance -----------------------------------------------------------------------------------------------
local function loads(body, p)
	local s = UI.section(body, "Wheel loads", { prov = "calculated" })
	local g = new("Frame", { Size = UDim2.new(1, 0, 0, 112), LayoutOrder = UI.order(s), Parent = s })
	new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -6, 0, 52),
		CellPadding = px(12, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = g,
	})
	local wheels = {}
	for i, n in { "Front left", "Front right", "Rear left", "Rear right" } do
		local f = new("Frame", { LayoutOrder = i, Parent = g })
		local function text(t, size, font, color, y, right)
			return new("TextLabel", {
				Text = t,
				TextSize = size,
				FontFace = font,
				TextColor3 = color,
				TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, 18),
				Position = px(0, y),
				Parent = f,
			})
		end
		text(n, 14, F.text, C.ink3, 0)
		local bar = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#32322f"),
			Size = UDim2.new(1, 0, 0, 6),
			Position = px(0, 21),
			Parent = f,
		})
		wheels[i] = {
			text("", 13.5, F.num, C.ink, 0, true),
			new("Frame", { BackgroundColor3 = C.cyan, Size = UDim2.fromScale(0, 1), Parent = bar }),
			text("", 13, F.text, C.ink3, 30),
		}
	end
	s = UI.section(body, "Balance now", { prov = "calculated" })
	local now = UI.box(s)
	local rows = {}
	for i, n in { "Front load share", "Roll", "Body slip", "Balance" } do
		local f = new("Frame", { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = UI.order(now), Parent = now })
		local function text(t, right, font)
			return new("TextLabel", {
				Text = t,
				TextSize = 14.5,
				FontFace = font,
				TextColor3 = if right then C.ink else C.ink2,
				TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
				Size = UDim2.fromScale(1, 1),
				Parent = f,
			})
		end
		text(n, false, F.text)
		rows[i] = text("", true, F.num)
	end
	local most = 6000
	local function scale()
		most = 6000
		if S.dynA then
			local c = S.dynA.ch
			for _, k in { "zFL", "zFR", "zRL", "zRR" } do
				for _, v in c[k] do
					most = math.max(most, v)
				end
			end
		end
	end
	local function paint()
		local i = sample()
		if not i then
			return
		end
		local c = S.dynA.ch
		local Z = { c.zFL[i], c.zFR[i], c.zRL[i], c.zRR[i] }
		local X = { c.xFL[i], c.xFR[i], c.xRL[i], c.xRR[i] }
		for k, w in wheels do
			w[1].Text = `{fmt(Z[k] / 1000, 2)} kN`
			w[2].Size = UDim2.fromScale(math.clamp(Z[k] / most, 0, 1), 1)
			w[2].BackgroundColor3 = if Z[k] < 150 then C.scarlet else C.cyan
			w[3].Text = `suspension {signed(X[k], 1)} mm`
		end
		local us = c.us[i]
		rows[1].Text = `{fmt((Z[1] + Z[2]) / math.max(1, Z[1] + Z[2] + Z[3] + Z[4]) * 100, 1)} %`
		rows[2].Text = `{fmt(math.abs(c.roll[i]), 2)} deg`
		rows[3].Text = `{signed(c.beta[i], 2)} deg`
		rows[4].Text = if us > 0.02 then `understeer {fmt(us, 2)} deg/g` elseif us < -0.02 then `oversteer {fmt(-us, 2)} deg/g` else "neutral"
	end
	scale()
	paint()
	p.on({ "dynA" }, scale)
	p.on({ "dynA", "dynT" }, paint)

	s = UI.section(body, "Mass and grip", { prov = "calculated" })
	local hold = UI.box(s)
	local was
	local function grip()
		local car = Store.active()
		local W = S.cond
		local key = `{Config.configHash(car)}|{S.fuel}|{S.compound}|{W.wetness}|{W.evolution}|{W.trackTemp}|{W.airTemp}`
		if key == was then
			return
		end
		was = key
		UI.clear(hold)
		local V = Sim.vehicle(car)
		local o = { cond = W, compound = S.compound, fuel = S.fuel }
		local slow, fast = Handling.lateralLimit(V, 25, o), Handling.lateralLimit(V, 75, o)
		local function first(q)
			return if q.balance > 1 then "rear first" else "front first"
		end
		UI.kv(hold, {
			{ "Mass with fuel", `{fmt(V.mass + S.fuel)} kg` },
			{ "Front share, at rest", `{fmt(V.wdF * 100, 1)} %` },
			{ "Centre of gravity height", `{fmt(H_CG * 1000)} mm` },
			{ "Roll moment on front axle", `{fmt(V.rollF * 100, 1)} %` },
			{ "Rolling resistance", `{fmt(V.crr * 1000, 1)} N per kN` },
			{ "Limit at 90 km/h", `{fmt(slow.g, 2)} g, {first(slow)}` },
			{ "Limit at 270 km/h", `{fmt(fast.g, 2)} g, {first(fast)}` },
			{
				"Porpoising index, limit 0.42",
				fmt(V.heave, 2),
				if V.heave > 0.42 then C.bad elseif V.heave > 0.34 then C.amber else nil,
			},
		})
		for _, q in V.problems do
			UI.text(hold, q, { color = C.amber, size = 14 })
		end
		UI.note(hold, "These come from the simulation. They are not team data.")
	end
	grip()
	p.on({ "configs", "activeId", "cond", "fuel", "compound" }, grip)
end

-- ---- below: time history ----------------------------------------------------------------------------------------------------
-- name, unit, channels, decimals, zero line
local SETS = {
	{
		"motion",
		"Motion",
		{
			{ "Speed", "km/h", { "v" }, 0 },
			{ "Acceleration, long. and lateral", "g", { "ax", "ay" }, 2, true },
			{ "Yaw rate", "deg/s", { "yaw" }, 1, true },
			{ "Body slip and steering", "deg", { "beta", "steer" }, 2, true },
		},
	},
	{
		"loads",
		"Wheel loads",
		{
			{ "Front tyre load", "N", { "zFL", "zFR" }, 0 },
			{ "Rear tyre load", "N", { "zRL", "zRR" }, 0 },
			{ "Tyre capacity used", "", { "uF", "uR" }, 2 },
		},
	},
	{
		"travel",
		"Suspension",
		{
			{ "Front travel", "mm", { "xFL", "xFR" }, 1, true },
			{ "Rear travel", "mm", { "xRL", "xRR" }, 1, true },
			{ "Ride height", "mm", { "hF", "hR" }, 1 },
			{ "Roll and pitch", "deg", { "roll", "pitch" }, 2, true },
		},
	},
	{
		"forces",
		"Forces",
		{
			{ "Lateral axle force", "N", { "fyF", "fyR" }, 0, true },
			{ "Longitudinal axle force", "N", { "fxF", "fxR" }, 0, true },
			{ "Downforce", "N", { "aeroF", "aeroR" }, 0 },
			{ "Drag", "N", { "drag" }, 0 },
		},
	},
}
local set = "motion"
local GREY2 = Color3.fromHex("#6d757f")
local function history(body, p)
	p.on({ "dynA", "dynB" }, p.rebuild)
	local a, b = S.dynA, S.dynB
	if not a then
		L.waiting(body, "Calculating the manoeuvre")
		return
	end
	local same = a == b or not b
	local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 34), Position = px(10, 0), Parent = body })
	UI.list(bar, 9, true, nil, Enum.VerticalAlignment.Center)
	local opts, chosen = {}, SETS[1][3]
	for i, q in SETS do
		opts[i] = { q[1], q[2] }
		if q[1] == set then
			chosen = q[3]
		end
	end
	UI.seg(bar, opts, set, function(v)
		set = v
		p.rebuild()
	end)
	UI.prov(bar, "calculated")
	UI.text(
		bar,
		if L.wide() < 760 then "" else `First colour is left, front or longitudinal.{if same then "" else " Grey is the comparison car."}`,
		{ size = 14, color = C.ink3, wrap = false }
	)
	local list = {}
	for i, q in chosen do
		local lines = {}
		for k, ch in q[3] do
			table.insert(lines, { y = a.ch[ch], color = SER[k] })
		end
		if not same then
			for k, ch in q[3] do
				table.insert(lines, { y = b.ch[ch], color = if k == 1 then OTHER else GREY2, dash = true })
			end
		end
		list[i] = { name = q[1], unit = q[2], dp = q[4], zero = q[5], h = 1, lines = lines }
	end
	local room = new("Frame", { Size = UDim2.new(1, -12, 1, -40), Position = px(6, 36), Parent = body })
	Traces.new(room, p, { s = a.ch.t, traces = list, length = length(), src = SRC })
end

-- ---- below: friction circle -------------------------------------------------------------------------------------------------
local function watch(p, keys, fn)
	local was = fn()
	p.on(keys, function()
		local v = fn()
		if v ~= was then
			was = v
			p.rebuild()
		end
	end)
end
local function state()
	local W = S.cond
	return table.concat({
		Config.configHash(Store.active()),
		Config.configHash(Store.other()),
		S.fuel,
		S.compound,
		W.wetness,
		W.evolution,
		W.trackTemp,
		W.airTemp,
		W.pressure,
	}, "|")
end
local CARS = { "configs", "activeId", "compareId", "cond", "fuel", "compound" }
local points = "lap"
local RINGS = { { 80, "#1c4a5a" }, { 160, "#25708a" }, { 240, "#3aa3c4" }, { 320, "#8fdcf0" } }
local function split(list)
	local x, y = {}, {}
	for i, q in list do
		x[i], y[i] = q[1], q[2]
	end
	return x, y
end
local function friction(body, p)
	watch(p, CARS, state)
	p.on({ if points == "lap" then "a" else "dynA" }, p.rebuild)
	L.head(body, "")
	local bar = new("Frame", { Size = UDim2.new(1, -110, 0, 32), Position = px(10, 2), Parent = body })
	UI.list(bar, 9, true, nil, Enum.VerticalAlignment.Center)
	UI.seg(bar, { { "lap", "From the lap" }, { "test", "From the manoeuvre" } }, points, function(v)
		points = v
		p.rebuild()
	end)
	UI.text(bar, "The limit grows with speed because downforce loads the tyres.", { size = 14, color = C.ink3, wrap = false })
	local left = new("Frame", { Size = UDim2.new(0.46, -1, 1, -34), Position = px(0, 34), Parent = body })
	local right = new("Frame", { Size = UDim2.new(0.54, 0, 1, -34), Position = UDim2.new(0.46, 0, 0, 34), Parent = body })
	local o = { cond = S.cond, compound = S.compound, fuel = S.fuel }
	local V = Sim.vehicle(Store.active())
	local r = if points == "lap" then S.a else S.dynA
	local c = r and r.ch
	local series = {}
	if c then
		local x, y = {}, {}
		for i = 1, #c.ax, math.max(1, #c.ax // 1100) do
			table.insert(x, c.ay[i])
			table.insert(y, c.ax[i])
		end
		table.insert(series, { x = x, y = y, kind = "dots", size = 1.4, alpha = 0.55, color = SER[1] })
	end
	for _, q in RINGS do
		local x, y = split(Handling.envelope(V, q[1] / 3.6, o))
		table.insert(series, { name = tostring(q[1]), x = x, y = y, color = Color3.fromHex(q[2]), width = 1.7 })
	end
	if Config.configHash(Store.active()) ~= Config.configHash(Store.other()) then
		local x, y = split(Handling.envelope(Sim.vehicle(Store.other()), 240 / 3.6, o))
		table.insert(series, { name = "other, 240 km/h", x = x, y = y, color = OTHER, width = 1.2 })
	end
	L.chart(left, "Longitudinal against lateral, g, by speed in km/h", {
		x = { min = -7, max = 7 },
		y = { min = -7, max = 3 },
		series = series,
	})
	if not c then
		L.waiting(right, "Calculating")
		return
	end
	local B, w = 24, 0.25
	local x, h, total = {}, { table.create(B, 0), table.create(B, 0), table.create(B, 0) }, 0
	for i = 1, B do
		x[i] = (i - 0.5) * w
	end
	for i = 2, #c.t do
		local dt = c.t[i] - c.t[i - 1]
		total += dt
		h[1][math.min(B, math.floor(math.abs(c.ay[i]) / w) + 1)] += dt
		h[if c.ax[i] < 0 then 2 else 3][math.min(B, math.floor(math.abs(c.ax[i]) / w) + 1)] += dt
	end
	series = {}
	local thin = math.max(2, Stage.free() / UI.scale * 0.54 / B / 4)
	for k, n in { "Lateral", "Braking", "Acceleration" } do
		for i = 1, B do
			h[k][i] *= 100 / math.max(1e-6, total)
		end
		series[k] = { name = n, x = x, y = h[k], kind = "bars", color = SER[k], size = thin, shift = (k - 2) * thin }
	end
	L.chart(right, "Share of the time, %", {
		x = { label = "Acceleration, g", min = 0, max = 6 },
		y = { min = 0 },
		series = series,
	})
end

-- ---- below: limits against speed --------------------------------------------------------------------------------------------
local function limits(body, p)
	watch(p, CARS, state)
	local cells = L.grid(body, 3, 0, 3)
	local a, b = Store.active(), Store.other()
	local same = Config.configHash(a) == Config.configHash(b)
	local x = {}
	for i = 1, 28 do
		x[i] = 50 + i * 10
	end
	local function run(c, fuel)
		local V = Sim.vehicle(c)
		local o = { cond = S.cond, compound = S.compound, fuel = fuel }
		local r = { g = {}, bal = {}, brake = {}, accel = {} }
		for i, k in x do
			local l, s = Handling.lateralLimit(V, k / 3.6, o), Handling.longLimit(V, k / 3.6, o)
			r.g[i], r.bal[i], r.brake[i], r.accel[i] = l.g, l.balance * 100, s.brake, s.accel
		end
		return r
	end
	local A, H, B = run(a, S.fuel), run(a, 100), if same then nil else run(b, S.fuel)
	local axis = { label = "Speed, km/h", min = 60, max = 330 }
	local function with(k, list)
		if B then
			table.insert(list, 1, { name = "Comparison", x = x, y = B[k], color = OTHER, width = 1.3 })
		end
		return list
	end
	L.chart(cells[1], "Lateral limit, g", {
		x = axis,
		series = with("g", {
			{ name = "Now", x = x, y = A.g, color = SER[1], width = 1.8 },
			{ name = "100 kg fuel", x = x, y = H.g, color = SER[2], width = 1.8 },
		}),
	})
	L.chart(cells[2], "Front grip over rear grip, %", {
		x = axis,
		series = with("bal", { { name = "Now", x = x, y = A.bal, color = SER[1], width = 1.8 } }),
		lines = { { y = 100, text = "above: oversteer" } },
	})
	L.chart(cells[3], "Braking and acceleration limits, g", {
		x = axis,
		series = {
			{ name = "Braking", x = x, y = A.brake, color = SER[1], width = 1.8 },
			{ name = "Acceleration", x = x, y = A.accel, color = SER[2], width = 1.8 },
		},
	})
end

-- ---- below: the tyre model --------------------------------------------------------------------------------------------------
local KINDS = { "soft", "medium", "hard", "intermediate", "wet" }
local function tyres(body, p)
	watch(p, { "compound", "a" }, function()
		return `{S.compound}|{if S.a then fmt(S.a.tyre.tF, 1) else ""}`
	end)
	local bar = L.head(body, "Tyre laws used by every simulation in AERO. The heavier line is the fitted compound.", function(r)
		UI.prov(r, "estimated")
	end)
	-- that label says it all: these are assumptions, not results
	for _, q in bar:GetDescendants() do
		if q:IsA("TextLabel") and q.Text == "Calculated" and q.Parent then
			(q.Parent :: any).Visible = false
		end
	end
	local room = UI.scroll(body, UDim2.new(1, 0, 1, -30), px(0, 30))
	room.ScrollingDirection = Enum.ScrollingDirection.X
	room.AutomaticCanvasSize = Enum.AutomaticSize.None
	local wide = math.max(Stage.free() / UI.scale, 5 * 158)
	room.CanvasSize = px(wide, 0)
	local inner = new("Frame", { Parent = room })
	local function fit()
		inner.Size = px(wide, math.max(0, room.AbsoluteSize.Y / UI.scale - 8))
	end
	fit()
	room:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local cells = L.grid(inner, 5, 0, 5)
	local function curve(from, to, n, fn)
		local x, y = {}, {}
		for i = 0, n do
			x[i + 1] = from + (to - from) * i / n
			y[i + 1] = fn(x[i + 1])
		end
		return x, y
	end
	local function all(from, to, n, fn)
		local s = {}
		for i, k in KINDS do
			local x, y = curve(from, to, n, function(v)
				return fn(k, v) * COMPOUNDS[k].mu * 100
			end)
			s[i] = {
				name = ({ "S", "M", "H", "Int", "Wet" })[i],
				x = x,
				y = y,
				color = SER[i],
				width = if k == S.compound then 2.6 else 1.2,
			}
		end
		return s
	end
	local marks = {}
	if S.a and S.a.tyre then
		local f, r = S.a.tyre.tF, S.a.tyre.tR
		-- one line is enough when both axles are about as warm
		marks = if math.abs(f - r) < 14 then { { x = (f + r) / 2, text = "now", read = true } } else { { x = f, text = "front" }, { x = r, text = "rear" } }
	end
	L.chart(cells[1], "Grip, % of best soft tyre", {
		x = { label = "Surface temperature, °C", min = 20, max = 170 },
		y = { min = 74 },
		series = all(20, 170, 60, Handling.tempGrip),
		lines = marks,
	})
	local function two(from, to, n, f, r, peak)
		local x, y = curve(from, to, n, f)
		local _, z = curve(from, to, n, r)
		return {
			{ name = "Front", x = x, y = y, color = SER[1], width = 1.8, peak = peak },
			{ name = "Rear", x = x, y = z, color = SER[2], width = 1.8 },
		}
	end
	L.chart(cells[2], "Lateral force, % of peak", {
		x = { label = "Slip angle, deg", min = 0, max = 12 },
		series = two(0, 12, 48, function(v)
			return Handling.slipCurve(v, 15.5) * 100
		end, function(v)
			return Handling.slipCurve(v, 17.5) * 100
		end, "max"),
	})
	L.chart(cells[3], "Friction coefficient", {
		x = {
			label = "Load on one tyre, kN",
			min = 0.5,
			max = 12.5,
		},
		series = two(0.5, 12.5, 40, function(v)
			return Handling.loadGrip(v * 1000, 3600)
		end, function(v)
			return Handling.loadGrip(v * 1000, 5000)
		end),
	})
	local x, y = curve(0, 100, 40, function(v)
		return Handling.wearGrip(v / 100) * 100
	end)
	L.chart(cells[4], "Grip left, %", {
		x = { label = "Tread worn, %", min = 0, max = 100 },
		series = { { x = x, y = y, color = SER[1], width = 1.8 } },
	})
	L.chart(cells[5], "Grip, % of best soft tyre", {
		x = { label = "Surface water, %", min = 0, max = 100 },
		series = all(0, 100, 40, function(k, v)
			return Vehicle.wetFactor(k, v / 100)
		end),
	})
end

App.add({
	id = "dynamics",
	short = "Dynamics",
	label = "Vehicle dynamics laboratory",
	about = "Loads, suspension, tyres and handling tests",
	leftWidth = 280,
	rightWidth = 300,
	bottomHeight = 284,
	left = { { title = "Tests and setup", build = tests } },
	right = { { title = "Loads and balance", build = loads } },
	bottom = {
		{ title = "Time history", build = history, flush = true },
		{ title = "Friction circle", least = 760, build = friction, flush = true },
		{ title = "Limits against speed", least = 700, build = limits, flush = true },
		{ title = "Tyre model", least = 740, build = tyres, flush = true },
	},
	enter = function()
		if not root then
			build()
		end
		root.Parent = Stage.world
		Rig.enter({ force = FORCE, drive = drive, floor = false })
		look(true)
		listen({ "dyn", "configs", "activeId", "compareId", "cond", "compound", "fuel" }, solve)
		solve()
	end,
	leave = function()
		for _, f in stops do
			f()
		end
		table.clear(stops)
		Store.set({ dynPlaying = false })
		root.Parent = nil
		Rig.leave()
	end,
	hud = hud,
	key = function(k)
		if k == Enum.KeyCode.Space and S.dynA then
			Store.set({ dynPlaying = not S.dynPlaying })
		end
		return k == Enum.KeyCode.Space
	end,
})
return {}
