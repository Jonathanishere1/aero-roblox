--!native
-- Telemetry center: channels, corner analysis and time differences. Counterpart of aero/src/labs/telemetry.tsx.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Lap = require(Shared.engine.Lap)
local Client = script.Parent.Parent
local App = require(Client.App)
local Canvas = require(Client.Canvas)
local Chart = require(Client.Chart)
local Derived = require(Client.Derived)
local GForce = require(Client.GForce)
local Graphs = require(Client.Graphs)
local Hud = require(Client.Hud)
local L = require(script.Parent.Shared)
local Lab = require(script.Parent.Circuit)
local LapStats = require(Client.LapStats)
local Replay = require(Client.Replay)
local Store = require(Client.Store)
local Traces = require(Client.Traces)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local SER, LIMIT = Chart.SER, Lap.LIMIT
local ALL = table.clone(Lap.CHANNELS)
for _, c in Derived.CHANNELS do
	table.insert(ALL, c)
end
local GREY, GREY2 = Color3.fromHex("#98958e"), Color3.fromHex("#6d757f")

local Telemetry = {}
-- label, unit, decimals, scale
local CH = {
	v = { "Speed", "km/h", 0, 3.6 },
	throttle = { "Throttle", "%", 0, 1 },
	brake = { "Brake pressure", "%", 0, 1 },
	steer = { "Steering wheel", "deg", 1, 1 },
	gear = { "Gear", "", 0, 1 },
	rpm = { "Engine speed", "rpm", 0, 1 },
	ax = { "Longitudinal acceleration", "g", 2, 1 },
	ay = { "Lateral acceleration", "g", 2, 1 },
	tFL = { "Tyre surface, front left", "°C", 0, 1 },
	tFR = { "Tyre surface, front right", "°C", 0, 1 },
	tRL = { "Tyre surface, rear left", "°C", 0, 1 },
	tRR = { "Tyre surface, rear right", "°C", 0, 1 },
	zFL = { "Tyre load, front left", "kN", 2, 0.001 },
	zFR = { "Tyre load, front right", "kN", 2, 0.001 },
	zRL = { "Tyre load, rear left", "kN", 2, 0.001 },
	zRR = { "Tyre load, rear right", "kN", 2, 0.001 },
	aeroF = { "Front downforce", "kN", 2, 0.001 },
	aeroR = { "Rear downforce", "kN", 2, 0.001 },
	drag = { "Drag", "kN", 2, 0.001 },
	ice = { "Engine power", "kW", 0, 1 },
	ers = { "MGU-K power", "kW", 0, 1 },
	soc = { "Battery", "MJ", 2, 1 },
	wear = { "Tyre wear", "%", 2, 1 },
	mode = { "Straight mode", "", 1, 1 },
	hF = { "Front ride height", "mm", 1, 1 },
	hR = { "Rear ride height", "mm", 1, 1 },
	bF = { "Front brake", "°C", 0, 1 },
	bR = { "Rear brake", "°C", 0, 1 },
	bal = { "Grip balance, front over rear", "", 2, 1 },
	lim = { "Limiting factor", "", 0, 1 },
	fuel = { "Fuel used", "kg", 3, 1 },
	gain = { "Value of energy", "ms/MJ", 0, 1 },
	g = { "Total g", "g", 2, 1 },
	grip = { "Grip in use, harder-worked axle", "%", 0, 1 },
	power = { "Engine and motor power", "kW", 0, 1 },
	abal = { "Front share of downforce", "%", 1, 1 },
	ld = { "Downforce over drag", "", 2, 1 },
	pos = { "Place on the road, left is positive", "m", 1, 1 },
	alt = { "Height above the lowest point", "m", 1, 1 },
	slope = { "Slope of the road", "%", 1, 1 },
}
-- the names in the table at the cursor, where there is less room
local BRIEF = {
	ax = "Forward g",
	ay = "Sideways g",
	tFL = "Tyre, front left",
	tFR = "Tyre, front right",
	tRL = "Tyre, rear left",
	tRR = "Tyre, rear right",
	zFL = "Load, front left",
	zFR = "Load, front right",
	zRL = "Load, rear left",
	zRR = "Load, rear right",
	bal = "Grip, front/rear",
	grip = "Grip in use",
	power = "Total power",
	abal = "Front aero share",
	pos = "Place on road",
	alt = "Height",
	slope = "Slope",
}
Telemetry.CH = CH
local SETS = {
	{ "driver", "Driver", { { "v" }, { "throttle", "brake" }, { "steer" }, { "gear" }, { "rpm" } } },
	{ "forces", "Forces", { { "v" }, { "ay" }, { "ax" }, { "grip" }, { "aeroF", "aeroR" }, { "drag" } } },
	{
		"tyres",
		"Tyres",
		{ { "v" }, { "tFL", "tFR" }, { "tRL", "tRR" }, { "zFL", "zFR" }, { "zRL", "zRR" }, { "wear" } },
	},
	{ "energy", "Energy", { { "v" }, { "ice" }, { "ers" }, { "soc" }, { "fuel" }, { "gain" } } },
	{ "road", "Road", { { "v" }, { "pos" }, { "g" }, { "slope" }, { "alt" } } },
	{ "platform", "Ride and brakes", { { "v" }, { "hF", "hR" }, { "mode" }, { "bF", "bR" }, { "bal" } } },
}
local GROUP = {
	throttle = "Throttle and brake",
	aeroF = "Downforce, front and rear",
	tFL = "Front tyre surface, left and right",
	tRL = "Rear tyre surface, left and right",
	zFL = "Front tyre load, left and right",
	zRL = "Rear tyre load, left and right",
	hF = "Ride height, front and rear",
	bF = "Brake discs, front and rear",
}
local ZERO = { ax = true, ay = true, steer = true, ers = true, pos = true, slope = true }

