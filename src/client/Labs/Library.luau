-- The part library: every team's version of each part, alone or on the car, with what each would change.
-- Counterpart of aero/src/labs/library.tsx and three/LibraryScene.tsx.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local Components = require(Shared.data.Components)
local Config = require(Shared.data.Config)
local Describe = require(Shared.data.Describe)
local Parts = require(Shared.data.Parts)
local Real = require(Shared.data.Real)
local Sources = require(Shared.data.Sources)
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Variants = require(Shared.data.Variants)
local Aero = require(Shared.engine.Aero)
local Client = script.Parent.Parent
local App = require(Client.App)
local Chart = require(Client.Chart)
local L = require(script.Parent.Shared)
local Rig = require(Client.Rig)
local Sim = require(Client.Sim)
local Stage = require(Client.Stage)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local LABEL = Describe.CATEGORY_LABEL

-- the part on show. other: a second one beside it
S.lib = { cat = "front_wing", ref = { team = "mclaren", variant = "standard" }, onCar = false, other = false }
S.libDone = 0
local function put(patch)
	local n = table.clone(S.lib)
	for k, v in patch do
		n[k] = v
	end
	if not Variants.HAS_VARIANTS(n.cat) and n.ref.variant ~= "standard" then
		n.ref = { team = n.ref.team, variant = "standard" }
	end
	Store.set({ lib = n })
end
local function same(a, b)
	return a.team == b.team and a.variant == b.variant
end
local function withPart(c, cat, ref)
	local n = table.clone(c)
	n.parts = table.clone(c.parts)
	n.parts[cat] = ref
	return n
end

-- ---- every team and specification of one category, each simulated on the active car -----------------------------------------
local memo, order, token = {}, {}, 0
local function refsOf(cat)
	local out = {}
	for _, t in Types.TEAM_IDS do
		if Variants.HAS_VARIANTS(cat) then
			for _, v in Types.VARIANTS do
				table.insert(out, { team = t, variant = v })
			end
		else
			table.insert(out, { team = t, variant = "standard" })
		end
	end
	return out
