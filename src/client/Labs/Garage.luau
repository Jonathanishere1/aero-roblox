-- The engineering garage: look at the car, take it apart, change its parts and its setup, and compare it with another car.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Components = require(Shared.data.Components)
local Describe = require(Shared.data.Describe)
local Params = require(Shared.data.Params)
local Parts = require(Shared.data.Parts)
local Real = require(Shared.data.Real)
local Sources = require(Shared.data.Sources)
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Aero = require(Shared.engine.Aero)
local EMath = require(Shared.engine.Math)
local Client = script.Parent.Parent
local App = require(Client.App)
local Rig = require(Client.Rig)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local UI = require(Client.UI)
local L = require(script.Parent.Shared)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local PART, PARTS = Parts.PART, Parts.PARTS

local VIEWS = {
	hero = { Vector3.new(-4.7, 1.75, 3.9), Vector3.new(-0.1, 0.38, 0) },
	front = { Vector3.new(-7, 0.85, 0), Vector3.new(0, 0.45, 0) },
	side = { Vector3.new(0.1, 0.8, 7.4), Vector3.new(0.1, 0.45, 0) },
	rear = { Vector3.new(4.9, 1.9, 3.7), Vector3.new(0.2, 0.38, 0) },
	top = { Vector3.new(0, 8.2, 0.01), Vector3.new(0, 0, 0) },
	under = { Vector3.new(-3.2, -2.5, 2.9), Vector3.new(0.2, 0.1, 0) },
	compare = { Vector3.new(-7.2, 3.7, 6.8), Vector3.new(0, 0.1, 0) },
}
local Garage = { VIEWS = VIEWS }

-- ---- taking the car apart, the tour, and the quiz ---------------------------------------------------------------------------
local CARD = 306
local mode = { tour = false, locate = false, quiz = nil }
local cardHost, hoverLabel, spreadHost
local hintHost -- in the toolbar, so that nothing lies over the parts
local drawCard

local function cardShare()
	local fw = Stage.free()
	return math.clamp(CARD * UI.scale / fw, 0, 0.6)
end
local function spread()
	local quiz = mode.quiz ~= nil
	local k = if quiz then cardShare() else 0
	local at, pos = Rig.fitApart(Vector3.new(-6.35, 3.42, 7.7), k)
	Stage.look(pos, at, { fitted = true, max = 40, side = k })
end
local function lookAtPart(id)
	local p = PART[id]
	if mode.locate then
		local at = Rig.scene(p.at)
		local d = Vector3.new(p.from[1], p.from[3], -p.from[2]).Unit * math.max(4, p.dist * 2.4)
		Stage.look(Vector3.new(at.X + d.X, math.max(0.6, at.Y + d.Y), at.Z + d.Z), at, { side = cardShare() })
		return
	end
	local apart = S.explode > 0
	if apart then
		local k = cardShare()
		local at, pos = Rig.fitPart(id, 1, k)
		if at then
			Stage.look(pos, at, { fitted = true, side = k, max = 40 })
		end
		return
	end
	local at = Rig.scene(p.at)
	local n = math.sqrt(p.from[1] ^ 2 + p.from[2] ^ 2 + p.from[3] ^ 2)
	local k = p.dist * 1.25 / n
	Stage.look(Vector3.new(at.X + p.from[1] * k, at.Y + p.from[3] * k, at.Z - p.from[2] * k), at, { floor = not S.underfloor })
end
local function select(id, focus)
	if S.selected ~= (id or false) then
		Store.set({ selected = id or false, hover = false })
	end
	if id and focus ~= false then
		lookAtPart(id)
	elseif not id and S.explode > 0 then
		spread()
	end
end
Garage.select = select
local function setMode(patch)
	for k, v in { tour = false, locate = false } do
		mode[k] = v
	end
	mode.quiz = nil
	for k, v in patch do
		mode[k] = v
	end
	Rig.locate, Rig.quiz = mode.locate, mode.quiz ~= nil and not (mode.quiz.result or mode.quiz.over)
	Rig.show()
end
--- Lets go of the chosen part, and of the tour or the look at it on the car.
local function clear()
	setMode({})
	select(nil)
	drawCard()
end
--- True while the player is looking for a part, so that nothing on screen may name it.
local function asking()
	local q = mode.quiz
	return q ~= nil and not q.result and not q.over
end
--- Puts the comparison car next to this one, or takes it away.
local function sideBySide(on)
	if on then
		setMode({})
		Store.set({ compare = true, explode = 0, selected = false, underfloor = false })
	else
		Store.set({ compare = false, underfloor = false })
	end
	drawCard()
	local v = if on then VIEWS.compare else VIEWS.hero
	Stage.look(v[1], v[2], { long = true, near = 0.9 })
