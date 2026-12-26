-- The circuit simulator: laps, races and the 3D replay on every 2026 circuit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local Outlines = require(Shared.data.Outlines)
local Lap = require(Shared.engine.Lap)
local Vehicle = require(Shared.engine.Vehicle)
local Client = script.Parent.Parent
local App = require(Client.App)
local Canvas = require(Client.Canvas)
local Chart = require(Client.Chart)
local Derived = require(Client.Derived)
local GForce = require(Client.GForce)
local L = require(script.Parent.Shared)
local RaceSim = require(Client.RaceSim)
local Replay = require(Client.Replay)
local Store = require(Client.Store)
local Traces = require(Client.Traces)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local LIMIT, COMPOUNDS = Lap.LIMIT, Vehicle.COMPOUNDS
local TYRES = { "soft", "medium", "hard", "intermediate", "wet" }
local function cname(c)
	return COMPOUNDS[c].label
end
local function tyreOptions()
	local o = {}
	for i, c in TYRES do
		o[i] = { c, cname(c) }
	end
	return o
end
local function nth(d)
	return `%.{d}f`
end

-- ---- list of circuits -------------------------------------------------------------------------------------------------------
local shapes = {}
local function outline(id)
	if not shapes[id] then
		local xs, ys = {}, {}
		for x, y in string.gmatch(Outlines[id], "[ML]([%d%.%-]+) ([%d%.%-]+)") do
			table.insert(xs, tonumber(x))
			table.insert(ys, tonumber(y))
		end
		shapes[id] = { xs, ys }
	end
	return shapes[id]
end
-- small letters without accents, so that "sao paulo" finds São Paulo
local PLAIN = {
	["á"] = "a",
	["à"] = "a",
	["â"] = "a",
	["ã"] = "a",
	["ä"] = "a",
	["Á"] = "a",
	["Ã"] = "a",
	["ç"] = "c",
	["Ç"] = "c",
	["é"] = "e",
	["è"] = "e",
	["ê"] = "e",
	["ë"] = "e",
	["É"] = "e",
	["í"] = "i",
	["ì"] = "i",
	["î"] = "i",
	["ï"] = "i",
	["Í"] = "i",
	["ñ"] = "n",
	["Ñ"] = "n",
	["ó"] = "o",
	["ò"] = "o",
	["ô"] = "o",
	["õ"] = "o",
	["ö"] = "o",
	["Ó"] = "o",
	["Ö"] = "o",
	["ú"] = "u",
	["ù"] = "u",
	["û"] = "u",
	["ü"] = "u",
	["Ú"] = "u",
	["Ü"] = "u",
}
local function simple(text)
	return string.lower((string.gsub(text, "[\xC2-\xF4][\x80-\xBF]*", PLAIN)))
end
local function list(body, p)
	local query = ""
	local head = UI.box(body, { pad = { 9, 9, 9, 4 } })
	local box = new("TextBox", {
		PlaceholderText = "Find a circuit",
		PlaceholderColor3 = C.ink3,
		Text = "",
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundColor3 = C.field,
		ClearTextOnFocus = false,
		Size = UDim2.new(1, 0, 0, 29),
		LayoutOrder = UI.order(head),
		Parent = head,
	})
	UI.round(box)
	UI.pad(box, 8, 0)
	local none = UI.section(body, nil)
	UI.note(none, "No circuit has this name.")
	local rows, groups = {}, {}
	local function group(title, set, about)
		local s = UI.section(body, title, { gap = 0 })
		groups[s] = set
		if about then
			UI.note(s, about)
		end
		for _, c in set do
			local b = new("TextButton", {
				Text = "",
				BackgroundColor3 = C.lift,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 40),
				LayoutOrder = UI.order(s),
				Parent = s,
			})
			local shape = outline(c.id)
			local xs, ys = {}, {}
			for i, x in shape[1] do
				xs[i], ys[i] = x * 0.78, shape[2][i] * 0.78 + 3
			end
			local g = Canvas.new(b, 47, 33)
			g.gui.Position = px(3, 3)
			g:path(xs, ys, C.white, 1.2, 1, true)
			g:flush()
			g.gui.ImageColor3 = C.ink3
			local name = new("TextLabel", {
				Text = (string.gsub(c.gp, " Grand Prix", "")),
				TextSize = 15,
				FontFace = F.head,
				TextColor3 = C.ink,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(1, -94, 0, 19),
				Position = px(57, 2),
				Parent = b,
			})
			new("TextLabel", {
				Text = c.venue,
				TextSize = 12.5,
				FontFace = F.text,
				TextColor3 = C.ink3,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(1, -57, 0, 16),
				Position = px(57, 20),
				Parent = b,
			})
			new("TextLabel", {
				Text = string.format("%.1f km", c.km),
				TextSize = 12.5,
				FontFace = F.num,
				TextColor3 = C.ink3,
				TextXAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 38, 0, 16),
				Position = UDim2.new(1, -40, 0, 4),
				Parent = b,
			})
			b.Activated:Connect(function()
				Store.setCircuit(c.id)
			end)
			UI.hover(b, function(on)
				if c.id ~= S.circuit then
					b.BackgroundTransparency = if on then 0.5 else 1
				end
			end)
			rows[c.id] = { b, g.gui, name, simple(`{c.gp} {c.venue} {c.city or ""} {c.id}`) }
			b.Destroying:Connect(function()
				g:destroy()
			end)
		end
	end
	group("2026 season", Circuits.SEASON)
	group("Archive", Circuits.ARCHIVE, "On the original 2026 calendar or a recent one, but not raced in 2026.")
	local function paint()
		for id, r in rows do
			local on = id == S.circuit
			r[1].BackgroundTransparency = if on then 0 else 1
			r[2].ImageColor3 = if on then C.scarlet else C.ink3
			r[1].Visible = query == "" or string.find(r[4], query, 1, true) ~= nil
		end
		-- a group without a match goes with its title
		local any = false
		for s, set in groups do
			local some = false
			for _, c in set do
				some = some or rows[c.id][1].Visible
			end
			s.Visible = some
			any = any or some
		end
		none.Visible = not any
	end
	box:GetPropertyChangedSignal("Text"):Connect(function()
		query = string.match(simple(box.Text), "^%s*(.-)%s*$")
		paint()
	end)
	p.on({ "circuit" }, paint)
	paint()
