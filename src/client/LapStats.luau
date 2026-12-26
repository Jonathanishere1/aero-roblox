--!native
-- Two tabs of the telemetry lab: the lap cut into short pieces, and figures of the whole lap.
local Client = script.Parent
local Chart = require(Client.Chart)
local Derived = require(Client.Derived)

local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local GAIN, LOSS = Color3.fromHex("#2e93b3"), Color3.fromHex("#d8463a")

local LapStats = {}
local function wait_(body)
	new("TextLabel", {
		Text = "Calculating the lap",
		TextSize = 16,
		FontFace = F.text,
		TextColor3 = C.ink3,
		Size = UDim2.fromScale(1, 1),
		Parent = body,
	})
end

-- ---- pieces -----------------------------------------------------------------------------------------------------------------
local count = 25
local function pieces(body, p)
	local a, b, file = S.a, S.b, S.file
	if not a or not b or not file then
		wait_(body)
		return
	end
	local same = a == b
	local x, y = Derived.pieces(a, file.length, count), Derived.pieces(b, file.length, count)
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 34), Position = px(8, 3), Parent = body })
	UI.list(bar, 10, true)
	UI.seg(bar, { { 12, "12 pieces" }, { 25, "25" }, { 50, "50" } }, count, function(v)
		count = v
		p.rebuild()
	end)
	local first, second = Store.lapNames()
	local total = 0
	for k = 1, count do
		total += math.min(x[k], y[k])
	end
	UI.text(
		bar,
		if same
			then "Average speed in each piece of the lap. Choose a comparison car to see where time is won."
			else string.format("Up: %s is slower than %s. The quicker of the two in every piece would make %s.", first, second, UI.lapText(total)),
		{ size = 14, color = C.ink3, wrap = false }
	)
	local mid, good, bad = {}, {}, {}
	local each = file.length / count
	local top = 0
	for k = 1, count do
		mid[k] = (k - 0.5) * each / 1000
		if same then
			good[k], bad[k] = each / x[k] * 3.6, 0
		else
			local d = x[k] - y[k]
			good[k], bad[k] = math.min(0, d), math.max(0, d)
			top = math.max(top, math.abs(d))
		end
	end
	local marks, ends = {}, { file.sectors[1] / 1000, file.sectors[2] / 1000 }
	for i, s in ends do
		marks[i] = { x = s, text = `Sector {i + 1}`, color = C.ink3 }
	end
	local room = new("Frame", { Size = UDim2.new(1, -8, 1, -42), Position = px(4, 38), Parent = body })
	local series = {
		{
			name = if same then "Average speed" else "Quicker",
			kind = "bars",
			x = mid,
			y = good,
			color = GAIN,
		},
	}
	if not same then
		series[2] = { name = "Slower", kind = "bars", x = mid, y = bad, color = LOSS }
	end
	Chart.new(room, {
		size = UDim2.fromScale(1, 1),
		x = { label = "Distance, km", min = 0, max = file.length / 1000 },
		y = if same then { label = "km/h", zero = true } else { label = "s", min = -top * 1.12 - 0.002, max = top * 1.12 + 0.002 },
		series = series,
		lines = marks,
		after = function(g, X, _, b)
			-- the turns along the bottom edge
			local last = -99
			for _, q in file.corners do
				local at = X(q.s / 1000)
				g:line(at, b.y1 - 5, at, b.y1, C.ink3, 1)
				if at - last > 17 then
					g:text(tostring(q.n), at, b.y1 - 12, "center", C.ink3, 12)
					last = at
				end
			end
		end,
		read = function(v)
			local k = math.clamp(math.floor(v * 1000 / each) + 1, 1, count)
			local near, away = nil, 1e9
			for _, q in file.corners do
				local d = math.abs(q.s - (k - 0.5) * each)
				if d < away then
					near, away = q, d
				end
			end
			local where = `{math.floor((k - 1) * each)} to {math.floor(k * each)} m` .. (if near and away < each then `, turn {near.n}` else "")
			local own = string.format("%s\n%.3f s, %.0f km/h", where, x[k], each / x[k] * 3.6)
			return if same then own else `{own}\n{string.format("%.3f s, %.0f km/h", y[k], each / y[k] * 3.6)}\n{UI.signed(x[k] - y[k], 3)} s`
		end,
		seek = function(v)
			Store.seekS(math.clamp(v * 1000, 0, file.length - 1))
		end,
	})
end
LapStats.pieces = { title = "Pieces", flush = true, build = pieces, keys = { "a", "b", "file" } }