end
function Garage.takeApart(on)
	local go = if on ~= nil then on else not (S.explode > 0.5)
	setMode({})
	Store.set({
		selected = false,
		hover = false,
		explode = if go then 1 else 0,
		underfloor = false,
		xray = if go then false else S.xray,
		compare = if go then false else S.compare,
	})
	if go then
		spread()
	else
		Stage.look(VIEWS.hero[1], VIEWS.hero[2], { long = true, near = 0.9 })
	end
	drawCard()
end
local function index(id)
	for i, p in PARTS do
		if p.id == id then
			return i
		end
	end
	return 0
end
local function step(d)
	if mode.quiz then
		return
	end
	local i = index(S.selected)
	local n = if i == 0 then (if d > 0 then 1 else #PARTS) else (i - 1 + d) % #PARTS + 1
	select(PARTS[n].id)
end

local HARD = { brake_ducts = true, steering_arms = true, toe_links = true, control = true, camera = true }
local ROUNDS, TRIES = 8, 3
local function startQuiz()
	local r = EMath.rng(os.time())
	local pool, ids = {}, {}
	for _, p in PARTS do
		if not HARD[p.id] then
			table.insert(pool, p.id)
		end
	end
	while #ids < ROUNDS do
		table.insert(ids, table.remove(pool, r.int(#pool) + 1))
	end
	Store.set({ selected = false })
	setMode({ quiz = { ids = ids, i = 1, misses = 0, score = 0, result = nil, said = "", over = false } })
	spread()
	drawCard()
end
local function answer(id)
	local q = mode.quiz
	if not q or q.over or q.result or not id then
		return
	end
	if id == q.ids[q.i] then
		q.result = "right"
		q.score += if q.misses == 0 then 1 else 0
	else
		q.misses += 1
		if q.misses >= TRIES then
			q.result = "shown"
		else
			q.said = `That is the {string.lower(PART[id].label)}.`
		end
	end
	Rig.quiz = q.result == nil
	if q.result then
		select(q.ids[q.i])
	end
	drawCard()
end
local tourToken = 0
local function readTime(id)
	local _, words = string.gsub(`{PART[id].about} {PART[id].how}`, "%S+", "")
	return 3 + 0.26 * words
end
local function armTour()
	tourToken += 1
	local mine = tourToken
	if not mode.tour or not S.selected then
		return
	end
	local id = S.selected
	task.delay(readTime(id), function()
		if mine == tourToken and mode.tour and S.selected == id and S.lab == "garage" then
			local i = index(id)
			if i >= #PARTS then
				mode.tour = false
				drawCard()
			else
				select(PARTS[i + 1].id)
			end
		end
	end)
end

local function close(parent, fn)
	local x = new("TextButton", { Text = "", Size = px(30, 30), Position = UDim2.new(1, -30, 0, 0), ZIndex = 3, Parent = parent })
	for i = -1, 1, 2 do
		new("Frame", {
			BackgroundColor3 = C.ink2,
			Size = px(13, 1.5),
			Rotation = 45 * i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = x,
		})
	end
	x.Activated:Connect(fn)
end
function drawCard()
	if not cardHost or not cardHost.Parent then
		return
	end
	UI.clear(cardHost)
	UI.clear(hintHost)
	spreadHost.Visible = true
	local q = mode.quiz
	hintHost.Visible = S.explode > 0 and not q and not S.selected
	if S.explode == 0 then
		return
	end
	if not q and not S.selected then
		local r = hintHost
		UI.text(r, UI.words("Click any part to see what it is for"), { wrap = false, size = 14.5, color = C.ink2 })
		UI.button(r, "Start the tour", function()
			setMode({ tour = true })
			select(PARTS[1].id)
		end, { small = true })
		UI.button(r, "Quiz me", startQuiz, { small = true })
		return
	end
	local f = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#1e1e1d"),
		Size = px(CARD - 16, 60),
		Position = px(10, 52),
		Active = true,
		Parent = cardHost,
	})
	UI.stroke(f, C.line2)
	-- a long card scrolls in a low window, and its buttons at the bottom stay in reach
	local low = if q then 0 else 82
	local roll = UI.scroll(f, UDim2.new(1, 0, 1, -low))
	local b = new("Frame", { Size = px(CARD - 16, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = roll }) -- as wide with a scroll bar as without
	local function fit()
		local room = cardHost and math.floor(cardHost.AbsoluteSize.Y / UI.scale) - 60 or 0
		if room < 100 or not f.Parent then
			return
		end
		local tall = math.min(math.ceil(b.AbsoluteSize.Y / UI.scale) + low, room)
		if f.Size.Y.Offset ~= tall then
			f.Size = px(CARD - 16, tall)
		end
		spreadHost.Visible = tall < room - 58
	end
	b:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local refit = cardHost:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	f.Destroying:Connect(function()
		refit:Disconnect()
	end)
	task.defer(fit)
	UI.list(b, 7)
	UI.pad(b, 14, 11, 14, 13)
	local function done()
		setMode({})
		select(nil)
		drawCard()
	end
	if q then
		close(f, done)
		local p = PART[q.ids[q.i]]
		if q.over then
			UI.text(b, "Find the part", { size = 14, color = C.ink3 })
			UI.text(b, `{q.score} of {#q.ids}`, { size = 26, font = F.bold })
			UI.text(b, "found on the first click.", { color = C.ink2 })
			local r = UI.box(b, { row = true })
			UI.button(r, "Play again", startQuiz, { small = true, go = true })
			UI.button(r, "Done", done, { small = true })
		elseif q.result then
			UI.text(b, `Find the part, {q.i} of {#q.ids}`, { size = 14, color = C.ink3 })
			UI.text(b, p.label, { size = 23, font = F.bold })
			UI.text(
				b,
				if q.result == "right" then "Correct." else "This is the one.",
				{ color = if q.result == "right" then C.green else C.bad, font = F.head }
			)
			UI.text(b, p.about, { size = 16 })
			UI.text(b, p.how, { color = C.ink2 })
			UI.button(b, if q.i >= #q.ids then "See the score" else "Next question", function()
				if q.i >= #q.ids then
					q.over = true
				else
					q.i += 1
					q.misses, q.result, q.said = 0, nil, ""
				end
				Rig.quiz = not q.over
				select(nil)
				drawCard()
			end, { small = true, go = true })
		else
			UI.text(b, `Find the part, {q.i} of {#q.ids}`, { size = 14, color = C.ink3 })
			UI.text(b, UI.words("Click the part that does this"), { size = 16, font = F.head })
			UI.text(b, p.about, { size = 17 })
			if q.said ~= "" then
				local n = TRIES - q.misses
				UI.text(b, `{q.said} {n} {if n == 1 then "try" else "tries"} left.`, { color = C.bad })
			end
			UI.button(b, "Show me", function()
				q.result = "shown"
				Rig.quiz = false
				select(q.ids[q.i])
				drawCard()
			end, { small = true })
		end
		return
	end
	local p = PART[S.selected]
	close(f, done)
	UI.text(b, if mode.tour then `Tour, {string.lower(p.group)}` else p.group, { size = 14, color = C.ink3 })
	UI.text(b, p.label, { size = 23, font = F.bold })
	local r = p.category and Store.active().parts[p.category]
	if r then
		local t = UI.box(b, { row = true, gap = 7 })
		new("Frame", { BackgroundColor3 = L.accent(r.team), Size = px(9, 9), LayoutOrder = 1, Parent = t })
		UI.text(t, L.partTag(r.team, r.variant), { wrap = false, color = C.ink2 }).LayoutOrder = 2
	end
	UI.text(b, "What it is for", { size = 14, font = F.head, color = C.ink3 })
	UI.text(b, p.about, { size = 17 })
	UI.text(b, "How it works", { size = 14, font = F.head, color = C.ink3 })
	UI.text(b, p.how, { color = C.ink2 })
	local look = r and Real.seen(r.team, p.category)
	if look then
		UI.text(b, `On the real {Teams[r.team].chassis}`, { size = 14, font = F.head, color = C.ink3 })
		UI.text(b, look, { color = C.ink2 })
	end
	if p.rule then
		UI.note(b, `In the rules: {p.rule}. {Real.article(p)}`)
	end
	local tail = UI.box(f, { pad = { 14, 8, 14, 11 }, gap = 7 })
	tail.AnchorPoint, tail.Position = Vector2.new(0, 1), UDim2.fromScale(0, 1)
	local acts = UI.box(tail, { row = true })
	UI.button(acts, "See it on the car", function()
		setMode({ locate = not mode.locate })
		select(S.selected)
		lookAtPart(S.selected)
		drawCard()
	end, { small = true, on = mode.locate })
	UI.button(acts, if mode.tour then "Stop the tour" else "Tour from here", function()
		setMode({ tour = not mode.tour })
		lookAtPart(S.selected)
		drawCard()
	end, { small = true, on = mode.tour })
	if mode.tour then
		local t = new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -low), Parent = f })
		local i = new("Frame", { BackgroundColor3 = C.scarlet, Size = UDim2.fromScale(0, 1), Parent = t })
		UI.tween(i, readTime(p.id), { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Linear)
	end
	local foot = UI.box(tail, { row = true, gap = 9 })
	UI.button(foot, "Previous", function()
		step(-1)
	end, { small = true })
	UI.text(foot, `{index(p.id)} of {#PARTS}`, { wrap = false, color = C.ink3, size = 14 })
	UI.button(foot, "Next", function()
		step(1)
	end, { small = true })
	armTour()
end

-- ---- panels -----------------------------------------------------------------------------------------------------------------
local filter = ""
local function explorer(body, p)
	local top = UI.box(body, { pad = { 8, 8, 8, 6 } })
	local box = new("TextBox", {
		Text = filter,
		PlaceholderText = "Filter components",
		PlaceholderColor3 = C.ink3,
		ClearTextOnFocus = false,
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundColor3 = C.field,
		Size = UDim2.new(1, 0, 0, 27),
		Parent = top,
	})
	UI.pad(box, 8, 0)
	UI.round(box)
	local listing = UI.box(body, { gap = 0 })
	local rows = {}
	local function paint()
		for id, r in rows do
			local on, hot = S.selected == id, S.hover == id and not asking()
			r.BackgroundTransparency = if on or hot then 0 else 1
			r.BackgroundColor3 = if on then C.pick else C.raise
			r.Name_.TextColor3 = if on then C.white else C.ink
		end
	end
	local function draw()
		UI.clear(listing)
		rows = {}
		local cfg, group, any = Store.active(), nil, false
		local main = cfg.parts.engine_cover.team -- only parts from another team are pointed out
		for _, q in PARTS do
			if filter == "" or string.find(string.lower(q.label), string.lower(filter), 1, true) then
				any = true
				if q.group ~= group then
					group = q.group
					local h = UI.box(listing, { pad = { 14, 11, 8, 3 } })
					UI.text(h, group, { size = 13.5, color = C.ink3 })
				end
				local r = q.category and cfg.parts[q.category]
				local b = new("TextButton", { Text = "", Size = UDim2.new(1, 0, 0, 25), LayoutOrder = UI.order(listing), Parent = listing })
				local other = r and r.team ~= main
				new("TextLabel", {
					Name = "Name_",
					Text = q.label,
					TextSize = if other and #q.label > 24 then 13 else 15, -- beside the team's letters there is less room
					FontFace = F.text,
					TextColor3 = C.ink,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Size = UDim2.new(1, if other then -48 else -22, 1, 0),
					Position = px(14, 0),
					Parent = b,
				})
				if other then
					new("TextLabel", {
						Text = Teams[r.team].short,
						TextSize = 13,
						FontFace = F.text,
						TextColor3 = L.accent(r.team),
						TextXAlignment = Enum.TextXAlignment.Right,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Size = px(30, 25),
						Position = UDim2.new(1, -38, 0, 0),
						Parent = b,
					})
				end
				rows[q.id] = b
				b.Activated:Connect(function()
					if mode.quiz then
						setMode({})
					end
					if S.selected == q.id then
						clear()
					else
						select(q.id)
					end
				end)
				b.MouseEnter:Connect(function()
					if not asking() then
						Store.set({ hover = q.id })
					end
				end)
				b.MouseLeave:Connect(function()
					if S.hover == q.id then
						Store.set({ hover = false })
					end
				end)
			end
		end
		if not any then
			UI.note(UI.box(listing, { pad = { 12, 10 } }), "No component matches.")
		end
		paint()
	end
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if box.Text ~= filter then
			filter = box.Text
			draw()
		end
	end)
	p.on({ "configs", "activeId" }, draw)
	p.on({ "selected", "hover" }, paint)
	draw()