end

-- ---- session ----------------------------------------------------------------------------------------------------------------
local function cond(patch)
	local c = table.clone(S.cond)
	for k, v in patch do
		c[k] = v
	end
	Store.set({ cond = c })
end
--- Changes a race lap from the replay into a lap of the player's own, with fresh tyres.
local function own(patch)
	if S.lapNote then
		patch.lapNote, patch.tyre = false, false
	end
	Store.set(patch)
end
local function session(body, p)
	local M, T = Circuits.CIRCUIT[S.circuit], Circuits.traitsOf(S.circuit)
	local s = UI.section(body, "Kind of lap")
	local seg = UI.seg(s, { { "flying", "Flying lap" }, { "qualifying", "Qualifying" }, { "race", "Race lap" } }, S.mode, Store.setMode, { width = "fill" })
	local note = UI.note(s, "")
	local tyres = new("Frame", { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = UI.order(s), Parent = s })
	local marks = {}
	for i, c in TYRES do
		local b = new("TextButton", {
			Text = "",
			BackgroundColor3 = C.lift,
			Size = UDim2.new(0.2, 0, 1, 0),
			Position = UDim2.fromScale((i - 1) * 0.2, 0),
			Parent = tyres,
		})
		local ring = new("Frame", { Size = px(15, 15), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5), Parent = b })
		new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = ring })
		UI.stroke(ring, Color3.fromHex(COMPOUNDS[c].color), 3)
		local t = new("TextLabel", {
			Text = if c == "intermediate" then "Inter" else cname(c),
			TextSize = 13,
			FontFace = F.head,
			Size = UDim2.new(1, 0, 0, 16),
			Position = px(0, 25),
			Parent = b,
		})
		b.Activated:Connect(function()
			own({ compound = c })
		end)
		marks[c] = { b, t }
	end
	if M.compounds then
		UI.note(s, `Pirelli brought {table.concat(M.compounds, ", ")} here.`)
	end
	local load = {
		label = "Fuel",
		value = S.fuel,
		min = 1,
		max = 105,
		step = 1,
		unit = "kg",
		def = Store.FUEL[S.mode],
		onChange = function(v)
			own({ fuel = v })
		end,
	}
	local fuel = UI.slider(s, load)
	local w = UI.section(body, "Weather", { gap = 1 })
	local sliders = {}
	local function slide(key, label, k, lo, hi, step, unit, def)
		sliders[key] = {
			UI.slider(w, {
				label = label,
				value = S.cond[key] * k,
				min = lo,
				max = hi,
				step = step,
				unit = unit,
				def = def,
				onChange = function(v)
					cond({ [key] = v / k })
				end,
			}),
			k,
		}
	end
	slide("trackTemp", "Track temperature", 1, 10, 62, 1, "°C", M.trackMax or 38)
	slide("airTemp", "Air temperature", 1, 5, 44, 1, "°C", M.airMax or 25)
	slide("wetness", "Surface water", 100, 0, 100, 5, "%", 0)
	slide("evolution", "Track grip", 100, 94, 104, 0.5, "%", 100)
	slide("wind", "Wind", 1, 0, 15, 0.5, "m/s", 0)
	slide("windDir", "Wind from", 1, 0, 355, 5, "deg", 0)
	local warn_ = UI.note(w, "", { color = C.amber })
	local lap = UI.section(body, "Lap", { prov = "calculated" })
	L.lapPicker(lap)
	L.comparePicker(lap)
	local figs = UI.box(lap, { gap = 0 })
	if M.pole then
		UI.note(
			lap,
			`The 2026 pole here was {UI.lapText(M.pole)} ({M.poleBy}, {M.poleTeam}{if M.wetQ then ", wet session" else ""}). AERO lap times are estimates and are not official.`
		)
	end
	local c = UI.section(body, "Circuit", { prov = "verified" })
	local rows = { { "Length", string.format("%.3f km", M.km) }, { "Race distance", `{M.laps} laps` } }
	if M.ran then
		table.insert(rows, { "Run in 2026", `{M.ran} laps, shortened` })
	end
	if M.dates then
		table.insert(rows, { "Dates", M.dates })
	end
	if M.recharge then
		table.insert(rows, { "Recovery limit, race and qualifying", `{M.recharge.race} and {M.recharge.quali} MJ` })
	end
	if M.otDet then
		table.insert(rows, { "Overtake detection, activation", `{M.otDet} and {M.otAct} m` })
	end
	if M.fastest then
		table.insert(rows, { "Fastest race lap, 2026", UI.lapText(M.fastest) })
	end
	UI.kv(c, rows)
	local g = UI.section(body, "Geometry and surface", { prov = "estimated" })
	local file = Circuits.load(S.circuit)
	local st = file.stats
	UI.kv(g, {
		-- some corners carry a letter, such as 1A, and are not counted
		{ "Turns", T.turns or tonumber(string.match(file.corners[#file.corners].n, "%d+")) },
		{ "Longest straight", string.format("%.0f m", st.longest) },
		{ "Elevation range", string.format("%.0f m", st.range) },
		{ "Steepest gradient", string.format("%.1f %%", st.maxGrade * (if st.maxGrade < 1 then 100 else 1)) },
		{ "Tightest radius on the line", string.format("%.0f m", st.minR) },
		{ "Lap in straight mode", string.format("%.0f %%", st.zoneShare * (if st.zoneShare <= 1 then 100 else 1)) },
		{ "Straight-mode zones", if file.zoneSource == "fia-map" then "FIA map" else "assumed" },
		{ "Sector lines", if file.sectorSource == "fia-map" then "FIA map" else "assumed" },
		{ "Road width used", `{T.width} m` },
		{ "Grip, wear, bumps", string.format("%.2f, %.2f, %.2f", T.grip, T.abrasion, T.bumps) },
	})
	UI.note(g, "Layout from open circuit geometry, elevation from open terrain data. Width, grip, wear and bumps are AERO assumptions.")
	local function paint()
		seg:set(S.mode)
		note.Text = S.lapNote
			or (
				if S.mode == "race"
					then "One lap with race energy limits and fuel. Use the race panel for a full distance."
					elseif S.mode == "flying" then "A clean lap with some fuel left in the car."
					else "Low fuel, full battery and qualifying energy limits."
			)
		for q, m in marks do
			m[1].BackgroundTransparency = if q == S.compound then 0 else 1
			m[2].TextColor3 = if q == S.compound then C.white else C.ink3
		end
		load.def = Store.FUEL[S.mode]
		fuel:set(S.fuel)
		for key, q in sliders do
			q[1]:set(S.cond[key] * q[2])
		end
		sliders.windDir[1].gui.Visible = S.cond.wind > 0
		local wet = S.compound == "wet" or S.compound == "intermediate"
		warn_.Text = if S.cond.wetness > 0.25 and not wet
			then "Dry tyres have little grip on this much water. Try intermediates."
			elseif S.cond.wetness < 0.1 and wet then "These tyres overheat on a dry track."
			else ""
		warn_.Visible = warn_.Text ~= ""
	end
	p.on({ "mode", "compound", "fuel", "cond", "lapNote" }, paint)
	paint()
	local function figures()
		UI.clear(figs)
		local a, b = S.a, S.b
		UI.figures(figs, {
			{
				"Lap time",
				if a then UI.lapText(a.time) else "",
				nil,
				if a and b and a ~= b then a.time - b.time else nil,
				"down",
			},
			{ "Top speed", if a then string.format("%.0f", a.vMax * 3.6) else "", "km/h" },
		}, 2)
	end
	p.on({ "a", "b" }, figures)
	figures()
end

-- ---- lap --------------------------------------------------------------------------------------------------------------------
local function empty(body, text)
	UI.middle(new("TextLabel", {
		Text = text,
		TextSize = 16,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextWrapped = true,
		Size = UDim2.new(1, -40, 1, 0),
		Position = px(20, 0),
		Parent = body,
	}))
end
--- Side by side columns that fill a flush tab. shares: list of widths. Returns their frames (scrolling).
local function split(body, shares)
	local out, x, total = {}, 0, 0
	for _, w in shares do
		total += w
	end
	for i, w in shares do
		local f = UI.scroll(body, UDim2.new(w / total, -1, 1, 0), UDim2.fromScale(x / total, 0))
		x += w
		if i < #shares then
			new("Frame", {
				BackgroundColor3 = C.line,
				Size = UDim2.new(0, 1, 1, 0),
				Position = UDim2.new(x / total, -1, 0, 0),
				ZIndex = 3,
				Parent = body,
			})
		end
		out[i] = f
	end
	return table.unpack(out)
end
local MODE = { race = "Race lap", flying = "Flying lap", qualifying = "Qualifying lap" }
local function meter(parent, name, v, right)
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, 27), LayoutOrder = UI.order(parent), Parent = parent })
	new("TextLabel", {
		Text = name,
		TextSize = 14,
		FontFace = F.text,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -90, 0, 18),
		Parent = f,
	})
	new("TextLabel", {
		Text = right,
		TextSize = 13,
		FontFace = F.num,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(0, 110, 0, 18),
		Position = UDim2.new(1, -110, 0, 0),
		Parent = f,
	})
	local b = new("Frame", { BackgroundColor3 = Color3.fromHex("#32322f"), Size = UDim2.new(1, 0, 0, 4), Position = px(0, 19), Parent = f })
	new("Frame", { BackgroundColor3 = C.cyan, Size = UDim2.fromScale(math.clamp(v, 0, 1), 1), Parent = b })