end
local function laps(cat, refs)
	local car = Store.active()
	local key = table.concat({ Config.configHash(car), cat, S.circuit, S.compound }, "|")
	local e = memo[key]
	if e then
		return e
	end
	token += 1
	local mine = token
	e = { m = {}, done = 0, n = #refs + 1 }
	memo[key] = e
	table.insert(order, key)
	if #order > 30 then
		memo[table.remove(order, 1)] = nil
	end
	local circuit, compound = S.circuit, S.compound
	task.spawn(function()
		-- the standard parts first, since the table opens on them
		local list = {}
		for i, r in refs do
			if r.variant == "standard" then
				table.insert(list, i)
			end
		end
		for i, r in refs do
			if r.variant ~= "standard" then
				table.insert(list, i)
			end
		end
		table.insert(list, 1, 0)
		for k, i in list do
			while S.busy or App.driving do
				task.wait(0.1)
			end
			if mine ~= token or S.lab ~= "library" and e.done > 0 then
				-- a newer question has replaced this one
				memo[key] = nil
				return
			end
			local ok, r = pcall(Sim.candidate, if i == 0 then car else withPart(car, cat, refs[i]), { circuit }, compound, 5, false)
			if not ok then
				warn("AERO library:", r)
				UI.toast("The library comparison failed.", true)
				return
			end
			e.m[i] = r
			e.done = k
			if k == e.n or k % 6 == 0 then
				Store.set({ libDone = S.libDone + 1 })
			end
			task.wait()
		end
	end)
	return e
end
local rowsKey, rowsNow
local function rowsOf(cat)
	local car = Store.active()
	local refs = refsOf(cat)
	local e = laps(cat, refs)
	local key = `{Config.configHash(car)}|{cat}|{S.circuit}|{S.compound}|{e.done}`
	if rowsKey == key then
		return rowsNow, e
	end
	local p = Store.platform(car, 250 / 3.6)
	local at = { hF = p.hF, hR = p.hR }
	local flat = { hF = p.hF, hR = p.hR, mode = 1 }
	local base = Sim.model(car)
	local b, bs = Aero.evalAero(base, at), Aero.evalAero(base, flat)
	local mass = Components.componentMass(cat, car.parts[cat].team, car.parts[cat].variant)
	local rows = {}
	for i, ref in refs do
		local m = Aero.buildAero(withPart(car, cat, ref))
		local a, s = Aero.evalAero(m, at), Aero.evalAero(m, flat)
		local q, q0 = e.m[i], e.m[0]
		rows[i] = {
			ref = ref,
			dl = a.l - b.l,
			dd = a.d - b.d,
			ds = s.d - bs.d,
			db = a.balance - b.balance,
			dm = Components.componentMass(cat, ref.team, ref.variant) - mass,
			cool = (a.cooling.massAt(60, 1.2) / b.cooling.massAt(60, 1.2) - 1) * 100,
			lap = if q and q0 then q.lap[1] - q0.lap[1] else nil,
			wear = if q and q0 then (q.wear - q0.wear) * 100 else 0,
		}
	end
	rowsKey, rowsNow = key, rows
	return rows, e
end

-- ---- the parts in the studio ------------------------------------------------------------------------------------------------
-- where to look from, for each category
local FROM = {
	nose = Vector3.new(-1, 0.5, 0.9),
	front_wing = Vector3.new(-1, 0.62, 0.8),
	sidepods = Vector3.new(-0.6, 0.5, 1),
	engine_cover = Vector3.new(-0.5, 0.55, 1),
	floor = Vector3.new(-0.8, 0.85, 1),
	diffuser = Vector3.new(1, -0.18, 0.7),
	rear_wing = Vector3.new(1, 0.35, 0.9),
	front_suspension = Vector3.new(-0.8, 0.5, 1),
	rear_suspension = Vector3.new(0.9, 0.6, 1),
	power_unit = Vector3.new(-0.5, 0.75, 1),
	wheels = Vector3.new(-0.6, 0.35, 1),
}
local spots, seen = { Vector3.zero, Vector3.zero }, ""
local function onlyOf(cat)
	local o = {}
	for _, p in Parts.PARTS do
		if p.category == cat then
			o[p.id] = true
		end
	end
	return o
end
local function settle()
	-- called when the models are there: stand them side by side and look at them
	local lib = S.lib
	local pair = not lib.onCar and lib.other
	local lo, hi = Rig.bounds(1)
	if not lo or lo.X > hi.X then
		return
	end
	local c, s = (lo + hi) / 2, hi - lo
	local gap = if pair then s.Z + 0.35 else 0
	local low = if lib.onCar or lib.cat == "diffuser" then 0 else math.max(0, 0.02 - lo.Y)
	spots[1] = if lib.onCar then Vector3.new(-Rig.CX, 0, 0) else Vector3.new(-c.X, low, gap / 2 - c.Z)
	if pair then
		local l2, h2 = Rig.bounds(2)
		if l2 and l2.X <= h2.X then
			local c2 = (l2 + h2) / 2
			spots[2] = Vector3.new(-c2.X, low, -gap / 2 - c2.Z)
		end
	end
	local key = `{lib.cat}{lib.onCar}{pair ~= false}`
	if key ~= seen then
		local first = seen == ""
		seen = key
		local R = math.max(0.35, math.sqrt(s.X ^ 2 + s.Y ^ 2 + (s.Z + gap) ^ 2) / 2)
		local f = (FROM[lib.cat] or Vector3.new(-1, 0.6, 1)).Unit * R * (if lib.onCar then 3.1 else 2.85)
		local at = if lib.onCar then Vector3.new(0, 0.4, 0) else Vector3.new(0, c.Y + low, 0)
		Rig.floor(lib.cat ~= "diffuser" or lib.onCar)
		Stage.look(at + f, at, { min = 0.3, floor = false, now = first })
	end
end
local function scene()
	local lib, car = S.lib, Store.active()
	Rig.beside = if lib.other then withPart(car, lib.cat, lib.other) else nil
	Rig.set({
		only = if lib.onCar then nil else onlyOf(lib.cat),
		force = {
			explode = 0,
			xray = false,
			underfloor = false,
			bounce = false,
			compare = not lib.onCar and lib.other ~= false,
			active = 0,
			autoActive = false,
		},
	})
	if lib.onCar then
		Rig.only = nil
	end
	Rig.setCar(withPart(car, lib.cat, lib.ref))
end

-- ---- panels -----------------------------------------------------------------------------------------------------------------
local function categories(body)
	local car = Store.active()
	for _, c in Types.CATEGORIES do
		local on = c == S.lib.cat
		local b = new("TextButton", {
			Text = "",
			BackgroundColor3 = C.lift,
			BackgroundTransparency = if on then 0 else 1,
			Size = UDim2.new(1, 0, 0, 32),
			LayoutOrder = UI.order(body),
			Parent = body,
		})
		new("TextLabel", {
			Text = LABEL[c],
			TextSize = 15,
			FontFace = if on then F.head else F.text,
			TextColor3 = if on then C.white else C.ink,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -20, 1, 0),
			Position = px(14, 0),
			Parent = b,
		})
		local team = car.parts[c].team
		new("TextLabel", {
			-- only a part from another team is pointed out
			Text = if team == car.parts.engine_cover.team then "" else Teams[team].short,
			TextSize = 13,
			FontFace = F.text,
			TextColor3 = C.ink3,
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(1, -10, 1, 0),
			Parent = b,
		})
		UI.hover(b, function(v)
			b.BackgroundTransparency = if on then 0 elseif v then 0.5 else 1
		end)
		b.Activated:Connect(function()
			put({ cat = c, other = if S.lib.other then car.parts[c] else false })
		end)
	end
	UI.note(
		UI.box(body, { pad = { 11, 10 } }),
		`{#Types.CATEGORIES * 11} team components. Those with specifications add {#Types.VARIANTS - 1} more each. The survival cell, halo, driver, radiators, gearbox and brakes are shared.`
	)