end

local FIRST = {
	nose = "nose",
	front_wing = "fw_main",
	front_suspension = "front_suspension",
	sidepods = "sidepods",
	engine_cover = "engine_cover",
	floor = "floor",
	diffuser = "diffuser",
	rear_wing = "rw_main",
	rear_suspension = "rear_suspension",
	power_unit = "engine",
	wheels = "wheels",
}
local function overview(body)
	local cfg = Store.active()
	local f = Store.figures(cfg)
	local s = UI.section(body, cfg.name)
	UI.text(
		s,
		if cfg.notes ~= "" then cfg.notes else UI.words("Click the car to take it apart, then click any part to see what it is for."),
		{ color = C.ink2 }
	)
	-- parts that are the same as the rest of the car are not listed one by one
	local main = cfg.parts.engine_cover.team
	local rows = {}
	for _, c in Types.CATEGORIES do
		local r = cfg.parts[c]
		if r.team == main and r.variant == "standard" then
			continue
		end
		table.insert(rows, {
			Describe.CATEGORY_LABEL[c],
			L.partTag(r.team, r.variant),
			if r.team == main then C.ink2 else L.accent(r.team),
			function()
				select(FIRST[c])
			end,
		})
	end
	local fitted = UI.section(body, "Fitted components")
	if #rows == 0 then
		UI.text(fitted, `Every part is the standard {Teams[main].name} one. Choose a part to swap it.`, { color = C.ink2 })
	else
		UI.kv(fitted, rows, { plain = true })
		if #rows < #Types.CATEGORIES then
			UI.note(fitted, `Everything else is standard {Teams[main].name}.`)
		end
	end
	rows = {}
	for i, c in Types.CATEGORIES do
		rows[i] = { Describe.CATEGORY_LABEL[c], string.format("%.1f", f.V.masses[c]) }
	end
	table.insert(rows, { "Cell, driver, gearbox, brakes, fluids", string.format("%.1f", Components.FIXED_MASS) })
	table.insert(rows, { "Ballast", string.format("%.1f", f.V.ballast) })
	table.insert(rows, { "Car without fuel, kg", string.format("%.1f", f.V.mass), C.white })
	local m = UI.section(body, "Mass", { prov = "estimated" })
	UI.kv(m, rows)
	UI.note(m, "The 768 kg minimum is published. The split between components is an AERO assumption.")
	local T = Teams[cfg.parts.engine_cover.team]
	UI.note(
		UI.section(body, "Livery"),
		`Bodywork is painted in the colours of the {T.name} {T.chassis} with partner names set in AERO fonts. No logo artwork is used, and AERO is not affiliated with any team or partner.`
	)
