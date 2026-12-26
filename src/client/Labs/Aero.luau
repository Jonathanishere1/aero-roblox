--!native
-- The aerodynamics laboratory: a wind tunnel, the loads on every part, and how they change with speed, ride height, yaw and
-- settings. Counterpart of aero/src/labs/aero.tsx and planes.tsx.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Params = require(Shared.data.Params)
local Aero = require(Shared.engine.Aero)
local Client = script.Parent.Parent
local App = require(Client.App)
local Assets = require(Client.Assets)
local Canvas = require(Client.Canvas)
local Chart = require(Client.Chart)
local Flow = require(Client.Flow)
local Hud = require(Client.Hud)
local L = require(script.Parent.Shared)
local Sim = require(Client.Sim)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local Surface = require(Client.Surface)
local Tunnel = require(Client.Tunnel)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local SER, OTHER = Chart.SER, Chart.OTHER
local put, FLOW, point = Tunnel.put, Tunnel.FLOW, Tunnel.point
local COMPS = {
	"front_wing",
	"rear_wing",
	"floor",
	"diffuser",
	"sidepods",
	"engine_cover",
	"nose",
	"wheels",
	"suspension",
	"chassis",
	"cooling",
}
local signed = UI.signed
local fmt = UI.num
--- Rebuilds a panel only when the text returned by fn changes.
local function watch(p, fn)
	local was = fn()
	p.on({ "tun", "configs", "activeId", "compareId" }, function()
		local now = fn()
		if now ~= was then
			was = now
			p.rebuild()
		end
	end)
end
local function hashes()
	return Config.configHash(Store.active()) .. Config.configHash(Store.other())
end
--- The state of the tunnel that the loads depend on.
local function air(speed)
	local T = S.tun
	return table.concat({ if speed == false then "" else T.speed, T.density, T.mode, T.yaw, tostring(T.hF), tostring(T.hR) }, "|")
end
local grid, head, waiting, later, chart = L.grid, L.head, L.waiting, L.later, L.chart

