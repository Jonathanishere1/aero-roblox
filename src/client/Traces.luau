--!native
-- Stacked channels over lap distance (or time) with one shared cursor. Click holds the cursor, the wheel zooms, dragging pans.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Chart = require(Client.Chart)
local Hud = require(Client.Hud)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S

local Traces = {}
Traces.LAP = {
	get = function()
		return S.s
	end,
	seek = function(s)
		Store.seekS(s)
	end,
	keys = { "s" },
	tick = function(v, step)
		return string.format(if step < 500 then "%.2f km" else "%.1f km", v / 1000)
	end,
	steps = { 100, 200, 250, 500, 1000, 2000 },
	least = 120,
}

local LM, RM, TM, BM = 46, 92, 17, 19
local function short(v)
	local a = math.abs(v)
	local t = if a >= 1000 then string.format("%.1fk", v / 1000) elseif a >= 20 then string.format("%.0f", v) else string.format("%.1f", v)
	return (string.gsub(t, "^%-", "\u{2212}"))
end

--[[ o: s (list), traces = { { name, unit, h, dp, zero, min, max, step, low, lines = { { y, color, dash, fill, k } } } },
	marks = { { s, n } }, bands = { { from, to } }, turns = { { from, to } }, sectors = { s, s }, length, src.
	low writes the lowest value at every mark and the highest of the part on show. ]]