end
local function inspector(body, p)
	local id = S.selected
	if not id then
		overview(body)
		return
	end
	local cfg = Store.active()
	local f = Store.figures(cfg)
	local q = PART[id]
	local c = q.category
	local r = c and cfg.parts[c]
	local comps = if c then L.COMP_OF[c] or {} elseif id == "monocoque" or id == "halo" then { "chassis" } elseif q.group == "Corners" then { "wheels" } else {}
	local dyn = 0.5 * 1.2 * (250 / 3.6) ^ 2
	local s = UI.section(body, q.label, {
		right = function(x)
			UI.button(x, "Clear", clear, { small = true })
		end,
	})
	UI.text(s, q.about, { color = C.ink2 })
	if S.explode == 0 then
		UI.note(s, q.how)
	end
	if r then
		UI.text(s, `<font color="{Teams[r.team].accent}"><b>{L.partTag(r.team, r.variant)}</b></font>. {Describe.modelText(c, r)}`, { rich = true })
	else
		UI.note(s, "Shared by every build. It is not offered as a swap.")
	end
	local look = r and Real.seen(r.team, c)
	if look then
		UI.text(UI.section(body, `On the real {Teams[r.team].chassis}`, { prov = "observed" }), look, { color = C.ink2 })
	end
	if q.rule then
		local k = UI.section(body, "Name in the 2026 rules", { prov = "verified" })
		UI.text(k, q.rule, { color = C.ink2 })
		UI.note(k, Real.article(q))
	end
	if r then
		local k = UI.section(body, "Fit another", {
			prov = "procedural",
			right = function(x)
				UI.button(x, "Compare all", function()
					App.library = c
					App.open("library")
				end, { small = true })
			end,
		})
		L.partPicker(k, c)
	end
	if #comps > 0 or c then
		local l, d, sig, rows = 0, 0, 0, {}
		for _, k in comps do
			l += f.corner.comp[k].l
			d += f.corner.comp[k].d
			sig = math.max(sig, Aero.AERO_SIGMA[k])
		end
		if c then
			table.insert(rows, {
				if q.label == Describe.CATEGORY_LABEL[c] then "Mass" else `Mass, whole {string.lower(Describe.CATEGORY_LABEL[c])}`,
				string.format("%.1f kg", f.V.masses[c]),
			})
		end
		if #comps > 0 then
			table.insert(rows, { "Downforce", `{UI.num(l * dyn / 1000, 2)} kN` })
			table.insert(rows, { "Share of car downforce", `{UI.num(l / f.corner.l * 100, 1)} %` })
			table.insert(rows, { "Drag", string.format("%.0f N", math.max(0, d * dyn)) })
			table.insert(rows, { "Share of car drag", string.format("%.1f %%", math.max(0, d / f.corner.d * 100)) })
			table.insert(rows, { "Uncertainty, one sigma", string.format("±%.0f %%", sig * 100) })
		end
		local k = UI.section(body, "Contribution at 250 km/h", { prov = "calculated" })
		UI.kv(k, rows)
		if #comps > 0 then
			UI.note(k, "Loads depend on the rest of the car, so shares do not add up when parts change. The aerodynamics laboratory shows each interaction.")
		end
	end
	if r then
		local rows = {}
		for i, x in Describe.modelFacts(c, r.team) do
			rows[i] = { x[1], x[2] }
		end
		UI.kv(UI.section(body, "Model dimensions", { prov = "procedural" }), rows)
		local docs = Sources.DOCUMENTED[r.team] and Sources.DOCUMENTED[r.team][c]
		if docs and #docs > 0 then
			local k = UI.section(body, "Published about this part", { prov = "verified" })
			for _, x in docs do
				UI.text(k, x.t, { color = C.ink2 })
				UI.note(k, Sources.SOURCE[x.src] and Sources.SOURCE[x.src].publisher or "")
			end
		end
	end
	if L.PART_SETUP[id] then
		local k = UI.section(body, "Adjustment", { prov = "estimated", gap = 1 })
		for _, key in L.PART_SETUP[id] do
			L.setupSlider(k, p, key)
		end
	end
