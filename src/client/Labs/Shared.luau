-- Words and small pieces that several labs use.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Params = require(Shared.data.Params)
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Variants = require(Shared.data.Variants)
local Client = script.Parent.Parent
local Chart = require(Client.Chart)
local Driven = require(Client.Driven)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local SER, OTHER = Chart.SER, Chart.OTHER

local L = {}
L.COMP_OF = {
	nose = { "nose" },
	front_wing = { "front_wing" },
	sidepods = { "sidepods", "cooling" },
	engine_cover = { "engine_cover" },
	floor = { "floor" },
	diffuser = { "diffuser" },
	rear_wing = { "rear_wing" },
	front_suspension = { "suspension" },
	rear_suspension = { "suspension" },
	wheels = { "wheels" },
}
L.COMP_LABEL = {
	front_wing = "Front wing",
	rear_wing = "Rear wing",
	floor = "Floor",
	diffuser = "Diffuser",
	sidepods = "Sidepods",
	engine_cover = "Engine cover",
	nose = "Nose",
	wheels = "Wheels",
	suspension = "Suspension",
	chassis = "Chassis and halo",
	cooling = "Cooling air",
}
-- setup parameters that act on each part
L.PART_SETUP = {
	fw_main = { "fwAngle", "fwFlap", "rhF" },
	fw_flaps = { "fwFlap", "fwAngle", "activeAero" },
	fw_endplates = { "fwAngle" },
	nose = { "rhF" },
	front_suspension = { "camberF", "toeF" },
	front_springs = { "springF", "dampF", "arbF", "rhF" },
	steering_arms = { "toeF" },
	rear_suspension = { "camberR", "toeR" },
	rear_springs = { "springR", "dampR", "arbR", "rhR" },
	toe_links = { "toeR" },
	sidepods = { "cooling" },
	inlets = { "cooling" },
	radiators = { "cooling" },
	engine_cover = { "cooling" },
	air_intake = { "cooling" },
	floor = { "floorSeal", "rhF", "rhR" },
	floorboard = { "floorSeal" },
	diffuser = { "diffuserKick", "rhR" },
	rw_main = { "rwAngle", "rwFlap" },
	rw_flaps = { "rwFlap", "rwAngle", "activeAero" },
	rw_endplates = { "rwAngle" },
	monocoque = { "massDist" },
	energy_store = { "deployBias", "harvest" },
	mguk = { "harvest", "deployBias" },
	tyres = { "tyrePressF", "tyrePressR", "camberF", "camberR" },
	brakes = { "brakeBias" },
	calipers = { "brakeBias" },
}
function L.partTag(team, variant)
	return Teams[team].name .. (if variant == "standard" then "" else `, {string.lower(Variants.VARIANT_LABEL[variant])}`)
end
function L.accent(team)
	return Color3.fromHex(Teams[team].accent)
end
function L.body(team)
	return Color3.fromHex(Teams[team].body)
end

--- A slider for one setup value of the active car.
function L.setupSlider(parent, p, key)
	local d = Params.PARAM[key]
	local v = Store.active().setup[key]
	if key == "activeAero" then
		local c = UI.check(parent, "Allow straight mode in the permitted zones", v > 0.5, function(on)
			Store.setSetup({ activeAero = if on then 1 else 0 })
		end)
		p.on({ "configs", "activeId" }, function()
			c:set(Store.active().setup[key] > 0.5)
		end)
		return c
	end
	local s = UI.slider(parent, {
		label = d.label,
		min = d.min,
		max = d.max,
		step = d.step,
		unit = d.unit,
		def = d.def,
		value = v,
		tip = `{d.help} Double-click the name to reset.`,
		onChange = function(x)
			Store.setSetup({ [key] = x })
		end,
	})
	p.on({ "configs", "activeId" }, function()
		s:set(Store.active().setup[key])
	end)
	return s
end

L.GROUPS = { "Aero", "Platform", "Suspension", "Alignment", "Systems", "Tyres", "Energy" }
--- The whole setup, or some of its groups, as a panel.
function L.setupPanel(groups)
	return function(body, p)
		for _, g in groups or L.GROUPS do
			local list = {}
			for _, d in Params.PARAMS do
				if d.group == g then
					table.insert(list, d)
				end
			end
			local s = UI.section(body, g, {
				prov = if g == "Aero" then "estimated" else nil,
				gap = 1,
				right = function(r)
					local b
					local function paint()
						local n, setup = 0, Store.active().setup
						for _, d in list do
							if math.abs(setup[d.key] - d.def) > d.step / 2 then
								n += 1
							end
						end
						b.Visible = n > 0
						b.Text = `Reset {n}`
					end
					b = new("TextButton", {
						Text = "",
						TextSize = 14,
						FontFace = F.head,
						TextColor3 = C.ink2,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.new(0, 0, 1, 0),
						Parent = r,
					})
					b.Activated:Connect(function()
						local patch = {}
						for _, d in list do
							patch[d.key] = d.def
						end
						Store.setSetup(patch)
					end)
					p.on({ "configs", "activeId" }, paint)
					paint()
				end,
			})
			for _, d in list do
				L.setupSlider(s, p, d.key)
			end
		end
	end