local function channelOptions(first)
	local o = {}
	if first then
		o[1] = { "", first }
	end
	for _, c in ALL do
		table.insert(o, { c, CH[c][1] })
	end
	return o
end

-- ---- channels ---------------------------------------------------------------------------------------------------------------
local set, extra = "driver", ""
local function channels(body, p)
	local a, b, file = S.a, S.b, S.file
	if not a or not b or not file then
		Lab.empty(body, "Calculating the lap")
		return
	end
	local same = a == b
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 40), Position = px(8, 2), Parent = body })
	UI.list(bar, 8, true)
	local names = {}
	for i, q in SETS do
		names[i] = { q[1], q[2] }
	end
	local function pickSet(v)
		set = v
		p.rebuild()
	end
	if L.wide() < 480 then
		UI.select(bar, names, set, pickSet, { width = 140 })
	else
		UI.seg(bar, names, set, pickSet)
	end
	UI.select(bar, channelOptions("Add a channel"), extra, function(v)
		extra = v
		p.rebuild()
	end, { width = math.clamp(L.wide() - 416, 112, 176) })
	local dashed = if same then nil else `Dashed: {(select(2, Store.lapNames()))}`
	if dashed and L.wide() >= 640 then
		UI.rest(bar, dashed)
	end
	local function trace(cs, h)
		if not a.ch[cs[1]] then
			return nil
		end
		local q = CH[cs[1]]
		local t = {
			name = if #cs > 1 then GROUP[cs[1]] else q[1],
			unit = q[2],
			dp = q[3],
			h = h or 1,
			step = cs[1] == "gear" or cs[1] == "mode",
			low = cs[1] == "v",
			zero = ZERO[cs[1]],
			lines = {},
		}
		if cs[1] == "throttle" or cs[1] == "brake" or cs[1] == "grip" then
			t.min, t.max = 0, 104
		end
		for i, c in cs do
			table.insert(t.lines, {
				y = a.ch[c],
				color = if cs[1] == "throttle" then (if i == 1 then SER[5] else SER[1]) else SER[i],
				name = CH[c][1],
				k = CH[c][4],
				fill = c == "ers" or c == "ice",
			})
		end
		if not same then
			for i, c in cs do
				table.insert(t.lines, {
					y = b.ch[c],
					color = if i == 1 then GREY else GREY2,
					name = "comparison",
					dash = true,
					k = CH[c][4],
				})
			end
		end
		return t
	end
	local list = {}
	for _, q in SETS do
		if q[1] == set then
			for _, c in q[3] do
				local t = trace(c, if c[1] == "v" then 1.5 elseif c[1] == "gear" or c[1] == "mode" then 0.6 else 1)
				if t then
					table.insert(list, t)
				end
			end
		end
	end
	if extra ~= "" then
		table.insert(list, trace({ extra }))
	end
	if not same and S.delta then
		table.insert(list, 2, {
			name = "Time to comparison, below zero is ahead",
			unit = "s",
			dp = 3,
			h = 1,
			zero = true,
			lines = { { y = S.delta, color = SER[4], name = "delta", fill = true } },
		})
	end
	local room = new("Frame", { Size = UDim2.new(1, -12, 1, -90), Position = px(6, 44), Parent = body })
	Traces.new(room, p, {
		s = a.ch.s,
		traces = list,
		marks = file.corners,
		bands = file.zones,
		turns = Derived.turns(a),
		sectors = file.sectors,
		length = file.length,
	})
	local foot = new("Frame", { Size = UDim2.new(1, -16, 0, 40), Position = UDim2.new(0, 8, 1, -43), Parent = body })
	UI.list(foot, 12, true)
	local t = new("Frame", { Size = px(L.span(190), 36), LayoutOrder = UI.order(foot), Parent = foot })
	L.transport(t, p)
	UI.rest(
		foot,
		if dashed and L.wide() < 640
			then dashed
			elseif UI.touch() then "Tap or drag to move the cursor."
			elseif L.wide() < 640 then "Scroll to zoom"
			elseif same then "Scroll to zoom, drag to pan. Choose a comparison car on the left."
			else "Click to hold the cursor, scroll to zoom, drag to pan."
	)