end

local function figures(body)
	local a, b = Store.active(), Store.other()
	local A, B = Store.figures(a), Store.figures(b)
	local x, y = S.a, S.b
	local same = a.id == b.id
	local function D(u, v)
		return if same or not u or not v then nil else u - v
	end
	UI.figures(body, {
		{ "Lap time", UI.lapText(x and x.time), nil, D(x and x.time, y and y.time), "down" },
		{ "Downforce area, corner", string.format("%.2f", A.corner.l), "m²", D(A.corner.l, B.corner.l), "up" },
		{ "Drag area, corner", string.format("%.3f", A.corner.d), "m²", D(A.corner.d, B.corner.d), "down" },
		{ "Drag area, straight", string.format("%.3f", A.straight.d), "m²", D(A.straight.d, B.straight.d), "down" },
		{ "Lift to drag", string.format("%.2f", A.corner.ld), nil, D(A.corner.ld, B.corner.ld), "up" },
		{
			"Front aero balance",
			string.format("%.1f", A.corner.balance * 100),
			"%",
			D(A.corner.balance * 100, B.corner.balance * 100),
		},
		{
			"Top speed",
			if x then string.format("%.0f", x.vMax * 3.6) else "--",
			"km/h",
			D(x and x.vMax * 3.6, y and y.vMax * 3.6),
			"up",
		},
		{
			"Coolant",
			if x then string.format("%.0f", x.coolant) else "--",
			"°C",
			D(x and x.coolant, y and y.coolant),
			"down",
		},
	}, 2, true)
	local s = UI.box(body, { pad = { 12, 7, 12, 8 }, gap = 3 })
	local bad = false
	for _, t in A.V.problems do
		bad = true
		UI.text(s, t, { color = C.amber })
	end
	if x and x.derate < 0.995 then
		bad = true
		UI.text(
			s,
			string.format("Coolant passes 118 °C, so engine power falls by %.1f %%. Open the cooling exits or fit a larger inlet.", (1 - x.derate) * 100),
			{ color = C.amber }
		)
	end
	if not bad then
		UI.text(s, "All parts fit together.", { color = C.ink2 })
	end
	if math.abs(A.corner.balance - 0.40) > 0.035 then
		local fwd = A.corner.balance > 0.4
		UI.text(
			s,
			`Aero balance is {if fwd then "forward" else "rearward"} of the usual 38 to 43 % range. Trim the {if fwd
				then "front flap down or the rear wing up"
				else "front flap up or the rear wing down"}.`,
			{ color = C.amber }
		)
	end