end
local saved = {}
local function lap(body, p)
	local a, b = S.a, S.b
	if not a then
		empty(body, if S.simError then `The lap could not be calculated. {S.simError}` else "Calculating the lap")
		return
	end
	local same = a == b
	local act, cmp = Store.lapNames()
	local tight = L.wide() < 760 -- a small window has room for this car and the change, not for both cars
	local c1, c2, c3 = split(body, if tight and not same then { 1.4, 1.05, 0.95 } else { 1.25, 1, 1.1 })
	local rows = {}
	local function row(name, f, d, unit, low, time)
		local x, y = f(a), f(b)
		local k = x - y
		local r = {
			name,
			if time then UI.lapText(x) else string.format(nth(if tight and unit == "km/h" then 0 else d), x) .. ` {unit}`,
		}
		if not same then
			if not tight then
				r[3] = if time then UI.lapText(y) else string.format(nth(d), y) .. ` {unit}`
			end
			r[if tight then 3 else 4] = {
				UI.signed(k, if time then 3 else d),
				if math.abs(k) < 10 ^ -d / 2 then C.ink3 elseif (k < 0) == low then C.green else C.bad,
			}
		end
		table.insert(rows, r)
	end
	row("Lap time", function(r)
		return r.time
	end, 3, "s", true, true)
	for i = 1, 3 do
		row(`Sector {i}`, function(r)
			return r.sectors[i]
		end, 3, "s", true)
	end
	row("Top speed", function(r)
		return r.vMax * 3.6
	end, 1, "km/h", false)
	row("Slowest corner", function(r)
		return r.vMin * 3.6
	end, 1, "km/h", false)
	row("Peak lateral", function(r)
		return r.peak.lat
	end, 2, "g", false)
	row("Peak braking", function(r)
		return r.peak.brake
	end, 2, "g", false)
	row(if tight then "Deployed" else "Energy deployed", function(r)
		return r.energy.deployed / 1e6
	end, 2, "MJ", false)
	row("Fuel used", function(r)
		return r.fuelUsed
	end, 3, "kg", true)
	row(if tight then "Tyre wear" else "Tyre wear, one lap", function(r)
		return r.wearLap * 100
	end, 2, "%", true)
	row("Hottest brake", function(r)
		return r.brakeMax
	end, 0, "°C", true)
	UI.table(
		c1,
		if same
			then { { MODE[S.mode], 3, true }, { act, 3 } }
			elseif tight then { { MODE[S.mode], 2.7, true }, { "This car", 2.1 }, { "Change", 1.6 } }
			else { { MODE[S.mode], 2.9, true }, { act, 2.3 }, { cmp, 2.3 }, { "Change", 1.6 } },
		rows
	)
	local s = UI.section(c2, "What limits the lap", { gap = 3 })
	for i, n in LIMIT do
		local d = UI.signed((a.share[i] - b.share[i]) * 100, 1)
		meter(
			s,
			n,
			a.share[i],
			if same
				then string.format("%.0f %%", a.share[i] * 100)
				elseif tight then string.format("%.0f %% %s", a.share[i] * 100, d)
				else string.format("%.0f %%  %s", a.share[i] * 100, d)
		)
	end
	if not same and #S.corners > 0 then
		local best = table.clone(S.corners)
		table.sort(best, function(x, y)
			return x.dt < y.dt
		end)
		local g, l = best[1], best[#best]
		UI.text(
			s,
			`Biggest gain at turn {g.n}: {UI.signed(g.dt, 3)} s. {UI.why(g.why[1] or "")}`
				.. (if l.dt > 0.004 then ` Biggest loss at turn {l.n}: {UI.signed(l.dt, 3)} s. {UI.why(l.why[1] or "")}` else ""),
			{ color = C.ink2, size = 14.5 }
		)
	end
	local r
	r = UI.section(c3, "Kept laps", {
		right = function(h)
			UI.button(h, "Keep", function()
				table.insert(saved, 1, {
					act,
					(string.gsub(Circuits.CIRCUIT[S.circuit].gp, " Grand Prix", "")),
					`{string.lower(cname(S.compound))}, {string.lower(MODE[S.mode])}`,
					a.time,
				})
				if #saved > 30 then
					table.remove(saved)
				end
				p.rebuild()
			end, { small = true })
		end,
	})
	if #saved == 0 then
		UI.note(r, "Keep a lap to see it here beside others. The list lasts until you leave.")
	else
		local out = {}
		for i, q in saved do
			out[i] = { q[1], q[2], q[3], UI.lapText(q[4]) }
		end
		UI.table(r, { { "Car", 3, true }, { "Circuit", 2, true }, { "Kind", 3, true }, { "Time", 2 } }, out)
	end
end

-- ---- corners ----------------------------------------------------------------------------------------------------------------
local function corners(body, p)
	local a, file = S.a, S.file
	if not a or not file then
		empty(body, "Calculating")
		return
	end
	local same, c, n = a == S.b, a.ch, #a.ch.s
	local function ix(q)
		return math.clamp(math.floor(q / file.length * n + 0.5) + 1, 1, n)
	end
	local rows, at = {}, {}
	for k, q in file.corners do
		local d
		for _, x in S.corners do
			if q.s >= x.from and q.s < x.to then
				d = x
			end
		end
		-- the lowest speed on the same stretch as in Telemetry (Compare.cornerDeltas), so that both labs give one figure
		local i, near = ix(q.s), math.max(4, math.floor(45 / file.length * n + 0.5))
		local first = math.max(if d then ix(d.from) else 1, i - near)
		for j = first, math.min(if d then ix(d.to) else n, i + near) - 1 do
			if c.v[j] < c.v[i] then
				i = j
			end
		end
		at[k] = c.s[i]
		rows[k] = {
			`{q.n}{if q.name then ` {q.name}` else ""}`,
			string.format("%.0f", q.s),
			if q.dir == "L" then "left" else "right",
			if math.abs(q.r) > 900 then "over 900" else string.format("%.0f", math.abs(q.r)),
			string.format("%.0f", c.v[i] * 3.6),
			string.format("%.0f", c.gear[i]),
			string.format("%.2f", math.abs(c.ay[i])),
			string.format("%.1f", (c.aeroF[i] + c.aeroR[i]) / 1000),
			LIMIT[c.lim[i] + 1],
		}
		if not same then
			rows[k][10] = if d
				then {
					UI.signed(d.dt, 3),
					if math.abs(d.dt) < 0.002 then C.ink3 elseif d.dt < 0 then C.green else C.bad,
				}
				else ""
		end
	end
	local cols = {
		{ "Turn", 3, true },
		{ "At, m", 1.3 },
		{ "Direction", 1.5, true },
		{ "Radius, m", 1.6 },
		{ "Speed, km/h", 1.8 },
		{ "Gear", 1 },
		{ "Lateral, g", 1.6 },
		{ "Downforce, kN", 2 },
		{ "Limit", 2.4, true },
	}
	if not same then
		table.insert(cols, { "Change, s", 1.6 })
	end
	UI.table(body, cols, rows, {
		onClick = function(i)
			Store.seekS(at[i])
		end,
	})
	local _ = p
end

-- ---- profile ----------------------------------------------------------------------------------------------------------------
local function profile(body, p)
	local file, a = S.file, S.a
	if not file then
		empty(body, "Loading the circuit")
		return
	end
	local n = file.n
	local s, grade, width, v = table.create(n), table.create(n), table.create(n), table.create(n)
	for i = 0, n - 1 do
		s[i + 1] = i * file.ds
		grade[i + 1] = (file.z[(i + 3) % n + 1] - file.z[(i - 3) % n + 1]) / (6 * file.ds) * 100
		width[i + 1] = file.w[math.min(#file.w, i // 8 + 1)]
		v[i + 1] = if a then a.ch.v[math.clamp(math.floor(i / n * #a.ch.v + 0.5) + 1, 1, #a.ch.v)] * 3.6 else 0
	end
	local SER = Chart.SER
	Traces.new(body, p, {
		s = s,
		length = file.length,
		marks = file.corners,
		bands = file.zones,
		turns = if a then Derived.turns(a) else nil,
		sectors = file.sectors,
		traces = {
			{
				name = "Elevation above the lowest point",
				unit = "m",
				h = 1.3,
				dp = 1,
				lines = { { y = file.z, color = SER[5], fill = true } },
			},
			{ name = "Gradient", unit = "%", dp = 1, zero = true, lines = { { y = grade, color = SER[3] } } },
			{
				name = "Curvature of the racing line, left up",
				unit = "1/km",
				dp = 1,
				zero = true,
				lines = { { y = file.k, k = 1000, color = SER[2] } },
			},
			{
				name = "Road width used",
				unit = "m",
				h = 0.6,
				dp = 1,
				min = 6,
				max = 17,
				lines = { { y = width, color = SER[4] } },
			},
			{ name = "Speed", unit = "km/h", lines = { { y = v, color = SER[1] } } },
		},
	})
end

-- ---- race -------------------------------------------------------------------------------------------------------------------
local sub = "time"
local function planPanel(f, p)
	local s = UI.section(f, nil, { gap = 5 })
	local r = S.race
	local plan = r.plan
	local options = tyreOptions()
	local function line(label)
		local b = new("Frame", { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = UI.order(s), Parent = s })
		UI.list(b, 6, true)
		local t = UI.text(b, label, { size = 14.5, color = C.ink2, wrap = false })
		t.AutomaticSize, t.Size = Enum.AutomaticSize.None, px(70, 27)
		return b
	end
	local b = line("Start on")
	UI.select(b, options, plan.start, function(v)
		RaceSim.setPlan({ start = v })
	end, { width = 116 })
	UI.button(b, "Add stop", function()
		local last = plan.stops[#plan.stops]
		local stops = table.clone(plan.stops)
		table.insert(stops, {
			lap = math.min(plan.laps - 1, math.floor(((if last then last.lap else 0) + plan.laps) / 2 + 0.5)),
			compound = "hard",
		})
		RaceSim.setPlan({ stops = stops })
	end, { small = true }):set({ enabled = #plan.stops <= 3 })
	for i, q in plan.stops do
		b = line("Stop, lap")
		local function change(patch)
			local stops = table.clone(plan.stops)
			local n = table.clone(stops[i])
			for k, v in patch do
				n[k] = v
			end
			stops[i] = n
			RaceSim.setPlan({ stops = stops })
		end
		local t = new("TextBox", {
			Text = tostring(q.lap),
			TextSize = 14,
			FontFace = F.num,
			TextColor3 = C.ink,
			BackgroundColor3 = Color3.fromHex("#181817"),
			Size = px(42, 27),
			LayoutOrder = UI.order(b),
			Parent = b,
		})
		UI.stroke(t, C.line2)
		t.FocusLost:Connect(function()
			local lap = math.clamp(math.floor(tonumber(t.Text) or q.lap), 1, plan.laps - 1)
			t.Text = tostring(lap)
			if lap ~= q.lap then
				change({ lap = lap })
			end
		end)
		UI.select(b, options, q.compound, function(v)
			change({ compound = v })
		end, { width = 98 })
		UI.button(b, "Remove", function()
			local stops = table.clone(plan.stops)
			table.remove(stops, i)
			RaceSim.setPlan({ stops = stops })
		end, { small = true })
	end
	UI.slider(s, {
		label = "Time lost per stop",
		value = plan.pitLoss,
		min = 14,
		max = 32,
		step = 0.5,
		unit = "s",
		def = 21.5,
		onChange = function(v)
			RaceSim.setPlan({ pitLoss = v })
		end,
	})
	UI.slider(s, {
		label = "Race distance",
		value = plan.laps,
		min = 5,
		max = 78,
		step = 1,
		unit = "laps",
		def = Circuits.CIRCUIT[S.circuit].laps,
		onChange = function(v)
			local stops = {}
			for _, q in plan.stops do
				if q.lap < v then
					table.insert(stops, q)
				end
			end
			RaceSim.setPlan({ laps = v, stops = stops, weather = RaceSim.rain(#plan.weather, v) })
		end,
	})
	UI.text(s, "Rain", { size = 14.5, color = C.ink2 })
	UI.seg(s, { { 0, "None" }, { 4, "Shower" }, { 2, "Wet finish" } }, #plan.weather, function(v)
		RaceSim.setPlan({ weather = RaceSim.rain(v, S.race.plan.laps) })
	end, { width = "fill" })
	UI.slider(s, {
		label = "Random seed",
		value = plan.seed,
		min = 1,
		max = 9999,
		step = 1,
		def = 2026,
		onChange = function(v)
			RaceSim.setPlan({ seed = v })
		end,
	})
	if #r.options > 0 then
		local rows = {}
		for i, o in r.options do
			local text = cname(o.start)
			for _, q in o.stops do
				text ..= `, lap {q.lap} {string.lower(cname(q.compound))}`
			end
			rows[i] = { text, if i == 1 then "best" else string.format("+%.1f s", o.total - r.options[1].total) }
		end
		UI.table(f, { { "Strategy, click to use", 4, true }, { "Gap", 1.3 } }, rows, {
			onClick = function(i)
				local o, stops = r.options[i], {}
				for k, q in o.stops do
					stops[k] = table.clone(q)
				end
				RaceSim.setPlan({ start = o.start, stops = stops })
			end,
		})
	end
	local _ = p
end
local function raceChart(f, p)
	local r = S.race
	local a, b = r.a, r.b
	if not a then
		empty(f, "Run the race to simulate every lap with fuel burn, tyre wear and stops.")
		return
	end
	local same = a == b
	local act, cmp = r.names[1], r.names[2]
	if same and sub == "gap" then
		sub = "time"
	end
	local options = { { "time", "Lap times" } }
	if not same then
		table.insert(options, { "gap", "Gap" })
	end
	for _, q in { { "wear", "Tyre wear" }, { "temp", "Tyre temperature" }, { "fuel", "Fuel" } } do
		table.insert(options, q)
	end
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 32), Position = px(8, 3), Parent = f })
	UI.list(bar, 10, true)
	UI.select(bar, options, sub, function(v)
		sub = v
		p.rebuild()
	end, { width = 158 })
	if r.ran ~= RaceSim.key() then
		UI.text(bar, "Settings changed", { size = 14, color = C.amber, wrap = false })
	else
		UI.prov(bar, "calculated")
	end
	local function lineOf(run, fn, skip)
		local x, y = {}, {}
		for i, l in run.laps do
			if not (skip and (l.pit or l.lap == 1)) then
				table.insert(x, l.lap)
				table.insert(y, fn(l, i))
			end
		end
		return x, y
	end
	local series, y, SER = {}, {}, Chart.SER
	local function add(name, run, fn, color, skip)
		local xs, ys = lineOf(run, fn, skip)
		table.insert(series, { name = name, x = xs, y = ys, color = color })
	end
	if sub == "time" then
		if not same then
			add(cmp, b, function(l)
				return l.time
			end, Chart.OTHER, true)
		end
		add(act, a, function(l)
			return l.time
		end, SER[1], true)
		y = { label = "Lap time, s" }
	elseif sub == "gap" then
		add("Gap", a, function(l, i)
			return l.total - b.laps[i].total
		end, SER[1])
		y = { label = "Gap to comparison, s. Below zero is ahead", zero = true }
	elseif sub == "wear" then
		add("Front", a, function(l)
			return l.wearF * 100
		end, SER[1])
		add("Rear", a, function(l)
			return l.wearR * 100
		end, SER[2])
		y = { label = "Tread worn, %", min = 0, max = 100 }
	elseif sub == "fuel" then
		add("Fuel", a, function(l)
			return l.fuel
		end, SER[3])
		y = { label = "Fuel left, kg", zero = true }
	else
		add("Front", a, function(l)
			return l.tF
		end, SER[1])
		add("Rear", a, function(l)
			return l.tR
		end, SER[2])
		y = { label = "Tyre surface at the line, °C" }
	end
	local lines = {}
	for i, l in a.laps do
		if l.pit then
			table.insert(lines, { x = l.lap, text = `to {string.lower(cname((a.laps[i + 1] or l).compound))}`, color = C.ink3 })
		end
	end
	local holder = new("Frame", { Size = UDim2.new(1, -8, 1, -38), Position = px(4, 36), Parent = f })
	Chart.new(holder, {
		size = UDim2.fromScale(1, 1),
		x = { min = 1, max = #a.laps, label = "Lap" },
		y = y,
		series = series,
		lines = lines,
		read = function(v)
			local l = a.laps[math.clamp(math.floor(v + 0.5), 1, #a.laps)]
			return `Lap {l.lap}, {string.lower(cname(l.compound))}{if l.pit then ", stops" else ""}\n{UI.lapText(l.time)}\nwear {string.format(
				"%.0f and %.0f %%",
				l.wearF * 100,
				l.wearR * 100
			)}\nfuel {string.format("%.1f kg", l.fuel)}`
		end,
	})
end
local pick = 2
local function race(body, p)
	local wide = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = body })
	local left = UI.scroll(wide, UDim2.new(0, 312, 1, -38))
	local go = new("Frame", { BackgroundColor3 = C.panel, Size = px(312, 38), Position = UDim2.new(0, 0, 1, -38), Parent = wide })
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 1), Parent = go })
	local row = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = go })
	UI.list(row, 6, true)
	UI.pad(row, 11, 0)
	local run = UI.button(row, "Run race", function()
		task.spawn(RaceSim.run)
	end, { small = true, go = true })
	local find = UI.button(row, "Find strategies", function()
		task.spawn(RaceSim.find)
	end, { small = true })
	local bar = new("Frame", { BackgroundColor3 = Color3.fromHex("#32322f"), Size = px(92, 4), LayoutOrder = 9, Parent = row })
	local fill = new("Frame", { BackgroundColor3 = C.cyan, Size = UDim2.fromScale(0, 1), Parent = bar })
	local mid = new("Frame", { Size = UDim2.new(1, -312 - 196, 1, 0), Position = px(312, 0), Parent = wide })
	local right = UI.scroll(wide, UDim2.new(0, 196, 1, 0), UDim2.new(1, -196, 0, 0))
	for _, x in { UDim2.new(0, 311, 0, 0), UDim2.new(1, -197, 0, 0) } do
		new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Position = x, Parent = wide })
	end
	local function side()
		UI.clear(right)
		local a, b = S.race.a, S.race.b
		if S.race.error then
			UI.section(right, "The race failed")
			UI.note(right, S.race.error, { color = C.bad })
		end
		if not a then
			return
		end
		UI.figures(right, {
			{ "Race time", UI.hms(a.total), nil, if a ~= b then a.total - b.total else nil, "down" },
			{ "Best lap", UI.lapText(a.best, 2) },
			{ "Start fuel", string.format("%.0f", a.startFuel), "kg" },
			{ "Stops", tostring(a.stops) },
		}, 1)
		local s = UI.section(right, "Watch a lap")
		if a.warning then
			UI.note(s, a.warning, { color = C.amber })
		end
		pick = math.min(pick, #a.laps)
		UI.slider(s, {
			label = "Lap",
			value = pick,
			min = 1,
			max = #a.laps,
			step = 1,
			onChange = function(v)
				pick = v
			end,
		})
		UI.button(s, "Load into the replay", function()
			RaceSim.replay(pick)
			App.tab("main", "Replay")
		end, { small = true, go = true })
		UI.note(s, "Uses that lap's fuel, tyre wear and water.")
	end
	local seen, waiting = {}, false
	local function paint()
		local r = S.race
		run:set({ text = if r.busy == "race" then "Running" else "Run race", enabled = not r.busy })
		find:set({ text = if r.busy == "plan" then "Searching" else "Find strategies", enabled = not r.busy })
		bar.Visible = r.busy == "race"
		fill.Size = UDim2.fromScale(r.progress, 1)
		local key = `{#r.plan.stops}|{r.plan.laps}`
		for _, q in r.plan.stops do
			key ..= `|{q.lap}{q.compound}`
		end
		if seen.key ~= key or seen.options ~= r.options or seen.rain ~= #r.plan.weather or seen.start ~= r.plan.start then
			if UI.isDragging() then
				-- the slider in hand stays; the list is made anew when it is let go
				if not waiting then
					waiting = true
					task.spawn(function()
						while UI.isDragging() do
							task.wait()
						end
						waiting = false
						if p.alive() then
							paint()
						end
					end)
				end
			else
				seen.key, seen.options, seen.rain, seen.start = key, r.options, #r.plan.weather, r.plan.start
				UI.clear(left)
				planPanel(left, p)
			end
		end
		local old = r.a ~= nil and r.ran ~= RaceSim.key()
		if seen.a ~= r.a or seen.b ~= r.b or seen.error ~= r.error or not seen.drawn then
			seen.a, seen.b, seen.error, seen.old, seen.drawn = r.a, r.b, r.error, old, true
			UI.clear(mid)
			raceChart(mid, p)
			side()
		elseif seen.old ~= old then
			seen.old = old
			UI.clear(mid)
			raceChart(mid, p)
		end
	end
	p.on({ "race", "configs", "activeId", "compareId", "cond" }, function()
		paint()
	end)
	paint()
end

App.add({
	id = "circuit",
	label = "Circuit simulator",
	short = "Circuit",
	about = "Laps, races and 3D replay on every 2026 circuit",
	leftWidth = 250,
	rightWidth = 316,
	bottomHeight = 262,
	main = { Replay.tab, GForce.tab },
	left = { { title = "Circuits", build = list } },
	right = { { title = "Session", build = session, keys = { "circuit", "yours", "activeId", "compareId", "configs" } } },
	bottom = {
		{ title = "Lap", build = lap, flush = true, keys = { "a", "b", "corners", "simError" } },
		{ title = "Race distance", least = 780, build = race, flush = true, keys = { "circuit" } },
		{ title = "Corners", least = 760, build = corners, keys = { "a", "corners" } },
		{ title = "Circuit profile", build = profile, flush = true, keys = { "file", "a" } },
	},
})
return { meter = meter, split = split, empty = empty }
