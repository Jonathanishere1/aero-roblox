--!native
-- The development laboratory: diagnosis, searches and explanations. Counterpart of aero/src/labs/develop.tsx.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local Config = require(Shared.data.Config)
local Describe = require(Shared.data.Describe)
local Lap = require(Shared.engine.Lap)
local MathM = require(Shared.engine.Math)
local Params = require(Shared.data.Params)
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Client = script.Parent.Parent
local App = require(Client.App)
local Canvas = require(Client.Canvas)
local Chart = require(Client.Chart)
local Develop = require(Client.Develop)
local L = require(script.Parent.Shared)
local Rig = require(Client.Rig)
local Sim = require(Client.Sim)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S, R = Store.S, Develop.run
local GOALS, METHODS, PARAM = Develop.GOALS, Develop.METHODS, Params.PARAM
local SER, OTHER = Chart.SER, Chart.OTHER
local signed, lapText = UI.signed, UI.lapText
local fmt = UI.num
local function thousands(n)
	return (string.gsub(tostring(n), "^(%d+)(%d%d%d)$", "%1,%2"))
end
local function partName(k)
	return Describe.CATEGORY_LABEL[k] or k
end
local function gp(id)
	return Circuits.CIRCUIT[id] and Circuits.CIRCUIT[id].gp or id
end
local function tone(v, small)
	return if math.abs(v) < small then C.ink3 elseif v < 0 then C.green else C.bad
end

-- ---- small shared pieces ----------------------------------------------------------------------------------------------------
local function meter(parent, v, color)
	local f = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#32322f"),
		Size = UDim2.new(1, 0, 0, 5),
		LayoutOrder = UI.order(parent),
		Parent = parent,
	})
	local bar = new("Frame", {
		BackgroundColor3 = color or C.cyan,
		Size = UDim2.fromScale(math.clamp(v, 0, 1), 1),
		Parent = f,
	})
	return function(q)
		bar.Size = UDim2.fromScale(math.clamp(q, 0, 1), 1)
	end, f
end
--- Buttons that can each be on or off. options: { { key, label } … }, set: the chosen keys.
local function chips(parent, options, set, changed)
	local f = UI.box(parent, { row = true, gap = 4, wrap = true })
	for _, q in options do
		UI.button(f, q[2], function(b)
			set[q[1]] = if set[q[1]] then nil else true
			b:set({ on = set[q[1]] == true })
			changed()
		end, { small = true, on = set[q[1]] == true })
	end
	return f
end
local function pair(parent, a, b, color)
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = UI.order(parent), Parent = parent })
	for i, t in { a, b } do
		new("TextLabel", {
			Text = t,
			TextSize = if i == 1 then 14.5 else 13.5,
			FontFace = if i == 1 then F.text else F.num,
			TextColor3 = if i == 1 then C.ink2 else color or C.ink,
			TextXAlignment = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(if i == 1 then 0.8 else 1, 0, 1, 0),
			Parent = f,
		})
	end
	return f
end
--- A map of coloured cells. o: x, y = names, left, bottom, turn = upright names below, value(i, j) → 0..1, ramp, tip(i, j), pick(i, j),
--- every = label every nth name.
local function heat(parent, o)
	local gui = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = parent })
	local note = new("TextLabel", {
		TextSize = 13.5,
		FontFace = F.text,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundColor3 = Color3.fromHex("#0b0d0f"),
		BackgroundTransparency = 0.08,
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		ZIndex = 8,
		Parent = gui,
	})
	UI.pad(note, 8, 5)
	UI.stroke(note, C.line2)
	local canvas, box, was
	local nx, ny = #o.x, #o.y
	local function draw()
		local size = gui.AbsoluteSize / UI.scale
		if not gui.Parent or size.X < 60 or size.Y < 40 or (was and (size - was).Magnitude < 1) then
			return
		end
		was = size
		if canvas then
			canvas:destroy()
		end
		canvas = Canvas.new(gui, size.X, size.Y)
		local x0, y0, x1, y1 = o.left, o.top or 6, size.X - (o.right or 10), size.Y - o.bottom
		box = { x0, y0, x1, y1 }
		local w, h = (x1 - x0) / nx, (y1 - y0) / ny
		local gap = if math.min(w, h) > 7 then 1 else 0
		for j = 1, ny do
			for i = 1, nx do
				local v = o.value(i, j)
				if v then
					canvas:rect(x0 + (i - 1) * w, y0 + (j - 1) * h, w - gap, h - gap, Canvas.color(o.ramp, v), 1)
				end
			end
		end
		local jump = math.max(o.every or 1, math.ceil(12 / h))
		for j = 1, ny, jump do
			canvas:text(o.y[j], x0 - 6, y0 + (j - 0.5) * h, "right", C.ink2, 12)
		end
		jump = math.max(o.every or 1, math.ceil((if o.turn then 12 else 34) / w))
		for i = 1, nx, jump do
			local x = x0 + (i - 0.5) * w
			if o.turn then
				local t = canvas:text(o.x[i], x, y1 + 5, "right", C.ink2, 12)
				t.Size, t.AnchorPoint, t.Rotation = px(o.bottom - 6, 14), Vector2.new(0.5, 0.5), -90
				t.Position = px(x, y1 + 4 + (o.bottom - 6) / 2)
			else
				canvas:text(o.x[i], x, y1 + 11, "center", C.ink2, 12)
			end
		end
		if o.labelX then
			canvas:text(o.labelX, (x0 + x1) / 2, size.Y - 9, "center", C.ink3)
		end
		canvas:flush()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(draw)
	end)
	task.defer(draw)
	gui.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
		end
	end)
	local function cell(p)
		if not box then
			return nil
		end
		local x, y = (p.X - gui.AbsolutePosition.X) / UI.scale, (p.Y - gui.AbsolutePosition.Y) / UI.scale
		local i = math.floor((x - box[1]) / (box[3] - box[1]) * nx) + 1
		local j = math.floor((y - box[2]) / (box[4] - box[2]) * ny) + 1
		if i < 1 or j < 1 or i > nx or j > ny then
			return nil
		end
		return i, j, x, y
	end
	gui.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			local i, j, x, y = cell(input.Position)
			note.Visible = i ~= nil
			if i then
				note.Text = o.tip(i, j)
				local w = note.AbsoluteSize.X / UI.scale
				note.Position = px(if x + 14 + w > box[3] then x - 14 - w else x + 14, math.max(2, y - 12))
			end
		end
	end)
	gui.MouseLeave:Connect(function()
		note.Visible = false
	end)
	if o.pick then
		gui.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				local i, j = cell(input.Position)
				if i then
					o.pick(i, j)
				end
			end
		end)
	end
	return gui