end
Garage.figures = figures

local function compare(body)
	local a, b = Store.active(), Store.other()
	local A, B = Store.figures(a), Store.figures(b)
	local x, y = S.a or {}, S.b or {}
	local top = UI.box(body, { pad = { 10, 8, 10, 8 } })
	L.comparePicker(top)
	local nan = 0 / 0
	local list = {
		{ "Lap time", x.time, y.time, 3, "down", true },
		{ "Downforce area, corner mode", A.corner.l, B.corner.l, 3, "up" },
		{ "Downforce area, straight mode", A.straight.l, B.straight.l, 3 },
		{ "Drag area, corner mode", A.corner.d, B.corner.d, 3, "down" },
		{ "Drag area, straight mode", A.straight.d, B.straight.d, 3, "down" },
		{ "Lift to drag", A.corner.ld, B.corner.ld, 2, "up" },
		{ "Front aero balance, %", A.corner.balance * 100, B.corner.balance * 100, 1 },
		{ "Front roll share, %", A.V.rollF * 100, B.V.rollF * 100, 1 },
		{ "Porpoising index", A.V.heave, B.V.heave, 3, "down" },
		{ "Mass, kg", A.V.mass, B.V.mass, 1, "down" },
		{ "Top speed, km/h", (x.vMax or nan) * 3.6, (y.vMax or nan) * 3.6, 1, "up" },
		{ "Slowest corner, km/h", (x.vMin or nan) * 3.6, (y.vMin or nan) * 3.6, 1, "up" },
		{ "Tyre wear per lap, %", (x.wearLap or nan) * 100, (y.wearLap or nan) * 100, 2, "down" },
	}
	local rows = {}
	local function n(v, k, lap)
		return if not v or v ~= v then "--" elseif lap then UI.lapText(v) else UI.num(v, k)
	end
	for _, q in list do
		local d = (q[2] or nan) - (q[3] or nan)
		table.insert(rows, {
			q[1],
			n(q[2], q[4], q[6]),
			n(q[3], q[4], q[6]),
			{
				if d == d then UI.signed(d, q[4]) else "--",
				if math.abs(d) < 1e-6 or not q[5] or d ~= d then C.ink3 elseif (d > 0) == (q[5] == "up") then C.green else C.bad,
			},
		})
	end
	local diff = Config.diffConfigs(a, b)
	for _, c in diff.parts do
		table.insert(rows, {
			Describe.CATEGORY_LABEL[c],
			L.partTag(a.parts[c].team, a.parts[c].variant),
			L.partTag(b.parts[c].team, b.parts[c].variant),
			{ "part", C.ink3 },
		})
	end
	for _, k in diff.setup do
		local d = Params.PARAM[k]
		table.insert(rows, {
			d.label,
			UI.num(a.setup[k], 2),
			UI.num(b.setup[k], 2),
			`{UI.signed(a.setup[k] - b.setup[k], 2)} {d.unit}`,
		})
	end
	UI.table(body, { { "Result", 5, true }, { a.name, 3 }, { b.name, 3 }, { "Difference", 3 } }, rows)
	if #diff.parts == 0 and #diff.setup == 0 then
		UI.note(UI.box(body, { pad = { 12, 8 } }), "These two cars are identical. Change a component or pick another comparison car.")
	end
