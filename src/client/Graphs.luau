--!native
-- A wall of graphs of the simulated lap that all follow one cursor. Counterpart of aero/src/labs/graphs.tsx.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Aero = require(Shared.engine.Aero)
local Lap = require(Shared.engine.Lap)
local Wavelet = require(Shared.engine.Wavelet)
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Chart = require(Client.Chart)
local Hud = require(Client.Hud)
local L = require(Client.Labs.Shared)
local Plot = require(Client.Plot)
local Sim = require(Client.Sim)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, new, px = UI.C, UI.new, UI.px
local S = Store.S
local SER, span, path = Chart.SER, Plot.span, Plot.path
local GRID, B_LINE = Color3.fromHex("#32322f"), Color3.fromHex("#98958e")
local seq, div = Canvas.seq, Canvas.div
local WHITE = Color3.new(1, 1, 1)
local PI = math.pi

local function shade(t)
	return Canvas.color(seq, t)
end
local function box(W, H, l, r)
	return { x0 = l or 42, y0 = 6, x1 = W - (r or 10), y1 = H - 32 }
end
local function kmh(c, i)
	return c.v[i] * 3.6
end

local PLOTS = {}
-- ---- grip cloud -------------------------------------------------------------------------------------------------------------
local view = { a = -0.7, e = 0.42 }
PLOTS[1] = function(c)
	local n = #c.s
	local v0, v1 = span({ c.v })
	local function Z(v)
		return (v - v0) / (v1 - v0)
	end
	local function project(W, H)
		local ca, sa, ce, se = math.cos(view.a), math.sin(view.a), math.cos(view.e), math.sin(view.e)
		-- the words around the foot of it stay on the graph from every side
		local k = math.min(W * 0.105, H * 0.125, (H * 0.46 - 9) / (5.65 * se + 2.7 * ce))
		return function(x, y, z)
			local u, v = x * ca - y * sa, x * sa + y * ca
			return W / 2 + u * k, H * 0.54 + v * se * k - (z - 0.5) * 5.4 * ce * k
		end
	end
	return {
		title = "Grip cloud",
		about = "Cornering and braking force at every speed. Drag to turn it.",
		spin = function(dx, dy)
			view.a -= dx * 0.01
			view.e = math.clamp(view.e + dy * 0.01, 0.08, 1.45)
		end,
		say = function(i)
			return string.format("%.1f g side, %.1f g forward, %.0f km/h", math.abs(c.ay[i]), c.ax[i], kmh(c, i))
		end,
		draw = function(g, W, H)
			local p = project(W, H)
			local function ring(z, r, color)
				local q = {}
				for k = 0, 48 do
					q[k + 1] = { p(r * math.cos(k / 24 * PI), r * math.sin(k / 24 * PI), z) }
				end
				path(g, q, color, 1)
			end
			for r = 1, 5 do
				ring(0, r, if r == 5 then C.line else GRID)
			end
			for z = 1, 4 do
				ring(z / 4, 5, GRID)
			end
			for _, q in { { 5, 0, "left" }, { -5, 0, "right" }, { 0, 5, "power" }, { 0, -5, "braking" } } do
				path(g, { { p(0, 0, 0) }, { p(q[1], q[2], 0) } }, GRID, 1)
				path(g, { { p(q[1], q[2], 0) }, { p(q[1], q[2], 1) } }, C.line, 1)
				local x, y = p(q[1] * 1.13, q[2] * 1.13, 0)
				g:text(q[3], x, y, "center")
			end
			-- how far the car reaches in each direction, in five speed bands
			for b = 0, 4 do
				local m = table.create(36, 0)
				for i = 1, n do
					if math.min(4, math.floor(Z(c.v[i]) * 5)) == b then
						local k = math.floor((math.atan2(c.ax[i], c.ay[i]) / (2 * PI) + 1) * 36) % 36 + 1
						m[k] = math.max(m[k], math.sqrt(c.ax[i] ^ 2 + c.ay[i] ^ 2))
					end
				end
				local xs, ys = {}, {}
				for k = 1, 36 do
					if m[k] > 0 then
						local t = (k - 0.5) / 36 * 2 * PI
						local x, y = p(m[k] * math.cos(t), m[k] * math.sin(t), (b + 0.5) / 5)
						table.insert(xs, x)
						table.insert(ys, y)
					end
				end
				if #xs > 2 then
					local col = shade(0.25 + b * 0.16)
					g:fill(xs, ys, col, 0.1)
					g:path(xs, ys, col, 1, 0.55, true)
				end
			end
			local pts = table.create(n)
			for i = 1, n do
				local x, y = p(c.ay[i], c.ax[i], Z(c.v[i]))
				pts[i] = { x, y, i }
				g:rect(x - 1.1, y - 1.1, 2.2, 2.2, shade(0.2 + 0.8 * Z(c.v[i])), 0.85)
			end
			g:text("height and colour: speed", 8, H - 9, "left")
			return pts
		end,
		live = function(m, W, H, i, pts)
			local p = project(W, H)
			local x0, y0 = p(0, 0, 0)
			local x1, y1 = p(c.ay[i], c.ax[i], 0)
			local x2, y2 = p(c.ay[i], c.ax[i], Z(c.v[i]))
			m.line(x0, y0, x1, y1, WHITE, 1, 0.4)
			m.line(x1, y1, x2, y2, WHITE, 1, 0.4)
			m.trail(pts, i, 45, SER[1], 2)
		end,
	}