end
--- Text and a button in the middle of an empty panel.
local function empty(body, p, text, label, fn, kind)
	local f = new("Frame", {
		Size = UDim2.new(1, -40, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = body,
	})
	UI.middle(f)
	UI.list(f, 10, false, Enum.HorizontalAlignment.Center)
	local t = UI.text(f, text, { size = 15, color = C.ink2 })
	t.TextXAlignment = Enum.TextXAlignment.Center
	if not fn then
		return f
	end
	local b = UI.button(f, label, fn, { go = true })
	local show, bar = meter(f, 0)
	bar.Size = px(200, 5)
	p.on({ "devBusy", "devProgress" }, function()
		b:set({ enabled = not S.devBusy })
		bar.Visible = S.devBusy == kind
		show(S.devProgress)
	end)
	b:set({ enabled = not S.devBusy })
	bar.Visible = S.devBusy == kind
	return f
end

-- ---- left: the search -------------------------------------------------------------------------------------------------------
local function search(body, p)
	local spec = Develop.spec
	local shape
	local function key()
		return `{spec.method}|{spec.goal}|{spec.goal2}|{next(spec.cats) ~= nil}|{spec.gx}|{spec.gy}`
	end
	shape = key()
	p.on({ "devSpec" }, function()
		if key() ~= shape then
			shape = key()
			p.rebuild()
		end
	end)
	local function put(k)
		return function(v)
			Develop.set({ [k] = v })
		end
	end
	local s = UI.section(body, "Search from", { gap = 7 })
	local car = UI.text(s, "", { color = C.ink2 })
	p.on({ "configs", "activeId" }, function()
		car.Text = Store.active().name
	end)
	car.Text = Store.active().name
	local where = UI.select(s, App.circuitOptions, S.circuit, function(v)
		Store.setCircuit(v)
	end)
	p.on({ "circuit" }, function()
		where:set(S.circuit)
	end)
	local row = UI.box(s, { row = true, gap = 9, cross = Enum.VerticalAlignment.Center })
	local go = UI.button(row, "Start search", function()
		if S.devBusy == "search" then
			Develop.stop()
		else
			Develop.search()
		end
	end, { go = true })
	local count = UI.text(row, "", { size = 14, color = C.ink3, wrap = false })
	local show, bar = meter(s, 0)
	local bad = UI.text(s, "", { color = C.bad, size = 14 })
	local function status()
		local on = S.devBusy == "search"
		go:set({ text = if on then "Stop" else "Start search", enabled = on or not S.devBusy })
		bar.Visible = on
		show(S.devProgress)
		bad.Visible = S.devError ~= false
		bad.Text = if S.devError then tostring(S.devError) else ""
		count.Text = if #R.cands > 1 then `{thousands(#R.cands)} cars in {fmt(R.ms, 1)} s` else ""
	end
	status()
	p.on({ "devBusy", "devProgress", "devError", "devRun" }, status)

	local goals, others = {}, {}
	for _, k in Develop.GOAL_ORDER do
		table.insert(goals, { k, GOALS[k].label })
		if k ~= spec.goal then
			table.insert(others, { k, GOALS[k].label })
		end
	end
	s = UI.section(body, "Goal", { gap = 7 })
	UI.select(s, goals, spec.goal, function(v)
		Develop.set({
			goal = v,
			goal2 = if spec.goal2 == v then (if v == "drag" then "lap" else "drag") else spec.goal2,
		})
	end)
	if spec.method == "nsga2" then
		UI.select(s, others, spec.goal2, put("goal2"), { prefix = "against: " })
	end
	if spec.goal ~= "lap" and spec.goal ~= "multi" then
		UI.slider(s, {
			label = "Lap time it may cost",
			min = 0,
			max = 2,
			step = 0.05,
			unit = "s",
			def = 0.3,
			value = spec.guard,
			onChange = put("guard"),
		})
	end
	local changed = function()
		Develop.set({})
	end
	if spec.goal == "multi" or (spec.method == "nsga2" and spec.goal2 == "multi") then
		UI.note(s, "Average over these circuits. Each one adds to the time a search takes.")
		local list = {}
		for i, c in Circuits.SEASON do
			list[i] = { c.id, Develop.place(c.id) }
		end
		chips(s, list, spec.circuits, changed)
	end
	s = UI.section(body, "Method", { gap = 7 })
	local list = {}
	for i, k in Develop.METHOD_ORDER do
		list[i] = { k, METHODS[k][1] }
	end
	UI.select(s, list, spec.method, put("method"))
	UI.note(s, METHODS[spec.method][2])
	if spec.method == "grid" then
		for _, k in { "gx", "gy" } do
			local other = if k == "gx" then spec.gy else spec.gx
			list = {}
			for _, d in Develop.setups() do
				if d.key ~= other then
					table.insert(list, { d.key, d.label })
				end
			end
			UI.select(s, list, spec[k], put(k), { prefix = if k == "gx" then "Across: " else "Up: " })
		end
	end
	UI.slider(s, {
		label = "Cars to try",
		min = 100,
		max = 3000,
		step = 50,
		unit = "",
		def = 600,
		value = spec.budget,
		onChange = put("budget"),
	})
	UI.slider(s, {
		label = "Random seed",
		min = 1,
		max = 9999,
		step = 1,
		unit = "",
		def = 2026,
		value = spec.seed,
		onChange = put("seed"),
	})
	if spec.method ~= "grid" then
		s = UI.section(body, "Settings it may change", { gap = 7 })
		list = {}
		for i, g in Develop.GROUPS do
			list[i] = { g, g }
		end
		chips(s, list, spec.groups, changed)
		local n = UI.note(s, "")
		local function tell()
			local k = 0
			for _, d in Develop.setups() do
				k += if spec.groups[d.group] then 1 else 0
			end
			n.Text = `{k} settings`
		end
		tell()
		p.on({ "devSpec" }, tell)
	end
	if spec.method ~= "grid" and spec.method ~= "cmaes" then
		s = UI.section(body, "Parts it may swap", { gap = 7 })
		list = {}
		for i, c in Develop.PART_CATS do
			list[i] = { c, partName(c) }
		end
		chips(s, list, spec.cats, changed)
		if next(spec.cats) ~= nil then
			UI.note(s, "From these teams")
			list = {}
			for i, t in Types.TEAM_IDS do
				list[i] = { t, Teams[t].short or Teams[t].name }
			end
			chips(s, list, spec.teams, changed)
			UI.check(s, "Include circuit-specific versions", spec.variants, put("variants"))
		end
	end
end

-- ---- over the 3D view -------------------------------------------------------------------------------------------------------
local stops = {}
local function listen(keys, fn)
	table.insert(stops, Store.on(keys, fn))
end
local function title(c)
	return if c.i == 0 then "Starting car" elseif c.gen < 0 then `Simplified car {c.i}` else `Candidate {c.i}`
end
local function hud(view)
	local tag = L.tag(view, { at = px(10, 9) })
	local name = UI.text(tag, "", { size = 15, font = F.head, wrap = false })
	local foot = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#181817"),
		BackgroundTransparency = 0.1,
		Size = px(500, 64),
		Position = UDim2.new(0, 10, 1, -10),
		AnchorPoint = Vector2.new(0, 1),
		Parent = view,
	})
	UI.stroke(foot, C.line)
	local hold = UI.box(foot)
	local function paint()
		local c, base = Develop.shown(), R.base
		name.Text = if S.devBusy == "search" then "Best car so far" elseif c then title(c) else Store.active().name
		foot.Visible = c ~= nil and base ~= nil
		if not foot.Visible then
			return
		end
		UI.clear(hold)
		local full = R.checked[c.i]
		local d = if full and R.checked[0] then full - R.checked[0] else c.m.lap[1] - base.lap[1]
		UI.figures(hold, {
			{ "Lap time", lapText(full or c.m.lap[1]), nil, if c.i > 0 then d else nil, "down" },
			{ "Top speed", fmt(c.m.vMax), "km/h" },
			{ "Cornering", fmt(c.m.corner, 2), "g" },
			{ "Downforce/drag", fmt(c.m.ld, 2) },
		}, 4)
	end
	paint()
	listen({ "devRun", "devSel", "devBusy", "activeId", "configs" }, paint)