end

-- ---- over the view ----------------------------------------------------------------------------------------------------------
local function hud(view)
	local bar = UI.strip(view, 7)
	local apart, buttons
	apart = UI.button(bar, "Take apart", function()
		Garage.takeApart()
	end, { small = true })
	UI.select(bar, { { "hero", "Three-quarter" }, { "front", "Front" }, { "side", "Side" }, { "rear", "Rear" }, { "top", "Top" } }, nil, function(k)
		if S.underfloor then
			Store.set({ underfloor = false })
		end
		Stage.look(VIEWS[k][1], VIEWS[k][2], { long = k ~= "front", near = 0.9 })
	end, { menu = true, placeholder = "View", width = 76, listWidth = 140 })
	buttons = {}
	local function toggle(key, label, tip, fn)
		buttons[key] = UI.button(bar, label, function()
			if fn then
				fn(not S[key])
			else
				Store.set({ [key] = not S[key] })
			end
		end, { small = true, quiet = true, on = S[key] })
		UI.tip(buttons[key].gui, tip)
	end
	toggle("underfloor", "Underfloor", "Look at the car from below", function(on)
		Store.set({ underfloor = on })
		local v = if on then VIEWS.under else VIEWS.hero
		Stage.look(v[1], v[2], { floor = not on, long = true, near = 0.9 })
	end)
	toggle("xray", "X-ray", "See through the bodywork")
	toggle("bounce", "Suspension", "Move the car on its springs")
	toggle("compare", "Side by side", "Show the comparison car next to this one", sideBySide)
	local aero = UI.select(
		bar,
		{ { "n", "Corner mode" }, { "s", "Straight mode" }, { "c", "Opening and closing" } },
		if S.autoActive then "c" elseif S.active > 0.5 then "s" else "n",
		function(k)
			Store.set({ autoActive = k == "c", active = if k == "s" then 1 else 0 })
		end,
		{ prefix = "Wings: ", width = 186 }
	)
	UI.tip(aero.gui, "The front and rear flaps flatten on straights and lift for corners")

	hintHost = UI.box(bar, { row = true, gap = 9, auto = Enum.AutomaticSize.XY, size = px(0, 0) })
	hintHost.Visible = false

	local foot = new("Frame", {
		Size = UDim2.new(1, -20, 0, 0),
		Position = UDim2.new(0, 10, 1, -10),
		AnchorPoint = Vector2.new(0, 1),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = view,
	})
	UI.list(foot, 8, true, nil, Enum.VerticalAlignment.Bottom)
	local spreadTag = L.tag(foot, { at = UDim2.new(), width = 206, padY = 3 })
	spreadHost = spreadTag
	local sl = UI.slider(spreadTag, {
		label = "Spread of the parts",
		min = 0,
		max = 100,
		unit = "%",
		value = S.explode * 100,
		onChange = function(v)
			Store.set({
				explode = v / 100,
				compare = if v > 0 then false else S.compare,
				underfloor = if v > 0 then false else S.underfloor,
			})
			if v == 0 then
				setMode({})
			end
			drawCard()
		end,
		-- the parts leave the picture unless the camera steps back with them
		onDone = function()
			if S.explode > 0 and not S.selected then
				spread()
			end
		end,
	})
	local name = L.tag(foot, { at = UDim2.new() })
	name:SetAttribute("Loose", true)
	local nameText = UI.text(name, "", { wrap = false, rich = true })
	cardHost = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = view })
	hoverLabel = new("TextLabel", {
		Text = "",
		TextSize = 15,
		FontFace = F.head,
		TextColor3 = C.ink,
		BackgroundColor3 = Color3.fromHex("#1e1e1d"),
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		ZIndex = 20,
		Parent = view,
	})
	UI.pad(hoverLabel, 7, 3)
	UI.stroke(hoverLabel, C.line2)
	local function paint()
		apart:set({ text = if S.explode > 0.5 then "Put back together" else "Take apart", on = S.explode > 0.5 })
		for k, b in buttons do
			b:set({ on = S[k] })
		end
		sl:set(S.explode * 100)
		local id = not asking() and (S.hover or S.selected)
		name.Visible = (id and not (S.explode > 0 and S.selected)) or S.compare
		if S.compare then
			nameText.Text = `<b>{UI.plain(Store.active().name)}</b> near side. Far side: {UI.plain(Store.other().name)}`
		elseif id then
			local c = PART[id].category
			local r = c and Store.active().parts[c]
			nameText.Text = `<b>{PART[id].label}</b>  {if r then L.partTag(r.team, r.variant) else "Shared part"}`
		end
	end
	local stops = {
		Store.on({
			"explode",
			"underfloor",
			"xray",
			"bounce",
			"compare",
			"hover",
			"selected",
			"activeId",
			"compareId",
			"configs",
		}, paint),
		Store.on({ "selected" }, drawCard),
		Store.on({ "underfloor" }, function()
			Rig.floor(not S.underfloor)
		end),
	}
	Garage.stop = function()
		for _, f in stops do
			f()
		end
	end
	paint()
	drawCard()
