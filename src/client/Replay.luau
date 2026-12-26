-- The 3D replay as a tab: cameras, road colours, the small map, instruments and the transport.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Lap = require(Shared.engine.Lap)
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Circuit = require(Client.Circuit)
local Hud = require(Client.Hud)
local L = require(Client.Labs.Shared)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S

local Replay = {}
Replay.CAMS = {
	{ "chase", "Chase" },
	{ "cockpit", "Cockpit" },
	{ "onboard", "Onboard" },
	{ "tv", "TV" },
	{ "trackside", "Trackside" },
	{ "overhead", "Overhead" },
	{ "free", "Free" },
	{ "map", "Circuit" },
}
Replay.OVERLAYS = {
	{ "none", "No overlay" },
	{ "speed", "Speed" },
	{ "pedals", "Throttle and brake" },
	{ "delta", "Time gain and loss" },
	{ "energy", "Electrical energy" },
	{ "lateral", "Lateral acceleration" },
	{ "gforce", "Combined g-force" },
	{ "limit", "Limiting factor" },
	{ "zones", "Straight-mode zones" },
}
local LEG = {
	speed = { Canvas.seq, "60 km/h", "340 km/h" },
	lateral = { Canvas.seq, "0 g", "5 g" },
	gforce = { Canvas.seq, "0 g", "6 g" },
	delta = { Canvas.div, "gaining", "losing" },
	energy = { Canvas.div, "deploying", "recovering" },
}
--- A coloured bar with a word at each end.
function Replay.scale(parent, ramp, a, b)
	local f = UI.box(parent, { row = true, gap = 6, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
	UI.text(f, a, { size = 13.5, color = C.ink2, wrap = false })
	local keys = {}
	for i = 0, 8 do
		keys[i + 1] = ColorSequenceKeypoint.new(i / 8, Canvas.color(ramp, i / 8))
	end
	new(
		"Frame",
		{ BackgroundColor3 = C.white, Size = px(92, 6), LayoutOrder = UI.order(f), Parent = f },
		{ new("UIGradient", { Color = ColorSequence.new(keys) }) }
	)
	UI.text(f, b, { size = 13.5, color = C.ink2, wrap = false })
	return f
end
function Replay.legend(parent, o)
	local l = LEG[o]
	if l then
		Replay.scale(parent, l[1], l[2], l[3])
	elseif o == "limit" then
		local f = UI.box(parent, { row = true, gap = 9, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
		for i, n in Lap.LIMIT do
			local q = UI.box(f, { row = true, gap = 4, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
			new("Frame", { BackgroundColor3 = Circuit.LIMIT_COL[i], Size = px(9, 9), LayoutOrder = UI.order(q), Parent = q })
			UI.text(q, n, { size = 13, color = C.ink2, wrap = false })
		end
	elseif o == "pedals" then
		UI.text(parent, "green throttle, red brake", { size = 13.5, color = C.ink2, wrap = false })
	elseif o == "zones" then
		UI.text(parent, "blue where the wings are in straight mode", { size = 13.5, color = C.ink2, wrap = false })
	end
end
--- Colour of sample i (0-based) of n around the circuit for an overlay.
function Replay.mapColor(o)
	local a, delta = S.a, S.delta
	if o == "none" or not a or not a.ch then
		return nil
	end
	local m = #a.ch.s
	return function(i, n)
		return Circuit.overlayColor(o, a, delta, math.clamp(math.floor(i / n * m + 0.5) + 1, 1, m))
	end
end

function Replay.build(body, p)
	local stop = Circuit.open()
	p.done(stop)
	-- top row
	local bar = UI.strip(body)
	local cams = UI.seg(bar, Replay.CAMS, S.cam, function(v)
		Store.set({ cam = v })
	end)
	p.on({ "cam" }, function()
		cams:set(S.cam)
	end)
	UI.select(bar, Replay.OVERLAYS, S.overlay, function(v)
		Store.set({ overlay = v })
	end, { width = 172 })
	local function tick(label, key, w)
		local t = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#171716"),
			BackgroundTransparency = 0.12,
			Size = px(w, 27),
			LayoutOrder = UI.order(bar),
			Parent = bar,
		})
		UI.pad(t, 8, 1, 4, 1)
		UI.check(t, label, S[key], function(v)
			Store.set({ [key] = v })
		end)
		return t
	end
	local ghost = tick("Comparison car", "ghost", 142)
	tick("Pedals", "pedals", 84)
	local note = new("TextLabel", {
		Text = "",
		TextSize = 14.5,
		FontFace = F.head,
		TextColor3 = C.amber,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = px(0, 27),
		LayoutOrder = UI.order(bar),
		Parent = bar,
	})
	local function top()
		ghost.Visible = S.b ~= S.a
		note.Text = if S.lapNote then S.lapNote else ""
	end
	p.on({ "a", "b", "lapNote" }, top)
	top()

	-- small map
	local mini, quit
	local function map()
		if quit then
			quit()
			quit = nil
		end
		if mini then
			mini:Destroy()
			mini = nil
		end
		-- in a low view it would lie over the instruments
		if not S.file or S.cam == "map" or body.AbsoluteSize.Y / UI.scale < 350 then
			return
		end
		mini = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#171716"),
			BackgroundTransparency = 0.25,
			Size = px(176, 132),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 46),
			Parent = body,
		})
		UI.below(bar, mini, 8)
		-- the map is made anew often, so it listens on its own and stops with the old one
		Hud.lapMap(mini, {
			on = function(keys, fn)
				quit = Store.on(keys, fn)
			end,
		}, { color = Replay.mapColor(S.overlay) })
	end
	p.done(function()
		if quit then
			quit()
			quit = nil
		end
	end)
	p.on({ "file", "a", "delta", "overlay" }, map)
	local flat
	Hud.sized(body, function()
		local now = body.AbsoluteSize.Y / UI.scale < 350
		if now ~= flat then
			flat = now
			map()
		end
	end)
	local wasMap = S.cam == "map"
	p.on({ "cam" }, function()
		if (S.cam == "map") ~= wasMap then
			wasMap = S.cam == "map"
			map()
		end
	end)
	map()

	-- bottom left: instruments and transport
	local low = new("Frame", { Size = px(452, 132), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Parent = body })
	local ll = UI.list(low, 6)
	Hud.telemetry(low, p)
	local dials = low:FindFirstChildWhichIsA("Frame")
	dials.ClipsDescendants = true
	local move = L.transport(low, p)
	-- in a low view the two stand side by side with only speed, gear, revs and pedals, so that the car stays in sight
	local function arrange()
		local w, h = body.AbsoluteSize.X / UI.scale, body.AbsoluteSize.Y / UI.scale
		local row = h < 350 and w > 560
		local wide = if h < 520 and w < 1000 then 206 else 452
		dials.Size = px(wide, 88)
		ll.FillDirection = if row then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		ll.VerticalAlignment = Enum.VerticalAlignment.Bottom
		low.Size = px(if row then w - 20 else 452, if row then 88 else 132)
		move.Size = if row then px(w - 26 - wide, 36) else UDim2.new(1, 0, 0, 36)
		Stage.covered = (if row or wide == 206 then 46 else 142) * UI.scale
		Stage.coveredTop = bar.AbsoluteSize.Y
	end
	Hud.sized(body, arrange)
	Hud.sized(bar, arrange)
	arrange()
	p.done(function()
		Stage.covered, Stage.coveredTop = 0, 0
	end)
	-- bottom right: pedals, legend
	local right = new("Frame", { Size = px(330, 150), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -10), Parent = body })
	local rl = UI.list(right, 6, false, Enum.HorizontalAlignment.Right)
	rl.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local keys = L.tag(right, { pad = 9, padY = 5 })
	keys.LayoutOrder = 1
	local graph = new("Frame", { Size = px(300, 104), LayoutOrder = 2, Parent = right })
	local function legend()
		UI.clear(keys)
		keys.Visible = S.overlay ~= "none"
		Replay.legend(keys, S.overlay)
	end
	p.on({ "overlay" }, legend)
	legend()
	local sub
	local function pedals()
		graph.Visible = S.pedals and body.AbsoluteSize.X / UI.scale > 784 and body.AbsoluteSize.Y / UI.scale >= 350
		if graph.Visible and not sub then
			sub = true
			Hud.pedals(graph, p)
		end
	end
	p.on({ "pedals" }, pedals)
	Hud.sized(body, pedals)

	-- while the scene is made
	local veil = new("Frame", {
		BackgroundColor3 = C.obsidian,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
		Active = true,
		Parent = body,
	})
	local word = new("TextLabel", {
		Text = "",
		TextSize = 19,
		FontFace = F.head,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = px(420, 28),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.5, -6),
		ZIndex = 21,
		Parent = veil,
	})
	local line = new("Frame", {
		BackgroundColor3 = C.line,
		Size = px(420, 3),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 21,
		Parent = veil,
	})
	local fill = new("Frame", { BackgroundColor3 = C.scarlet, Size = UDim2.fromScale(0, 1), ZIndex = 22, Parent = line })
	local function state(t, k)
		veil.Visible = t ~= nil
		if t then
			word.Text = t
			fill.Size = UDim2.fromScale(math.clamp(k or 0, 0, 1), 1)
		end
	end
	local c = Circuit.changed.Event:Connect(state)
	p.done(function()
		c:Disconnect()
	end)
	if not Circuit.track or Circuit.track.file.id ~= S.circuit then
		state(`Building {Store.Circuits.CIRCUIT[S.circuit].venue}`, 0)
	end
end
Replay.tab = { title = "Replay", flush = true, three = true, build = Replay.build }

return Replay