-- ---- over the 3D view -------------------------------------------------------------------------------------------------------
local stops = {}
local function hud(view)
	local bar = UI.strip(view, 7)
	local shows = {}
	for i, k in Tunnel.ORDER do
		shows[i] = { k, FLOW[k].label }
	end
	local pick = UI.select(bar, shows, S.tun.flow, function(v)
		Tunnel.setFlow(v)
	end, { prefix = "Show: ", width = 190 })
	UI.tip(pick.gui, "What the air and the colours show")
	local run
	run = UI.button(bar, if S.tun.running then "Pause air" else "Run air", function()
		put({ running = not S.tun.running })
	end, { small = true, quiet = true })
	local VIEWS = {
		{ Vector3.new(-4.7, 1.75, 3.9), Vector3.new(-0.1, 0.38, 0) },
		{ Vector3.new(0.1, 0.8, 7.4), Vector3.new(0.1, 0.45, 0) },
		{ Vector3.new(4.9, 1.9, 3.7), Vector3.new(0.2, 0.38, 0) },
		{ Vector3.new(0, 8.2, 0.01), Vector3.zero },
	}
	UI.select(bar, { { 1, "Three-quarter" }, { 2, "Side" }, { 3, "Rear" }, { 4, "Top" } }, nil, function(k)
		Stage.look(VIEWS[k][1], VIEWS[k][2], { long = true, near = 0.86 })
	end, { menu = true, placeholder = "View", width = 76, listWidth = 140 })

	local foot = new("Frame", {
		Size = UDim2.new(1, -20, 0, 0),
		Position = UDim2.new(0, 10, 1, -10),
		AnchorPoint = Vector2.new(0, 1),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = view,
	})
	UI.list(foot, 8, true, nil, Enum.VerticalAlignment.Bottom)
	-- one small caption; what the colours mean in full shows under the pointer
	local hint = ""
	local key = L.tag(foot, { at = UDim2.new(), width = 250 })
	UI.tip(key, function()
		return hint
	end)
	local probe = L.tag(foot, { at = UDim2.new(), gap = 1 })
	probe:SetAttribute("Loose", true)
	local pa, pb = UI.text(probe, "", { wrap = false, size = 15, font = F.head }), UI.text(probe, "", { wrap = false, size = 13, font = F.num, color = C.ink2 })
	probe.Visible = false
	local side = new("Frame", {
		Size = UDim2.new(1, -20, 0, 0),
		Position = UDim2.new(1, -10, 0, 78),
		AnchorPoint = Vector2.new(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = view,
	})
	UI.below(bar, side, 8)
	UI.list(side, 6, false, Enum.HorizontalAlignment.Right)
	local state = L.tag(side, { at = UDim2.new() })
	local stateText = UI.text(state, "", { wrap = false, size = 14 })
	local function status()
		local text = Tunnel.problem or Tunnel.note
		state.Visible = text ~= ""
		stateText.Text = text
		stateText.TextColor3 = if Tunnel.problem then C.bad else C.ink2
	end
	local shown
	local function paint()
		local T = S.tun
		local D = FLOW[T.flow]
		pick:set(T.flow)
		run:set({ text = if T.running then "Pause air" else "Run air" })
		local extra = {}
		if T.paint then
			table.insert(extra, "Paint streaks follow the air; it pools where the air is slow.")
		end
		if T.tufts then
			table.insert(extra, "Green tufts lie in attached air, red ones flutter in slow air.")
		end
		if T.needles then
			table.insert(extra, "Longer needles mean more pressure (red) or suction (cyan).")
		end
		local sign = `{T.flow}|{#extra}|{T.paint}|{Flow.exact}`
		if sign == shown then
			return
		end
		shown = sign
		UI.clear(key)
		UI.text(key, `{D.label}, {D.unit}`, { size = 15, font = F.head })
		local keys = {}
		for i = 0, 8 do
			keys[i + 1] = ColorSequenceKeypoint.new(i / 8, Flow.color(D.ramp, i / 8))
		end
		new(
			"Frame",
			{ BackgroundColor3 = C.white, Size = UDim2.new(1, 0, 0, 7), LayoutOrder = UI.order(key), Parent = key },
			{ new("UIGradient", { Color = ColorSequence.new(keys) }) }
		)
		local ends = new("Frame", { Size = UDim2.new(1, 0, 0, 14), LayoutOrder = UI.order(key), Parent = key })
		for i, t in D.scale do
			new("TextLabel", {
				Text = t,
				TextSize = 12.5,
				FontFace = F.num,
				TextColor3 = C.ink2,
				TextXAlignment = if i == 1 then Enum.TextXAlignment.Left elseif i == 2 then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right,
				Size = UDim2.fromScale(1, 1),
				Parent = ends,
			})
		end
		local source = if Flow.exact
			then "Solved airflow for this car, 4 cm grid. Not validated CFD."
			else "Stored airflow scaled by this car's wing and floor loads. Not validated CFD."
		local words = table.concat({ D.text, unpack(extra) }, " ")
		hint = `{words}\n{source}`
		UI.note(key, if Flow.exact then "Solved airflow, not validated CFD" else "Scaled airflow, not validated CFD", { size = 13 })
	end
	paint()
	status()
	table.insert(stops, Store.on({ "tun", "flowVersion" }, paint))
	local c = Tunnel.changed.Event:Connect(status)
	table.insert(stops, function()
		c:Disconnect()
	end)
	Stage.onHover = function(ray)
		local r = Tunnel.probe(ray)
		probe.Visible = r ~= nil
		if r then
			local T = S.tun
			local q = 0.5 * T.density * (T.speed / 3.6) ^ 2
			pa.Text = r.part
			pb.Text = `Cp {signed(r.cp, 2)}, {fmt(r.cp * q / 1000, 2)} kPa. Air {fmt(r.speed * T.speed, 0)} km/h, turbulence {fmt(r.ti * 100, 0)} %`
		end
	end
	Stage.onClick = nil
end

-- ---- left: what the tunnel does ---------------------------------------------------------------------------------------------
local function controls(body, p)
	local T = S.tun
	local wind = UI.section(body, "Wind")
	local sliders = {}
	local function slide(parent, key, o)
		o.value = o.get and o.get() or T[key]
		o.onChange = o.onChange or function(v)
			put({ [key] = v })
		end
		sliders[key] = { UI.slider(parent, o), o.get or function()
			return S.tun[key]
		end }
	end
	slide(wind, "speed", { label = "Wind speed", min = 80, max = 340, unit = "km/h", def = 250 })
	slide(wind, "yaw", { label = "Yaw", min = -12, max = 12, step = 0.5, unit = "deg", def = 0 })
	slide(wind, "density", {
		label = "Air density",
		min = 0.9,
		max = 1.3,
		step = 0.005,
		unit = "kg/m³",
		def = 1.2,
		tip = "Mexico City is close to 0.93, a cool day at sea level 1.25.",
	})
	local mode = UI.seg(wind, { { 0, "Corner mode" }, { 1, "Straight mode" } }, T.mode, function(v)
		put({ mode = v })
	end)
	local ride = UI.section(body, "Ride height", {
		right = function(h)
			UI.button(h, "Let it settle", function()
				put({ hF = false, hR = false })
			end, { small = true })
		end,
	})
	local function heights()
		return point(Store.active())
	end
	slide(ride, "hF", {
		label = "Front, dynamic",
		min = 5,
		max = 55,
		step = 0.5,
		unit = "mm",
		get = function()
			return heights().hF * 1000
		end,
		onChange = function(v)
			put({ hF = v / 1000, hR = S.tun.hR or heights().hR })
		end,
	})
	slide(ride, "hR", {
		label = "Rear, dynamic",
		min = 10,
		max = 95,
		step = 0.5,
		unit = "mm",
		get = function()
			return heights().hR * 1000
		end,
		onChange = function(v)
			put({ hR = v / 1000, hF = S.tun.hF or heights().hF })
		end,
	})
	UI.note(ride, "Settled means where the springs hold the car at this wind speed.")
	local layers = UI.section(body, "Layers")
	local checks = {}
	local function tick(key, label)
		checks[key] = UI.check(layers, label, T[key], function(v)
			put({ [key] = v })
		end)
	end
	tick("particles", "Moving streaks")
	tick("lines", "Streamlines")
	tick("surface", "Colour the bodywork")
	tick("shape", "Vortex or wake surface")
	tick("paint", "Flow paint on the bodywork")
	tick("tufts", "Wool tufts")
	tick("needles", "Pressure needles")
	tick("kit", "Struts, probes and cameras")
	local cut = UI.section(body, "Cutting plane")
	local slice = UI.seg(
		cut,
		{
			{ "none", "None" },
			{ "side", "Side" },
			{ "top", "Plan" },
			{ "rear", "Across" },
			{ "scan", "Six across" },
		},
		T.slice,
		function(v)
			put({ slice = v, sliceAt = if v == "top" then 0.3 elseif v == "rear" then 4.4 else 0 })
		end,
		{ width = "fill", flow = true }
	)
	local room = UI.box(cut)
	local shown
	local function plane()
		if shown == S.tun.slice then
			if sliders.sliceAt then
				sliders.sliceAt[1]:set(S.tun.sliceAt)
			end
			return
		end
		shown = S.tun.slice
		UI.clear(room)
		sliders.sliceAt = nil
		if shown ~= "none" and shown ~= "scan" then
			T = S.tun
			slide(room, "sliceAt", {
				label = "Plane position",
				min = if shown == "side" then -1.2 elseif shown == "top" then 0.03 else -1.6,
				max = if shown == "side" then 1.2 elseif shown == "top" then 1.3 else 5.9,
				step = 0.01,
				unit = "m",
			})
		end
	end
	plane()
	slide(cut, "amount", { label = "Detail of the air", min = 0.4, max = 2, step = 0.1, def = 1 })
	local set = UI.section(body, "Wing and floor settings", { prov = "estimated" })
	for _, k in { "fwAngle", "fwFlap", "rwAngle", "rwFlap", "floorSeal", "diffuserKick", "cooling" } do
		L.setupSlider(set, p, k)
	end
	p.on({ "tun", "configs", "activeId" }, function()
		mode:set(S.tun.mode)
		slice:set(S.tun.slice)
		plane()
		for k, q in sliders do
			if k ~= "sliceAt" then
				q[1]:set(q[2]())
			end
		end
		for k, q in checks do
			q:set(S.tun[k])
		end
	end)
end

-- ---- right: loads -----------------------------------------------------------------------------------------------------------
local function loads(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	local T = S.tun
	local a, b = Store.active(), Store.other()
	local P, Q = point(a), point(b)
	local same = a.id == b.id
	local r, q = P.r, P.q
	local function d(x, y)
		return if same then nil else x - y
	end
	local v = T.speed / 3.6
	UI.figures(body, {
		{ "Dynamic pressure", fmt(q / 1000, 2), "kPa" },
		{ "Downforce", fmt(q * r.l / 1000, 2), "kN", d(q * r.l / 1000, q * Q.r.l / 1000), "up" },
		{ "Drag", fmt(q * r.d / 1000, 2), "kN", d(q * r.d / 1000, q * Q.r.d / 1000), "down" },
		{ "Lift to drag", fmt(r.ld, 2), nil, d(r.ld, Q.r.ld), "up" },
		{ "Front balance", fmt(r.balance * 100, 1), "%", d(r.balance * 100, Q.r.balance * 100) },
		{ "Power for drag", fmt(q * r.d * v / 1000, 0), "kW", d(q * r.d * v / 1000, q * Q.r.d * v / 1000), "down" },
	}, 1)
	UI.kv(UI.section(body, "Method", { prov = "calculated" }), {
		{ "q = ½ρv²", `½ × {fmt(T.density, 3)} × {fmt(v, 1)}² = {fmt(q, 0)} Pa` },
		{ "D = q CdA", `{fmt(q, 0)} × {fmt(r.d, 3)} = {fmt(q * r.d, 0)} N` },
		{ "F = q ClA", `{fmt(q, 0)} × {fmt(r.l, 3)} = {fmt(q * r.l, 0)} N` },
		{ "One sigma, downforce", `±{fmt(P.unc.l / r.l * 100, 0)} %` },
		{ "One sigma, drag", `±{fmt(P.unc.d / r.d * 100, 0)} %` },
	})
	local rows = {}
	for i, c in COMPS do
		rows[i] = {
			L.COMP_LABEL[c],
			fmt(r.comp[c].l * q, 0),
			fmt(r.comp[c].d * q, 0),
			{ fmt(Aero.AERO_SIGMA[c] * 100, 0), C.ink3 },
		}
	end
	UI.table(
		UI.section(body, "Loads by component", { prov = "calculated" }),
		{ { "Component", 2.2, true }, { "Down, N", 1.2 }, { "Drag, N", 1.2 }, { "± %", 0.7 } },
		rows
	)
	UI.kv(UI.section(body, "State of the flow", { prov = "calculated" }), {
		{ "Energy left in the air entering the floor", `{fmt(r.flow.floorHead * 100, 0)} %` },
		{ "Floor edge seal", `{fmt(r.flow.seal * 100, 0)} %` },
		{ "Front outwash matched to the sidepods", `{fmt(r.flow.match * 100, 0)} %` },
		{ "Air reaching the rear wing", `{fmt(r.flow.rearQ * 100, 0)} %` },
		{ "Base pressure behind the diffuser", `Cp {signed(r.flow.base, 3)}` },
		{ "Front wing stalled", `{fmt(r.fw.stall * 100, 0)} %` },
		{ "Rear wing stalled", `{fmt(r.rw.stall * 100, 0)} %` },
		{ "Diffuser separated", `{fmt(r.floor.stall * 100, 0)} %` },
		{ `Radiator air at {fmt(T.speed, 0)} km/h`, `{fmt(r.cooling.massAt(v, T.density), 2)} kg/s` },
	})
end
local function source(body, p)
	p.on({ "flowVersion" }, p.rebuild)
	local s = UI.section(body, "Where the airflow comes from", { prov = "illustrative" })
	UI.text(
		s,
		"AERO solved the air around the baseline car once for corner mode and once for straight mode, with a lattice-Boltzmann solver, a moving road and turning wheels. The solver used 6.4 million cells of 2 cm. The result is stored on a 4 cm grid.",
		{ color = C.ink2 }
	)
	UI.text(
		s,
		if Flow.exact
			then "The view shows that solution."
			else "This car, or this ride height, has not been solved. The view shows the baseline airflow, made stronger or weaker around each wing, under the floor and behind the diffuser by how much load they carry now.",
		{ color = if Flow.exact then C.green else C.amber }
	)
	UI.note(
		s,
		"A real car needs hundreds of millions of cells. This grid shows where the air goes, but it cannot resolve boundary layers, so its forces are not used. All loads in AERO come from the reduced-order model."
	)
	local k = UI.section(body, "What Roblox leaves out")
	UI.note(
		k,
		"The desktop version of AERO can solve the air for any car on the graphics card, and can export the shape for outside CFD. Roblox gives games no access to the graphics card, so this version always starts from the stored airflow."
	)
	local P = point(Store.active())
	UI.kv(UI.section(body, "Attitude in the tunnel", { prov = "calculated" }), {
		{ "Front ride height", `{fmt(P.hF * 1000, 1)} mm` },
		{ "Rear ride height", `{fmt(P.hR * 1000, 1)} mm` },
		{ "Stored grid", "224 × 112 × 64 cells" },
	})
	watch(p, function()
		return hashes() .. air()
	end)
end

-- ---- below: speed sweep -----------------------------------------------------------------------------------------------------
local sweeps, sweepOrder = {}, {}
local function sweep(c)
	local T = S.tun
	local key = table.concat({ Config.configHash(c), T.density, T.mode, T.yaw }, "|")
	if sweeps[key] then
		return sweeps[key]
	end
	local o = { v = {}, l = {}, d = {}, ld = {}, bal = {}, sl = {}, sd = {}, hF = {}, hR = {} }
	local m, rho, mode, yaw = Sim.model(c), T.density, T.mode, math.rad(T.yaw)
	for k = 60, 350, 10 do
		local at = Store.platform(c, k / 3.6, rho, mode)
		local r = Aero.evalAero(m, { hF = at.hF, hR = at.hR, mode = mode, yaw = yaw })
		local q, u = 0.5 * rho * (k / 3.6) ^ 2 / 1000, Aero.aeroUncertainty(r)
		table.insert(o.v, k)
		table.insert(o.l, q * r.l)
		table.insert(o.d, q * r.d)
		table.insert(o.ld, r.ld)
		table.insert(o.bal, r.balance * 100)
		table.insert(o.hF, at.hF * 1000)
		table.insert(o.hR, at.hR * 1000)
		table.insert(o.sl, q * u.l)
		table.insert(o.sd, q * u.d)
		Assets.breathe()
	end
	sweeps[key] = o
	table.insert(sweepOrder, key)
	if #sweepOrder > 8 then
		sweeps[table.remove(sweepOrder, 1)] = nil
	end
	return o
end
local function speedSweep(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	local a, b = Store.active(), Store.other()
	head(body, "As the rear sinks, the floor chokes and the balance moves back.", L.cars(a, b))
	local cells = grid(body, 5, 30)
	later(body, p, function()
		return { sweep(a), if a.id == b.id then nil else sweep(b) }
	end, function(R)
		local A, B = R[1], R[2]
		for i, q in
			{
				{ "Downforce, kN", "l", "sl", 2 },
				{ "Drag, kN", "d", "sd", 2 },
				{ "Lift to drag", "ld", nil, 2 },
				{ "Front balance, %", "bal", nil, 1 },
			}
		do
			local series = {}
			if B then
				table.insert(series, { name = b.name, x = B.v, y = B[q[2]], color = OTHER, width = 1.3 })
			end
			table.insert(series, { name = a.name, x = A.v, y = A[q[2]], color = SER[1], width = 1.8 })
			chart(cells[i], q[1], {
				x = { label = "Speed, km/h", min = 60, max = 350 },
				y = if q[3] then { min = 0 } else {},
				series = series,
				legend = false,
				lines = { { x = S.tun.speed, read = true } },
				before = if q[3]
					then function(g, X, Y)
						local xs, ys = {}, {}
						for k, v in A.v do
							xs[k], ys[k] = X(v), Y(A[q[2]][k] + A[q[3]][k])
						end
						for k = #A.v, 1, -1 do
							table.insert(xs, X(A.v[k]))
							table.insert(ys, Y(A[q[2]][k] - A[q[3]][k]))
						end
						g:fill(xs, ys, SER[1], 0.18)
					end
					else nil,
				read = function(x)
					local k = math.clamp(math.round((x - 60) / 10) + 1, 1, #A.v)
					return `{A.v[k]} km/h: {fmt(A[q[2]][k], q[4])}{if B then `, against {fmt(B[q[2]][k], q[4])}` else ""}`
				end,
			})
		end
		local s = {
			{ name = "Rear", x = A.v, y = A.hR, color = SER[2], width = 1.8 },
			{ name = "Front", x = A.v, y = A.hF, color = SER[1], width = 1.8 },
		}
		if B then
			table.insert(s, 1, { x = B.v, y = B.hF, color = OTHER, width = 1.1 })
			table.insert(s, 1, { x = B.v, y = B.hR, color = OTHER, width = 1.1 })
		end
		chart(cells[5], "Ride height, mm", {
			x = { label = "Speed, km/h", min = 60, max = 350 },
			y = { min = 0 },
			series = s,
			lines = { { x = S.tun.speed, read = B == nil } },
			read = function(x)
				local k = math.clamp(math.round((x - 60) / 10) + 1, 1, #A.v)
				return `{A.v[k]} km/h: front {fmt(A.hF[k], 1)}, rear {fmt(A.hR[k], 1)}`
			end,
		})
	end)
end

-- ---- below: slices through the air ------------------------------------------------------------------------------------------
local PLANES = {
	{ "Behind the front wing", -0.55 },
	{ "Behind the front wheels", 0.55 },
	{ "Beside the sidepods", 1.7 },
	{ "Ahead of the rear wheels", 2.85 },
	{ "Behind the diffuser", 4.2 },
	{ "A metre behind the car", 5.5 },
}
local DEPTH = 2.4 -- above 1 keeps more of the colours for the strongest losses
local LOST = 1.8 -- loss passes 1 where slow air also sits in suction; the most behind any car is about 1.8
local arrows, chosen = true, 5
local function plane(parent, name, x, o)
	local on = S.tun.slice == "rear" and math.abs(S.tun.sliceAt - x) < 0.02
	new("TextLabel", {
		Text = name,
		TextSize = if o.large then 14 else 13,
		FontFace = F.head,
		TextColor3 = if on then C.scarlet else C.ink2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, if o.large then -72 else -10, 0, 20),
		Position = px(8, 1),
		Parent = parent,
	})
	local total = new("TextLabel", {
		Text = "",
		TextSize = 12.5,
		FontFace = F.num,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, -14, 0, 20),
		Position = px(6, 1),
		Parent = parent,
	})
	local area = new("TextButton", {
		Text = "",
		Size = UDim2.new(1, 0, 1, -21),
		Position = px(0, 21),
		ClipsDescendants = true,
		Parent = parent,
	})
	area.Activated:Connect(function()
		o.click()
	end)
	local canvas
	local scale, left, base -- pixels per metre and the place of the origin, for the pointer
	Hud.sized(area, function(W, H)
		if canvas then
			canvas:destroy()
			canvas = nil
		end
		if W < 60 or H < 50 or not Flow.ready() then
			return
		end
		local g = Canvas.new(area, W, H)
		canvas = g
		local Y, Z = 1.35, 1.35
		local k = math.min((W - 34) / (2 * Y), (H - 22) / Z)
		local ox, oy = W / 2 + 8, H - 17
		scale, left, base = k, ox, oy
		local lost, dx = 0, Flow.dx
		local fast, slow, low, side = 0, 9, 9, 0
		for j = 0, math.floor(Z / dx) - 1 do
			for i = 0, math.floor(2 * Y / dx) - 1 do
				local y, z = -Y + (i + 0.5) * dx, (j + 0.5) * dx
				local u, v, w, c = Flow.sample(x, y, z)
				if u and not Flow.solid(x, y, z) then
					lost += math.max(0, 1 - (c + u * u + v * v + w * w)) * dx * dx
					fast, slow, low = math.max(fast, u), math.min(slow, u), math.min(low, c)
					side = math.max(side, math.sqrt(v * v + w * w))
				end
			end
		end
		if o.facts then
			o.facts({ lost = lost, fast = fast, slow = slow, low = low, side = side })
		end
		total.Text = if o.large then `{fmt(lost, 2)} m²` else ""
		g:field(ox - Y * k, oy - Z * k, 2 * Y * k, Z * k, function(a, b)
			local y, z = (a - 0.5) * 2 * Y, (1 - b) * Z
			if Flow.solid(x, y, z) then
				return 70, 77, 85
			end
			local u, v, w, c = Flow.sample(x, y, z)
			if not u then
				return 13, 15, 18
			end
			local h = math.max(0, 1 - (c + u * u + v * v + w * w))
			local r, gg, bl = Canvas.seq(math.min(1, h / LOST) ^ DEPTH)
			local f = math.min(1, h * 2.4)
			return 13 + (r - 13) * f, 15 + (gg - 15) * f, 18 + (bl - 18) * f
		end)
		if arrows and o.large then
			local st = math.max(dx, 11 / k)
			for a = 0, math.floor(2 * Y / st) - 1 do
				for b = 0, math.floor(Z / st) - 1 do
					local y, z = -Y + (a + 0.5) * st, (b + 0.5) * st
					local u, v, w = Flow.sample(x, y, z)
					if u and not Flow.solid(x, y, z) then
						local s = math.sqrt(v * v + w * w)
						if s >= 0.02 then
							local l = math.min(st * 1.25 * k, 5 + s * 34)
							local ux, uz = v / s, w / s
							local x0, y0 = ox + y * k, oy - z * k
							local x1, y1 = x0 + ux * l, y0 - uz * l
							local alpha = math.min(0.95, 0.22 + s * 2.4)
							g:line(x0, y0, x1, y1, C.white, 1, alpha)
							g:fill(
								{ x1 + ux * 2, x1 - ux * 2.6 - uz * 2, x1 - ux * 2.6 + uz * 2 },
								{ y1 - uz * 2, y1 + uz * 2.6 - ux * 2, y1 + uz * 2.6 + ux * 2 },
								C.white,
								alpha
							)
						end
					end
				end
			end
		end
		for _, y in { -1, 0, 1 } do
			g:text(tostring(y), ox + y * k, oy + 9, "center", C.ink3, 12)
		end
		for _, z in { 0.5, 1 } do
			g:text(tostring(z), ox - Y * k - 5, oy - z * k, "right", C.ink3, 12)
		end
		g:flush()
	end)
	if o.large then
		local tag = new("TextLabel", {
			Text = "",
			TextSize = 13,
			FontFace = F.num,
			TextColor3 = C.ink,
			BackgroundColor3 = Color3.fromHex("#1e1e1d"),
			BackgroundTransparency = 0.1,
			AutomaticSize = Enum.AutomaticSize.XY,
			TextXAlignment = Enum.TextXAlignment.Left,
			Visible = false,
			ZIndex = 6,
			Parent = area,
		}, {
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 6),
				PaddingRight = UDim.new(0, 6),
				PaddingTop = UDim.new(0, 3),
				PaddingBottom = UDim.new(0, 3),
			}),
		})
		area.MouseMoved:Connect(function()
			if not scale then
				return
			end
			local at = UserInputService:GetMouseLocation() - GuiService:GetGuiInset() - area.AbsolutePosition
			local a, b = at.X / UI.scale, at.Y / UI.scale
			local y, z = (a - left) / scale, (base - b) / scale
			local u, v, w, c = Flow.sample(x, y, math.max(0, z))
			tag.Visible = u ~= nil and z >= 0 and math.abs(y) <= 1.35 and z <= 1.35
			if tag.Visible and u then
				local v0 = S.tun.speed
				tag.Text = if Flow.solid(x, y, z)
					then "inside the car"
					else `{fmt(u * v0, 0)} km/h back, {fmt(math.sqrt(v * v + w * w) * v0, 0)} km/h across\nCp {fmt(c, 2)}, pressure lost {fmt(
						math.max(0, 1 - (c + u * u + v * v + w * w)),
						2
					)}`
				tag.Position = px(if a > 170 then a - 186 else a + 14, math.max(0, b - 40))
			end
		end)
		area.MouseLeave:Connect(function()
			tag.Visible = false
		end)
	end
	area.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
			canvas = nil
		end
	end)