end

App.add({
	id = "garage",
	short = "Garage",
	label = "Engineering garage",
	about = "Inspect, take apart and rebuild the car",
	leftWidth = 214,
	rightWidth = 330,
	bottomHeight = 192,
	left = { { title = "Components", build = explorer } },
	right = {
		{ title = "Inspector", build = inspector, keys = { "selected", "activeId", "configs" } },
		{ title = "Setup", build = L.setupPanel() },
	},
	bottom = {
		{ title = "Performance", build = figures, keys = { "a", "configs", "activeId", "compareId" } },
		{ title = "Compare", build = compare, keys = { "a", "configs", "activeId", "compareId" } },
	},
	enter = function()
		Rig.enter({ click = true })
		if S.explode > 0 then
			spread()
		else
			local v = if S.compare then VIEWS.compare elseif S.underfloor then VIEWS.under else VIEWS.hero
			Stage.look(v[1], v[2], { now = true, long = true, near = 0.9, floor = not S.underfloor })
		end
		Rig.floor(not S.underfloor)
		Stage.onClick = function(ray)
			local id = Rig.pick(ray)
			if mode.locate then
				setMode({})
				select(S.selected)
				drawCard()
			elseif mode.quiz then
				answer(id)
			elseif S.explode > 0 then
				local toured = mode.tour
				mode.tour = false
				select(id)
				if toured then
					drawCard() -- the same part may be clicked, and its card still says that a tour is running
				end
			elseif id and not S.xray and not S.compare then
				Garage.takeApart(true)
			else
				select(id, false)
			end
		end
		Stage.onHover = function(ray, at)
			local id = ray and Rig.pick(ray) or false
			if id ~= S.hover then
				Store.set({ hover = id })
			end
			if hoverLabel and hoverLabel.Parent then
				hoverLabel.Visible = id and not mode.quiz and not (S.explode > 0 and id == S.selected) or false
				if hoverLabel.Visible then
					hoverLabel.Text = if S.explode > 0 or S.xray or S.compare then PART[id].label else UI.words("Click to take the car apart")
					local v = Stage.view
					hoverLabel.Position = px((at.X - v.x0) / UI.scale + 14, (at.Y - v.y0) / UI.scale - 26)
				end
			end
		end
	end,
	leave = function()
		setMode({})
		if Garage.stop then
			Garage.stop()
		end
		cardHost, hoverLabel, hintHost = nil, nil, nil
		Rig.leave()
	end,
	hud = hud,
	resized = function()
		if S.explode > 0 and Rig.car() and not Rig.isLoading() then
			if S.selected then
				lookAtPart(S.selected)
			else
				spread()
			end
		end
	end,
	key = function(k)
		if k == Enum.KeyCode.E then
			Garage.takeApart()
		elseif k == Enum.KeyCode.Right then
			step(1)
		elseif k == Enum.KeyCode.Left then
			step(-1)
		elseif k == Enum.KeyCode.X then
			Store.set({ xray = not S.xray })
		elseif k == Enum.KeyCode.K then
			sideBySide(not S.compare)
		elseif k == Enum.KeyCode.Backspace and S.selected and not mode.quiz then
			clear()
		end
	end,
})
return Garage