end

local filter, sortBy = "standard", "team"
local function tone(x, up, e)
	return if math.abs(x) < (e or 5e-4) then C.ink3 elseif (x > 0) == up then C.green else C.bad
end
local function matrix(body, p)
	local lib = S.lib
	local cat, car = lib.cat, Store.active()
	local rows, e = rowsOf(cat)
	local has = Variants.HAS_VARIANTS(cat)
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 38), Position = px(8, 1), Parent = body })
	UI.list(bar, 8, true)
	if has then
		local o = {}
		for i, v in Types.VARIANTS do
			o[i] = { v, Variants.VARIANT_LABEL[v] }
		end
		table.insert(o, { "all", "All" })
		local function pick(v)
			filter = v
			p.rebuild()
		end
		-- six buttons and the sorting menu do not fit side by side in a small window
		if L.wide() < 640 then
			UI.select(bar, o, filter, pick, { width = 170 })
		else
			UI.seg(bar, o, filter, pick)
		end
	end
	UI.select(
		bar,
		{
			{ "team", "Sort by team" },
			{ "lap", "Sort by lap time" },
			{ "dl", "Sort by downforce" },
			{ "ds", "Sort by straight-line drag" },
		},
		sortBy,
		function(v)
			sortBy = v
			p.rebuild()
		end,
		{ width = 200 }
	)
	local line = new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 2), Position = px(0, 39), Parent = body })
	if e.done < e.n then
		new("Frame", { BackgroundColor3 = C.cyan, Size = UDim2.fromScale(e.done / e.n, 1), Parent = line })
	end
	local list = {}
	for _, r in rows do
		if not has or filter == "all" or r.ref.variant == filter then
			table.insert(list, r)
		end
	end
	if sortBy ~= "team" then
		local place = {}
		for i, r in list do
			place[r] = i
		end
		table.sort(list, function(a, b)
			local x, y
			if sortBy == "dl" then
				x, y = b.dl, a.dl
			elseif sortBy == "ds" then
				x, y = a.ds, b.ds
			else
				x, y = a.lap or 9, b.lap or 9
			end
			if x == y then
				return place[a] < place[b]
			end
			return x < y
		end)
	end
	local cells = {}
	for i, r in list do
		cells[i] = {
			`      {L.partTag(r.ref.team, r.ref.variant)}{if same(car.parts[cat], r.ref) then "  (fitted)" else ""}`,
			if r.lap then { UI.signed(r.lap, 3), tone(r.lap, false, 0.003) } else { "...", C.ink3 },
			{ UI.signed(r.dl, 3), tone(r.dl, true) },
			{ UI.signed(r.dd, 3), tone(r.dd, false) },
			{ UI.signed(r.ds, 3), tone(r.ds, false) },
			`{UI.signed(r.db * 100, 1)} %`,
			{ `{UI.signed(r.cool, 1)} %`, tone(r.cool, true, 0.05) },
			{ UI.signed(r.dm, 1), tone(r.dm, false, 0.05) },
		}
	end
	local room = UI.scroll(body, UDim2.new(1, 0, 1, -66), px(0, 41))
	local tight = L.wide() < 760
	local _, made = UI.table(
		room,
		{
			{ `{LABEL[cat]} from`, 3.4, true },
			{ "Lap, s", 1.3 },
			{ if tight then "Down" else "Downforce", 1.5 },
			{ "Drag, corner", 1.6 },
			{ "Drag, straight", 1.7 },
			{ "Balance", 1.3 },
			{ "Cooling air", 1.5 },
			{ "Mass, kg", 1.2 },
		},
		cells,
		{
			tall = tight, -- the headings take two lines in a small window
			onClick = function(i)
				put({ ref = list[i].ref })
			end,
		}
	)
	for i, r in made do
		new("Frame", {
			BackgroundColor3 = Color3.fromHex(Teams[list[i].ref.team].body),
			Size = px(9, 9),
			Position = UDim2.new(0, 9, 0.5, -5),
			Parent = r,
		})
		if same(lib.ref, list[i].ref) then
			r:SetAttribute("On", true)
			r.BackgroundTransparency = 0
		end
	end
	new("TextLabel", {
		Text = `Change from fitting each part to {car.name}, at {Circuits.CIRCUIT[S.circuit].venue}. Areas in m².`,
		TextSize = 13,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.new(0, 10, 1, -23),
		Parent = body,
	})