end

--- Team buttons for one category, and its specification.
function L.partPicker(parent, cat)
	local r = Store.active().parts[cat]
	local f = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = UI.order(parent),
		Parent = parent,
	})
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -2, 0, 27),
		CellPadding = px(2, 1),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = f,
	})
	for i, t in Types.TEAM_IDS do
		local on = r.team == t
		local b = new("TextButton", {
			Text = "",
			BackgroundColor3 = if on then C.pick else C.panel,
			LayoutOrder = i,
			Parent = f,
		})
		new("Frame", { BackgroundColor3 = L.accent(t), Size = px(8, 8), Position = px(6, 10), Parent = b })
		UI.tip(b, Teams[t].chassis)
		UI.hover(b, function(v)
			if not on then
				b.BackgroundColor3 = if v then C.lift else C.panel
			end
		end)
		new("TextLabel", {
			Text = if t == "redbull" then "Red Bull" else Teams[t].name, -- the full name does not fit a third of the panel
			TextSize = 14,
			FontFace = F.head,
			TextColor3 = if on then C.white else C.ink2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -22, 1, 0),
			Position = px(20, 0),
			Parent = b,
		})
		b.Activated:Connect(function()
			if Store.active().parts[cat].team ~= t then
				Store.setPart(cat, t)
			end
		end)
	end
	if Variants.HAS_VARIANTS(cat) then
		local o = {}
		for i, v in Types.VARIANTS do
			o[i] = { v, Variants.VARIANT_LABEL[v] }
		end
		UI.select(parent, o, r.variant, function(v)
			Store.setPart(cat, Store.active().parts[cat].team, v)
		end)
		UI.note(parent, Variants.VARIANT_USE[r.variant])
	end
end

--- Which car the active one is measured against.
--- Chooses between the simulated lap and the laps driven here during this visit. Shows nothing until there is one.
function L.lapPicker(parent)
	local laps = Driven.laps(S.circuit)
	if #laps == 0 then
		return nil
	end
	local o = { { "sim", `Simulated lap of {Store.active().name}` } }
	for _, q in laps do
		table.insert(o, { q.id, `Your lap {q.number}: {UI.lapText(q.lap.time)}{if q.lap.valid then "" else ", left the road"}` })
	end
	return UI.select(parent, o, if S.yours then S.yours.id else "sim", function(id)
		Store.showLap(Driven.find(id) or false)
	end, { prefix = "Lap: " })
end
function L.comparePicker(parent)
	return UI.select(
		parent,
		function()
			local o = {}
			for i, c in S.configs do
				o[i] = { c.id, c.name }
			end
			return o
		end,
		S.compareId,
		function(id)
			Store.set({ compareId = id })
		end,
		{ prefix = "Against: " }
	)
end

--- Play and drag through the simulated lap, or through another recording that offers the same functions as LAP.
local LAP = {
	keys = { "t", "a" },
	states = { "playing", "a" },
	rates = { { 0.1, "0.1x" }, { 0.25, "0.25x" }, { 0.5, "0.5x" }, { 1, "1x" }, { 2, "2x" }, { 4, "4x" } },
	ready = function()
		return S.a ~= false
	end,
	length = function()
		return S.a and S.a.time or 1
	end,
	at = function()
		return S.t
	end,
	seek = function(t)
		Store.seekT(t)
	end,
	playing = function()
		return S.playing
	end,
	play = function(on)
		Store.set({ playing = on })
	end,
	rate = function()
		return S.rate
	end,
	setRate = function(v)
		Store.set({ rate = v })
	end,
	text = function(t)
		return UI.lapText(t, 2)
	end,
}
function L.transport(parent, p, o)
	o = o or LAP
	local f = new("Frame", {
		BackgroundColor3 = C.pit,
		BackgroundTransparency = 0.1,
		Size = UDim2.new(1, 0, 0, 36),
		LayoutOrder = UI.order(parent),
		Parent = parent,
	})
	UI.round(f, 4)
	local play
	local l = new("Frame", { Size = px(120, 36), Position = px(5, 0), Parent = f })
	UI.list(l, 4, true)
	play = UI.button(l, "Play", function()
		if o.ready() then
			o.play(not o.playing())
		end
	end, { small = true, width = 58 })
	local track = new("TextButton", { Text = "", Size = UDim2.new(1, -240, 1, 0), Position = px(76, 0), Parent = f })
	local bar = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#3a3a37"),
		Size = UDim2.new(1, 0, 0, 4),
		Position = UDim2.new(0, 0, 0.5, -2),
		Parent = track,
	})
	local fill = new("Frame", { BackgroundColor3 = C.scarlet, Size = UDim2.fromScale(0, 1), Parent = bar })
	local time = new("TextLabel", {
		Text = "",
		TextSize = 15,
		FontFace = F.num,
		TextColor3 = C.ink,
		Size = px(78, 36),
		Position = UDim2.new(1, -156, 0, 0),
		Parent = f,
	})
	local rates = new("Frame", { Size = px(70, 36), Position = UDim2.new(1, -75, 0, 0), Parent = f })
	UI.list(rates, 0, true)
	UI.select(rates, o.rates, o.rate(), o.setRate, { width = 70 })
	UI.drag(track, function(q)
		if o.ready() then
			local k = math.clamp((q.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 0.9999)
			o.seek(k * o.length())
		end
	end)
	local function paint()
		fill.Size = UDim2.fromScale(math.clamp(o.at() / math.max(1e-6, o.length()), 0, 1), 1)
		time.Text = o.text(o.at())
	end
	local function state()
		play:set({ text = if o.playing() then "Pause" else "Play", enabled = o.ready() })
	end
	p.on(o.keys, paint)
	p.on(o.states, state)
	paint()
	state()
	return f
end

--- How wide the player may be in a row that needs `rest` for other things.
function L.span(rest)
	return math.clamp(L.wide() - 16 - rest, 240, 390)
end
--- A small dark label over the 3D view.
function L.tag(parent, o)
	local f = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#171716"),
		BackgroundTransparency = 0.06,
		Size = px(o.width or 0, o.height or 0),
		AutomaticSize = if o.width then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		AnchorPoint = o.anchor or Vector2.zero,
		Position = o.at,
		Parent = parent,
	})
	UI.round(f, 4)
	UI.list(f, o.gap or 4)
	UI.pad(f, o.pad or 9, o.padY or 7)
	return f