end
local function planes(body, p)
	p.on({ "flowVersion" }, p.rebuild)
	local was = `{S.tun.slice}{S.tun.sliceAt}`
	p.on({ "tun" }, function()
		local now = `{S.tun.slice}{S.tun.sliceAt}`
		if now ~= was and (S.tun.slice == "rear" or string.find(was, "^rear")) then
			was = now
			p.rebuild()
		end
	end)
	if not Flow.ready() then
		waiting(body, "Loading the stored airflow")
		return
	end
	local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 34), Position = px(10, 0), Parent = body })
	UI.list(bar, 9, true, nil, Enum.VerticalAlignment.Center)
	UI.seg(bar, { { true, "With arrows" }, { false, "Colour only" } }, arrows, function(v)
		arrows = v
		p.rebuild()
	end)
	local keys = {}
	for i = 0, 6 do
		keys[i + 1] =
			ColorSequenceKeypoint.new(i / 6, Color3.fromHex("#0d0f12"):Lerp(Canvas.color(Canvas.seq, (i / 6) ^ DEPTH), math.min(1, i / 6 * 2.4 * LOST)))
	end
	UI.text(bar, "Total pressure lost  0", { size = 13.5, wrap = false, color = C.ink2 })
	new(
		"Frame",
		{ BackgroundColor3 = C.white, Size = px(84, 6), LayoutOrder = UI.order(bar), Parent = bar },
		{ new("UIGradient", { Color = ColorSequence.new(keys) }) }
	)
	UI.text(bar, tostring(LOST), { size = 13.5, wrap = false, color = C.ink2 })
	UI.rest(bar, `Seen from behind, metres. {if UI.touch() then "Touch" else "Point at"} it to read the air.`)
	local room = new("Frame", { Size = UDim2.new(1, 0, 1, -34), Position = px(0, 34), Parent = body })
	-- one large slice, its figures, and the other five to choose from
	local wide, high = Stage.free() / UI.scale, body.AbsoluteSize.Y / UI.scale - 34
	local tight = wide < 520 -- the smallest phones
	local big = math.clamp((high - 43) * 2 + 34, 150, math.max(150, wide * (if tight then 0.36 else 0.42)))
	local beside = if tight then 158 else 196
	local first = new("Frame", { Size = UDim2.new(0, big, 1, 0), Parent = room })
	local facts = new("Frame", { Size = UDim2.new(0, beside, 1, 0), Position = px(big, 0), Parent = room })
	local rest = new("Frame", { Size = UDim2.new(1, -big - beside, 1, 0), Position = px(big + beside, 0), Parent = room })
	local q = PLANES[chosen]
	local placed = S.tun.slice == "rear" and math.abs(S.tun.sliceAt - q[2]) < 0.02
	local function place()
		put(if placed then { slice = "none", sliceAt = 0 } else { slice = "rear", sliceAt = q[2] })
	end
	plane(first, q[1], q[2], {
		large = true,
		click = place,
		facts = function(d)
			UI.clear(facts)
			local s = UI.section(UI.scroll(facts), nil, { gap = 4 })
			UI.kv(s, {
				{ "Pressure lost", `{fmt(d.lost, 2)} m²` },
				{ "Fastest air", `{fmt(d.fast * 100, 0)} %` },
				{ "Slowest air", `{fmt(d.slow * 100, 0)} %` },
				{ "Lowest Cp", fmt(d.low, 2) },
				{ "Most sideways", `{fmt(d.side * 100, 0)} %` },
			})
			UI.button(
				s,
				if tight then (if placed then "Take out" else "Place in tunnel") elseif placed then "Take out of the tunnel" else "Place in the tunnel",
				place,
				{ small = true }
			)
		end,
	})
	local function choose(i)
		chosen = i
		if placed then
			put({ sliceAt = PLANES[i][2] })
		else
			p.rebuild()
		end
	end
	if wide - big - 196 < 470 then -- too narrow for pictures
		local s = UI.section(UI.scroll(rest), nil, { gap = 3 })
		for i, r in PLANES do
			UI.button(s, r[1], function()
				choose(i)
			end, { small = true, on = i == chosen, width = "fill" })
		end
		return
	end
	local cells, n = grid(rest, 6, 0, 3), 0
	for i, r in PLANES do
		if i ~= chosen then
			n += 1
			plane(cells[n], r[1], r[2], {
				click = function()
					choose(i)
				end,
			})
		end
	end