end

-- ---- right: the chosen car, explained ---------------------------------------------------------------------------------------
local AXES = {
	{
		"Lap time",
		function(m)
			return -m.lap[1]
		end,
	},
	{
		"Cornering",
		function(m)
			return m.corner
		end,
	},
	{
		"Top speed",
		function(m)
			return m.vMax
		end,
	},
	{
		"Low drag",
		function(m)
			return -m.cdaStraight
		end,
	},
	{
		"Tyre life",
		function(m)
			return -m.wear
		end,
	},
	{
		"Low energy",
		function(m)
			return -m.work
		end,
	},
}
local function radar(parent, c, base)
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, 236), LayoutOrder = UI.order(parent), Parent = parent })
	local low, high = {}, {}
	for i, a in AXES do
		local v = {}
		for k, q in R.cands do
			v[k] = a[2](q.m)
		end
		table.sort(v)
		low[i], high[i] = v[math.floor(#v * 0.05) + 1], v[#v]
	end
	local W, H = 296, 236
	local g = Canvas.new(f, W, H)
	local cx, cy, r = W / 2, H / 2, 84
	local function at(i, k)
		local a = (i - 1) / #AXES * 2 * math.pi - math.pi / 2
		return cx + math.cos(a) * r * k, cy + math.sin(a) * r * k
	end
	local function ring(value, color, width, fill)
		local xs, ys = {}, {}
		for i = 1, #AXES do
			xs[i], ys[i] = at(i, value(i))
		end
		if fill then
			g:fill(xs, ys, color, 0.14)
		end
		g:path(xs, ys, color, width, 1, true)
	end
	for q = 1, 4 do
		ring(function()
			return q / 4
		end, C.line2, 1)
	end
	for i, a in AXES do
		local x, y = at(i, 1)
		g:line(cx, cy, x, y, C.line, 1)
		x, y = at(i, 1.12)
		g:text(a[1], x, y, if math.abs(x - cx) < 4 then "center" elseif x > cx then "left" else "right", C.ink2, 12.5)
	end
	local function of(m)
		return function(i)
			local span = high[i] - low[i]
			return math.clamp((AXES[i][2](m) - low[i]) / (if span == 0 then 1 else span), 0.02, 1)
		end
	end
	ring(of(base), OTHER, 1.4)
	ring(of(c.m), SER[1], 2, true)
	g:flush()
	f.Destroying:Connect(function()
		g:destroy()
	end)
end
local function sentences(m, base)
	local say = {}
	local function part(a, b)
		return (a / b - 1) * 100
	end
	local dc, dd = part(m.clCorner, base.clCorner), part(m.cdaStraight, base.cdaStraight)
	if math.abs(dc) > 0.4 then
		table.insert(say, `It makes {fmt(math.abs(dc), 1)} % {if dc > 0 then "more" else "less"} downforce in corners.`)
	end
	if math.abs(dd) > 0.4 then
		table.insert(say, `Straight-line drag {if dd > 0 then "rises" else "falls"} by {fmt(math.abs(dd), 1)} %.`)
	end
	if math.abs(m.vMax - base.vMax) > 0.4 then
		table.insert(say, `Top speed changes by {signed(m.vMax - base.vMax, 1)} km/h, which also depends on corner exits and battery use.`)
	end
	if math.abs(m.balance - base.balance) > 0.006 then
		table.insert(
			say,
			`In corners the {if m.balance < 0 then "front" else "rear"} has {fmt(math.abs(m.balance) * 100, 1)} % less grip than the {if m.balance < 0
				then "rear"
				else "front"}. Before, the {if base.balance < 0 then "front" else "rear"} was {fmt(math.abs(base.balance) * 100, 1)} % short.`
		)
	end
	if math.abs(m.wear / base.wear - 1) > 0.01 then
		table.insert(say, `Tyres wear {fmt(math.abs(part(m.wear, base.wear)))} % {if m.wear > base.wear then "faster" else "slower"}.`)
	end
	if m.derate < 0.998 then
		table.insert(say, "The engine loses some power to heat. A larger cooling opening would help on hotter days.")
	end
	if m.problems > base.problems then
		table.insert(say, "It adds a compatibility warning. Open it in the garage to read it.")
	end
	return say
end
local function explain(body, p)
	p.on({ "devSel", "devAbl" }, p.rebuild)
	local c, base = Develop.candidate(), R.base
	if not c or not base then
		UI.note(UI.section(body), "When a search finishes, the best car is explained here: what changed, and what each change is worth.")
		return
	end
	local s = UI.section(body, title(c), { prov = "calculated", gap = 6 })
	local full = R.checked[c.i]
	local d = if full and R.checked[0] then full - R.checked[0] else c.m.lap[1] - base.lap[1]
	UI.text(
		s,
		if math.abs(d) < 0.0005 then "Same lap time as the start" else `{fmt(math.abs(d), 3)} s {if d < 0 then "faster" else "slower"} than {R.start.name}`,
		{ color = tone(d, 0.0005) }
	)
	if c.i > 0 then
		for _, t in sentences(c.m, base) do
			UI.text(s, t, { color = C.ink2, size = 14.5 })
		end
		local row = UI.box(s, { row = true, gap = 6, wrap = true })
		UI.button(row, "Add to my cars", Develop.adopt, { go = true, small = true })
		local b = UI.button(row, "Drop changes that do nothing", Develop.simplify, { small = true })
		local function able()
			b:set({ enabled = R.ablation ~= nil and #R.ablation.items > 0 and not S.devBusy })
		end
		able()
		p.on({ "devBusy" }, able)
		s = UI.section(body, "What each change is worth", { gap = 4 })
		UI.note(s, "Measured by undoing that change alone in the finished car. These are gains inside this model. A real team would find less.")
		local ab = R.ablation
		if not ab or ab.i ~= c.i then
			UI.text(s, "Measuring", { color = C.ink3 })
		else
			local most = 0.004
			for _, q in ab.items do
				most = math.max(most, math.abs(q.dt))
			end
			for _, q in ab.items do
				local f = new("Frame", { Size = UDim2.new(1, 0, 0, 43), LayoutOrder = UI.order(s), Parent = s })
				local function text(t, size, font, color, y, w, right)
					new("TextLabel", {
						Text = t,
						TextSize = size,
						FontFace = font,
						TextColor3 = color,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
						Size = UDim2.new(1, -w, 0, 18),
						Position = px(0, y),
						Parent = f,
					})
				end
				text(if q.part then partName(q.key) else q.label, 14.5, F.text, C.ink, 0, 62)
				text(signed(q.dt, 3), 14, F.num, tone(q.dt, 0.002), 0, 0, true)
				text(`{q.from} to {q.to}`, 13, F.text, C.ink3, 17, 0)
				local track = new("Frame", {
					BackgroundColor3 = Color3.fromHex("#1d2125"),
					Size = UDim2.new(1, 0, 0, 3),
					Position = px(0, 37),
					Parent = f,
				})
				local w = math.abs(q.dt) / most * 0.5
				new("Frame", {
					BackgroundColor3 = Color3.fromHex(if q.dt < 0 then "#2e93b3" else "#d8463a"),
					Size = UDim2.fromScale(w, 1),
					Position = UDim2.fromScale(if q.dt < 0 then 0.5 - w else 0.5, 0),
					Parent = track,
				})
			end
			if #ab.items > 0 then
				UI.note(s, `Changes working together account for a further {signed(ab.rest, 3)} s, because effects do not simply add up.`)
			end
		end
	end
	s = UI.section(body, "Selected car against the start")
	radar(s, c, base)
	UI.note(s, "Red is the selected car, grey the start. Each axis runs from the weakest to the strongest car tried in this search.")
end

-- ---- below: progress and trade-offs -----------------------------------------------------------------------------------------
local across, up, ranBefore = "drag", "lap", nil
local function progress(body, p)
	if #R.hist == 0 then
		empty(
			body,
			p,
			`Choose a goal on the left and start a search.\nEvery car it tries is simulated at the {gp(S.circuit)} by the same lap model as the rest of AERO.`
		)
		p.on({ "devRun" }, function()
			if #R.hist > 0 then
				p.rebuild()
			end
		end)
		return
	end
	local spec, run = R.spec, R.hist
	if ranBefore ~= run then
		ranBefore = run
		if spec.method == "nsga2" then
			across, up = spec.goal, spec.goal2
		end
	end
	local left = new("Frame", { Size = UDim2.new(0.5, -1, 1, 0), Parent = body })
	local right = new("Frame", { Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(0.5, 0), Parent = body })
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Parent = right })

	-- how the search went, or the map of a grid search
	local function story()
		local best, mid, sorted = { x = {}, y = {} }, { x = {}, y = {} }, {}
		for i, q in R.hist do
			best.x[i], best.y[i] = q[1], (q[2] - 1) * 100
			if i > 1 then
				table.insert(mid.x, q[1])
				table.insert(mid.y, (q[3] - 1) * 100)
				table.insert(sorted, (q[3] - 1) * 100)
			end
		end
		table.sort(sorted)
		local hi = math.max(0.05, sorted[math.floor((#sorted - 1) * 0.8) + 1] or 1)
		local lo = math.min(0, best.y[#best.y])
		return {
			x = { label = "Cars tried", min = 0, max = math.max(2, R.hist[#R.hist][1]) },
			y = { min = lo - (hi - lo) * 0.06, max = hi },
			series = {
				{ name = "Middle of each batch", x = mid.x, y = mid.y, color = OTHER, width = 1.2 },
				{ name = "Best so far", x = best.x, y = best.y, color = SER[1], width = 2.2, kind = "step" },
			},
		}
	end
	if spec.method == "grid" and not S.devBusy and #R.cands > 10 then
		local g, X, Y, at = GOALS[spec.goal], {}, {}, {}
		local seenX, seenY = {}, {}
		for i = 2, #R.cands do
			local s = R.cands[i].car.setup
			local x, y = s[spec.gx], s[spec.gy]
			if not seenX[x] then
				seenX[x] = true
				table.insert(X, x)
			end
			if not seenY[y] then
				seenY[y] = true
				table.insert(Y, y)
			end
			at[`{x}|{y}`] = R.cands[i]
		end
		table.sort(X)
		table.sort(Y, function(a, b)
			return a > b
		end)
		local v = {}
		for i = 2, #R.cands do
			v[i - 1] = g.show(R.cands[i].m, R.base)
		end
		table.sort(v)
		local lo, hi = v[1], v[math.floor((#v - 1) * 0.92) + 1]
		local function cand(i, j)
			return at[`{X[i]}|{Y[j]}`]
		end
		local function names(list)
			local o = {}
			for i, q in list do
				o[i] = (string.gsub(string.gsub(fmt(q, 2), "0+$", ""), "%.$", ""))
			end
			return o
		end
		local dx, dy = PARAM[spec.gx], PARAM[spec.gy]
		new("TextLabel", {
			Text = `{g.axis}. {dy.label}, {dy.unit}, upwards. Bright is better.`,
			TextSize = 14,
			FontFace = F.head,
			TextColor3 = C.ink2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -20, 0, 22),
			Position = px(10, 2),
			Parent = left,
		})
		heat(new("Frame", { Size = UDim2.new(1, 0, 1, -26), Position = px(0, 26), Parent = left }), {
			x = names(X),
			y = names(Y),
			left = 46,
			bottom = 34,
			every = 3,
			labelX = `{dx.label}, {dx.unit}`,
			ramp = Canvas.seq,
			value = function(i, j)
				local c = cand(i, j)
				if not c then
					return nil
				end
				local k = math.clamp((g.show(c.m, R.base) - lo) / math.max(1e-9, hi - lo), 0, 1)
				return if g.up then k else 1 - k
			end,
			tip = function(i, j)
				local c = cand(i, j)
				return `{dx.label} {names(X)[i]} {dx.unit}\n{dy.label} {names(Y)[j]} {dy.unit}\n{string.split(g.axis, ",")[1]} {if c
					then fmt(g.show(c.m, R.base), g.dp)
					else "not tried"}`
			end,
			pick = function(i, j)
				local c = cand(i, j)
				if c then
					Develop.select(c.i)
				end
			end,
		})
	else
		local chart = L.chart(left, "Score against the start, %. Lower is better", story())
		p.on({ "devRun" }, function()
			if R.hist == run then
				local q = story()
				chart:update({ x = q.x, y = q.y, series = q.series })
			end
		end)
	end

	-- every car tried, one result against another
	local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 32), Position = px(10, 0), Parent = right })
	UI.list(bar, 7, true, nil, Enum.VerticalAlignment.Center)
	local list = {}
	for _, k in Develop.GOAL_ORDER do
		if k ~= "multi" or #R.circuits > 1 then
			table.insert(list, { k, GOALS[k].short })
		end
	end
	local w = math.clamp((L.wide() / 2 - 86) / 2, 84, 136)
	UI.select(bar, list, up, function(v)
		up = v
		p.rebuild()
	end, { width = w })
	UI.text(bar, "against", { size = 14, color = C.ink3, wrap = false })
	UI.select(bar, list, across, function(v)
		across = v
		p.rebuild()
	end, { width = w })
	local gx, gy = GOALS[across], GOALS[up]
	local function cloud()
		local base = R.base
		if not base then
			return { x = { min = 0, max = 1 }, y = { min = 0, max = 1 }, series = {} }
		end
		local front = {}
		for _, i in R.front do
			front[i] = true
		end
		local tried = { kind = "dots", size = 1.8, alpha = 0.6, color = Color3.fromHex("#6d7a86"), x = {}, y = {}, ids = {} }
		local function span(g)
			local v = {}
			for i, c in R.cands do
				v[i] = g.show(c.m, base)
			end
			table.sort(v)
			local lo, hi = v[math.floor(#v * 0.01) + 1], v[math.min(#v, math.floor(#v * 0.97) + 1)]
			if g.up then
				hi = v[#v]
			end
			local gap = (hi - lo) * 0.06
			gap = if gap == 0 then 0.01 else gap
			return lo - gap, hi + gap
		end
		local x0, x1 = span(gx)
		local y0, y1 = span(gy)
		local function inside(x, y)
			return x >= x0 and x <= x1 and y >= y0 and y <= y1
		end
		for _, c in R.cands do
			local x, y = gx.show(c.m, base), gy.show(c.m, base)
			if not front[c.i] and inside(x, y) then
				table.insert(tried.x, x)
				table.insert(tried.y, y)
				table.insert(tried.ids, c.i)
			end
		end
		local series: { any } = { tried }
		if #R.front > 0 then
			local x, y = {}, {}
			for k, i in R.front do
				local c = R.cands[i + 1]
				x[k], y[k] = gx.show(c.m, base), gy.show(c.m, base)
			end
			table.insert(series, { name = "Best trade-offs", x = x, y = y, color = SER[2], width = 1.4 })
			table.insert(series, { kind = "dots", x = x, y = y, size = 3, color = SER[2], ids = R.front })
		end
		local function one(name, c, size, color)
			table.insert(series, {
				name = name,
				kind = "dots",
				x = { gx.show(c.m, base) },
				y = { gy.show(c.m, base) },
				ids = { c.i },
				size = size,
				color = color,
			})
		end
		one("Start", R.cands[1], 4.5, C.white)
		local c = Develop.candidate()
		if c then
			one("Selected", c, 5.5, SER[1])
		end
		return {
			x = { label = gx.axis, min = x0, max = x1 },
			y = { min = y0, max = y1 },
			series = series,
		}
	end
	local room = new("Frame", { Size = UDim2.new(1, 0, 1, -34), Position = px(0, 34), Parent = right })
	local o: any = cloud()
	o.tip = function(s, i)
		local c = R.cands[s.ids[i] + 1]
		return `{title(c)}\n{string.split(gx.axis, ",")[1]} {fmt(gx.show(c.m, R.base), gx.dp)}\n{string.split(gy.axis, ",")[1]} {fmt(
			gy.show(c.m, R.base),
			gy.dp
		)}\n{UI.words("Click")} to inspect it`
	end
	o.pick = function(s, i)
		if S.devBusy ~= "search" then
			Develop.select(s.ids[i])
		end
	end
	local plot = L.chart(room, gy.axis, o)
	p.on({ "devRun", "devSel" }, function()
		if R.hist == run then
			local q = cloud()
			plot:update({ x = q.x, y = q.y, series = q.series })
		end
	end)
	p.on({ "devBusy" }, function()
		if R.hist ~= run or (spec.method == "grid" and not S.devBusy) then
			p.rebuild()
		end
	end)
end

-- ---- below: ranking ---------------------------------------------------------------------------------------------------------
local list = "best"
local function ranking(body, p)
	p.on({ "devRun", "devSel" }, p.rebuild)
	local base = R.base
	if not base or #R.top == 0 then
		empty(body, p, "The best cars of a search are listed here.")
		return
	end
	local g = GOALS[R.spec.goal]
	local top = 0
	if #R.front > 0 then
		top = 34
		local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 32), Position = px(10, 1), Parent = body })
		UI.list(bar, 7, true, nil, Enum.VerticalAlignment.Center)
		UI.seg(
			bar,
			{
				{ "best", `Best for {string.lower(g.label)}` },
				{ "front", `Trade-off curve, {#R.front} car{if #R.front == 1 then "" else "s"}` },
			},
			list,
			function(v)
				list = v
				p.rebuild()
			end
		)
	end
	local cars = R.top
	if list == "front" and #R.front > 0 then
		cars = {}
		for k, i in R.front do
			cars[k] = R.cands[i + 1]
		end
	end
	local function with(text, d, small, low)
		return { `{text}  {signed(d, small)}`, tone(if low then d else -d, 10 ^ -small / 2) }
	end
	local rows = {}
	for k, c in cars do
		local full = R.checked[c.i]
		rows[k] = {
			tostring(k),
			{
				if c.i == 0 then "Start" elseif c.gen < 0 then `Simplified {c.i}` else `Candidate {c.i}`,
				if c.m.problems > base.problems then C.amber else C.ink,
			},
			with(lapText(c.m.lap[1]), c.m.lap[1] - base.lap[1], 3, true),
			if full then with(lapText(full), full - R.checked[0], 3, true) else "",
			fmt(g.show(c.m, base), g.dp),
			with(fmt(c.m.vMax, 1), c.m.vMax - base.vMax, 1, false),
			with(fmt(c.m.corner, 2), c.m.corner - base.corner, 2, false),
			with(fmt(c.m.ld, 2), c.m.ld - base.ld, 2, false),
			fmt(c.m.wear * 100, 2),
		}
		-- the lap time already has a column
		if R.spec.goal == "lap" then
			table.remove(rows[k], 5)
		end
	end
	local room = UI.scroll(body, UDim2.new(1, 0, 1, -top), px(0, top))
	local short = string.split(g.axis, ",")
	local cols: { any } = {
		{ "", 0.35 },
		{ "Car", 1.45, true },
		{ "Lap", 1.8 },
		{ "At full detail", 1.8 },
		{ short[1], 1.2 },
		{ "Top, km/h", 1.4 },
		{ "Cornering, g", 1.35 },
		{ "Downf./drag", 1.35 },
		{ "Wear, %", 0.85 },
	}
	if R.spec.goal == "lap" then
		table.remove(cols, 5)
	end
	local _, made = UI.table(room, cols, rows, {
		onClick = function(i)
			Develop.select(cars[i].i)
		end,
	})
	for k, r in made do
		if cars[k].i == R.sel then
			r:SetAttribute("On", true)
			r.BackgroundTransparency = 0
		end
	end
end

-- ---- below: diagnosis -------------------------------------------------------------------------------------------------------
local OUT = {
	{
		"Lap",
		function(m)
			return m.lap[1]
		end,
		3,
		"s",
	},
	{
		"Corner",
		function(m)
			return m.corner
		end,
		3,
		"g",
	},
	{
		"Top",
		function(m)
			return m.vMax
		end,
		2,
		"km/h",
	},
	{
		"Downf.",
		function(m)
			return m.clCorner
		end,
		3,
		"m²",
	},
	{
		"Drag",
		function(m)
			return m.cdaStraight
		end,
		4,
		"m²",
	},
	{
		"Wear",
		function(m)
			return m.wear * 100
		end,
		3,
		"%",
	},
	{
		"Front",
		function(m)
			return m.balance * 100
		end,
		2,
		"% of rear",
	},
	{
		"Energy",
		function(m)
			return m.work
		end,
		3,
		"MJ",
	},
}
local function columns(body, widths)
	local out, x = {}, 0
	for i, w in widths do
		local f = new("Frame", { Size = UDim2.new(w, -1, 1, 0), Position = UDim2.fromScale(x, 0), Parent = body })
		if i > 1 then
			new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Position = px(-1, 0), Parent = f })
		end
		out[i] = f
		x += w
	end
	return out
end
local function diagnosis(body, p)
	local cells = columns(body, { 0.28, 0.38, 0.34 })
	local d = Develop.diag
	local function key()
		return `{Config.configHash(Store.active())}:{S.circuit}`
	end
	local was, had = key(), S.a
	p.on({ "configs", "activeId", "circuit", "a", "devDiag" }, function()
		if key() ~= was or S.a ~= had or Develop.diag ~= d then
			p.rebuild()
		end
	end)
	local stale = d and d.key ~= was
	local V = Sim.vehicle(Store.active())
	local s = UI.box(UI.scroll(cells[1], UDim2.fromScale(1, 1)), { gap = 8, pad = { 11, 9, 11, 11 } })
	UI.text(s, "What limits this car", { font = F.head })
	local b = UI.button(s, "Test every change", function()
		if S.devBusy == "diagnose" then
			Develop.stop()
		else
			Develop.diagnose()
		end
	end, { go = true, small = true })
	local show, bar = meter(s, 0)
	local function status()
		local on = S.devBusy == "diagnose"
		b:set({ text = if on then "Stop" else "Test every change", go = not on, enabled = on or not S.devBusy })
		bar.Visible = on
		show(S.devProgress)
	end
	status()
	p.on({ "devBusy", "devProgress" }, status)
	local function say(t, warnColor)
		UI.text(s, t, { size = 14.5, color = if warnColor then C.amber else C.ink2 })
	end
	for _, t in V.problems do
		say(t, true)
	end
	local a = S.a
	if a then
		local most = 2
		for i = 2, #a.share do
			if a.share[i] > a.share[most] then
				most = i
			end
		end
		say(
			`The car is power-limited for {fmt(a.share[1] * 100)} % of the lap. After that, {string.lower(Lap.LIMIT[most])} holds it back most, at {fmt(
				a.share[most] * 100
			)} %.`
		)
		if a.derate < 0.998 then
			say(`Coolant reaches {fmt(a.coolant)} °C and the engine loses {fmt((1 - a.derate) * 100, 1)} % of its power.`, true)
		elseif a.coolant < 108 then
			say(`Coolant peaks at {fmt(a.coolant)} °C, so the cooling opening could be smaller.`)
		end
	end
	if V.heave > 0.34 and V.heave <= 0.42 then
		say("Floor load is close to the point where the car would start to porpoise.")
	end
	if stale then
		say("The car or circuit has changed since this test.", true)
	end
	if not d then
		empty(cells[2], p, "Tests each setting up and down, and every team's version of every part.")
		empty(cells[3], p, "Sensitivity of every result to every setting")
		return
	end
	local best, seen, better, tried = {}, {}, 0, 0
	local sorted = table.clone(d.trials)
	table.sort(sorted, function(x, y)
		return x.dt < y.dt
	end)
	for _, t in sorted do
		tried += if t.same then 0 else 1
		if t.dt < -0.0015 then
			better += 1
			if not seen[t.kind .. t.label] and #best < 14 then
				seen[t.kind .. t.label] = true
				table.insert(best, t)
			end
		end
	end
	if not stale then
		UI.note(
			s,
			`{tried} single changes were simulated at the {gp(S.circuit)}. {if better > 0
				then `{better} made the car faster.`
				else "None made the car faster, so gains need several changes at once. Use a search."}`
		)
	end
	local room = UI.scroll(cells[2], UDim2.fromScale(1, 1))
	local rows = {}
	for i, t in best do
		rows[i] = {
			if t.kind == "part" then partName(t.label) else t.label,
			{ t.note, C.ink3 },
			{ signed(t.dt, 3), C.green },
		}
	end
	if #best == 0 then
		UI.note(UI.box(room, { pad = { 11, 9, 11, 9 } }), "No single change helps.")
	else
		UI.table(
			room,
			{
				{ "Best changes", 1.35, true },
				{ if stale then "" else UI.words("Click to apply"), 1.45, true },
				{ "Lap, s", 0.8 },
			},
			rows,
			{
				onClick = if stale
					then nil
					else function(i)
						local t = best[i]
						if t.part then
							Store.setPart(t.part[1], t.part[2].team, t.part[2].variant)
						else
							Store.setSetup(t.setup)
						end
						Store.toast(`Applied: {if t.kind == "part" then partName(t.label) else t.label}, {t.note}.`)
					end,
			}
		)
	end
	local most, X, Y = {}, {}, {}
	for i, o in OUT do
		X[i] = o[1]
		most[i] = 1e-9
		for _, q in d.matrix do
			most[i] = math.max(most[i], math.abs(o[2](q.m) - o[2](d.base)))
		end
	end
	for j, q in d.matrix do
		Y[j] = PARAM[q.key].label
	end
	new("TextLabel", {
		Text = "Raising each setting: red raises the result, blue lowers it",
		TextSize = 13.5,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -20, 0, 22),
		Position = px(10, 2),
		Parent = cells[3],
	})
	local map = UI.scroll(cells[3], UDim2.new(1, 0, 1, -24), px(0, 24))
	map.AutomaticCanvasSize = Enum.AutomaticSize.None
	local tall = #Y * 14 + 26
	map.CanvasSize = px(0, tall)
	heat(new("Frame", { Size = UDim2.new(1, -8, 0, tall), Parent = map }), {
		x = X,
		y = Y,
		left = 128,
		bottom = 22,
		ramp = Canvas.div,
		value = function(i, j)
			return 0.5 + 0.5 * (OUT[i][2](d.matrix[j].m) - OUT[i][2](d.base)) / most[i]
		end,
		tip = function(i, j)
			local q, o = d.matrix[j], OUT[i]
			return `{PARAM[q.key].label} {signed(q.step, 2)} {PARAM[q.key].unit}\n{o[1]} {signed(o[2](q.m) - o[2](d.base), o[3])} {o[4]}`
		end,
	})
end

-- ---- below: every circuit ---------------------------------------------------------------------------------------------------
local function calendar(body, p)
	p.on({ "devMatrix", "circuit" }, p.rebuild)
	local M = Develop.matrix
	if not M then
		empty(
			body,
			p,
			`Compares your saved cars and four wing packages on all {#Circuits.SEASON} circuits, then names the quickest for each.`,
			"Compare on every circuit",
			Develop.everywhere,
			"circuits"
		)
		return
	end
	local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 32), Position = px(10, 0), Parent = body })
	UI.list(bar, 9, true, nil, Enum.VerticalAlignment.Center)
	local b = UI.button(bar, "Run again", Develop.everywhere, { small = true })
	UI.rest(bar, UI.words("Gap to the quickest, s. Click a circuit to search for its fastest car."))
	UI.prov(bar, "calculated")
	local function able()
		b:set({
			enabled = not S.devBusy,
			text = if S.devBusy == "circuits" then `{fmt(S.devProgress * 100)} % done` else "Run again",
		})
	end
	able()
	p.on({ "devBusy", "devProgress" }, able)
	local n = #M.names
	local cols: { any } = { { "Circuit", 1.3, true }, { "Quickest", 1.6, true } }
	for k, name in M.names do
		cols[k + 2] = { name, 1.15 }
	end
	local rows, sum = {}, table.create(n, 0)
	local calm, hot = C.ink2, Color3.fromHex("#ff7a68")
	for i, id in M.ids do
		local v = M.t[i]
		local low, high, who = math.huge, 0, 1
		for k, t in v do
			if t < low then
				low, who = t, k
			end
			high = math.max(high, t)
		end
		local r: { any } = { { Develop.place(id), if id == S.circuit then C.scarlet else C.ink }, { M.names[who], C.green } }
		for k, t in v do
			sum[k] += t / low - 1
			r[k + 2] = if k == who then lapText(t) else { `+{fmt(t - low, 3)}`, calm:Lerp(hot, (t - low) / math.max(1e-6, high - low)) }
		end
		rows[i] = r
	end
	local best = 1
	for k = 2, n do
		if sum[k] < sum[best] then
			best = k
		end
	end
	local last: { any } = { { "Average behind", C.ink2 }, { M.names[best], C.green } }
	for k = 1, n do
		last[k + 2] = `{fmt(sum[k] / #M.ids * 100, 2)} %`
	end
	table.insert(rows, 1, last)
	UI.table(UI.scroll(body, UDim2.new(1, 0, 1, -34), px(0, 34)), cols, rows, {
		onClick = function(i)
			local id = M.ids[i - 1]
			if id and not S.devBusy then
				Store.setCircuit(id)
				Develop.search({ goal = "lap" })
				App.tab("bottom", "Progress and trade-offs")
			end
		end,
	})
end

-- ---- below: uncertainty -----------------------------------------------------------------------------------------------------
local laps, seed = 200, 2026
local function risk(body, p)
	p.on({ "devMc", "activeId", "compareId", "circuit" }, p.rebuild)
	local cells = columns(body, { 0.3, 0.43, 0.27 })
	local s = UI.box(UI.scroll(cells[1], UDim2.fromScale(1, 1)), { gap = 5, pad = { 11, 9, 11, 11 } })
	UI.text(
		s,
		"Repeats the lap with the uncertain inputs varied at random: grip, the aerodynamic model, track temperature, wind and the driver.",
		{ size = 14.5, color = C.ink2 }
	)
	local b
	UI.slider(s, {
		label = "Laps",
		min = 100,
		max = 1000,
		step = 50,
		unit = "",
		def = 200,
		value = laps,
		onChange = function(v)
			laps = v
			if S.devBusy ~= "mc" then
				b:set({ text = `Run {laps} laps` })
			end
		end,
	})
	UI.slider(s, {
		label = "Random seed",
		min = 1,
		max = 9999,
		step = 1,
		unit = "",
		def = 2026,
		value = seed,
		onChange = function(v)
			seed = v
		end,
	})
	b = UI.button(s, `Run {laps} laps`, function()
		if S.devBusy == "mc" then
			Develop.stop()
		else
			Develop.monteCarlo(laps, seed)
		end
	end, { go = true, small = true })
	local show, bar = meter(s, 0)
	local function status()
		local on = S.devBusy == "mc"
		b:set({ text = if on then "Stop" else `Run {laps} laps`, enabled = on or not S.devBusy })
		bar.Visible = on
		show(S.devProgress)
	end
	status()
	p.on({ "devBusy", "devProgress" }, status)
	local A, B = Store.active(), Store.other()
	UI.note(s, `{A.name}{if A.id ~= B.id then ` against {B.name}` else ""} at the {gp(S.circuit)}. Both cars meet exactly the same conditions.`)
	local mc = Develop.mc
	if not mc then
		L.waiting(cells[2], "No run yet")
		return
	end
	local lo, hi = math.huge, 0
	for _, r in { mc.a, mc.b } do
		for _, t in r.times do
			lo, hi = math.min(lo, t), math.max(hi, t)
		end
	end
	local N = 28
	local w = (hi - lo) / N
	local function count(times)
		local x, y = {}, table.create(N, 0)
		for i = 1, N do
			x[i] = lo + (i - 0.5) * w
		end
		for _, t in times do
			y[math.min(N, math.floor((t - lo) / w) + 1)] += 100 / #times
		end
		return x, y
	end
	local series = {}
	local thin = math.max(2, Stage.free() / UI.scale * 0.43 / N * 0.72)
	if mc.b then
		local x, y = count(mc.b.times)
		table.insert(series, { name = mc.bn, x = x, y = y, kind = "bars", color = OTHER, alpha = 0.55, size = thin })
	end
	local x, y = count(mc.a.times)
	table.insert(series, { name = mc.an, x = x, y = y, kind = "bars", color = SER[1], alpha = 0.72, size = thin })
	L.chart(cells[2], `Share of laps, {gp(mc.circuit)}, %`, {
		x = { label = "Lap time, s", min = lo, max = hi },
		y = { min = 0 },
		series = series,
	})
	local r = UI.box(UI.scroll(cells[3], UDim2.fromScale(1, 1)), { gap = 4, pad = { 11, 9, 11, 11 } })
	pair(r, "Middle lap", lapText(mc.a.p50))
	pair(r, "9 in 10 laps within", `{fmt((mc.a.p95 - mc.a.p5) / 2, 2)} s`)
	if mc.b then
		local n = 0
		for i, t in mc.a.times do
			n += if t < mc.b.times[i] then 1 else 0
		end
		pair(r, `Faster than {mc.bn}`, `{fmt(n / #mc.a.times * 100)} %`)
	end
	UI.text(r, "What causes the spread", { font = F.head })
	for _, q in mc.a.drivers do
		pair(r, q.name, `{fmt(q.corr ^ 2 * 100)} %`)
		meter(r, q.corr ^ 2)
	end
end

-- ---- below: correlation -----------------------------------------------------------------------------------------------------
local RESULTS = {
	{
		"Lap time",
		function(m)
			return m.lap[1]
		end,
	},
	{
		"Cornering",
		function(m)
			return m.corner
		end,
	},
	{
		"Top speed",
		function(m)
			return m.vMax
		end,
	},
	{
		"Downforce",
		function(m)
			return m.clCorner
		end,
	},
	{
		"Drag",
		function(m)
			return m.cdaStraight
		end,
	},
	{
		"Tyre wear",
		function(m)
			return m.wear
		end,
	},
	{
		"Energy",
		function(m)
			return m.work
		end,
	},
	{
		"Balance",
		function(m)
			return m.balance
		end,
	},
}
local function ranks(v)
	local order, out = table.create(#v), table.create(#v, 0)
	for i = 1, #v do
		order[i] = i
	end
	table.sort(order, function(a, b)
		return if v[a] == v[b] then a < b else v[a] < v[b]
	end)
	for k, i in order do
		out[i] = k
	end
	return out
end
local function correlation(body, p)
	p.on({ "devBusy" }, p.rebuild)
	local cands = R.cands
	if #cands < 40 or S.devBusy == "search" then
		empty(
			body,
			p,
			"Run a search to see which settings move together with which results.\nEven sampling gives the fairest picture.",
			"Run 600 even samples",
			function()
				Develop.search({ method = "latin", cats = {}, budget = 600 })
			end,
			"search"
		)
		return
	end
	local rng = MathM.rng(7)
	local names, cols, settings = {}, {}, 0
	for _, d in Develop.setups() do
		local seen, n, v = {}, 0, {}
		for i, c in cands do
			local q = c.car.setup[d.key]
			if not seen[q] then
				seen[q] = true
				n += 1
			end
			-- equal settings get a tiny difference, so that their order says nothing
			v[i] = q + (rng.u() - 0.5) * 1e-9
		end
		if n > 4 then
			settings += 1
			table.insert(names, d.label)
			table.insert(cols, ranks(v))
		end
	end
	for _, o in RESULTS do
		local v = {}
		for i, c in cands do
			v[i] = o[2](c.m)
		end
		table.insert(names, o[1])
		table.insert(cols, ranks(v))
	end
	local n, mid = #cands, (#cands + 1) / 2
	local whole = (n ^ 3 - n) / 12
	local m = {}
	for a = 1, #cols do
		m[a] = m[a] or {}
		for b = a, #cols do
			m[b] = m[b] or {}
			local s, x, y = 0, cols[a], cols[b]
			for i = 1, n do
				s += (x[i] - mid) * (y[i] - mid)
			end
			m[a][b], m[b][a] = s / whole, s / whole
		end
	end
	local cells = columns(body, { 0.62, 0.38 })
	local map = UI.scroll(cells[1], UDim2.fromScale(1, 1))
	map.AutomaticCanvasSize = Enum.AutomaticSize.None
	local tall = #names * 13 + 96
	map.CanvasSize = px(0, tall)
	heat(new("Frame", { Size = UDim2.new(1, -8, 0, tall), Parent = map }), {
		x = names,
		y = names,
		left = 128,
		bottom = 90,
		turn = true,
		ramp = Canvas.div,
		value = function(i, j)
			return 0.5 + 0.5 * m[j][i]
		end,
		tip = function(i, j)
			return `{names[j]}\n{names[i]}\ncorrelation {fmt(m[j][i], 2)}`
		end,
	})
	local s = UI.box(UI.scroll(cells[2], UDim2.fromScale(1, 1)), { gap = 4, pad = { 11, 9, 11, 11 } })
	UI.text(s, "Settings that matter most for lap time", { font = F.head })
	UI.note(
		s,
		`Rank correlation over {thousands(n)} cars{if R.spec.method == "latin"
			then "."
			else ". A search that homes in on good cars can hide or exaggerate links."} Positive means raising the setting goes with a slower lap.`
	)
	local order = {}
	for i = 1, settings do
		order[i] = i
	end
	table.sort(order, function(a, b)
		return math.abs(m[a][settings + 1]) > math.abs(m[b][settings + 1])
	end)
	for k = 1, math.min(12, settings) do
		local v = m[order[k]][settings + 1]
		pair(s, names[order[k]], signed(v, 2))
		meter(s, math.abs(v))
	end
end

-- ---- the car in the view ----------------------------------------------------------------------------------------------------
local shownKey
local shownAt = 0
local function showCar()
	local c = Develop.shown()
	-- loading other teams' parts takes a moment, so a running search changes the car only now and then
	if S.devBusy == "search" and os.clock() - shownAt < 4 then
		return
	end
	local key = if c then Config.configHash(Develop.asCar(c.car)) else ""
	if key == shownKey then
		return
	end
	shownKey, shownAt = key, os.clock()
	Rig.setCar(if c then Develop.asCar(c.car) else nil)
end

App.add({
	id = "develop",
	short = "Develop",
	label = "Development laboratory",
	about = "Diagnosis, optimisation and explanation",
	leftWidth = 318,
	rightWidth = 330,
	bottomHeight = 330,
	left = { { title = "Search", build = search } },
	right = { { title = "Selected car", build = explain } },
	bottom = {
		{ title = "Progress and trade-offs", build = progress, flush = true },
		{ title = "Ranking", least = 740, build = ranking, flush = true },
		{ title = "Diagnosis", least = 740, build = diagnosis, flush = true },
		{ title = "Every circuit", least = 740, build = calendar, flush = true },
		{ title = "Uncertainty", least = 740, build = risk, flush = true },
		{ title = "Correlation", least = 740, build = correlation, flush = true },
	},
	enter = function()
		local c = Develop.shown()
		shownKey = if c then Config.configHash(Develop.asCar(c.car)) else ""
		Rig.enter({ force = { explode = 0 }, car = if c then Develop.asCar(c.car) else nil })
		Stage.look(Vector3.new(-4.6, 1.75, 3.9), Vector3.new(0, 0.42, 0), { now = true, long = true, near = 0.98 })
		listen({ "devRun", "devSel", "devBusy" }, showCar)
	end,
	leave = function()
		for _, f in stops do
			f()
		end
		table.clear(stops)
		Rig.leave()
	end,
	hud = hud,
})
return {}