end

-- ---- charts in the panels below the 3D view ---------------------------------------------------------------------------------
--- Width of the part of the window between the side panels, in the units the interface is drawn in.
function L.wide()
	return (Stage.free()) / UI.scale
end
--- Four charts next to each other, or two by two in a narrow window.
function L.grid(body, n, top, columns)
	local out = {}
	local w = Stage.free()
	local cols = columns or if w / UI.scale < 640 then math.ceil(n / 2) else n
	local rows = math.ceil(n / cols)
	for i = 1, n do
		local c, r = (i - 1) % cols, (i - 1) // cols
		local f = new("Frame", {
			Size = UDim2.new(1 / cols, -1, 1 / rows, -top / rows),
			Position = UDim2.new(c / cols, 0, r / rows, top - top * r / rows),
			Parent = body,
		})
		if c > 0 then
			new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Position = px(-1, 0), Parent = f })
		end
		out[i] = f
	end
	return out
end
--- The two cars' names with their colours, once for a whole row of small graphs. `width` is what it needs on the heading line.
function L.cars(a, b)
	local list = if a.id == b.id then {} else { { b.name, OTHER }, { a.name, SER[1] } }
	local width = 100
	for _, q in list do
		width += 28 + #q[1] * 7
	end
	return function(r)
		for _, q in list do
			local f = UI.box(r, { row = true, gap = 5, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
			new("Frame", { BackgroundColor3 = q[2], Size = px(12, 2), LayoutOrder = UI.order(f), Parent = f })
			UI.text(f, q[1], { size = 13, color = C.ink2, wrap = false })
		end
	end,
		math.clamp(width, 230, 440)
end
--- The line above a set of charts.
function L.head(body, text, right, width)
	width = if right then width or 230 else 0
	local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 30), Position = px(10, 0), Parent = body })
	new("TextLabel", {
		Text = text,
		TextSize = 14,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		LineHeight = 0.9,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -width, 1, 0),
		Parent = bar,
	})
	local r = new("Frame", { Size = UDim2.new(0, width, 1, 0), Position = UDim2.new(1, -width, 0, 0), Parent = bar })
	UI.list(r, 9, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	if right then
		right(r)
	end
	UI.prov(r, "calculated")
	return bar
end
function L.waiting(body, text)
	return UI.middle(new("TextLabel", {
		Text = text or "Calculating",
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink3,
		Size = UDim2.fromScale(1, 1),
		Parent = body,
	}))
end
--- Works something out in small steps, then draws it if the panel is still there.
function L.later(body, p, work, draw)
	local note = L.waiting(body)
	task.spawn(function()
		local ok, r = pcall(work)
		if not p.alive() then
			return
		end
		note:Destroy()
		if ok then
			draw(r)
		else
			warn("AERO:", r)
			L.waiting(body, "This could not be calculated.")
		end
	end)
end
function L.chart(parent, title, o)
	new("TextLabel", {
		Text = title,
		TextSize = 14.5,
		FontFace = F.head,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -20, 0, 20),
		Position = px(10, 0),
		Parent = parent,
	})
	local f = new("Frame", { Size = UDim2.new(1, 0, 1, -20), Position = px(0, 20), Parent = parent })
	o.size = UDim2.fromScale(1, 1)
	return Chart.new(f, o)
end

return L