end

local function compat(n, cat, ref, car)
	local o = {}
	for _, t in Sim.vehicle(n).problems do
		table.insert(o, { false, t })
	end
	local corner = Store.figures(n).corner
	if cat == "power_unit" and Components.PU_OF[ref.team] ~= Components.PU_OF[car.parts.sidepods.team] then
		table.insert(o, {
			true,
			"The bodywork was drawn around another power unit. AERO assumes common mounts, so it fits here.",
		})
	end
	if corner.flow.match < 0.9 and (cat == "front_wing" or cat == "sidepods" or cat == "floor") then
		table.insert(o, {
			false,
			string.format("Front-end outwash and sidepod undercut do not match well. The floor seal works at %.0f %%.", corner.flow.match * 100),
		})
	end
	if math.abs(corner.balance - 0.38) > 0.045 then
		table.insert(o, {
			false,
			string.format("Aero balance would be %.1f %% front. Retrim the wings after fitting.", corner.balance * 100),
		})
	end
	if cat == "front_suspension" or cat == "rear_suspension" then
		table.insert(o, { true, "Pick-up points are assumed common to all cells." })
	end
	local bad = false
	for _, q in o do
		bad = bad or not q[1]
	end
	if not bad then
		table.insert(o, { true, "Fits the active car without a warning." })
	end
	return o
end
local function prosCons(r, cat, V)
	if cat == "wheels" then
		return { "Changes the look only" }, { "No performance effect in the model" }
	end
	local up, dn = {}, {}
	local function add(x, e, good, a, b)
		if math.abs(x) > e then
			table.insert(if (x > 0) == good then up else dn, if x > 0 then a else b)
		end
	end
	add(r.dl, 0.008, true, "More downforce in corner mode", "Less downforce in corner mode")
	add(r.ds, 0.003, false, "More drag in straight mode", "Less drag in straight mode")
	add(r.dd, 0.004, false, "More drag in corner mode", "Less drag in corner mode")
	add(r.cool, 0.6, true, "More cooling air", "Less cooling air")
	add(r.dm, 0.15, false, "Heavier", "Lighter")
	add(r.wear, 0.02, false, "Wears the tyres faster", "Easier on the tyres")
	if V == "street" then
		table.insert(up, "Suited to slow circuits with hot conditions")
	elseif V == "low_drag" then
		table.insert(up, "Suited to long straights")
	end
	return up, dn