end

-- ---- below: pressure --------------------------------------------------------------------------------------------------------
local function flipped(list)
	local o = table.create(#list)
	for i, v in list do
		o[i] = -v
	end
	return o
end
--- Suction is drawn upwards, as engineers do, so the values are turned over and the scale is written the right way.
local UPSIDE = {
	flip = true,
	format = function(v)
		return Chart.short(-v, 0.1)
	end,
}
local function pressure(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	local a, b = Store.active(), Store.other()
	head(body, "Mid semi-span and floor centreline, from the reduced-order model.", L.cars(a, b))
	local P, Q = point(a).r, point(b).r
	local same = a.id == b.id
	local cells = grid(body, 4, 30)
	for i, q in { { "Front wing Cp, suction upwards", P.fw, Q.fw }, { "Rear wing Cp, suction upwards", P.rw, Q.rw } } do
		local s = {}
		if not same then
			table.insert(s, { x = q[3].cp.x, y = flipped(q[3].cp.lo), color = OTHER, width = 1.3 })
		end
		table.insert(s, { name = "Suction side", x = q[2].cp.x, y = flipped(q[2].cp.lo), color = SER[1], width = 1.8 })
		table.insert(s, { name = "Pressure side", x = q[2].cp.x, y = flipped(q[2].cp.up), color = SER[2], width = 1.8 })
		chart(cells[i], q[1], { x = { label = "Share of chord", min = 0, max = 1 }, y = UPSIDE, series = s })
	end
	local s = {}
	if not same then
		table.insert(s, { name = b.name, x = Q.floor.x, y = flipped(Q.floor.cp), color = OTHER, width = 1.3 })
	end
	table.insert(s, { name = a.name, x = P.floor.x, y = flipped(P.floor.cp), color = SER[1], width = 1.8 })
	chart(cells[3], "Floor Cp, suction upwards", {
		x = { label = "Behind the front axle, m", min = 0.6, max = 3.7 },
		y = UPSIDE,
		series = s,
		legend = false,
		lines = { { x = 2.86, text = "diffuser" } },
	})
	chart(cells[4], "Front wing section lift coefficient", {
		x = { label = "From the centreline, m", min = 0 },
		series = {
			{ name = "Section load", x = P.fw.y, y = P.fw.cl, color = SER[1], width = 1.8 },
			{ name = "Stall limit", x = P.fw.y, y = P.fw.clmax, color = OTHER, width = 1.3 },
		},
	})
end

-- ---- below: ride height and yaw ---------------------------------------------------------------------------------------------
local RAKES = { 15, 25, 35 }
local function rideHeight(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	head(body, "Fixed attitudes, no springs. On the steep left side the floor chokes and the car can porpoise.")
	local cells = grid(body, 4, 30)
	local a = Store.active()
	local P = point(a)
	later(body, p, function()
		local m, mode = Sim.model(a), S.tun.mode
		local x, out, yaw = {}, {}, {}
		for i = 0, 20 do
			x[i + 1] = 5 + i * 2.25
		end
		for r, rake in RAKES do
			out[r] = {}
			for i, h in x do
				out[r][i] = Aero.evalAero(m, { hF = h / 1000, hR = (h + rake) / 1000, mode = mode })
			end
			Assets.breathe()
		end
		for i = 0, 12 do
			yaw[i + 1] = Aero.evalAero(m, { hF = P.hF, hR = P.hR, mode = mode, yaw = math.rad(i) })
		end
		return { x = x, out = out, yaw = yaw }
	end, function(R)
		local function column(list, fn)
			local o = {}
			for i, q in list do
				o[i] = fn(q)
			end
			return o
		end
		local axis = { label = "Front ride height, mm", min = 5, max = 50 }
		for i, q in
			{
				{
					"Downforce area by rake, m²",
					function(r)
						return r.l
					end,
					P.r.l,
				},
				{
					"Front balance by rake, %",
					function(r)
						return r.balance * 100
					end,
					P.r.balance * 100,
				},
			}
		do
			local s = {}
			for r, rake in RAKES do
				s[r] = { name = `{rake} mm`, x = R.x, y = column(R.out[r], q[2]), color = SER[r], width = 1.8 }
			end
			chart(cells[i], q[1], {
				x = axis,
				series = s,
				after = function(g, X, Y)
					g:dot(X(P.hF * 1000), Y(q[3]), 5.5, C.panel, 1)
					g:dot(X(P.hF * 1000), Y(q[3]), 4, C.white, 1)
					g:text("now", X(P.hF * 1000) + 9, Y(q[3]) - 7, "left", C.ink, 12.5)
				end,
			})
		end
		local s = {}
		for i, q in
			{
				{ "Front wing", "front_wing" },
				{ "Floor", "floor" },
				{ "Diffuser", "diffuser" },
				{ "Rear wing", "rear_wing" },
			}
		do
			s[i] = {
				name = q[1],
				x = R.x,
				y = column(R.out[2], function(r)
					return r.comp[q[2]].l
				end),
				color = SER[i],
				width = 1.8,
			}
		end
		chart(cells[3], "By part at 25 mm rake, m²", { x = axis, series = s })
		local deg, y0 = {}, R.yaw[1]
		for i = 0, 12 do
			deg[i + 1] = i
		end
		s = {}
		for i, q in { { "Downforce", "l" }, { "Drag", "d" }, { "Balance", "balance" } } do
			s[i] = {
				name = q[1],
				x = deg,
				y = column(R.yaw, function(r)
					return (r[q[2]] / y0[q[2]] - 1) * 100
				end),
				color = SER[i],
				width = 1.8,
			}
		end
		chart(cells[4], "Change with yaw, %", { x = { label = "Yaw, deg", min = 0, max = 12 }, series = s })
	end)
end

-- ---- below: response surface ------------------------------------------------------------------------------------------------
local PAIR = {
	wings = { "fwAngle", "rwAngle" },
	flaps = { "fwFlap", "rwFlap" },
	floor = { "floorSeal", "diffuserKick" },
}
local axes, height = "heights", "l"
local HEIGHT = {
	l = {
		"Downforce area, m²",
		function(r)
			return r.l
		end,
	},
	d = {
		"Drag area, m²",
		function(r)
			return r.d
		end,
	},
	ld = {
		"Lift to drag",
		function(r)
			return r.l / r.d
		end,
	},
	balance = {
		"Front balance, %",
		function(r)
			return r.balance * 100
		end,
	},
}
local function response(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	local bar = new("Frame", { Size = UDim2.new(1, -20, 0, 36), Position = px(10, 0), Parent = body })
	UI.list(bar, 9, true, nil, Enum.VerticalAlignment.Center)
	UI.seg(
		bar,
		{
			{ "heights", "Ride heights" },
			{ "wings", "Wing angles" },
			{ "flaps", "Flap trims" },
			{ "floor", "Seal and diffuser" },
		},
		axes,
		function(v)
			axes = v
			p.rebuild()
		end
	)
	UI.seg(bar, { { "l", "Downforce" }, { "d", "Drag" }, { "ld", "Lift to drag" }, { "balance", "Balance" } }, height, function(v)
		height = v
		p.rebuild()
	end)
	UI.prov(bar, "calculated")
	local room = new("Frame", { Size = UDim2.new(1, 0, 1, -36), Position = px(0, 36), Parent = body })
	local a = Store.active()
	local P = point(a)
	later(room, p, function()
		local mode = S.tun.mode
		local x, y, z = {}, {}, {}
		local value = HEIGHT[height][2]
		if axes == "heights" then
			for i = 0, 16 do
				x[i + 1], y[i + 1] = 8 + i * 2.625, 15 + i * 4.0625
			end
			local m = Sim.model(a)
			for j, R in y do
				z[j] = {}
				for i, f in x do
					z[j][i] = value(Aero.evalAero(m, { hF = f / 1000, hR = R / 1000, mode = mode }))
				end
				Assets.breathe()
			end
			return {
				x = x,
				y = y,
				z = z,
				xName = "Front height, mm",
				yName = "Rear height, mm",
				mark = { x = P.hF * 1000, y = P.hR * 1000 },
			}
		end
		local kx, ky = PAIR[axes][1], PAIR[axes][2]
		local X, Y = Params.PARAM[kx], Params.PARAM[ky]
		for i = 0, 10 do
			x[i + 1], y[i + 1] = X.min + (X.max - X.min) * i / 10, Y.min + (Y.max - Y.min) * i / 10
		end
		for j, v in y do
			z[j] = {}
			for i, u in x do
				local c = table.clone(a)
				c.setup = table.clone(a.setup)
				c.setup[kx], c.setup[ky] = u, v
				z[j][i] = value(Aero.evalAero(Aero.buildAero(c), { hF = P.hF, hR = P.hR, mode = mode }))
			end
			Assets.breathe()
		end
		return {
			x = x,
			y = y,
			z = z,
			xName = `{X.label}, {X.unit}`,
			yName = `{Y.label}, {Y.unit}`,
			mark = { x = a.setup[kx], y = a.setup[ky] },
		}
	end, function(d)
		d.zName = HEIGHT[height][1]
		d.mark.label = "this car"
		Surface.new(room, d)
	end)
end

-- ---- below: how parts act on each other -------------------------------------------------------------------------------------
--- Puts a colour behind one cell of a table: cyan below zero, red above.
local function tint(row, cols, k, t)
	local x, total = 0, 0
	for i, c in cols do
		total += c[2]
		if i < k then
			x += c[2]
		end
	end
	new("Frame", {
		BackgroundColor3 = Canvas.color(Canvas.div, 0.5 + 0.5 * math.clamp(t, -1, 1)),
		BackgroundTransparency = 0.45,
		Size = UDim2.new(cols[k][2] / total, -4, 1, -2),
		Position = UDim2.new(x / total, 4, 0, 0),
		ZIndex = 0,
		Parent = row,
	})
end
local quantity = "dl"
local function interactions(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	local T = S.tun
	local a = Store.active()
	local P = point(a)
	local items = Sim.interactions(a, P.hF, P.hR, T.mode, math.rad(T.yaw))
	local s = UI.section(body, "What one part does to another", { prov = "calculated" })
	UI.seg(s, { { "dl", "Downforce" }, { "dd", "Drag" }, { "dBal", "Balance" } }, quantity, function(v)
		quantity = v
		p.rebuild()
	end)
	local k, unit, places = P.q, "N", 0
	if quantity == "dBal" then
		k, unit, places = 100, "%", 2
	end
	local most, sum = 1e-6, 0
	for _, i in items do
		most = math.max(most, math.abs(i[quantity] * k))
		sum += i.dl
	end
	local to = { "floor", "diffuser", "cooling" }
	local cols = { { "Acting part", 1.4, true } }
	for _, c in to do
		table.insert(cols, { `on {string.lower(L.COMP_LABEL[c])}`, 1 })
	end
	local rows, at = {}, {}
	for r, from in { "front_wing", "wheels", "rear_wing", "sidepods" } do
		rows[r] = { L.COMP_LABEL[from] }
		for c, t in to do
			local text = ""
			for _, i in items do
				if i.from == from and i.to == t then
					text = `{signed(i[quantity] * k, places)} {unit}`
					table.insert(at, { r, c + 1, i[quantity] * k / most })
				end
			end
			rows[r][c + 1] = text
		end
	end
	local _, made = UI.table(s, cols, rows, { height = 27 })
	for _, q in at do
		tint(made[q[1]], cols, q[2], q[3])
	end
	UI.note(
		s,
		`Each cell is the load of the whole car with that interaction, minus the load without it. Together they change downforce by {signed(sum * P.q, 0)} N, so component loads measured alone would not add up to the car.`
	)
	local e = UI.section(body, "Why")
	for _, i in items do
		UI.text(e, `{i.text}. <font color="#8d949c">{signed(i.dl * P.q, 0)} N</font>`, { rich = true, color = C.ink2, size = 14.5 })
	end
end

-- ---- below: components and settings -----------------------------------------------------------------------------------------
local SENS = { "fwAngle", "fwFlap", "rwAngle", "rwFlap", "floorSeal", "diffuserKick", "rhF", "rhR", "cooling" }
local function shares(body, p)
	watch(p, function()
		return hashes() .. air()
	end)
	local T = S.tun
	head(body, `Where the loads come from at {fmt(T.speed, 0)} km/h, and what one step of each setting changes.`)
	local a = Store.active()
	local P = point(a)
	local cells = {}
	for i, q in { { 0, 0.26 }, { 0.26, 0.26 }, { 0.52, 0.48 } } do
		cells[i] = new("Frame", {
			Size = UDim2.new(q[2], -1, 1, -30),
			Position = UDim2.new(q[1], 0, 0, 30),
			Parent = body,
		})
	end
	local order = table.clone(COMPS)
	table.sort(order, function(x, y)
		return P.r.comp[x].d > P.r.comp[y].d
	end)
	for i, q in { { "l", "Downforce, N", SER[1] }, { "d", "Drag, N", SER[2] } } do
		local f = UI.scroll(cells[i])
		local s = UI.section(f, q[2], { gap = 3 })
		local lo, hi = 0, 1
		for _, c in order do
			local v = P.r.comp[c][q[1]] * P.q
			lo, hi = math.min(lo, v), math.max(hi, v)
		end
		for _, c in order do
			local v = P.r.comp[c][q[1]] * P.q
			local r = new("Frame", { Size = UDim2.new(1, 0, 0, 17), LayoutOrder = UI.order(s), Parent = s })
			new("TextLabel", {
				Text = L.COMP_LABEL[c],
				TextSize = 13.5,
				FontFace = F.text,
				TextColor3 = C.ink2,
				TextXAlignment = Enum.TextXAlignment.Right,
				Size = px(98, 17),
				Parent = r,
			})
			local bar = new("Frame", { Size = UDim2.new(1, -152, 1, 0), Position = px(106, 0), Parent = r })
			new("Frame", {
				BackgroundColor3 = q[3],
				Size = UDim2.new(math.max(0.004, math.abs(v) / (hi - lo)), 0, 0, 10),
				Position = UDim2.new((math.min(v, 0) - lo) / (hi - lo), 0, 0.5, -5),
				Parent = bar,
			})
			new("TextLabel", {
				Text = fmt(v, 0),
				TextSize = 13,
				FontFace = F.num,
				TextColor3 = C.ink,
				TextXAlignment = Enum.TextXAlignment.Left,
				Size = px(44, 17),
				Position = UDim2.new((math.max(v, 0) - lo) / (hi - lo), 5, 0, 0),
				Parent = bar,
			})
		end
	end
	later(cells[3], p, function()
		local out = {}
		for i, k in SENS do
			local d = Params.PARAM[k]
			local st = math.max(d.step, (d.max - d.min) / 20)
			local function f(v)
				local c = table.clone(a)
				c.setup = table.clone(a.setup)
				c.setup[k] = math.clamp(v, d.min, d.max)
				local at = Store.platform(c, T.speed / 3.6, T.density, T.mode)
				return Aero.evalAero(Sim.model(c), { hF = at.hF, hR = at.hR, mode = T.mode })
			end
			local now = a.setup[k]
			local x, y = f(now + st), f(now - st)
			local s = st / (math.min(d.max, now + st) - math.max(d.min, now - st))
			out[i] = {
				d,
				st,
				(x.lF - y.lF) * s * P.q,
				(x.lR - y.lR) * s * P.q,
				(x.d - y.d) * s * P.q,
				(x.balance - y.balance) * s * 100,
			}
			Assets.breathe()
		end
		return out
	end, function(out)
		local cols = {
			{ "One step more", 2.9, true },
			{ "Front, N", 0.95 },
			{ "Rear, N", 0.95 },
			{ "Drag, N", 0.95 },
			{ "Balance", 1.1 },
		}
		local rows, most = {}, { 1e-9, 1e-9, 1e-9, 1e-9 }
		for i, r in out do
			rows[i] = {
				`{r[1].label}  +{fmt(r[2], if r[2] < 1 then 2 else 1)} {r[1].unit}`,
				signed(r[3], 0),
				signed(r[4], 0),
				signed(r[5], 0),
				`{signed(r[6], 2)} %`,
			}
			for k = 1, 4 do
				most[k] = math.max(most[k], math.abs(r[k + 2]))
			end
		end
		local room = UI.scroll(cells[3])
		local _, made = UI.table(room, cols, rows)
		most[1] = math.max(most[1], most[2]) -- front and rear load share one scale
		most[2] = most[1]
		for i, r in out do
			for k = 1, 4 do
				tint(made[i], cols, k + 1, r[k + 2] / most[k])
			end
		end
	end)
end

App.add({
	id = "aero",
	short = "Tunnel",
	label = "Aerodynamics laboratory",
	about = "Wind tunnel, pressure and load analysis",
	leftWidth = 236,
	rightWidth = 330,
	bottomHeight = 268,
	left = { { title = "Tunnel", build = controls } },
	right = { { title = "Loads", build = loads }, { title = "Airflow", build = source } },
	bottom = {
		{ title = "Speed sweep", build = speedSweep, flush = true },
		{ title = "Air slices", least = 820, build = planes, flush = true },
		{ title = "Pressure", build = pressure, flush = true },
		{ title = "Ride height and yaw", build = rideHeight, flush = true },
		{ title = "Response surface", least = 720, build = response, flush = true },
		{ title = "Interactions", build = interactions },
		{ title = "Components and settings", least = 760, build = shares, flush = true },
	},
	enter = Tunnel.enter,
	leave = function()
		for _, f in stops do
			f()
		end
		table.clear(stops)
		Stage.onHover = nil
		Tunnel.leave()
	end,
	hud = hud,
	key = function(k)
		if k == Enum.KeyCode.Space then
			put({ running = not S.tun.running })
			return true
		end
		return false
	end,
})
return {}