end

-- ---- values at the cursor ---------------------------------------------------------------------------------------------------
local function point(body, p)
	local s = UI.section(body, "Lap", { gap = 7 })
	UI.select(s, App.circuitOptions, S.circuit, function(v)
		Store.setCircuit(v)
	end)
	UI.seg(s, { { "flying", "Flying" }, { "qualifying", "Qualifying" }, { "race", "Race" } }, S.mode, function(v)
		Store.setMode(v)
	end, { width = "fill" })
	L.lapPicker(s)
	L.comparePicker(s)
	local a, b, file = S.a, S.b, S.file
	if not a or not b or not file then
		UI.note(s, if S.simError then `The lap could not be calculated. {S.simError}` else "Calculating")
		return
	end
	local same, n = a == b, #a.ch.s
	local q = UI.section(body, nil, { gap = 5 })
	local where = UI.text(q, "", { size = 16.5, font = F.bold })
	local rows, made = { { "Time", "", if same then nil else "" } }, nil
	for i, c in ALL do
		rows[i + 1] = { BRIEF[c] or CH[c][1], "" }
	end
	local cols = if same then { { "Channel", 2.6, true }, { "Value", 2 } } else { { "Channel", 2.5, true }, { "Value", 1.75 }, { "Change", 1.6 } }
	if not same then
		for i in rows do
			rows[i][3] = ""
		end
	end
	local _, lines = UI.table(q, cols, rows, { height = 21 })
	made = {}
	for i, r in lines do
		made[i] = {}
		for _, t in r:GetChildren() do
			if t:IsA("TextLabel") then
				table.insert(made[i], t)
			end
		end
	end
	local function put(i, k, text)
		local t = made[i][k]
		if t and t.Text ~= text then
			t.Text = text
		end
	end
	local function paint()
		local i = math.clamp(math.floor(S.s / file.length * n + 0.5) + 1, 1, n)
		local j = math.min(#b.ch.s, i)
		local cor = file.corners[1]
		for _, x in file.corners do
			if math.abs(x.s - S.s) < math.abs(cor.s - S.s) then
				cor = x
			end
		end
		where.Text = string.format("%.0f m, ", S.s)
			.. (if math.abs(cor.s - S.s) < 90 then `turn {cor.n}{if cor.name then ` {cor.name}` else ""}` else "straight")
		put(1, 2, UI.lapText(a.ch.t[i]))
		if not same then
			put(1, 3, UI.signed(if S.delta then S.delta[i] else 0, 3))
		end
		for k, c in ALL do
			local q2 = CH[c]
			if not a.ch[c] then
				put(k + 1, 2, "not driven")
				continue
			end
			local x, y = a.ch[c][i] * q2[4], b.ch[c][j] * q2[4]
			if c == "lim" then
				put(k + 1, 2, LIMIT[x + 1])
				if not same then
					put(k + 1, 3, if x == y then "" else LIMIT[y + 1])
				end
			else
				put(k + 1, 2, UI.num(x, q2[3]) .. (if q2[2] ~= "" then ` {q2[2]}` else ""))
				if not same then
					put(k + 1, 3, UI.signed(x - y, q2[3]))
				end
			end
		end
	end
	p.on({ "s" }, paint)
	paint()
end

-- ---- map --------------------------------------------------------------------------------------------------------------------
local function map(body, p)
	local a, file = S.a, S.file
	if not a or not file then
		Lab.empty(body, "Loading the circuit")
		return
	end
	local same = a == S.b
	local eff = S.overlay
	if eff == "none" or (same and eff == "delta") then
		eff = if same then "speed" else "delta"
	end
	local o = {}
	for _, q in Replay.OVERLAYS do
		if q[1] ~= "none" and not (same and q[1] == "delta") then
			table.insert(o, q)
		end
	end
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 66), Position = px(8, 5), Parent = body })
	UI.list(bar, 5)
	UI.select(bar, o, eff, function(v)
		Store.set({ overlay = v })
	end, { width = 190 })
	local leg = UI.box(bar, { row = true, gap = 6 })
	Replay.legend(leg, eff)
	local room = new("Frame", { Size = UDim2.new(1, -8, 1, -72), Position = px(4, 70), Parent = body })
	Hud.lapMap(room, p, { corners = true, color = Replay.mapColor(eff), onPick = Store.seekS })