function Traces.new(parent, p, o)
	local src = o.src or Traces.LAP
	local gui = new("TextButton", {
		Text = "",
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		LayoutOrder = UI.order(parent),
		Parent = parent,
	})
	local live = new("Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = gui })
	local line = new("Frame", { BackgroundColor3 = C.white, BackgroundTransparency = 0.2, Size = px(1, 10), ZIndex = 5, Parent = live })
	local from, to = 0, o.length
	local canvas, W, H = nil, 0, 0
	local geo, reads = {}, {}
	local self = { gui = gui }
	local function X(v)
		return LM + (v - from) / (to - from) * (W - LM - RM)
	end
	local cursor
	local function draw()
		if W < 160 or H < 40 or #o.s < 2 then
			return
		end
		if canvas and canvas.w == W and canvas.h == H then
			canvas:clear()
		else
			if canvas then
				canvas:destroy()
			end
			canvas = Canvas.new(gui, W, H)
		end
		for _, r in reads do
			r.row:Destroy()
		end
		geo, reads = {}, {}
		local s, n = o.s, #o.s
		local ds = o.length / n
		local i0, i1 = math.max(1, math.floor(from / ds)), math.min(n, math.ceil(to / ds) + 2)
		local total = 0
		for _, t in o.traces do
			total += t.h or 1
		end
		local right = W - RM
		for _, q in o.bands or {} do
			local parts = if q.from < q.to then { { q.from, q.to } } else { { q.from, o.length }, { 0, q.to } }
			for _, b in parts do
				local a, c = math.clamp(X(b[1]), LM, right), math.clamp(X(b[2]), LM, right)
				canvas:rect(a, TM, c - a, H - TM - BM, C.cyan, 0.06)
			end
		end
		-- where the car is turning hard
		for _, q in o.turns or {} do
			local a, c = math.clamp(X(q[1]), LM, right), math.clamp(X(q[2]), LM, right)
			if c > a then
				canvas:rect(a, TM, c - a, H - TM - BM, C.white, 0.035)
			end
		end
		for i, v in o.sectors or {} do
			local x = X(v)
			if x > LM and x < right then
				canvas:rect(math.floor(x), TM - 4, 1, H - TM - BM + 4, C.ink3, 0.55)
				canvas:text(`S{i + 1}`, x + 4, H - BM - 7, "left", C.ink3, 11.5, F.head)
			end
		end
		local lastX = -99
		for _, m in o.marks or {} do
			local x = X(m.s)
			if x >= LM and x <= right then
				canvas:rect(math.floor(x), TM, 1, H - TM - BM, Color3.fromHex("#32322f"))
				if x - lastX > 16 then
					canvas:text(tostring(m.n), x, 9, "center", C.ink3, 12, F.head)
					lastX = x
				end
			end
		end
		local y = TM
		local free = H - TM - BM
		local pxn = right - LM
		for ti, t in o.traces do
			local h = free * (t.h or 1) / total - 5
			local lo, hi = t.min or 1e9, t.max or -1e9
			for _, l in t.lines do
				local k = l.k or 1
				for i = i0, i1 do
					local v = l.y[i]
					if v and v == v then
						v *= k
						if not t.min then
							lo = math.min(lo, v)
						end
						if not t.max then
							hi = math.max(hi, v)
						end
					end
				end
			end
			if t.zero then
				lo, hi = math.min(lo, 0), math.max(hi, 0)
			end
			if hi - lo < 2e-3 * (if t.dp and t.dp > 0 then 10 ^ (2 - t.dp) else 100) then
				local m, w = (hi + lo) / 2, 2 * 10 ^ -(t.dp or 0)
				lo, hi = t.min or m - w, t.max or m + w
			end
			local pad = (hi - lo) * 0.06
			lo, hi = t.min or lo - pad, t.max or hi + pad
			geo[ti] = { y = y, h = h, lo = lo, hi = hi }
			local function Y(v)
				return y + h - (v - lo) / (hi - lo) * h
			end
			canvas:rect(LM, math.floor(y), pxn, 1, C.line)
			canvas:rect(LM, math.floor(y + h), pxn, 1, C.line)
			if h > 26 then
				-- round values up the side
				local st = if t.step and hi - lo < 12 then 2 else Chart.nice(hi - lo, h / 19)
				while t.step and st / (hi - lo) * h < 13 do
					st *= 2
				end
				for v = math.ceil(lo / st - 1e-6) * st, hi + st * 1e-6, st do
					local at = Y(v)
					if at > y + 2 and at < y + h - 1 then
						canvas:rect(LM, math.floor(at), pxn, 1, C.line, 0.55)
					end
					if at > y + 4 and at < y + h - 3 then
						canvas:text(if hi >= 1000 then short(v) else Chart.short(v, st), LM - 5, at, "right", C.ink3, 11.5, F.num)
					end
				end
			else
				-- too low for a scale: only the highest round value
				local st = if t.step then 1 else Chart.nice(hi - lo, 2)
				local v = math.floor(hi / st + 1e-6) * st
				canvas:text(
					if hi >= 1000 then short(v) else Chart.short(v, st),
					LM - 5,
					math.clamp(Y(v), y + 6, y + math.max(6, h - 4)),
					"right",
					C.ink3,
					11.5,
					F.num
				)
			end
			if lo < 0 and hi > 0 then
				canvas:rect(LM, math.floor(Y(0)), pxn, 1, C.line2)
			end
			-- the comparison goes underneath
			local order = {}
			for _, l in t.lines do
				if l.dash then
					table.insert(order, l)
				end
			end
			for _, l in t.lines do
				if not l.dash then
					table.insert(order, l)
				end
			end
			for _, l in order do
				local k = l.k or 1
				local xs, ys, m = {}, {}, 0
				local per = (i1 - i0) / pxn
				if per > 2 and not t.step then
					-- the highest and lowest value under each column, so short spikes stay visible
					for q = 0, math.floor(pxn) do
						local j0 = math.floor(i0 + q * per)
						local j1 = math.min(i1, math.floor(i0 + (q + 1) * per))
						local mn, mx = 1e9, -1e9
						for j = j0, j1 do
							local v = l.y[j] * k
							mn, mx = math.min(mn, v), math.max(mx, v)
						end
						m += 1
						xs[m], ys[m] = X(s[j0]), Y(mn)
						if mx - mn > (hi - lo) / h then
							m += 1
							xs[m], ys[m] = xs[m - 1], Y(mx)
						end
					end
				else
					for i = i0, i1 do
						local x = X(s[i])
						if t.step and m > 0 then
							m += 1
							xs[m], ys[m] = x, ys[m - 1]
						end
						m += 1
						xs[m], ys[m] = x, Y((l.y[i] or 0) * k)
					end
				end
				for i = 1, m do
					xs[i], ys[i] = math.clamp(xs[i], LM, right), math.clamp(ys[i], y, y + h)
				end
				if l.fill and m > 1 then
					local fx, fy = table.clone(xs), table.clone(ys)
					local z = math.clamp(Y(math.max(lo, 0)), y, y + h)
					table.insert(fx, xs[m])
					table.insert(fy, z)
					table.insert(fx, xs[1])
					table.insert(fy, z)
					canvas:fill(fx, fy, l.color, 0.13)
				end
				canvas:path(xs, ys, l.color, if l.dash then 1.1 else 1.5, if l.dash then 0.75 else 1)
			end
			if t.low and h > 58 then
				local l = t.lines[1]
				local k, before = l.k or 1, -99
				for _, m in o.marks or {} do
					local x = X(m.s)
					if x > LM + 8 and x < right - 8 and x - before > 25 then
						local at, least = 1, math.huge
						for i = math.max(1, math.floor((m.s - 70) / ds) + 1), math.min(n, math.floor((m.s + 70) / ds) + 1) do
							if l.y[i] < least then
								at, least = i, l.y[i]
							end
						end
						-- only where the car really slows, not in a kink taken flat
						if least * k < lo + (hi - lo) * 0.88 then
							local yy = Y(least * k)
							canvas:text(string.format("%.0f", least * k), X(s[at]), if yy + 9 < y + h - 3 then yy + 9 else yy - 9, "center", C.ink, 11.5, F.num)
							before = x
						end
					end
				end
				local at, most = i0, -math.huge
				for i = i0, i1 do
					if l.y[i] > most then
						at, most = i, l.y[i]
					end
				end
				canvas:text(
					string.format("%.0f", most * k),
					math.clamp(X(s[at]), LM + 60, math.max(LM + 60, right - 14)),
					Y(most * k) + 9,
					"center",
					C.ink,
					11.5,
					F.num
				)
			end
			if h > 15 then
				local l = canvas:text(t.name, LM + 4, y + 9, "left", C.ink2, 13, F.head)
				l.BackgroundColor3, l.BackgroundTransparency = C.panel, 0.25
				l.AutomaticSize, l.Size = Enum.AutomaticSize.X, px(0, 15)
			end
			-- numbers at the cursor
			for j = 1, math.min(#t.lines, if h > 26 then (if h > 58 then 4 else 2) else 1) do
				local l = t.lines[j]
				local row = new("Frame", { Size = px(RM - 8, 14), Position = px(right + 7, y + (j - 1) * 14), Parent = live })
				new("Frame", { BackgroundColor3 = l.color, Size = px(7, 3), Position = px(0, 6), Parent = row })
				local v = new("TextLabel", {
					Text = "",
					TextSize = 12,
					FontFace = F.num,
					TextColor3 = C.ink,
					TextXAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -11, 1, 0),
					Position = px(11, 0),
					Parent = row,
				})
				local dot = new("Frame", {
					BackgroundColor3 = l.color,
					Size = px(6, 6),
					AnchorPoint = Vector2.new(0.5, 0.5),
					ZIndex = 6,
					Parent = live,
				}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
				row.Destroying:Connect(function()
					dot:Destroy()
				end)
				table.insert(reads, { row = row, v = v, dot = dot, l = l, t = t, g = geo[ti], unit = j == 1 })
			end
			y += h + 5
		end
		local step = src.steps[#src.steps]
		for _, q in src.steps do
			if (to - from) / q < math.max(2, pxn / 64) then
				step = q
				break
			end
		end
		for v = math.ceil(from / step) * step, to, step do
			canvas:text(src.tick(v, step), X(v), H - 8, "center", C.ink3, 11.5, F.num)
		end
		canvas:flush()
		cursor()
	end
	cursor = function()
		if not canvas then
			return
		end
		local at = src.get()
		local x = X(at)
		local on = x >= LM and x <= W - RM
		line.Visible = on
		line.Position, line.Size = px(math.floor(x), TM), px(1, H - TM - BM)
		local n = #o.s
		local i = math.clamp(math.floor(at / (o.length / n) + 0.5) + 1, 1, n)
		for _, r in reads do
			local v = (r.l.y[i] or 0) * (r.l.k or 1)
			r.v.Text = UI.num(v, r.t.dp) .. (if r.unit and r.t.unit ~= "" then ` {r.t.unit}` else "")
			r.dot.Visible = on
			r.dot.Position = px(x, math.clamp(r.g.y + r.g.h - (v - r.g.lo) / (r.g.hi - r.g.lo) * r.g.h, r.g.y, r.g.y + r.g.h))
		end
	end
	Hud.sized(gui, function(w, h)
		W, H = w, h
		draw()
	end)
	p.on(src.keys, function()
		cursor()
	end)

	-- pointer
	local press
	local function value(x)
		return math.clamp(from + ((x - gui.AbsolutePosition.X) / UI.scale - LM) / math.max(1, W - LM - RM) * (to - from), 0, o.length)
	end
	local waiting = false
	local function later()
		if not waiting then
			waiting = true
			task.defer(function()
				waiting = false
				if gui.Parent then
					draw()
				end
			end)
		end
	end
	UI.drag(gui, function(q)
		if not press then
			press = { x = q.X, from = from, to = to, moved = false }
			return
		end
		local d = (q.X - press.x) / UI.scale
		local span = press.to - press.from
		if math.abs(d) > 3 then
			press.moved = true
		end
		if press.moved then
			if span < o.length - 1 then
				local a = math.clamp(press.from - d / (W - LM - RM) * span, 0, o.length - span)
				from, to = a, a + span
				later()
			else
				src.seek(value(q.X))
			end
		end
	end, function()
		if press and not press.moved then
			src.seek(value(press.x))
		end
		press = nil
	end)
	local function zoom(f)
		local m = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local at = value(m.X)
		local w = math.clamp((to - from) * f, src.least, o.length)
		local q = (at - from) / (to - from)
		local a = math.clamp(at - q * w, 0, o.length - w)
		from, to = a, a + w
		later()
	end
	gui.MouseWheelForward:Connect(function()
		zoom(0.8)
	end)
	gui.MouseWheelBackward:Connect(function()
		zoom(1.25)
	end)
	function self.all()
		from, to = 0, o.length
		later()
	end
	function self.update(patch)
		for k, v in patch do
			o[k] = v
		end
		if to > o.length then
			from, to = 0, o.length
		end
		later()
	end
	gui.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
		end
	end)
	return self
end

return Traces