end

-- ---- lap ring ---------------------------------------------------------------------------------------------------------------
local RINGS = {
	{
		function(c, i)
			return c.v[i] / 98
		end,
		SER[1],
		"line",
	},
	{
		function(c, i)
			return c.ay[i] / 5
		end,
		SER[2],
		"mid",
	},
	{
		function(c, i)
			return (c.throttle[i] - c.brake[i]) / 100
		end,
		SER[5],
		"pedal",
		SER[1],
	},
	{
		function(c, i)
			return c.ers[i] / 360
		end,
		SER[3],
		"mid",
		SER[2],
	},
}
PLOTS[2] = function(c, b, file)
	local n = #c.s
	local function geo(W, H)
		local R = math.min(W, H) / 2 - 17
		return R, R * 0.19, function(rad, s)
			local t = s / file.length * 2 * PI - PI / 2
			return W / 2 + rad * math.cos(t), H / 2 + rad * math.sin(t)
		end
	end
	return {
		title = "Lap ring",
		about = "One lap bent into a circle, clockwise from the start line. From the outside: speed, side force, pedals, electric motor.",
		say = function(i)
			return string.format("%.0f m, %.0f km/h, motor %.0f kW", c.s[i], kmh(c, i), c.ers[i])
		end,
		draw = function(g, W, H)
			local R, w, at = geo(W, H)
			local pts = table.create(n)
			for _, q in file.corners do
				path(g, { { at(R * 0.2, q.s) }, { at(R + 2, q.s) } }, GRID, 1)
				local x, y = at(R + 10, q.s)
				g:text(tostring(q.n), x, y, "center", nil, 12)
			end
			for k, q in RINGS do
				local o = R - (k - 1) * (w + R * 0.035)
				local base, amp = if q[3] == "line" then o - w else o - w / 2, if q[3] == "line" then w else w / 2
				g:dot(W / 2, H / 2, o, GRID, 1, 1)
				g:dot(W / 2, H / 2, o - w, GRID, 1, 1)
				local wide = math.max(1, 2 * PI * o / n * 1.15)
				for i = 1, n do
					local v = q[1](c, i)
					local x0, y0 = at(base, c.s[i])
					local x1, y1 = at(base + amp * v, c.s[i])
					g:line(x0, y0, x1, y1, if v < 0 and q[4] then q[4] else q[2], wide, if q[3] == "line" then 0.22 else 0.8)
					if k == 1 then
						pts[i] = { x1, y1, i }
					end
				end
				if k == 1 then
					if b then
						local o2 = table.create(#b.s)
						for i, s in b.s do
							o2[i] = { at(base + amp * q[1](b, i), s) }
						end
						path(g, o2, B_LINE, 1)
					end
					path(g, pts, q[2], 1.6)
				end
			end
			return pts
		end,
		live = function(m, W, H, i)
			local R, _, at = geo(W, H)
			local x0, y0 = at(R * 0.16, c.s[i])
			local x1, y1 = at(R + 3, c.s[i])
			m.line(x0, y0, x1, y1, WHITE, 1.4)
		end,
	}
end

-- ---- ride height map --------------------------------------------------------------------------------------------------------
PLOTS[3] = function(c, b)
	local N = 40
	local map = Sim.map(Store.active())
	local x0, x1 = span({ c.hF, if b then b.hF else {} }, 0.16)
	local y0, y1 = span({ c.hR, if b then b.hR else {} }, 0.14)
	local o = { lF = 0, lR = 0, d = 0 }
	local z = table.create(N + 1)
	for j = 0, N do
		z[j + 1] = table.create(N + 1)
		for i = 0, N do
			Aero.readMap(map, (x0 + (x1 - x0) * i / N) / 1000, (y0 + (y1 - y0) * j / N) / 1000, 0, o)
			z[j + 1][i + 1] = o.lF + o.lR
		end
	end
	local lo, hi = span(z)
	return {
		title = "Ride height map",
		about = "Lines join ride heights that give the same downforce in corner mode. The coloured track is where the car runs during the lap, from slow (dark) to fast (light).",
		say = function(i)
			return string.format("front %.1f mm, rear %.1f mm", c.hF[i], c.hR[i])
		end,
		draw = function(g, W, H)
			local q = box(W, H)
			g:field(q.x0, q.y0, q.x1 - q.x0, q.y1 - q.y0, function(u, v)
				local X, Y = u * N, (1 - v) * N
				local i, j = math.min(N - 1, math.floor(X)), math.min(N - 1, math.floor(Y))
				local fx, fy = X - i, Y - j
				local p, r = z[j + 1], z[j + 2]
				local w = (p[i + 1] * (1 - fx) + p[i + 2] * fx) * (1 - fy) + (r[i + 1] * (1 - fx) + r[i + 2] * fx) * fy
				local red, gr, bl = seq((w - lo) / (hi - lo) * 0.5)
				return red, gr, bl, 0.75
			end)
			local x, y = Plot.axes(g, q, { x0, x1, "front ride height, mm" }, { y0, y1, "rear, mm" }, false)
			local cw, ch = (q.x1 - q.x0) / N, (q.y1 - q.y0) / N
			local step = (hi - lo) / 13
			local line = Color3.fromHex("#dff3f8")
			for k = 1, 12 do
				local l = lo + k * step
				local mark
				for j = 0, N - 1 do
					local p, r = z[j + 1], z[j + 2]
					for i = 0, N - 1 do
						local v = { p[i + 1], p[i + 2], r[i + 2], r[i + 1] }
						if math.min(v[1], v[2], v[3], v[4]) < l and math.max(v[1], v[2], v[3], v[4]) >= l then
							local P = { { i, j }, { i + 1, j }, { i + 1, j + 1 }, { i, j + 1 } }
							local hits = {}
							for e = 1, 4 do
								local m = e % 4 + 1
								if (v[e] < l) ~= (v[m] < l) then
									local t = (l - v[e]) / (v[m] - v[e])
									table.insert(hits, q.x0 + (P[e][1] + (P[m][1] - P[e][1]) * t) * cw)
									table.insert(hits, q.y1 - (P[e][2] + (P[m][2] - P[e][2]) * t) * ch)
								end
							end
							for e = 1, #hits - 3, 4 do
								g:line(hits[e], hits[e + 1], hits[e + 2], hits[e + 3], line, if k % 3 == 0 then 1.3 else 0.7, 0.33)
								if i == 6 + k * 2 then
									mark = { hits[e], hits[e + 1] }
								end
							end
						end
					end
				end
				if k % 3 == 0 and mark then
					g:text(string.format("%.1f", l), mark[1], mark[2] - 7, "center", C.ink, 12)
				end
			end
			if b then
				local other = {}
				for i, v in b.hF do
					other[i] = { x(v), y(b.hR[i]) }
				end
				path(g, other, B_LINE, 1)
			end
			local v0, v1 = span({ c.v })
			local pts = {}
			for i, v in c.hF do
				pts[i] = { x(v), y(c.hR[i]), i }
			end
			path(g, pts, function(i)
				local t = (c.v[i] - v0) / (v1 - v0)
				return Color3.fromRGB(110 + 145 * t, 20 + 150 * t, 16 + 130 * t)
			end, 2)
			return pts
		end,
		live = function(m, W, H, i, pts)
			local q, a = box(W, H), pts[i]
			if a then
				m.line(q.x0, a[2], q.x1, a[2], WHITE, 1, 0.27)
				m.line(a[1], q.y0, a[1], q.y1, WHITE, 1, 0.27)
			end
		end,
	}
end

-- ---- corner fingerprints ----------------------------------------------------------------------------------------------------
local DIMS = {
	{ "Entry", "km/h", 0 },
	{ "Braking", "g", 1 },
	{ "Apex", "km/h", 0 },
	{ "Side force", "g", 1 },
	{ "Downforce", "kN", 1 },
	{ "Outer tyre", "kN", 1 },
	{ "Front brake", "°C", 0 },
	{ "Exit", "km/h", 0 },
}
PLOTS[4] = function(c, _, file)
	local n = #c.s
	local st = file.length / n
	local rows = {}
	for r, q in file.corners do
		local k = math.floor(q.s / st + 0.5)
		local function best(a, b, f, low)
			local v = if low then math.huge else -math.huge
			for i = math.floor(a / st + 0.5), math.floor(b / st) do
				local w = f((k + i) % n + 1)
				v = if low then math.min(v, w) else math.max(v, w)
			end
			return v
		end
		local i0 = k % n + 1
		for i = -math.floor(45 / st + 0.5), math.floor(45 / st) do
			local j = (k + i) % n + 1
			if c.v[j] < c.v[i0] then
				i0 = j
			end
		end
		local function speed(i)
			return kmh(c, i)
		end
		rows[r] = {
			n = q.n,
			name = q.name,
			i = i0,
			v = {
				best(-200, 0, speed),
				math.max(0, -best(-200, 0, function(i)
					return c.ax[i]
				end, true)),
				kmh(c, i0),
				best(-45, 45, function(i)
					return math.abs(c.ay[i])
				end),
				(c.aeroF[i0] + c.aeroR[i0]) / 1000,
				best(-45, 45, function(i)
					return math.max(c.zFL[i], c.zFR[i], c.zRL[i], c.zRR[i])
				end) / 1000,
				best(-60, 60, function(i)
					return c.bF[i]
				end),
				best(0, 150, speed),
			},
		}
	end
	local R = {}
	for k = 1, #DIMS do
		local l = {}
		for i, r in rows do
			l[i] = r.v[k]
		end
		R[k] = { span({ l }) }
	end
	local function xy(W, H, k, v)
		local d = R[k][2] - R[k][1]
		return 30 + (k - 1) / (#DIMS - 1) * (W - 60), H - 24 - (v - R[k][1]) / (if d > 0 then d else 1) * (H - 68)
	end
	local function at(i)
		local best, who = math.huge, rows[1]
		for _, r in rows do
			local d = math.abs(r.i - i)
			d = math.min(d, n - d)
			if d < best then
				best, who = d, r
			end
		end
		return who
	end
	local function curve(W, H, v)
		local q = {}
		for k = 1, #v do
			local x1, y1 = xy(W, H, k, v[k])
			if k > 1 then
				local x0, y0 = xy(W, H, k - 1, v[k - 1])
				for e = 1, 10 do
					local t = e / 11
					q[#q + 1] = { x0 + (x1 - x0) * (1.5 * t * (1 - t) + t ^ 3), y0 + (y1 - y0) * t * t * (3 - 2 * t) }
				end
			end
			q[#q + 1] = { x1, y1 }
		end
		return q
	end
	return {
		title = "Corner fingerprints",
		about = "Every corner is one line across eight measurements. Colour shows apex speed. The red line is the corner nearest the car.",
		dot = false,
		say = function(i)
			local r = at(i)
			return string.format("turn %s%s, apex %.0f km/h", tostring(r.n), if r.name then ` {r.name}` else "", r.v[3])
		end,
		draw = function(g, W, H)
			local pts = {}
			for k, q in DIMS do
				local x, y0 = xy(W, H, k, R[k][1])
				local _, y1 = xy(W, H, k, R[k][2])
				g:line(x, y0, x, y1, C.line, 1)
				g:text(
					q[1],
					if k == 1 then x - 20 elseif k == #DIMS then x + 22 else x,
					if W < 470 and k % 2 == 0 then 21 else 8,
					if k == 1 then "left" elseif k == #DIMS then "right" else "center",
					C.ink2,
					12.5
				)
				g:text(string.format(`%.{q[3]}f`, R[k][2]), x, 34, "center", nil, 12)
				g:text(string.format(`%.{q[3]}f`, R[k][1]) .. (if W < 470 then "" else ` {q[2]}`), x, H - 10, "center", nil, 12)
			end
			for _, r in rows do
				local d = R[3][2] - R[3][1]
				path(g, curve(W, H, r.v), shade(0.25 + 0.75 * (r.v[3] - R[3][1]) / (if d > 0 then d else 1)), 1.3, 0.7)
				for k, v in r.v do
					local x, y = xy(W, H, k, v)
					table.insert(pts, { x, y, r.i })
					g:rect(x - 1.5, y - 1.5, 3, 3, C.ink3)
				end
			end
			return pts
		end,
		live = function(m, W, H, i)
			local r = at(i)
			local last
			for _, q in curve(W, H, r.v) do
				if last then
					m.line(last[1], last[2], q[1], q[2], SER[1], 2.6)
				end
				last = q
			end
		end,
	}
end

-- ---- rhythm -----------------------------------------------------------------------------------------------------------------
local F0, F1, ROWS, COLS = 0.04, 3, 36, 200
PLOTS[5] = function(c)
	local n, T = #c.t, c.t[#c.t]
	local y, j = table.create(1024), 1
	for i = 0, 1023 do
		local t = i / 1024 * T
		while j < n - 1 and c.t[j + 1] < t do
			j += 1
		end
		local w = (t - c.t[j]) / math.max(1e-6, c.t[j + 1] - c.t[j])
		y[i + 1] = c.ax[j] + (c.ax[j + 1] - c.ax[j]) * math.min(1, w)
	end
	local freq = {}
	for k = 0, ROWS - 1 do
		freq[k + 1] = F0 * (F1 / F0) ^ (k / (ROWS - 1))
	end
	local z = Wavelet.scalogram(y, T / 1024, freq, COLS)
	local _, max = span(z)
	return {
		title = "Rhythm of braking and power",
		about = "Wavelet map of forward force. Bright patches show how quickly the car swaps between braking and accelerating. Slow swings are at the bottom, sharp ones at the top.",
		say = function(i)
			return string.format("%.1f s, %.1f g forward", c.t[i], c.ax[i])
		end,
		draw = function(g, W, H)
			local q = box(W, H)
			g:field(q.x0, q.y0, q.x1 - q.x0, q.y1 - q.y0, function(u, v)
				local X, Y = u * (COLS - 1), (1 - v) * (ROWS - 1)
				local i, k = math.min(COLS - 2, math.floor(X)), math.min(ROWS - 2, math.floor(Y))
				local fx, fy = X - i, Y - k
				local a, b = z[k + 1], z[k + 2]
				local w = (a[i + 1] * (1 - fx) + a[i + 2] * fx) * (1 - fy) + (b[i + 1] * (1 - fx) + b[i + 2] * fx) * fy
				local t = math.sqrt(math.max(0, w) / max)
				local r, gr, bl = seq(t)
				local s = math.min(1, t * 3.2)
				return 14 + (r - 14) * s, 16 + (gr - 16) * s, 19 + (bl - 19) * s, 1
			end)
			local function Y(f)
				return q.y1 - math.log(f / F0) / math.log(F1 / F0) * (q.y1 - q.y0)
			end
			local function X(t)
				return q.x0 + t / T * (q.x1 - q.x0)
			end
			for _, f in { 0.05, 0.1, 0.2, 0.5, 1, 2 } do
				g:line(q.x0 - 3, Y(f), q.x1, Y(f), WHITE, 1, 0.08)
				g:text(tostring(f), q.x0 - 6, Y(f), "right", nil, 12)
			end
			for t = 0, T, 10 do
				g:text(tostring(t), X(t), q.y1 + 10, "center", nil, 12)
			end
			g:text("lap time, s", q.x1, q.y1 + 24, "right", C.ink2, 12.5)
			g:text("swings per second", q.x0 + 5, q.y0 + 9, "left", C.ink, 12.5)
			-- the signal itself, along the bottom of the map
			local lo, hi = span({ c.ax })
			local pts = {}
			for i = 1, n do
				pts[i] = { X(c.t[i]), q.y1 - 3 - (c.ax[i] - lo) / (hi - lo) * (q.y1 - q.y0) * 0.24, i }
			end
			path(g, pts, WHITE, 1, 0.7)
			return pts
		end,
		live = function(m, W, H, i, pts)
			local q = box(W, H)
			if pts[i] then
				m.line(pts[i][1], q.y0, pts[i][1], q.y1, WHITE, 1)
			end
		end,
	}
end

-- ---- gears ------------------------------------------------------------------------------------------------------------------
PLOTS[6] = function(c)
	local n = #c.s
	local T = c.t[n]
	return {
		title = "Gear map",
		about = "Engine speed against road speed. Each fan line is one gear. The bars show how long the engine spends at each speed.",
		say = function(i)
			return string.format("gear %.0f, %.0f rpm, %.0f km/h", c.gear[i], c.rpm[i], kmh(c, i))
		end,
		draw = function(g, W, H)
			local q = box(W, H, 46, 58)
			local x0, x1 = span({ c.v }, 0.06)
			x0, x1 = x0 * 3.6, x1 * 3.6
			local y0, y1 = span({ c.rpm }, 0.07)
			y0, y1 = y0 / 1000, y1 / 1000
			local x, y = Plot.axes(g, q, { x0, x1, "speed, km/h" }, { y0, y1, "thousand rpm" })
			for k = 1, 8 do
				local s, m = 0, 0
				for i = 1, n do
					if math.floor(c.gear[i] + 0.5) == k then
						s += c.rpm[i] / kmh(c, i) / 1000
						m += 1
					end
				end
				if m > 0 then
					local e, col = s / m, shade(0.25 + k * 0.09)
					local a, b = math.max(x0, y0 / e), math.min(x1, y1 / e)
					if b > a then
						g:line(x(a), y(a * e), x(b), y(b * e), col, 1, 0.35)
						g:text(tostring(k), x(b) - 5, y(b * e) + 9, "right", col, 12.5)
					end
				end
			end
			local pts = table.create(n)
			for i = 1, n do
				pts[i] = { x(kmh(c, i)), y(c.rpm[i] / 1000), i }
				if i > 1 and math.floor(c.gear[i] + 0.5) ~= math.floor(c.gear[i - 1] + 0.5) then
					g:line(pts[i - 1][1], pts[i - 1][2], pts[i][1], pts[i][2], C.line2, 0.8)
				end
			end
			for i, p in pts do
				g:rect(p[1] - 1.4, p[2] - 1.4, 2.8, 2.8, shade(0.25 + c.gear[i] * 0.09))
			end
			local B = 22
			local h, m = table.create(B, 0), 0
			for i = 2, n do
				local k = math.clamp(math.floor((c.rpm[i] / 1000 - y0) / (y1 - y0) * B) + 1, 1, B)
				h[k] += c.t[i] - c.t[i - 1]
				m = math.max(m, h[k])
			end
			local bh = (q.y1 - q.y0) / B
			for k, v in h do
				if v > 0 then
					g:rect(q.x1 + 5, q.y1 - k * bh + 1, v / m * 46, math.max(1, bh - 2), SER[2])
				end
			end
			g:text(string.format("%.0f %% most", m / T * 100), q.x1 + 54, q.y1 + 10, "right", nil, 12)
			return pts
		end,
		live = function(m, _, _, i, pts)
			m.trail(pts, i, 40, WHITE, 1.6)
		end,
	}
end

-- ---- battery ----------------------------------------------------------------------------------------------------------------
PLOTS[7] = function(c, b)
	return {
		title = "Battery path",
		about = "Battery charge against speed over the lap. Red stretches spend energy, cyan stretches put it back.",
		say = function(i)
			return string.format("%.2f MJ, motor %.0f kW", c.soc[i], c.ers[i])
		end,
		draw = function(g, W, H)
			local q = box(W, H)
			local v0, v1 = span({ c.v }, 0.05)
			local e0, e1 = span({ c.soc, if b then b.soc else {} }, 0.06)
			local x, y = Plot.axes(g, q, { v0 * 3.6, v1 * 3.6, "speed, km/h" }, { e0, e1, "battery, MJ" })
			if b then
				local o = {}
				for i, v in b.v do
					o[i] = { math.clamp(x(v * 3.6), q.x0, q.x1), y(b.soc[i]) }
				end
				path(g, o, B_LINE, 1, 0.6)
			end
			local pts = {}
			for i, v in c.v do
				pts[i] = { x(v * 3.6), y(c.soc[i]), i }
			end
			path(g, pts, function(i)
				return Canvas.color(div, 0.5 + c.ers[i] / 700)
			end, 2.2)
			for i = 60, #pts - 3, 90 do
				local p, r = pts[i], pts[i + 2]
				local dx, dy = r[1] - p[1], r[2] - p[2]
				local d = math.sqrt(dx * dx + dy * dy)
				if d > 0.8 then
					dx, dy = dx / d, dy / d
					g:fill(
						{ p[1] + dx * 5, p[1] - dx * 3 - dy * 3.4, p[1] - dx * 3 + dy * 3.4 },
						{ p[2] + dy * 5, p[2] - dy * 3 + dx * 3.4, p[2] - dy * 3 - dx * 3.4 },
						C.ink2,
						1
					)
				end
			end
			return pts
		end,
		live = function(m, _, _, i, pts)
			m.trail(pts, i, 50, WHITE, 2)
		end,
	}
end

-- ---- barcode ----------------------------------------------------------------------------------------------------------------
local function of(k)
	return function(c, i)
		return c[k][i]
	end
end
local BARS = {
	{ "Speed", of("v") },
	{ "Throttle", of("throttle") },
	{ "Brake", of("brake") },
	{ "Gear", of("gear") },
	{ "Steering", of("steer"), true },
	{ "Side force", of("ay"), true },
	{
		"Downforce",
		function(c, i)
			return c.aeroF[i] + c.aeroR[i]
		end,
	},
	{ "Drag", of("drag") },
	{ "Engine", of("ice") },
	{ "Motor", of("ers"), true },
	{ "Battery", of("soc") },
	{
		"Load left",
		function(c, i)
			return c.zFL[i] + c.zRL[i]
		end,
	},
	{
		"Load right",
		function(c, i)
			return c.zFR[i] + c.zRR[i]
		end,
	},
	{ "Front brake", of("bF") },
	{
		"Front tyre",
		function(c, i)
			return (c.tFL[i] + c.tFR[i]) / 2
		end,
	},
	{
		"Rear tyre",
		function(c, i)
			return (c.tRL[i] + c.tRR[i]) / 2
		end,
	},
}
local HELD = { SER[2], SER[3], SER[1], SER[6], SER[4], Color3.fromHex("#6f66c9"), C.ink3 }
PLOTS[8] = function(c, _, file)
	local n, X0 = #c.s, 74
	local D = {}
	for k, q in BARS do
		local v = table.create(n)
		for i = 1, n do
			v[i] = q[2](c, i)
		end
		local lo, hi = span({ v })
		local m = math.max(math.abs(lo), math.abs(hi), 1e-9)
		for i = 1, n do
			v[i] = if q[3] then 0.5 + v[i] / m / 2 else (v[i] - lo) / (if hi > lo then hi - lo else 1)
		end
		D[k] = v
	end
	return {
		title = "Lap barcode",
		about = "Sixteen signals as colour, dark for low and light for high. Signals that swing both ways go from cyan to red. The last row shows what holds the car back.",
		dot = false,
		say = function(i)
			return string.format("%.0f m, held back by %s", c.s[i], string.lower(Lap.LIMIT[math.floor(c.lim[i] + 0.5) + 1] or "nothing"))
		end,
		draw = function(g, W, H)
			local N = #BARS + 1
			local w, h = W - X0 - 10, (H - 26) / N
			for k = 1, N do
				local y = 4 + (k - 1) * h
				g:field(X0, y, w, math.max(1, h - 1.5), function(u)
					local i = math.min(n, math.floor(u * n) + 1)
					if k == N then
						local r, gr, b = Canvas.rgb(HELD[math.floor(c.lim[i] + 0.5) + 1] or C.ink3)
						return r, gr, b, 1
					end
					local r, gr, b = (if BARS[k][3] then div else seq)(D[k][i])
					return r, gr, b, 1
				end)
				g:text(if k < N then BARS[k][1] else "Held back by", X0 - 6, y + h / 2, "right", C.ink2, 12)
			end
			local last = 0
			for _, q in file.corners do
				local x = X0 + q.s / file.length * w
				g:line(x, H - 22, x, H - 18, C.ink3, 1)
				if x - last > 15 then
					g:text(tostring(q.n), x, H - 10, "center", nil, 12)
					last = x
				end
			end
			local pts = {}
			for k = 0, N - 1, 2 do
				for i = 1, n, 3 do
					table.insert(pts, { X0 + (i - 1) / n * w, 4 + (k + 0.5) * h, i })
				end
			end
			return pts
		end,
		live = function(m, W, H, i)
			local x = X0 + (i - 1) / #c.s * (W - X0 - 10)
			m.line(x, 2, x, H - 22, WHITE, 1.5)
		end,
	}
end

local Graphs = {}
local function build(body, p)
	local a, file = S.a, S.file
	if not a or not file then
		new("TextLabel", {
			Text = "Calculating the lap",
			TextSize = 16,
			FontFace = UI.F.text,
			TextColor3 = C.ink3,
			Size = UDim2.fromScale(1, 1),
			Parent = body,
		})
		return
	end
	local c, b = a.ch, if S.b and S.b ~= a then S.b.ch else nil
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 42), Position = px(8, 3), Parent = body })
	UI.list(bar, 12, true)
	local t = new("Frame", { Size = px(L.span(230), 36), LayoutOrder = UI.order(bar), Parent = bar })
	L.transport(t, p)
	local first, second = Store.lapNames()
	UI.rest(bar, `{first}. {if b then `Grey line: {second}. ` else ""}{UI.words("Click")} any graph to move the car there.`)
	local room = UI.scroll(body, UDim2.new(1, 0, 1, -46), px(0, 46))
	local layout = room:FindFirstChildOfClass("UIListLayout")
	if layout then
		layout:Destroy()
	end
	room.AutomaticCanvasSize = Enum.AutomaticSize.None
	local made = {}
	local function place(W, H)
		local cols = if W >= 1000 then 3 elseif W >= 560 then 2 else 1
		local rows = math.ceil(#PLOTS / cols)
		local h = math.max(286, (H - 1) / rows)
		for i, q in made do
			local x, y = (i - 1) % cols, (i - 1) // cols
			q.gui.Size = UDim2.new(1 / cols, -1, 0, h - 1)
			q.gui.Position = UDim2.new(x / cols, 0, 0, y * h)
		end
		room.CanvasSize = UDim2.fromOffset(0, rows * h * UI.scale)
	end
	local W, H = 0, 0
	local alive = true
	p.done(function()
		alive = false
	end)
	-- one graph a frame, so opening the tab never stalls
	task.spawn(function()
		for k, make in PLOTS do
			if not alive then
				return
			end
			local o = make(c, b, file)
			o.at = function()
				return (Store.indexAt(a, S.t))
			end
			o.pick = function(i)
				Store.seekS(c.s[i])
			end
			made[k] = Plot.new(room, o)
			if W > 0 then
				place(W, H)
			end
			task.wait()
		end
	end)
	Hud.sized(room, function(w, h)
		W, H = w, h
		place(w, h)
	end)
	p.on({ "t" }, function()
		for _, q in made do
			q.move()
		end
	end)
end
Graphs.tab = { title = "Graphs", flush = true, three = false, build = build, keys = { "a", "b", "file" } }
return Graphs
