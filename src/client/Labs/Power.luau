--!native
-- The power unit laboratory: where the energy goes, energy strategy, acceleration and cooling. Counterpart of aero/src/labs/power.tsx.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Circuits = require(Shared.data.Circuits)
local Components = require(Shared.data.Components)
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Rules = require(Shared.engine.Rules)
local Vehicle = require(Shared.engine.Vehicle)
local Client = script.Parent.Parent
local App = require(Client.App)
local Assets = require(Client.Assets)
local Chart = require(Client.Chart)
local Derived = require(Client.Derived)
local L = require(script.Parent.Shared)
local Rig = require(Client.Rig)
local Sim = require(Client.Sim)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local Traces = require(Client.Traces)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local SER, OTHER = Chart.SER, Chart.OTHER
local RULES, TUNE, PU, PU_OF = Rules.RULES, Vehicle.TUNE, Components.PU, Components.PU_OF
local STUD, CX = Assets.STUD, Rig.CX
local signed = UI.signed
local function fmt(v, d)
	return string.format(`%.{d or 0}f`, v)
end
local function thousands(v)
	return (string.gsub(tostring(v), "^(%d+)(%d%d%d)$", "%1,%2"))
end
local function hashes()
	return Config.configHash(Store.active()) .. Config.configHash(Store.other())
end
local function curveNow()
	return if Circuits.CIRCUIT[S.circuit].curve == "rev1" then "rev1" else "base"