-- ---- figures ----------------------------------------------------------------------------------------------------------------
local function figures(body, _)
	local a, b = S.a, S.b
	if not a or not b or not a.ch.g then
		wait_(body)
		return
	end
	local same = a == b
	local x, y = Derived.stats(a), Derived.stats(b)
	local first, second = Store.lapNames()
	local scroll = UI.scroll(body, UDim2.fromScale(1, 1))
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = scroll })
	local columns = {}
	for i = 1, 2 do
		columns[i] = UI.box(holder, { pad = { 8, 4, 8, 8 }, gap = 8, size = UDim2.new(1 / 2, 0, 0, 0) })
		columns[i].Position = UDim2.fromScale((i - 1) / 2, 0)
	end
	local list = holder:FindFirstChildOfClass("UIListLayout")
	if list then
		list:Destroy()
	end
	local function tab(col, title, rows)
		local out = {}
		for i, q in rows do
			local name, unit, dp, u, v = q[1], q[2], q[3], q[4], q[5]
			local f = `%.{dp}f`
			local r = { name, string.format(f, u) .. unit }
			if not same then
				r[3] = string.format(f, v) .. unit
				r[4] = { UI.signed(u - v, dp), if math.abs(u - v) < 0.5 * 10 ^ -dp then C.ink3 else C.ink }
			end
			out[i] = r
		end
		UI.table(
			columns[col],
			if same then { { title, 2.6, true }, { first, 2 } } else { { title, 2.6, true }, { first, 1.6 }, { second, 1.6 }, { "Change", 1.3 } },
			out,
			{ height = 21 }
		)
	end
	tab(1, "Pedals, share of the lap", {
		{ "Full throttle, %", "", 1, x.full * 100, y.full * 100 },
		{ "Part throttle, %", "", 1, x.part * 100, y.part * 100 },
		{ "Braking, %", "", 1, x.brake * 100, y.brake * 100 },
		{ "Neither pedal, %", "", 1, x.coast * 100, y.coast * 100 },
		{ "Mean throttle, %", "", 1, x.throttle, y.throttle },
		{ "Braking zones", "", 0, x.brakes, y.brakes },
		{ "Gear changes", "", 0, x.shifts, y.shifts },
	})
	local gears = {}
	for k = 1, 8 do
		gears[k] = { `Gear {k}, %`, "", 1, x.gear[k] * 100, y.gear[k] * 100 }
	end
	tab(1, "Gears, share of the lap", gears)
	tab(2, "Speed", {
		{ "Average, km/h", "", 1, a.vMean * 3.6, b.vMean * 3.6 },
		{ "Top, km/h", "", 1, a.vMax * 3.6, b.vMax * 3.6 },
		{ "Slowest corner, km/h", "", 1, a.vMin * 3.6, b.vMin * 3.6 },
		{ "Time above 300 km/h, %", "", 1, x.over300 * 100, y.over300 * 100 },
		{ "Time in straight mode, %", "", 1, x.straight * 100, y.straight * 100 },
	})
	tab(2, "Grip", {
		{ "Mean load on the driver, g", "", 2, x.g, y.g },
		{ "Peak sideways, g", "", 2, a.peak.lat, b.peak.lat },
		{ "Peak braking, g", "", 2, a.peak.brake, b.peak.brake },
		{ "Peak acceleration, g", "", 2, a.peak.accel, b.peak.accel },
		{ "Time above 90 % of the grip, %", "", 1, x.hard * 100, y.hard * 100 },
	})
	tab(2, "Air", {
		{ "Mean front share of downforce, %", "", 1, x.abal, y.abal },
		{ "Mean downforce over drag", "", 2, x.ld, y.ld },
		{ "Energy lost to drag, MJ", "", 1, x.lossDrag, y.lossDrag },
		{ "Lowest front ride height, mm", "", 1, x.hF, y.hF },
		{ "Lowest rear ride height, mm", "", 1, x.hR, y.hR },
	})
	tab(1, "Tyres and brakes", {
		{ "Mean front surface, C", "", 0, x.tF, y.tF },
		{ "Mean rear surface, C", "", 0, x.tR, y.tR },
		{ "Hottest surface, C", "", 0, x.tMax, y.tMax },
		{ "Wear over the lap, %", "", 2, a.wearLap * 100, b.wearLap * 100 },
		{ "Hottest front brake, C", "", 0, a.brakeMax, b.brakeMax },
	})
	tab(2, "Energy", {
		{ "Spent by the motor, MJ", "", 2, a.energy.deployed / 1e6, b.energy.deployed / 1e6 },
		{ "Recovered, MJ", "", 2, a.energy.harvested / 1e6, b.energy.harvested / 1e6 },
		{ "Battery at the start, MJ", "", 2, a.energy.soc0 / 1e6, b.energy.soc0 / 1e6 },
		{ "Lowest battery, MJ", "", 2, x.socMin, y.socMin },
		{ "Battery at the end, MJ", "", 2, a.energy.socEnd / 1e6, b.energy.socEnd / 1e6 },
		{ "Fuel, kg", "", 3, a.fuelUsed, b.fuelUsed },
	})
end
LapStats.figures = { title = "Lap figures", least = 820, flush = true, build = figures, keys = { "a", "b" } }

return LapStats