end
local function detail(body)
	local lib, car = S.lib, Store.active()
	local cat, ref = lib.cat, lib.ref
	local rows = rowsOf(cat)
	local r = rows[1]
	for _, q in rows do
		if same(q.ref, ref) then
			r = q
		end
	end
	local T = Teams[ref.team]
	local fitted = same(car.parts[cat], ref)
	local n = withPart(car, cat, ref)
	local corner = Store.figures(n).corner
	local s = UI.section(body, Describe.partName(cat, ref), { gap = 8 })
	UI.text(s, `Inspired by the <font color="{T.accent}"><b>{T.name} {T.chassis}</b></font>. {Describe.modelText(cat, ref)}`, { rich = true, color = C.ink2 })
	if Variants.HAS_VARIANTS(cat) then
		local o = {}
		for i, v in Types.VARIANTS do
			o[i] = { v, Variants.VARIANT_LABEL[v] }
		end
		UI.select(s, o, ref.variant, function(v)
			put({ ref = { team = ref.team, variant = v } })
		end)
		UI.note(s, Variants.VARIANT_USE[ref.variant])
	end
	local acts = UI.box(s, { row = true, gap = 6, wrap = true })
	UI.button(acts, if fitted then "Fitted" else "Fit to car", function()
		Store.setPart(cat, ref.team, ref.variant)
		UI.toast(`Fitted {Describe.partName(cat, ref)}.`)
	end, { go = true, enabled = not fitted, small = true })
	UI.button(acts, "Show on car", function()
		put({ onCar = not lib.onCar })
	end, { on = lib.onCar, small = true })
	UI.button(acts, "Beside fitted part", function()
		put({ other = if lib.other then false else car.parts[cat] })
	end, { on = lib.other ~= false, enabled = not lib.onCar, small = true })

	local comps = L.COMP_OF[cat] or {}
	local l, d, sig = 0, 0, 0
	for _, k in comps do
		l += corner.comp[k].l
		d += corner.comp[k].d
		sig = math.max(sig, Aero.AERO_SIGMA[k])
	end
	local list = {
		{
			`Lap time at {Circuits.CIRCUIT[S.circuit].venue}`,
			if r.lap then `{UI.signed(r.lap, 3)} s` else "simulating",
			if r.lap then tone(r.lap, false, 0.003) else C.ink3,
		},
		{ "Mass", string.format("%.1f kg", Components.componentMass(cat, ref.team, ref.variant)) },
	}
	if #comps > 0 then
		table.insert(list, { "Downforce area of this part", string.format("%.3f m²", l) })
		table.insert(list, { "Drag area of this part", string.format("%.3f m²", d) })
	end
	table.insert(list, { "Whole-car downforce change", `{UI.signed(r.dl, 3)} m²` })
	table.insert(list, { "Whole-car drag change, straight", `{UI.signed(r.ds, 3)} m²` })
	table.insert(list, { "Radiator airflow change", `{UI.signed(r.cool, 1)} %` })
	if #comps > 0 then
		table.insert(list, { "Uncertainty of this part, one sigma", string.format("±%.0f %%", sig * 100) })
	end
	UI.kv(UI.section(body, "Estimated contribution", { prov = "calculated" }), list)
	local k = UI.section(body, "Compatibility", { prov = "calculated" })
	for _, q in compat(n, cat, ref, car) do
		UI.text(k, q[2], { color = if q[1] then C.green else C.amber, size = 14.5 })
	end
	local up, dn = prosCons(r, cat, ref.variant)
	k = UI.section(body, "Against the fitted part", { gap = 3 })
	for _, t in up do
		UI.text(k, t, { color = C.green, size = 14.5 })
	end
	for _, t in dn do
		UI.text(k, t, { color = C.bad, size = 14.5 })
	end
	if #up == 0 then
		UI.text(k, "No clear advantage over the fitted part", { color = C.ink2, size = 14.5 })
	end
	if #dn == 0 then
		UI.text(k, "No clear drawback against the fitted part", { color = C.ink2, size = 14.5 })
	end
	local docs = Sources.DOCUMENTED[ref.team] and Sources.DOCUMENTED[ref.team][cat] or {}
	local look = Real.seen(ref.team, cat)
	if look then
		UI.text(UI.section(body, `On the real {T.chassis}`, { prov = "observed" }), look, { color = C.ink2, size = 14.5 })
	end
	k = UI.section(body, "Published about this part", { prov = if #docs > 0 then "verified" else nil })
	for _, x in docs do
		UI.text(k, x.t, { color = C.ink2, size = 14.5 })
		UI.note(k, Sources.SOURCE[x.src] and Sources.SOURCE[x.src].publisher or "")
	end
	if #docs == 0 then
		UI.note(k, "Nothing specific was found for this part. Its shape follows photographs, within the 2026 dimensions.")
	end
	local facts = {}
	for i, x in Describe.modelFacts(cat, ref.team) do
		facts[i] = { x[1], x[2] }
	end
	UI.kv(UI.section(body, "Model dimensions", { prov = "procedural" }), facts)
end

local function tradeoff(body)
	local lib = S.lib
	local rows = rowsOf(lib.cat)
	local xs, ys = {}, {}
	for i, r in rows do
		xs[i], ys[i] = r.ds, r.dl
	end
	Chart.new(body, {
		size = UDim2.fromScale(1, 1),
		x = { label = "Change in straight-mode drag area, m²", pad = 0.05 },
		y = { label = "Change in downforce area, m²" },
		lines = { { x = 0 }, { y = 0 } },
		series = {
			{
				kind = "dots",
				x = xs,
				y = ys,
				color = function(i)
					return if same(rows[i].ref, lib.ref) then C.white else L.accent(rows[i].ref.team)
				end,
				size = function(i)
					return if same(rows[i].ref, lib.ref) then 6.5 else 4.5
				end,
			},
		},
		tip = function(_, i)
			local r = rows[i]
			return `{L.partTag(r.ref.team, r.ref.variant)}\nDownforce {UI.signed(r.dl, 3)} m²\nStraight drag {UI.signed(r.ds, 3)} m²\nLap {if r.lap
				then UI.signed(r.lap, 3) .. " s"
				else "not ready"}`
		end,
		pick = function(_, i)
			put({ ref = rows[i].ref })
		end,
	})
end

local stop
local function hud(view)
	local tag = L.tag(view, { at = UDim2.new(0, 10, 1, -10), anchor = Vector2.new(0, 1), gap = 1 })
	local a = UI.text(tag, "", { wrap = false, size = 16, font = F.head })
	local b = UI.text(tag, "", { wrap = false, size = 14, color = C.ink3 })
	local function say()
		local lib = S.lib
		a.Text = Describe.partName(lib.cat, lib.ref)
		b.Text = if lib.onCar
			then `shown on {Store.active().name}`
			elseif lib.other then `near side. Far side: {Describe.partName(lib.cat, lib.other)}`
			elseif UI.touch() then "drag to turn, pinch to zoom"
			else "drag to turn, scroll to zoom"
	end
	say()
	local off = Store.on({ "lib", "configs", "activeId" }, function()
		say()
		if S.lab == "library" then
			scene()
		end
	end)
	stop = off
end

App.add({
	id = "library",
	short = "Parts",
	label = "Component library",
	about = "Compare parts inspired by all eleven teams",
	leftWidth = 200,
	rightWidth = 340,
	bottomHeight = 300,
	left = { { title = "Categories", build = categories, keys = { "lib", "configs", "activeId" } } },
	right = {
		{
			title = "Component",
			build = detail,
			keys = { "lib", "libDone", "configs", "activeId", "circuit", "compound" },
		},
	},
	bottom = {
		{
			title = "All teams",
			build = matrix,
			flush = true,
			keys = { "lib", "libDone", "configs", "activeId", "circuit", "compound" },
		},
		{
			title = "Downforce and drag",
			build = tradeoff,
			flush = true,
			keys = { "lib", "libDone", "configs", "activeId", "circuit", "compound" },
		},
	},
	enter = function()
		seen = ""
		if App.library then
			local cat = App.library
			App.library = nil
			put({ cat = cat, other = if S.lib.other then Store.active().parts[cat] else false })
		end
		local lib = S.lib
		Rig.enter({
			car = withPart(Store.active(), lib.cat, lib.ref),
			beside = if lib.other then withPart(Store.active(), lib.cat, lib.other) else nil,
			only = if lib.onCar then nil else onlyOf(lib.cat),
			force = {
				explode = 0,
				xray = false,
				underfloor = false,
				bounce = false,
				compare = not lib.onCar and lib.other ~= false,
				active = 0,
				autoActive = false,
			},
			changed = settle,
			spot = function(i)
				return spots[i]
			end,
		})
	end,
	leave = function()
		if stop then
			stop()
			stop = nil
		end
		Rig.leave()
	end,
	hud = hud,
})
return {}