end
--- The sample of the lap at the replay position, and the lap's channels.
local function now()
	local a = S.a
	if not a or not a.ch then
		return nil
	end
	return math.clamp((Store.indexAt(a, S.t)), 1, #a.ch.s), a.ch
end

-- ---- routes of energy through the car ---------------------------------------------------------------------------------------
-- Points in car axes: metres behind the front axle, to the driver's right, and up. The value of each comes from the simulated lap.
local HEX = { fuel = "#e0a02a", ice = "#ff5a45", out = "#45d0f2", back = "#5fd17c", white = "#f4f5f6", heat = "#c0642f" }
local COLOR: any = {}
for k, v in HEX do
	COLOR[k] = Color3.fromHex(v)
end
local ROUTES: any = {
	{
		id = "fuel",
		c = "fuel",
		max = 850,
		{ 1.72, 0, 0.50 },
		{ 2.0, 0.02, 0.56 },
		{ 2.3, 0.03, 0.5 },
		{ 2.55, 0, 0.40 },
	},
	{ id = "ice", c = "ice", max = 420, { 2.55, 0, 0.26 }, { 2.95, 0, 0.28 }, { 3.2, 0, 0.30 }, { 3.4, 0, 0.31 } },
	{
		id = "store",
		c = "out",
		max = 350,
		{ 1.95, -0.02, 0.24 },
		{ 2.0, 0.16, 0.22 },
		{ 2.08, 0.19, 0.18 },
		{ 2.15, 0.12, 0.15 },
	},
	{
		id = "k",
		c = "out",
		max = 350,
		{ 2.15, 0.1, 0.15 },
		{ 2.4, 0.11, 0.13 },
		{ 2.8, 0.08, 0.18 },
		{ 3.2, 0.02, 0.27 },
		{ 3.4, 0, 0.30 },
	},
	{
		id = "wheel",
		c = "white",
		max = 380,
		mirror = true,
		{ 3.4, 0, 0.31 },
		{ 3.4, 0.25, 0.315 },
		{ 3.4, 0.5, 0.32 },
		{ 3.4, 0.72, 0.32 },
	},
	{
		id = "heat",
		c = "heat",
		max = 320,
		mirror = true,
		{ 2.5, 0.12, 0.36 },
		{ 2.2, 0.32, 0.42 },
		{ 1.95, 0.42, 0.40 },
		{ 1.75, 0.45, 0.35 },
	},
}
local tubes, tubePart = {}, nil
local function buildTubes()
	tubePart = Stage.block(Stage.world, Vector3.one * 0.01, CFrame.identity, Color3.new(), { transparency = 1, shadow = false })
	tubePart.Name = "Energy"
	-- one pulse, brighter in the middle and rounded across
	local W, H = 64, 16
	local b = buffer.create(W * H * 4)
	for y = 0, H - 1 do
		local a = (y + 0.5) / H * 2 - 1
		local round = math.sqrt(math.max(0, 1 - a * a))
		for x = 0, W - 1 do
			local f = (x + 0.5) / W
			local up, down = math.clamp(f / 0.35, 0, 1), math.clamp((1 - f) / 0.45, 0, 1)
			local d = up * up * (3 - 2 * up) * down * down * (3 - 2 * down)
			local v = math.min(255, (0.45 + 0.6 * d) * 255) // 1
			local alpha = (0.3 + 0.65 * d) * math.min(1, round * 1.5) * 255 // 1
			buffer.writeu32(b, (y * W + x) * 4, v * 65793 + alpha * 16777216)
		end
	end
	local image = Assets.finished(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
	end, function(img)
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), b)
	end)
	for _, r in ROUTES do
		local sides = if r.mirror then { 1, -1 } else { 1 }
		for _, side in sides do
			local P, total = {}, 0
			for i, q in ipairs(r) do
				P[i] = Vector3.new(q[1] - CX, q[3] + 0.035, -q[2] * side) * STUD
				if i > 1 then
					total += (P[i] - P[i - 1]).Magnitude
				end
			end
			local at, h = {}, {}
			for i, q in P do
				local d = (P[math.min(#P, i + 1)] - P[math.max(1, i - 1)]) / (if i == 1 or i == #P then 1 else 2)
				local a = Instance.new("Attachment")
				a.CFrame = CFrame.lookAlong(q, d) * CFrame.Angles(0, math.pi / 2, 0) -- the curve leaves along the x axis
				a.Parent = tubePart
				at[i], h[i] = a, d.Magnitude / 3
			end
			local list = {}
			for i = 1, #P - 1 do
				local m = Instance.new("Beam")
				m.Attachment0, m.Attachment1, m.CurveSize0, m.CurveSize1 = at[i], at[i + 1], h[i], h[i + 1]
				m.FaceCamera, m.LightInfluence, m.LightEmission, m.Segments = true, 0, 0.35, 10
				m.TextureMode, m.TextureContent = Enum.TextureMode.Stretch, image
				m.TextureLength = math.max(1, math.round((P[i + 1] - P[i]).Magnitude / total * 5))
				m.TextureSpeed = 0
				m.ZOffset = 5 -- in front of the bodywork it runs behind
				m.Parent = tubePart
				list[i] = m
			end
			table.insert(tubes, { r = r, beams = list, phase = 0, p = -1, color = "" })
		end
	end
end
local spin = 0
local function drive(c, dt)
	local i, ch = now()
	if not i then
		return
	end
	local running = S.playing
	if running then
		spin = (spin + dt * math.min(28, ch.v[i] / 0.355) * math.min(1, S.rate)) % (2 * math.pi)
	end
	c.spin = spin
	c.front, c.rear = ch.mode[i], ch.mode[i]
	c.hF, c.hR, c.roll = ch.hF[i] / 1000, ch.hR[i] / 1000, 0
	c.steer = math.rad(ch.steer[i] / 13.5)
	c:setBrakeGlow(ch.bF[i], ch.bR[i])
	local V = Sim.vehicle(Store.active())
	local ice, ers, brake = ch.ice[i], ch.ers[i], ch.brake[i] > 0.5
	local fuel = if brake then 90 else (0.12 + 0.88 * ch.throttle[i] / 100) * RULES.fuelMJh / 3.6
	local val = {
		fuel = fuel,
		ice = ice,
		store = ers,
		k = ers,
		wheel = if brake then ers else ice + ers * 0.95,
		heat = fuel * 0.36 * V.pu.heat,
	}
	local rate = math.min(2, if running then S.rate else 0.35)
	for _, q in tubes do
		local r = q.r
		local v = val[r.id]
		local p = math.min(1, math.abs(v) / r.max)
		local color = if v < 0 and (r.id == "store" or r.id == "k" or r.id == "wheel") then "back" else r.c
		if math.abs(p - q.p) > 0.01 or color ~= q.color then
			q.p = p
			local width = (0.012 + 0.052 * math.sqrt(p)) * STUD
			for _, b in q.beams do
				b.Enabled = p >= 0.004
				b.Width0, b.Width1 = width, width
				if color ~= q.color then
					b.Color = ColorSequence.new(COLOR[color])
				end
			end
			q.color = color
		end
		q.phase = (q.phase + (if r.mirror then 0.5 else 1) * (if v < 0 then -1 else 1) * dt * (0.5 + 2.6 * p) * rate) % 1
		for _, b in q.beams do
			b:SetTextureOffset(q.phase)
		end
	end
end
local FORCE = { xray = true, explode = 0, compare = false, underfloor = false, bounce = false, active = 0, autoActive = false }
local function enter()
	if not tubePart then
		buildTubes()
	end
	tubePart.Parent = Stage.world
	Rig.enter({ force = FORCE, drive = drive })
	Stage.look(Vector3.new(-1.6, 2.5, 4.3), Vector3.new(0.85, 0.28, 0), { now = true, long = true, near = 1.17 })
end
local function leave()
	tubePart.Parent = nil
	Rig.leave()
end

-- ---- over the 3D view -------------------------------------------------------------------------------------------------------
local stops = {}
local function hud(view)
	local bar, W = UI.strip(view, 2), L.wide()
	local cells = {}
	for i, q in { { "Speed", "km/h" }, { "Engine", "kW" }, { "Electric", "kW" }, { "Battery", "MJ" }, { "Gear", "" } } do
		local t = UI.box(bar, {
			gap = 0,
			size = UDim2.new(if W < 640 then 0.2 else 0, if W < 640 then -3 elseif i == 5 then 142 else 112, 0, 0),
		})
		cells[i] = {
			UI.text(t, q[1], { size = 13, color = C.ink3, wrap = false }),
			UI.text(t, "", { size = 17, font = F.num, wrap = false }),
			q[2],
		}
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
		Size = px(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = foot,
	})
	UI.pad(key, 9, 0)
	UI.list(key, 12, true, nil, Enum.VerticalAlignment.Center)
	for _, q in
		{
			{ "fuel", "fuel" },
			{ "ice", "crankshaft" },
			{ "out", "deploying" },
			{ "back", "recovering" },
			{ "heat", "heat" },
		}
	do
		local f = UI.box(key, { row = true, gap = 5, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
		new("Frame", { BackgroundColor3 = COLOR[q[1]], Size = px(12, 4), LayoutOrder = UI.order(f), Parent = f })
		UI.text(f, q[2], { size = 14, wrap = false, color = C.ink2 })
	end
	UI.prov(key, "calculated")
	local room = new("Frame", { Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 2, Parent = foot })
	L.transport(room, {
		on = function(keys, fn)
			fn()
			table.insert(stops, Store.on(keys, fn))
		end,
	})
	local function paint()
		local i, ch = now()
		if not i then
			return
		end
		local ers = ch.ers[i]
		cells[1][2].Text = `{fmt(ch.v[i] * 3.6)} km/h`
		cells[2][2].Text = `{fmt(ch.ice[i])} kW`
		cells[3][1].Text = if ers < -1 then "Recovering" else "Electric"
		cells[3][2].Text = `{fmt(math.abs(ers))} kW`
		cells[4][2].Text = `{fmt(ch.soc[i], 2)} MJ`
		cells[5][2].Text = `{fmt(ch.gear[i])}  {fmt(ch.rpm[i] / 1000, 1)}k rpm`
	end
	paint()
	table.insert(stops, Store.on({ "t", "a" }, paint))
end

-- ---- left: the power unit ---------------------------------------------------------------------------------------------------
local function unit(body, p)
	local was = Store.active().parts.power_unit.team
	p.on({ "configs", "activeId" }, function()
		local t = Store.active().parts.power_unit.team
		if t ~= was then
			was = t
			p.rebuild()
		end
	end)
	local id = PU_OF[was]
	local P = PU[id]
	local s = UI.section(body, "Maker", { prov = "estimated" })
	local g = UI.box(s, { gap = 0 })
	local seen = {}
	for i, t in Types.TEAM_IDS do
		local u = PU[PU_OF[t]]
		if not seen[u.id] then
			seen[u.id] = true
			local on = u.id == id
			local b = new("TextButton", {
				Text = "",
				BackgroundColor3 = if on then C.lift else C.panel,
				Size = UDim2.new(1, 0, 0, 27),
				LayoutOrder = i,
				Parent = g,
			})
			new("Frame", { BackgroundColor3 = L.accent(t), Size = px(9, 9), Position = px(8, 9), Parent = b })
			for k, q in { { u.makers, 14.5, F.head, if on then C.white else C.ink2 }, { u.name, 13.5, F.text, C.ink3 } } do
				new("TextLabel", {
					Text = q[1],
					TextSize = q[2],
					FontFace = q[3],
					TextColor3 = q[4],
					TextXAlignment = if k == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
					Size = UDim2.new(1, -34, 1, 0),
					Position = px(26, 0),
					LayoutOrder = k,
					Parent = b,
				})
			end
			UI.hover(b, function(v)
				b.BackgroundColor3 = if v or on then C.lift else C.panel
			end)
			b.Activated:Connect(function()
				Store.setPart("power_unit", t, "standard")
			end)
		end
	end
	UI.text(s, P.note, { color = C.ink2, size = 14.5 })
	local users = {}
	for _, t in Types.TEAM_IDS do
		if PU_OF[t] == id then
			table.insert(users, Teams[t].name)
		end
	end
	UI.kv(s, {
		{ "Peak thermal efficiency", `{fmt(P.eta * 100, 1)} %` },
		{ "Best engine speed", `{thousands(P.nBest)} rpm` },
		{ "Electrical efficiency, one way", `{fmt(P.ersEta * 100, 1)} %` },
	})
	UI.note(s, `Used by {table.concat(users, ", ")}.`)
	UI.note(s, "Makers do not publish power or efficiency. The spread between units is an AERO assumption with no overall winner.")
	s = UI.section(body, "Energy management", { prov = "estimated", gap = 1 })
	for _, k in { "deployBias", "harvest", "cooling" } do
		L.setupSlider(s, p, k)
	end
	s = UI.section(body, "2026 rules applied", { prov = "verified" })
	UI.kv(s, {
		{ "Fuel energy flow", `{thousands(RULES.fuelMJh)} MJ/h` },
		{ "Reached above", `{thousands(RULES.fuelRev)} rpm` },
		{ "Below that", "0.27 × rpm + 165 MJ/h" },
		{ "Engine speed limit", `{thousands(RULES.revLimit)} rpm` },
		{ "MGU-K power", `±{RULES.ersPower / 1000} kW` },
		{ "MGU-K torque at the crank", `{RULES.ersTorque} Nm` },
		{ "Battery working range", `{RULES.esWindow / 1e6} MJ` },
		{ "Forward gears", tostring(RULES.gears) },
		{ "Heat recovery from the turbo", "not allowed" },
	})
	UI.note(s, "FIA 2026 Formula 1 Regulations, Section C. The full reference is under Sources.")
end

-- ---- right: where the power goes now ----------------------------------------------------------------------------------------
local PATHS = {
	{ "fuel", { 100, 52, 124, 52 } },
	{ "heat", { 170, 30, 170, 12, 214, 12 } },
	{ "ice", { 216, 52, 288, 52, 288, 86 } },
	{ "bat", { 100, 164, 124, 164 } },
	{ "k", { 216, 164, 230, 164, 230, 108, 244, 108 } },
	{ "drag", { 314, 130, 314, 206 } },
	{ "disc", { 264, 130, 264, 228, 216, 228 } },
}
local BOXES = {
	{ 4, 30, 96, "Fuel", "fuel" },
	{ 124, 30, 92, "Engine", "ice" },
	{ 4, 142, 96, "Battery", "soc" },
	{ 124, 142, 92, "MGU-K", "bat" },
	{ 244, 86, 104, "Rear wheels", "out" },
	{ 124, 206, 92, "Brake discs", "disc" },
	{ 280, 206, 68, "Air", "drag" },
}
local DASH = 16
--- A schematic whose line widths follow the energy moving at the replay position.
local function diagram(parent, p)
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, 254), LayoutOrder = UI.order(parent), Parent = parent })
	local lines, values = {}, {}
	-- drawn 352 wide; a narrower panel squeezes it sideways
	local room = App.panels.right.frame.Size.X.Offset - 34
	local K = math.clamp(room / 352, 0.7, 1)
	for _, q in PATHS do
		local k, v = q[1], q[2]
		local e = { bars = {}, dashes = {}, legs = {}, length = 0, off = 0 }
		for i = 1, #v - 3, 2 do
			local x0, y0, x1, y1 = v[i] * K, v[i + 1], v[i + 2] * K, v[i + 3]
			local len = math.abs(x1 - x0) + math.abs(y1 - y0)
			table.insert(e.legs, { x0, y0, (x1 - x0) / len, (y1 - y0) / len, len })
			e.length += len
			table.insert(
				e.bars,
				new("Frame", {
					BackgroundTransparency = 0.5,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = px((x0 + x1) / 2, (y0 + y1) / 2),
					Parent = f,
				})
			)
		end
		for i = 1, math.ceil(e.length / DASH) do
			e.dashes[i] = new("Frame", {
				BackgroundColor3 = C.white,
				BackgroundTransparency = 0.15,
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 2,
				Parent = f,
			})
		end
		lines[k] = e
	end
	for _, q in BOXES do
		local b = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#282827"),
			Size = px(q[3] * K, 44),
			Position = px(q[1] * K, q[2]),
			ZIndex = 3,
			Parent = f,
		})
		UI.stroke(b, Color3.fromHex("#4c4c48"))
		new("TextLabel", {
			Text = q[4],
			TextSize = if K < 0.95 then 13 else 14,
			FontFace = F.head,
			TextColor3 = C.ink2,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -10, 0, 18),
			Position = px(8, 4),
			ZIndex = 4,
			Parent = b,
		})
		values[q[5]] = new("TextLabel", {
			Text = "",
			TextSize = if K < 0.95 then 12 else 13,
			FontFace = F.num,
			TextColor3 = C.ink,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -8, 0, 18),
			Position = px(8, 22),
			ZIndex = 4,
			Parent = b,
		})
	end
	values.heat = new("TextLabel", {
		Text = "",
		TextSize = 13,
		FontFace = F.num,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = px(120, 18),
		Position = px(222 * K, 3),
		Parent = f,
	})
	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#32322f"),
		Size = px(96 * K, 4),
		Position = px(4 * K, 190),
		ZIndex = 4,
		Parent = f,
	})
	local level = new("Frame", {
		BackgroundColor3 = COLOR.out,
		Size = px(0, 4),
		Position = px(4 * K, 190),
		ZIndex = 5,
		Parent = f,
	})
	local function paint()
		local i, c = now()
		if not i then
			return
		end
		local V = Sim.vehicle(Store.active())
		local brake, ice, ers = c.brake[i] > 0.5, c.ice[i], c.ers[i]
		local fuel = if brake then 90 else (0.12 + 0.88 * c.throttle[i] / 100) * RULES.fuelMJh / 3.6
		local out, back = math.max(0, ers), math.max(0, -ers)
		local drag = c.drag[i] * c.v[i] / 1000
		local wheels = ice * TUNE.driveEff + out * V.pu.ersEta * TUNE.driveEff
		local stop = if brake then math.max(0, c.brake[i] * 265 * c.v[i] / 1000) else 0
		local heat, disc = math.max(0, fuel - ice), math.max(0, stop - back)
		local move = if out > 0 then out else back
		local tone = if back > 0 then COLOR.back else COLOR.out
		for k, q in
			{
				fuel = { fuel, COLOR.fuel },
				ice = { ice, COLOR.ice },
				heat = { heat, Color3.fromHex("#8a4a26") },
				bat = { move, tone },
				k = { move, tone },
				drag = { if brake then drag else math.min(drag, wheels), Color3.fromHex("#98958e") },
				disc = { disc, COLOR.heat },
			}
		do
			local e = lines[k]
			local w = if q[1] < 0.5 then 0 else 1.5 + 19 * math.sqrt(math.min(1, q[1] / 900))
			e.moving = q[1] >= 2
			e.dir = if (k == "bat" or k == "k") and back > 0 then -1 else 1
			for n, b in e.bars do
				local g = e.legs[n]
				b.BackgroundColor3 = q[2]
				b.Size = if g[3] ~= 0 then px(g[5] + (if n < #e.bars then w else 0), w) else px(w, g[5])
			end
		end
		values.fuel.Text = `{fmt(fuel)} kW`
		values.ice.Text = `{fmt(ice)} kW`
		values.heat.Text = `heat {fmt(heat)} kW`
		values.bat.Text = `{fmt(move)} kW {if back > 0.5 then "in" elseif out > 0.5 then "out" else ""}`
		values.soc.Text = `{fmt(c.soc[i], 2)} MJ`
		values.out.Text = `{fmt(if brake then stop else wheels)} kW`
		values.drag.Text = `{fmt(drag)} kW`
		values.disc.Text = `{fmt(disc)} kW`
		level.Size = px(math.clamp(c.soc[i] / 4, 0, 1) * 96 * K, 4)
	end
	local function dashes(dt)
		for _, e in lines do
			e.off = (e.off + (if S.playing then 50 * dt else 0) * (e.dir or 1)) % DASH
			for n, d in e.dashes do
				local s = e.off + (n - 1) * DASH
				d.Visible = e.moving and s < e.length
				if d.Visible then
					local g = e.legs[1]
					for _, leg in e.legs do
						g = leg
						if s <= leg[5] then
							break
						end
						s -= leg[5]
					end
					d.Position = px(g[1] + g[3] * s, g[2] + g[4] * s)
					d.Size = if g[3] ~= 0 then px(5, 1.6) else px(1.6, 5)
				end
			end
		end
	end
	paint()
	dashes(0)
	p.on({ "t", "a", "configs" }, function()
		paint()
		if not S.playing then
			dashes(0)
		end
	end)
	p.every(function(dt)
		if S.playing then
			dashes(dt or 1 / 60)
		end
	end)
end
local function flow(body, p)
	p.on({ "a", "b" }, p.rebuild)
	diagram(UI.section(body, "Power flow now", { prov = "calculated" }), p)
	local a, b = S.a, S.b
	if not a then
		UI.note(UI.section(body, "Energy over this lap"), "Calculating the lap")
		return
	end
	local M = Circuits.CIRCUIT[S.circuit]
	local s = UI.section(body, "Energy over this lap", { prov = "calculated" })
	local function d(k)
		return if a == b or not b then nil else (a.energy[k] - b.energy[k]) / 1e6
	end
	UI.figures(s, {
		{ "Deployed", fmt(a.energy.deployed / 1e6, 2), "MJ", d("deployed") },
		{ "Recovered", fmt(a.energy.harvested / 1e6, 2), "MJ", d("harvested") },
		{ "Recovery limit", fmt(a.energy.limit / 1e6, 1), "MJ" },
		{ "Fuel", fmt(a.fuelUsed, 2), "kg" },
	}, 2)
	UI.kv(s, {
		{ "Recovered under braking", `{fmt(a.energy.braking / 1e6, 2)} MJ` },
		{ "Recovered at part throttle", `{fmt(a.energy.partThrottle / 1e6, 2)} MJ` },
		{ "Taken from the engine on straights", `{fmt(a.energy.superclip / 1e6, 2)} MJ` },
		{ "Battery at the start", `{fmt(a.energy.soc0 / 1e6, 2)} MJ` },
		{ "Battery at the end", `{fmt(a.energy.socEnd / 1e6, 2)} MJ` },
		{ "Coolant", `{fmt(a.coolant)} C` },
		{ "Power lost to heat", `{fmt((1 - a.derate) * 100, 1)} %` },
	})
	UI.note(s, `{M.gp} limits recovery to {M.recharge.quali} MJ a lap in qualifying and {M.recharge.race} MJ in the race.`)
end

-- ---- below: power and gearing -----------------------------------------------------------------------------------------------
local function watch(p, fn)
	local was = fn()
	p.on({ "configs", "activeId", "compareId", "circuit", "cond", "a" }, function()
		local v = fn()
		if v ~= was then
			was = v
			p.rebuild()
		end
	end)
end
local function curves(body, p)
	watch(p, function()
		return `{hashes()}|{S.circuit}|{S.cond.airTemp}|{S.cond.pressure}|{S.cond.humidity}`
	end)
	L.head(body, "The upright line is the replay position. The car tops out where force meets drag.")
	local cells = L.grid(body, 4, 30)
	local a, b = Store.active(), Store.other()
	L.later(body, p, function()
		local V, W = Sim.vehicle(a), Sim.vehicle(b)
		local rho = Vehicle.airDensity(S.cond)
		local d: any = { V = V, W = W, rpm = {}, pa = {}, pb = {}, ta = {}, tb = {}, sp = {}, tot = {}, res = { {}, {} } }
		for i = 1, 56 do
			local r = 4000 + (i - 1) * 200
			d.rpm[i] = r / 1000
			d.pa[i], d.pb[i] = Vehicle.icePower(V.pu, r) / 1000, Vehicle.icePower(W.pu, r) / 1000
			d.ta[i], d.tb[i] = d.pa[i] * 1000 / (r * math.pi / 30), d.pb[i] * 1000 / (r * math.pi / 30)
		end
		local main, M = curveNow(), Circuits.CIRCUIT[S.circuit]
		d.std, d.over, d.alt = {}, {}, if M.alt then {} else nil
		for i = 1, 72 do
			local k = i * 5
			local v = k / 3.6
			d.sp[i] = k
			d.std[i] = Rules.deployLimit(v, main, false) / 1000
			d.over[i] = Rules.deployLimit(v, main, true) / 1000
			if d.alt then
				d.alt[i] = Rules.deployLimit(v, M.alt, true) / 1000
			end
			local q = 0.5 * rho * v * v
			for m = 0, 1 do
				local t = Store.platform(a, v, rho, m)
				d.res[m + 1][i] = (q * t.d + V.crr * (V.mass * 9.81 + q * (t.lF + t.lR))) / 1000
			end
			local n = Vehicle.gearFor(V, v).rpm
			d.tot[i] = (Vehicle.icePower(V.pu, math.max(4200, n)) * TUNE.driveEff + Rules.deployLimit(v, main, true) * V.pu.ersEta * TUNE.driveEff) / v / 1000
		end
		d.gears = {}
		for g, ratio in V.ratios do
			local x, y = {}, {}
			for i = 1, 72 do
				local v = i * 5 / 3.6
				local n = v / Vehicle.RW * ratio * 30 / math.pi
				if n >= 4500 and n <= 13400 then
					table.insert(x, i * 5)
					table.insert(y, Vehicle.icePower(V.pu, n) * TUNE.driveEff / v / 1000)
				end
			end
			d.gears[g] = { x, y }
		end
		return d
	end, function(d)
		local same = d.V.pu.id == d.W.pu.id
		local an, bn = d.V.pu.makers, d.W.pu.makers
		local live = {}
		local function cell(i, title, spec, at)
			local ch = L.chart(cells[i], title, spec)
			table.insert(live, { ch, at })
		end
		-- the replay position moves over the charts without redrawing them
		local function rpm(i, ch)
			return ch.rpm[i] / 1000
		end
		local function kmh(i, ch)
			return ch.v[i] * 3.6
		end
		for k, q in { { "Crankshaft power, kW", d.pa, d.pb, "kW" }, { "Crankshaft torque, Nm", d.ta, d.tb, "Nm" } } do
			local s = {}
			if not same then
				table.insert(s, { name = bn, x = d.rpm, y = q[3], color = OTHER, width = 1.3 })
			end
			table.insert(s, { name = an, x = d.rpm, y = q[2], color = SER[1], width = 1.8, peak = "max" })
			cell(k, q[1], {
				x = { label = "Engine speed, thousand rpm", min = 4, max = 15 },
				series = s,
				read = function(x)
					local i = math.clamp(math.round((x - 4) * 5) + 1, 1, #d.rpm)
					return `{thousands(math.round(d.rpm[i] * 1000))} rpm: {fmt(q[2][i])} {q[4]}{if same then "" else `, against {fmt(q[3][i])}`}`
				end,
			}, rpm)
		end
		local s = {
			{ name = "Standard", x = d.sp, y = d.std, color = SER[1], width = 1.8 },
			{ name = "Overtake", x = d.sp, y = d.over, color = SER[2], width = 1.8 },
		}
		if d.alt then
			table.insert(s, { name = "Reduced", x = d.sp, y = d.alt, color = SER[3], width = 1.8 })
		end
		cell(3, "MGU-K limit, kW", {
			x = { label = "Speed, km/h", min = 0, max = 360 },
			y = { min = 0, max = 380 },
			series = s,
		}, kmh)
		s = {}
		for g, q in d.gears do
			s[g] = { name = if g == 1 then "Engine" else nil, x = q[1], y = q[2], color = SER[1], width = 1.1 }
		end
		table.insert(s, { name = "Hybrid", x = d.sp, y = d.tot, color = SER[2], width = 1.8 })
		table.insert(s, { name = "Drag", x = d.sp, y = d.res[1], color = SER[3], width = 1.3 })
		table.insert(s, { name = "Low drag", x = d.sp, y = d.res[2], color = SER[5] or SER[4], width = 1.3 })
		cell(4, "Force at the wheels, kN", {
			x = { label = "Speed, km/h", min = 40, max = 360 },
			y = { min = 0, max = 16 },
			series = s,
		}, kmh)
		local marks = {}
		for i, q in live do
			marks[i] = new("Frame", {
				BackgroundColor3 = Color3.fromHex("#98958e"),
				Size = px(1, 10),
				ZIndex = 4,
				Parent = q[1].gui,
			})
		end
		-- and a number for each curve it crosses
		local dots = {}
		for i, q in live do
			dots[i] = {}
			for _, line in q[1].spec.series do
				if line.name then
					local f = new("Frame", {
						BackgroundColor3 = line.color,
						Size = px(5, 5),
						ZIndex = 5,
						Visible = false,
						Parent = q[1].gui,
					})
					local t = new("TextLabel", {
						Text = "",
						TextSize = 12,
						FontFace = F.num,
						TextColor3 = C.ink,
						Size = px(44, 14),
						ZIndex = 5,
						Parent = f,
					})
					table.insert(dots[i], { s = line, f = f, t = t })
				end
			end
		end
		local function paint()
			local i, ch = now()
			for k, q in live do
				local b = q[1].box
				local x = i and b and q[1]:X(q[2](i, ch))
				marks[k].Visible = x ~= nil and x >= b.x0 and x <= b.x1
				if marks[k].Visible then
					marks[k].Position, marks[k].Size = px(x, b.y0), px(1, b.y1 - b.y0)
				end
				local at = {}
				for _, o in dots[k] do
					local v = marks[k].Visible and Chart.level(o.s, q[2](i, ch))
					o.f.Visible = v ~= false and v ~= nil and v >= q[1].y0 and v <= q[1].y1
					if o.f.Visible then
						o.y, o.v = q[1]:Y(v), v
						table.insert(at, o)
					end
				end
				table.sort(at, function(m, n)
					return m.y < n.y
				end)
				local last, right = -99, x and b and x + 50 < b.x1
				for _, o in at do
					o.f.Position = px(math.round(x) - 2, math.round(o.y) - 2)
					local y = math.max(o.y - 14, last + 12, b.y0 - 6)
					o.t.Visible = y - o.y < 10
					if o.t.Visible then
						last = y
						o.t.Text = Chart.figure(o.v)
						o.t.Position = px(if right then 9 else -48, y - o.y + 2)
						o.t.TextXAlignment = if right then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
					end
				end
			end
		end
		paint()
		p.on({ "t", "a" }, paint)
	end)
end

-- ---- below: energy over the lap ---------------------------------------------------------------------------------------------
local function lapEnergy(body, p)
	p.on({ "a", "b", "file" }, p.rebuild)
	local a, b, file = S.a, S.b, S.file
	if not a or not b or not a.ch or not file then
		L.waiting(body, "Calculating the lap")
		return
	end
	local c, d = a.ch, b.ch
	local function two(k, m)
		local o = { { y = c[k], color = SER[1], k = m or 1 } }
		if a ~= b then
			table.insert(o, { y = d[k], color = OTHER, dash = true, k = m or 1 })
		end
		return o
	end
	local room = new("Frame", { Size = UDim2.new(1, -12, 1, -8), Position = px(6, 4), Parent = body })
	Traces.new(room, p, {
		s = c.s,
		length = file.length,
		marks = file.corners,
		bands = file.zones,
		turns = Derived.turns(a),
		sectors = file.sectors,
		traces = {
			{ name = "Speed", unit = "km/h", h = 1.2, dp = 0, low = true, lines = two("v", 3.6) },
			{
				name = "Engine",
				unit = "kW",
				h = 0.8,
				dp = 0,
				min = 0,
				max = 460,
				lines = { { y = c.ice, color = SER[3], fill = true } },
			},
			{
				name = "MGU-K, deploy up, recover down",
				unit = "kW",
				h = 1.2,
				dp = 0,
				min = -370,
				max = 370,
				zero = true,
				lines = { { y = c.ers, color = SER[2], fill = true } },
			},
			{ name = "Battery", unit = "MJ", h = 1, dp = 2, min = 0, max = 4, lines = two("soc") },
			{
				name = "Lap time saved by energy here",
				unit = "ms/MJ",
				h = 0.9,
				dp = 0,
				min = 0,
				lines = { { y = c.gain, color = SER[4] } },
			},
		},
	})
end

-- ---- below: energy strategies -----------------------------------------------------------------------------------------------
local BIAS, HARVEST = { 0, 25, 50, 75, 100 }, { 30, 65, 100 }
local strat: any = { key = "", rows = {}, done = 0 }
S.stratDone = 0
local function strategies(body, p)
	local car = Store.active()
	local base = table.clone(car)
	base.setup = table.clone(car.setup)
	base.setup.deployBias, base.setup.harvest = 0, 0
	local W = S.cond
	local key = table.concat({
		Config.configHash(base),
		S.circuit,
		W.airTemp,
		W.trackTemp,
		W.pressure,
		W.wetness,
		W.wind,
		S.compound,
		S.fuel,
		S.mode,
	}, "|")
	p.on({ "stratDone", "a", "configs", "activeId" }, p.rebuild)
	if strat.key ~= key then
		local mine = { key = key, rows = {}, done = 0 }
		strat = mine
		local circuit, opts = S.circuit, { mode = S.mode, compound = S.compound, cond = table.clone(S.cond), fuel = S.fuel, iters = 5 }
		task.spawn(function()
			for _, h in HARVEST do
				for _, v in BIAS do
					while S.busy or App.driving do
						task.wait(0.1)
					end
					if strat ~= mine or S.lab ~= "power" then
						if strat == mine then
							strat = { key = "", rows = {}, done = 0 }
						end
						return
					end
					local c = table.clone(car)
					c.setup = table.clone(car.setup)
					c.setup.deployBias, c.setup.harvest = v, h
					local ok, r = pcall(Sim.lap, c, circuit, opts)
					if not ok then
						warn("AERO strategies:", r)
						mine.failed = true
						Store.set({ stratDone = S.stratDone + 1 })
						return
					end
					mine.done += 1
					table.insert(mine.rows, {
						bias = v,
						harvest = h,
						time = r.time,
						used = r.energy.deployed / 1e6,
						top = r.vMax * 3.6,
					})
					if mine.done % 3 == 0 then
						Store.set({ stratDone = S.stratDone + 1 })
					end
				end
			end
		end)
	end
	if #strat.rows < 15 then
		L.waiting(body, if strat.failed then "The strategies could not be calculated." else `Running 15 energy strategies on this circuit, {#strat.rows} done`)
		return
	end
	L.head(body, `Same car, {Circuits.CIRCUIT[S.circuit].gp}. Bias 0 spends energy evenly, 100 spends it only where it gains most.`)
	local left = new("Frame", { Size = UDim2.new(0.46, -1, 1, -30), Position = px(0, 30), Parent = body })
	local right = new("Frame", { Size = UDim2.new(0.54, 0, 1, -30), Position = UDim2.new(0.46, 0, 0, 30), Parent = body })
	local s = {}
	for i, h in HARVEST do
		local x, y = {}, {}
		for _, r in strat.rows do
			if r.harvest == h then
				table.insert(x, r.bias)
				table.insert(y, r.time)
			end
		end
		s[i] = { name = `Harvest {h} %`, x = x, y = y, color = SER[i], width = 1.8 }
		s[i + 3] = { x = x, y = y, color = SER[i], kind = "dots", size = 3 }
	end
	L.chart(left, "Lap time, s", {
		x = { label = "Deployment bias, %", min = 0, max = 100 },
		y = {
			format = function(v)
				return fmt(v, 2)
			end,
		},
		series = s,
	})
	local rows = table.clone(strat.rows)
	table.sort(rows, function(x, y)
		return x.time < y.time
	end)
	local out, on = {}, nil
	for i, r in rows do
		if r.bias == car.setup.deployBias and r.harvest == car.setup.harvest then
			on = i
		end
		out[i] = {
			`Bias {r.bias}, harvest {r.harvest}`,
			UI.lapText(r.time),
			signed(r.time - rows[1].time, 3),
			`{fmt(r.used, 2)} MJ`,
			fmt(r.top),
		}
	end
	local _, made = UI.table(UI.scroll(right), { { "Strategy", 1.7, true }, { "Lap", 1.1 }, { "Gap", 0.8 }, { "Used", 0.9 }, { "Top, km/h", 1 } }, out, {
		onClick = function(i)
			Store.setSetup({ deployBias = rows[i].bias, harvest = rows[i].harvest })
			UI.toast(`The car now uses bias {rows[i].bias} and harvest {rows[i].harvest}.`)
		end,
	})
	if on then
		made[on]:SetAttribute("On", true)
		made[on].BackgroundTransparency = 0
	end
end

-- ---- below: acceleration ----------------------------------------------------------------------------------------------------
local against = "t"
local function run(c, electric, mode)
	local V = Sim.vehicle(c)
	local rho, curve = Vehicle.airDensity(S.cond), curveNow()
	local A = V.att[mode + 1][3]
	local mass = V.mass + 10
	local v, t, s, e, nxt = 80 / 3.6, 0, 0, 0, 85
	local o = { k = { 80 }, t = { 0 }, s = { 0 } }
	for _ = 1, 20000 do
		if v >= 98 then
			break
		end
		local x = math.min(36.99, v / 3)
		local j = math.floor(x)
		local f = x - j
		local function g(q)
			return q[j + 1] + (q[j + 2] - q[j + 1]) * f
		end
		local q = 0.5 * rho * v * v
		local Z = mass * 9.81 + q * (g(A.lF) + g(A.lR))
		local zR = mass * 9.81 * (1 - V.wdF) + q * g(A.lR)
		local el = if electric and e < 4e6 then Rules.deployLimit(v, curve, true) else 0
		local P = Vehicle.icePower(V.pu, math.max(4200, Vehicle.gearFor(V, v).rpm)) * TUNE.driveEff + el * V.pu.ersEta * TUNE.driveEff
		local a = (math.min(P / v, zR * TUNE.mu * 0.9) - q * g(A.d) - V.crr * Z) / (mass * 1.03)
		if a < 0.03 then
			break
		end
		e += el * 0.01
		v += a * 0.01
		s += v * 0.01
		t += 0.01
		while v * 3.6 >= nxt do
			table.insert(o.k, nxt)
			table.insert(o.t, t)
			table.insert(o.s, s)
			nxt += 5
		end
	end
	return o
end
local function acceleration(body, p)
	watch(p, function()
		local W = S.cond
		return `{hashes()}|{S.circuit}|{W.airTemp}|{W.pressure}|{W.humidity}`
	end)
	L.head(body, "")
	local bar = new("Frame", { Size = UDim2.new(1, -110, 0, 32), Position = px(10, 2), Parent = body })
	UI.list(bar, 9, true, nil, Enum.VerticalAlignment.Center)
	UI.seg(bar, { { "t", "Against time" }, { "s", "Against distance" } }, against, function(v)
		against = v
		p.rebuild()
	end)
	UI.text(bar, "Flat road, full battery, traction limited at first.", { size = 14, color = C.ink3, wrap = false })
	local room = new("Frame", { Size = UDim2.new(1, 0, 1, -34), Position = px(0, 34), Parent = body })
	local a, b = Store.active(), Store.other()
	L.later(room, p, function()
		local function mode(c)
			return if c.setup.activeAero > 0.5 then 1 else 0
		end
		local o = {
			{ "Straight mode", run(a, true, mode(a)), "Straight" },
			{ "Corner mode", run(a, true, 0), "Corner" },
			{ "Engine only", run(a, false, mode(a)), "Engine only" },
		}
		if a.id ~= b.id then
			o[4] = { b.name, run(b, true, mode(b)), "Comparison" }
		end
		return o
	end, function(R)
		local left = new("Frame", { Size = UDim2.new(0.5, -1, 1, 0), Parent = room })
		local s = {}
		for i, q in R do
			s[i] = {
				name = q[1],
				x = q[2][against],
				y = q[2].k,
				color = if i == 4 then OTHER else SER[i],
				width = if i == 4 then 1.3 else 1.8,
			}
		end
		L.chart(left, "Speed, km/h", {
			x = {
				label = if against == "t" then "Time from 80 km/h, s" else "Distance from 80 km/h, m",
				min = 0,
				max = if against == "t" then 24 else 1600,
			},
			y = { min = 80 },
			series = s,
		})
		local cols, rows = { { "From 80 to", 1.35, true } }, {}
		for i, q in R do
			cols[i + 1] = { q[3], 1.3 }
		end
		for i, k in { 100, 200, 250, 300, 320, 340 } do
			rows[i] = { `{k} km/h` }
			for n, q in R do
				local at = table.find(q[2].k, k)
				rows[i][n + 1] = if at then (if against == "t" then `{fmt(q[2].t[at], 2)} s` else `{fmt(q[2].s[at])} m`) else "never"
			end
		end
		UI.table(UI.scroll(room, UDim2.fromScale(0.5, 1), UDim2.fromScale(0.5, 0)), cols, rows, { height = 26 })
	end)
end

-- ---- below: heat ------------------------------------------------------------------------------------------------------------
local function thermal(body, p)
	watch(p, function()
		local a = S.a
		return `{Config.configHash(Store.active())}|{S.cond.airTemp}|{S.cond.pressure}|{if a then fmt(a.vMean, 2) else ""}`
	end)
	local a, file = S.a, S.file
	local mean = if a then a.vMean else 60
	L.head(body, `Heat balance at the lap's mean speed, {fmt(mean * 3.6)} km/h.`)
	local cells = L.grid(body, 3, 30, 3)
	local car, W = Store.active(), S.cond
	if a and a.ch and file then
		Traces.new(cells[3], p, {
			s = a.ch.s,
			length = file.length,
			marks = file.corners,
			traces = {
				{
					name = "Brake discs",
					unit = "C",
					dp = 0,
					lines = { { y = a.ch.bF, color = SER[1] }, { y = a.ch.bR, color = SER[2] } },
				},
			},
		})
	end
	L.later(body, p, function()
		local d = { k = { 0, 15, 30, 45, 60, 80, 100 }, now = {}, hot = {}, drag = {} }
		local rho = Vehicle.airDensity(W)
		local hotter = table.clone(W)
		hotter.airTemp += 12
		for i, k in d.k do
			local c = table.clone(car)
			c.setup = table.clone(car.setup)
			c.setup.cooling = k
			local V = Sim.vehicle(c)
			d.now[i] = Vehicle.cooling(V, mean, rho, W.airTemp, 1).coolant
			d.hot[i] = Vehicle.cooling(V, mean, Vehicle.airDensity(hotter), hotter.airTemp, 1).coolant
			d.drag[i] = Store.platform(c, 70, rho, 1).d
			Assets.breathe()
		end
		return d
	end, function(d)
		L.chart(cells[1], "Coolant, C", {
			x = { label = "Cooling opening, %", min = 0, max = 100 },
			series = {
				{ name = "Today", x = d.k, y = d.now, color = SER[1], width = 1.8 },
				{ name = "12 C hotter", x = d.k, y = d.hot, color = SER[3], width = 1.8 },
			},
			lines = { { y = 118, text = "power falls above 118 C", color = C.amber } },
		})
		L.chart(cells[2], "Drag area in straight mode, m²", {
			x = { label = "Cooling opening, %", min = 0, max = 100 },
			series = { { x = d.k, y = d.drag, color = SER[2], width = 1.8 } },
			lines = { { x = car.setup.cooling, text = "now", read = true } },
		})
	end)
end

App.add({
	id = "power",
	short = "Power",
	label = "Power unit laboratory",
	about = "Engine, hybrid system and energy strategy",
	leftWidth = 268,
	rightWidth = 376,
	bottomHeight = 262,
	left = { { title = "Power unit", build = unit } },
	right = { { title = "Power flow", build = flow } },
	bottom = {
		{ title = "Power and gearing", build = curves, flush = true },
		{ title = "Energy over the lap", build = lapEnergy, flush = true },
		{ title = "Strategies", least = 780, build = strategies, flush = true },
		{ title = "Acceleration", least = 780, build = acceleration, flush = true },
		{ title = "Thermal", least = 800, build = thermal, flush = true },
	},
	enter = enter,
	leave = function()
		for _, f in stops do
			f()
		end
		table.clear(stops)
		leave()
	end,
	hud = hud,
	key = function(k)
		if k == Enum.KeyCode.Space and S.a then
			Store.set({ playing = not S.playing })
		end
	end,
})
return {}