end

-- ---- corner by corner -------------------------------------------------------------------------------------------------------
local sel = 1
local function corners(body, p)
	local a, b, file, cs = S.a, S.b, S.file, S.corners
	if not a or not b or not file then
		Lab.empty(body, "Calculating")
		return
	end
	if a == b or #cs == 0 then
		Lab.empty(body, "Both cars are identical, so there is nothing to explain yet. Choose a different comparison car at the top left.")
		return
	end
	local left, right = Lab.split(body, { 3, 2 })
	sel = math.clamp(sel, 1, #cs)
	local m, sum = 0.01, 0
	for _, q in cs do
		m = math.max(m, math.abs(q.dt))
		sum += q.dt
	end
	local function tone(v)
		return if math.abs(v) < 0.002 then C.ink3 elseif v < 0 then C.green else C.bad
	end
	local rows = {}
	local tight = L.wide() < 760 -- a small window has room for the changes only, the speeds stand beside the table
	for i, q in cs do
		rows[i] = {
			if tight then tostring(q.n) else `{q.n}{if q.name then ` {q.name}` else ""}`,
			{ UI.signed(q.dt, 3), tone(q.dt) },
			"",
			if tight then UI.signed(q.vA - q.vB, 1) else string.format("%.0f  %s", q.vA, UI.signed(q.vA - q.vB, 1)),
			if q.brakeA and q.brakeB then `{UI.signed(q.brakeA - q.brakeB, 0)}{if tight then "" else " m"}` else "",
			if tight then UI.signed(q.exitA - q.exitB, 1) else string.format("%.0f  %s", q.exitA, UI.signed(q.exitA - q.exitB, 1)),
		}
	end
	rows[#cs + 1] = { "Lap", { UI.signed(a.time - b.time, 3), if sum < 0 then C.green else C.bad }, "", "", "", "" }
	local made
	local detail
	local function mark()
		for i, r in made do
			r:SetAttribute("On", i == sel)
			r.BackgroundTransparency = if i == sel then 0 else 1
		end
	end
	local _
	_, made = UI.table(
		left,
		{
			{ "Turn", if tight then 1.6 else 2.3, true },
			{ if tight then "Time" else "Change", if tight then 2.2 else 1.5 },
			{ "", 2.2 },
			{ "Apex, km/h", 2.2 },
			{ if tight then "Brake, m" else "Braking", 1.8 },
			{ "Exit, km/h", 2.2 },
		},
		rows,
		{
			tall = tight,
			onClick = function(i)
				if cs[i] then
					sel = i
					Store.seekS(cs[i].apex)
					mark()
					detail()
				end
			end,
		}
	)
	-- the bars sit in the third column
	local from, wide = (if tight then 3.8 else 2.3 + 1.5) / 12.2, 2.2 / 12.2
	for i, q in cs do
		local h = new("Frame", {
			Size = UDim2.new(wide, -16, 0, 9),
			Position = UDim2.new(from, 12, 0.5, -4),
			Parent = made[i],
		})
		new("Frame", { BackgroundColor3 = C.line2, Size = UDim2.new(0, 1, 1, 0), Position = UDim2.fromScale(0.5, 0), Parent = h })
		local w = math.abs(q.dt) / m / 2
		new("Frame", {
			BackgroundColor3 = if q.dt < 0 then Color3.fromHex("#2e93b3") else Color3.fromHex("#d8463a"),
			Size = UDim2.new(w, 0, 1, -2),
			Position = UDim2.new(if q.dt < 0 then 0.5 - w else 0.5, 0, 0, 1),
			Parent = h,
		})
	end
	detail = function()
		UI.clear(right)
		local c = cs[sel]
		local act, cmp = Store.lapNames()
		local s = UI.section(right, `Turn {c.n}{if c.name then `, {c.name}` else ""}`, { gap = 6 })
		UI.text(
			s,
			if math.abs(c.dt) < 0.002 then "No change" else string.format("%.3f s %s against %s", math.abs(c.dt), if c.dt < 0 then "gained" else "lost", cmp),
			{ color = tone(c.dt), size = 15 }
		)
		for _, w in c.why do
			UI.text(s, UI.why(w), { color = C.ink2, size = 14.5 })
		end
		local list = {}
		for _, q in
			{
				{ "Approach speed", "topA", "topB", "km/h", 0, 1, "Approach" },
				{ "Apex speed", "vA", "vB", "km/h", 1, 1, "Apex" },
				{ "Exit speed", "exitA", "exitB", "km/h", 0, 1, "Exit" },
				{ "Downforce at apex", "loadA", "loadB", "kN", 2, 0.001, "Downforce" },
				{ "Hotter front tyre", "tempA", "tempB", "°C", 0, 1, "Front tyre" },
			}
		do
			local f = `%.{q[5]}f`
			local unit = if tight then "" else ` {q[4]}`
			table.insert(list, {
				if tight then `{q[7]}, {q[4]}` else q[1],
				string.format(f, c[q[2]] * q[6]) .. unit,
				string.format(f, c[q[3]] * q[6]) .. unit,
			})
		end
		local unit = if tight then "" else " MJ"
		table.insert(list, {
			if tight then "Electric, MJ" else "Electrical energy",
			string.format("%.2f", c.ersA) .. unit,
			string.format("%.2f", c.ersB) .. unit,
		})
		table.insert(list, { "Limited by", c.limA, c.limB })
		UI.table(s, {
			{ "", if tight then 2.6 else 2, true },
			{ if tight then "This car" else act, 2 },
			{ if tight then "Other car" else cmp, 2 },
		}, list, { tall = tight, wrap = tight })
	end
	mark()
	detail()
end

-- ---- correlation ------------------------------------------------------------------------------------------------------------
local COR = { "v", "throttle", "brake", "ax", "ay", "aeroF", "aeroR", "drag", "ers", "soc", "hF", "hR", "tFL", "tRL", "bF" }
local cx, cy = "v", "ay"
local function corName(c)
	return if c == "ay" then "Lateral, absolute" elseif c == "ax" then "Longitudinal" else (string.gsub(CH[c][1], "Tyre surface, ", "Tyre, "))
end
local function size(c)
	return c == "ay" or c == "steer"
end
local function correlation(body, p)
	local a, file = S.a, S.file
	if not a or not file then
		Lab.empty(body, "Calculating")
		return
	end
	local n, N = #a.ch.s, #COR
	local V = {}
	for k, c in COR do
		local d, sum = table.create(n), 0
		for i, v in a.ch[c] do
			d[i] = if size(c) then math.abs(v) else v
			sum += d[i]
		end
		sum /= n
		local q = 0
		for i = 1, n do
			d[i] -= sum
			q += d[i] * d[i]
		end
		q = if q > 0 then math.sqrt(q) else 1
		for i = 1, n do
			d[i] /= q
		end
		V[k] = d
	end
	-- a driven lap has fewer channels than a simulated one
	if not a.ch[cx] then
		cx = "v"
	end
	if not a.ch[cy] then
		cy = "ay"
	end
	local have = {}
	for _, o in channelOptions() do
		if a.ch[o[1]] then
			table.insert(have, o)
		end
	end
	local M = {}
	for i = 1, N do
		M[i] = {}
		for j = 1, N do
			local s = 0
			if j < i then
				s = M[j][i]
			else
				for k = 1, n do
					s += V[i][k] * V[j][k]
				end
			end
			M[i][j] = s
		end
	end
	local left = new("Frame", { Size = UDim2.new(0.5, -1, 1, 0), Parent = body })
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Position = UDim2.fromScale(0.5, 0), Parent = body })
	local right = new("Frame", { Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(0.5, 0), Parent = body })
	-- the matrix
	local grid = new("TextButton", { Text = "", Size = UDim2.fromScale(1, 1), Parent = left })
	local word = new("TextLabel", {
		Text = "Point at a square to read it.",
		TextSize = 13.5,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -20, 0, 18),
		Position = UDim2.new(0, 10, 1, -21),
		ZIndex = 4,
		Parent = left,
	})
	local canvas
	local X0, Y0, w, h = 134, 8, 10, 10
	Hud.sized(grid, function(W, H)
		if canvas then
			canvas:destroy()
		end
		canvas = Canvas.new(grid, W, H)
		w, h = (W - X0 - 12) / N, (H - Y0 - 28) / N
		for i = 1, N do
			for j = 1, N do
				canvas:rect(X0 + (j - 1) * w, Y0 + (i - 1) * h, w - 1.5, h - 1.5, Canvas.color(Canvas.div, (M[i][j] + 1) / 2))
			end
			canvas:text(corName(COR[i]), X0 - 6, Y0 + (i - 0.5) * h, "right", C.ink2, math.clamp(h * 0.95, 9.5, 12.5))
		end
		canvas:flush()
	end)
	local function cell(q)
		local x = (q.X - grid.AbsolutePosition.X) / UI.scale
		local y = (q.Y - grid.AbsolutePosition.Y) / UI.scale
		local j, i = math.floor((x - X0) / w) + 1, math.floor((y - Y0) / h) + 1
		if i >= 1 and j >= 1 and i <= N and j <= N then
			return i, j
		end
		return nil
	end
	grid.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			local i, j = cell(input.Position)
			if i then
				word.Text = `{corName(COR[i])} and {string.lower(corName(COR[j]))}: correlation {UI.signed(M[i][j], 2)}`
			end
		end
	end)
	grid.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local i, j = cell(input.Position)
			if i then
				cx, cy = COR[j], COR[i]
				p.rebuild()
			end
		end
	end)
	grid.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
		end
	end)
	-- one channel against another
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 38), Position = px(8, 2), Parent = right })
	UI.list(bar, 8, true)
	UI.select(bar, have, cx, function(v)
		cx = v
		p.rebuild()
	end, { width = 160 })
	UI.select(bar, have, cy, function(v)
		cy = v
		p.rebuild()
	end, { width = 160 })
	local st = math.max(1, n // 700)
	local xs, ys, at = {}, {}, {}
	for i = 1, n, st do
		local x, y = a.ch[cx][i], a.ch[cy][i]
		table.insert(xs, (if size(cx) then math.abs(x) else x) * CH[cx][4])
		table.insert(ys, (if size(cy) then math.abs(y) else y) * CH[cy][4])
		table.insert(at, a.ch.s[i])
	end
	local function name(c)
		return CH[c][1] .. (if CH[c][2] ~= "" then `, {CH[c][2]}` else "")
	end
	local room = new("Frame", { Size = UDim2.new(1, 0, 1, -40), Position = px(0, 40), Parent = right })
	Chart.new(room, {
		size = UDim2.fromScale(1, 1),
		x = { label = name(cx), pad = 0.03 },
		y = { label = name(cy) },
		series = { { kind = "dots", x = xs, y = ys, color = SER[2], alpha = 0.55, size = 1.7 } },
		tip = function(_, i)
			return string.format(`%.0f m\n{CH[cx][1]} %.{CH[cx][3]}f {CH[cx][2]}\n{CH[cy][1]} %.{CH[cy][3]}f {CH[cy][2]}`, at[i], xs[i], ys[i])
		end,
		pick = function(_, i)
			Store.seekS(at[i])
		end,
	})
end

App.add({
	id = "telemetry",
	label = "Telemetry centre",
	short = "Telemetry",
	about = "Channels, corner analysis and time differences",
	leftWidth = 292,
	rightWidth = 330,
	bottomHeight = 262,
	main = {
		{ title = "Channels", flush = true, three = false, build = channels, keys = { "a", "b", "delta" } },
		Graphs.tab,
		GForce.tab,
		Replay.tab,
	},
	left = { { title = "At the cursor", build = point, keys = { "a", "b", "file", "circuit", "mode", "yours", "activeId", "compareId", "configs" } } },
	right = { { title = "Circuit map", build = map, flush = true, keys = { "a", "b", "overlay", "delta" } } },
	bottom = {
		{ title = "Corner by corner", build = corners, flush = true, keys = { "a", "b", "corners" } },
		LapStats.pieces,
		LapStats.figures,
		{ title = "Correlation", least = 720, build = correlation, flush = true, keys = { "a" } },
	},
})
return Telemetry
