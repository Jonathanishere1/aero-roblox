--!native
-- Graphs with axes, a legend, a cursor and a readout, drawn on a Canvas.
local UserInputService = game:GetService("UserInputService")
local Canvas = require(script.Parent.Canvas)
local UI = require(script.Parent.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px

local Chart = {}
Chart.__index = Chart
local SER = {
	Color3.fromHex("#e5383b"),
	Color3.fromHex("#2fa8cc"),
	Color3.fromHex("#d08c0a"),
	Color3.fromHex("#9085e9"),
	Color3.fromHex("#55a630"),
	Color3.fromHex("#d55181"),
}
Chart.SER = SER
Chart.OTHER = Color3.fromHex("#98958e")

local function nice(span, n)
	local raw = span / math.max(1, n)
	local p = 10 ^ math.floor(math.log10(raw))
	local q = raw / p
	return (if q < 1.5 then 1 elseif q < 3 then 2 elseif q < 7 then 5 else 10) * p
end
local function short(v, step)
	local d = math.max(0, math.ceil(-math.log10(step) - 1e-6))
	local s = string.format(`%.{math.min(4, d)}f`, v)
	return if tonumber(s) == 0 then "0" else (string.gsub(s, "^%-", "\u{2212}"))
end
Chart.nice, Chart.short = nice, short
-- a value with about three figures
local function figure(v)
	local a = math.abs(v)
	local s = string.format(if a >= 100 then "%.0f" elseif a >= 10 then "%.1f" elseif a >= 1 then "%.2f" else "%.3f", v)
	return if tonumber(s) == 0 then (string.gsub(s, "^%-", "")) else (string.gsub(s, "^%-", "\u{2212}"))
end
Chart.figure = figure
-- the height of a line at x, read between its points; nil outside them
local function level(q, x)
	local xs, n = q.x, math.min(#q.x, #q.y)
	if n < 2 or x < xs[1] or x > xs[n] then
		return nil
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if xs[m] <= x then
			lo = m
		else
			hi = m
		end
	end
	local a, b = q.y[lo], q.y[hi]
	if a ~= a or b ~= b then
		return nil
	end
	return if xs[hi] > xs[lo] then a + (b - a) * (x - xs[lo]) / (xs[hi] - xs[lo]) else a
end
Chart.level = level

--[[ spec: height, x = { min, max, label, format }, y = { min, max, label, zero, format, flip when the values were turned over }, right = { … } for a second scale,
	series = { { name, x, y, color, kind = "line" | "area" | "dots" | "bars" | "step", width, alpha, right, size } … },
	bands = { { from, to, color, alpha } }, lines = { { x or y, text, color } }, legend = false to hide it,
	seek = function(x) when pressed or dragged, read = function(x) → text, pick = function(series, i) for dots, before/after = function(canvas, X, Y) ]]
function Chart.new(parent, spec)
	local self = setmetatable({ spec = spec, cursor = nil }, Chart)
	self.gui = new("TextButton", {
		Text = "",
		Size = spec.size or UDim2.new(1, 0, 0, spec.height or 180),
		LayoutOrder = UI.order(parent),
		ClipsDescendants = true,
		Parent = parent,
	})
	self.live = new("Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = self.gui })
	self.line = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
		Size = px(1, 10),
		Visible = false,
		ZIndex = 5,
		Parent = self.live,
	})
	self.hair = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.65,
		Size = px(1, 10),
		Visible = false,
		ZIndex = 5,
		Parent = self.live,
	})
	self.note = new("TextLabel", {
		Text = "",
		TextSize = 13.5,
		FontFace = F.num,
		RichText = true,
		TextColor3 = C.ink,
		BackgroundColor3 = Color3.fromHex("#141413"),
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		ZIndex = 7,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = self.live,
	})
	UI.pad(self.note, 7, 4)
	UI.stroke(self.note, C.line2)
	local size, waiting = nil, false
	local function resized()
		if waiting then
			return
		end
		waiting = true
		task.defer(function()
			waiting = false
			if self.dead or not self.gui.Parent then
				return
			end
			local s = self.gui.AbsoluteSize / UI.scale
			if self.gui.Parent and s.X > 30 and s.Y > 20 and (not size or (s - size).Magnitude > 1) then
				size = s
				self:draw()
			end
		end)
	end
	self.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resized)
	self.gui.Destroying:Connect(function()
		self.dead = true
		if self.canvas then
			self.canvas:destroy()
		end
	end)
	resized()
	local pressed = false
	local function at(p)
		return (p.X - self.gui.AbsolutePosition.X) / UI.scale, (p.Y - self.gui.AbsolutePosition.Y) / UI.scale
	end
	if spec.seek then
		UI.drag(self.gui, function(p)
			pressed = true
			local x = at(p)
			if self.box then
				spec.seek(math.clamp(self:unX(x), self.x0, self.x1))
			end
		end, function()
			pressed = false
		end)
	end
	if spec.pick then
		self.gui.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				local s, i = self:nearest(at(input.Position))
				if s then
					spec.pick(s, i)
				end
			end
		end)
	end
	self.gui.MouseMoved:Connect(function()
		if not pressed and self.box then
			local inset = game:GetService("GuiService"):GetGuiInset()
			local m = UserInputService:GetMouseLocation() - inset
			self:hover(at(m))
		end
	end)
	self.gui.MouseLeave:Connect(function()
		self.hair.Visible, self.note.Visible = false, false
	end)
	return self
end

function Chart:X(v)
	local b = self.box
	return b.x0 + (v - self.x0) / (self.x1 - self.x0) * (b.x1 - b.x0)
end
function Chart:unX(p)
	local b = self.box
	return self.x0 + (p - b.x0) / (b.x1 - b.x0) * (self.x1 - self.x0)
end
function Chart:Y(v, right)
	local b = self.box
	local lo, hi = self.y0, self.y1
	if right then
		lo, hi = self.r0, self.r1
	end
	return b.y1 - (v - lo) / (hi - lo) * (b.y1 - b.y0)
end

local function range(list, key, right)
	local lo, hi = math.huge, -math.huge
	for _, s in list do
		if (s.right or false) == right or key == "x" then
			for _, v in s[key] do
				if v == v then
					lo, hi = math.min(lo, v), math.max(hi, v)
				end
			end
		end
	end
	return lo, hi
end
local function widen(lo, hi, axis)
	if axis.zero then
		lo, hi = math.min(lo, 0), math.max(hi, 0)
	end
	if lo > hi then
		lo, hi = 0, 1
	end
	if hi - lo < 1e-9 then
		lo, hi = lo - 1, hi + 1
	end
	local d = (hi - lo) * 0.06
	return axis.min or (if axis.zero and lo == 0 then 0 else lo - d), axis.max or (if axis.zero and hi == 0 then 0 else hi + d)
end

function Chart:draw()
	if self.dead then
		return
	end
	local spec = self.spec
	local s = self.gui.AbsoluteSize / UI.scale
	local W, H = s.X, s.Y
	if W < 30 or H < 20 then
		return
	end
	if self.canvas then
		self.canvas:destroy()
	end
	local g = Canvas.new(self.gui, W, H)
	self.canvas = g
	local ax, ay = spec.x or {}, spec.y or {}
	local x0, x1 = range(spec.series, "x", false)
	self.x0, self.x1 = ax.min or x0, ax.max or x1
	if self.x1 - self.x0 < 1e-9 or self.x0 ~= self.x0 or self.x0 == math.huge then
		self.x0, self.x1 = 0, 1
	end
	if ax.pad then
		local d = (self.x1 - self.x0) * ax.pad
		self.x0 -= d
		self.x1 += d
	end
	local lo, hi = range(spec.series, "y", false)
	self.y0, self.y1 = widen(lo, hi, ay)
	if spec.right then
		lo, hi = range(spec.series, "y", true)
		self.r0, self.r1 = widen(lo, hi, spec.right)
	end
	local names = 0
	for _, q in spec.series do
		if q.name then
			names += 1
		end
	end
	local legend = spec.legend ~= false and names > 1
	-- the names go on a row of their own when they would run into the axis label
	local long = 0
	if legend and ay.label then
		long = (utf8.len(ay.label) or 0) * 6.8 + 20
		for _, q in spec.series do
			long += if q.name then (utf8.len(q.name) or 0) * 6.8 + 29 else 0
		end
	end
	local stacked = long > W
	-- names that do not fit side by side continue on another row
	local rows, used = { {} }, 0
	if legend then
		for k, q in spec.series do
			if q.name then
				local w = (utf8.len(q.name) or 0) * 6.6 + 29
				if used > 0 and used + w - 12 > W - 16 then
					table.insert(rows, {})
					used = 0
				end
				table.insert(rows[#rows], { k, q })
				used += w
			end
		end
	end
	local topPad = (if stacked then 42 elseif legend or ay.label then 24 else 9) + (#rows - 1) * 17
	self.box = {
		x0 = spec.left or 48,
		y0 = topPad,
		x1 = W - (if spec.right then 46 else 12),
		y1 = H - (if ax.hide then 8 elseif ax.label then 36 else 22),
	}
	local b = self.box
	local function X(v)
		return self:X(v)
	end
	local function Y(v, r)
		return self:Y(v, r)
	end
	local grid = Color3.fromHex("#32322f")
	-- scales
	local step = ay.step or nice(self.y1 - self.y0, (b.y1 - b.y0) / 34)
	for v = math.ceil(self.y0 / step - 1e-6) * step, self.y1 + step * 1e-6, step do
		local y = math.floor(Y(v)) + 0.5
		g:line(b.x0, y, b.x1, y, if math.abs(v) < step * 1e-6 then C.line2 else grid, 1)
		g:text(if ay.format then ay.format(v) else short(v, step), b.x0 - 6, y, "right")
	end
	if spec.right then
		local rs = nice(self.r1 - self.r0, (b.y1 - b.y0) / 40)
		for v = math.ceil(self.r0 / rs - 1e-6) * rs, self.r1 + rs * 1e-6, rs do
			g:text(if spec.right.format then spec.right.format(v) else short(v, rs), b.x1 + 6, Y(v, true), "left")
		end
	end
	if not ax.hide then
		if ax.names then
			for i, n in ax.names do
				g:text(n, X(i), b.y1 + 11, "center")
			end
		else
			local xs = ax.step or nice(self.x1 - self.x0, (b.x1 - b.x0) / (if b.x1 - b.x0 < 260 then 42 else 74))
			for v = math.ceil(self.x0 / xs - 1e-6) * xs, self.x1 + xs * 1e-6, xs do
				local x = math.floor(X(v)) + 0.5
				g:line(x, b.y0, x, b.y1, grid, 1, 0.7)
				g:text(if ax.format then ax.format(v) else short(v, xs), x, b.y1 + 11, "center")
			end
		end
		if ax.label then
			g:text(ax.label, (b.x0 + b.x1) / 2, H - 9, "center", C.ink3)
		end
	end
	for _, q in spec.bands or {} do
		local a, c = math.clamp(X(q.from), b.x0, b.x1), math.clamp(X(q.to), b.x0, b.x1)
		g:rect(a, b.y0, c - a, b.y1 - b.y0, q.color or C.cyan, q.alpha or 0.12)
	end
	for _, q in spec.lines or {} do
		if q.x then
			local x = X(q.x)
			if x >= b.x0 and x <= b.x1 then
				g:line(x, b.y0, x, b.y1, q.color or C.line2, 1)
				if q.text then
					-- the figures read at this line stand on its right
					local left = q.read and x - 40 > b.x0
					g:text(q.text, if left then x - 4 else x + 3, b.y0 + 6, if left then "right" else "left", q.color or C.ink3, 12)
				end
			end
		else
			local y = Y(q.y, q.right)
			if y >= b.y0 and y <= b.y1 then
				g:line(b.x0, y, b.x1, y, q.color or C.line2, 1)
				if q.text then
					g:text(q.text, b.x1 - 4, y - 7, "right", q.color or C.ink3, 12)
				end
			end
		end
	end
	if spec.before then
		spec.before(g, X, Y, b)
	end
	for k, q in spec.series do
		local color = q.color or SER[(k - 1) % #SER + 1]
		local n = math.min(#q.x, #q.y)
		if q.kind == "bars" then
			local w = q.size or math.max(2, (b.x1 - b.x0) / math.max(1, n) * 0.62)
			local z = math.clamp(Y(math.clamp(0, self.y0, self.y1)), b.y0, b.y1)
			for i = 1, n do
				local y = Y(q.y[i], q.right)
				g:rect(
					X(q.x[i]) - w / 2 + (q.shift or 0),
					math.min(y, z),
					w,
					math.max(1, math.abs(z - y)),
					if type(color) == "function" then color(i) else color,
					q.alpha or 1
				)
			end
		elseif q.kind == "dots" then
			for i = 1, n do
				g:dot(
					X(q.x[i]),
					Y(q.y[i], q.right),
					if type(q.size) == "function" then q.size(i) else q.size or 3,
					if type(color) == "function" then color(i) else color,
					q.alpha or 0.9
				)
			end
		else
			local xs, ys = table.create(n), table.create(n)
			local m = 0
			for i = 1, n do
				local v = q.y[i]
				if v == v then
					if q.kind == "step" and m > 0 then
						m += 1
						xs[m], ys[m] = X(q.x[i]), ys[m - 1]
					end
					m += 1
					xs[m], ys[m] = X(q.x[i]), math.clamp(Y(v, q.right), b.y0 - 2, b.y1 + 2)
				end
			end
			if q.kind == "area" and m > 1 then
				local ax2, ay2 = table.clone(xs), table.clone(ys)
				local z = Y(math.clamp(0, self.y0, self.y1), q.right)
				table.insert(ax2, xs[m])
				table.insert(ay2, z)
				table.insert(ax2, xs[1])
				table.insert(ay2, z)
				g:fill(ax2, ay2, color, 0.16)
			end
			g:path(xs, ys, color, q.width or 1.6, q.alpha)
		end
	end
	-- the highest or lowest point of a line that asks for it
	for k, q in spec.series do
		if q.peak then
			local at, sign = nil, if q.peak == "min" then -1 else 1
			for i = 1, math.min(#q.x, #q.y) do
				if q.y[i] == q.y[i] and q.x[i] >= self.x0 and q.x[i] <= self.x1 and (not at or q.y[i] * sign > q.y[at] * sign) then
					at = i
				end
			end
			if at then
				local x, y = X(q.x[at]), Y(q.y[at], q.right)
				local color = if type(q.color) == "function" then C.ink else q.color or SER[(k - 1) % #SER + 1]
				local up = y - sign * 10
				g:dot(x, y, 2.6, color, 1)
				g:text(
					figure(q.y[at]),
					math.clamp(x, b.x0 + 16, math.max(b.x0 + 16, b.x1 - 16)),
					if up < b.y0 + 4 or up > b.y1 - 4 then y + sign * 10 else up,
					"center",
					C.ink,
					12
				)
			end
		end
	end
	-- the values where an upright marker meets the lines
	for _, l in spec.lines or {} do
		if l.x and l.read and l.x >= self.x0 and l.x <= self.x1 then
			local at = {}
			for k, q in spec.series do
				local v = q.kind ~= "bars" and q.kind ~= "dots" and level(q, l.x)
				if v and v >= self.y0 and v <= self.y1 then
					local color = if type(q.color) == "function" then C.ink else q.color or SER[(k - 1) % #SER + 1]
					table.insert(at, { y = Y(v, q.right), v = v, color = color })
				end
			end
			table.sort(at, function(m, n)
				return m.y < n.y
			end)
			local x, last = X(l.x), if l.text then b.y0 + 6 else -99
			local right = x + 44 < b.x1
			for _, q in at do
				g:dot(x, q.y, 2.6, q.color, 1)
				local y = math.max(q.y - 7, last + 12, b.y0 + 5)
				-- crowded values are left to the pointer
				if y < b.y1 - 4 and y - q.y < 16 then
					g:text(figure(q.v), if right then x + 6 else x - 6, y, if right then "left" else "right", C.ink, 12)
					last = y
				end
			end
		end
	end
	if spec.after then
		spec.after(g, X, Y, b)
	end
	if ay.label then
		g:text(ay.label, b.x0 - 40, 10, "left", C.ink3)
	end
	if spec.right and spec.right.label then
		g:text(spec.right.label, W - 4, 10, "right", C.ink3)
	end
	if legend then
		for i, row in rows do
			local l = new("Frame", {
				Size = px(W - 16, 20),
				Position = px(8, (if stacked then 19 else 0) + (i - 1) * 17),
				ZIndex = 3,
				Parent = g.gui,
			})
			UI.list(l, 12, true, if ay.label and not stacked then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left)
			for _, e in row do
				local k, q = e[1], e[2]
				local f = new("Frame", { AutomaticSize = Enum.AutomaticSize.X, Size = px(0, 18), LayoutOrder = k, Parent = l })
				new("Frame", {
					BackgroundColor3 = if type(q.color) == "function" then C.ink2 else q.color or SER[(k - 1) % #SER + 1],
					Size = if q.kind == "dots" then px(7, 7) else px(12, 2),
					Position = UDim2.new(0, 0, 0.5, if q.kind == "dots" then -3 else -1),
					Parent = f,
				})
				new("TextLabel", {
					Text = q.name,
					TextSize = 13,
					FontFace = F.text,
					TextColor3 = C.ink2,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.new(0, 0, 1, 0),
					Position = px(17, 0),
					Parent = f,
				})
			end
		end
	end
	g:flush()
	self:setCursor(self.cursor)
end

--- Replaces the data and draws again. Parts of the spec that are not given stay.
function Chart:update(patch)
	for k, v in patch do
		self.spec[k] = v
	end
	self:draw()
end
function Chart:setCursor(x)
	self.cursor = x
	local b = self.box
	if not b then
		return
	end
	if x and x >= self.x0 and x <= self.x1 then
		self.line.Visible = true
		self.line.Position = px(math.floor(self:X(x)), b.y0)
		self.line.Size = px(1, b.y1 - b.y0)
	else
		self.line.Visible = false
	end
end

local function find(list, v)
	local lo, hi = 1, #list
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if list[m] <= v then
			lo = m
		else
			hi = m
		end
	end
	return if hi > 0 and list[hi] and math.abs(list[hi] - v) < math.abs(list[lo] - v) then hi else lo
end
Chart.find = find
function Chart:nearest(x, y)
	local best, bs, bi = 400, nil, nil
	for _, s in self.spec.series do
		if s.kind == "dots" then
			for i = 1, #s.x do
				local d = (self:X(s.x[i]) - x) ^ 2 + (self:Y(s.y[i], s.right) - y) ^ 2
				if d < best then
					best, bs, bi = d, s, i
				end
			end
		end
	end
	return bs, bi
end
local function hex(c)
	return "#" .. c:ToHex()
end
function Chart:hover(x, y)
	local b = self.box
	if not b or x < b.x0 or x > b.x1 or y < b.y0 or y > b.y1 then
		self.hair.Visible, self.note.Visible = false, false
		return
	end
	local spec = self.spec
	local text
	if spec.tip then
		local s, i = self:nearest(x, y)
		text = if s then spec.tip(s, i) else nil
		self.hair.Visible = false
	elseif spec.read then
		text = spec.read(self:unX(x))
		self.hair.Visible = true
	else
		local v = self:unX(x)
		local out = {}
		for k, s in spec.series do
			if s.name and #s.x > 0 and s.kind ~= "dots" then
				local i = find(s.x, v)
				local color = if type(s.color) == "function" then C.ink else s.color or SER[(k - 1) % #SER + 1]
				local val = if spec.y and spec.y.flip then -s.y[i] else s.y[i]
				table.insert(out, `<font color="{hex(color)}">{UI.plain(s.name)}</font> {if val == val then figure(val) else "no value"}`)
			end
		end
		text = if #out > 0 then table.concat(out, "\n") else nil
		self.hair.Visible = #out > 0
	end
	self.hair.Position, self.hair.Size = px(math.floor(x), b.y0), px(1, b.y1 - b.y0)
	self.note.Visible = text ~= nil and text ~= ""
	if self.note.Visible then
		self.note.Text = text
		local w = self.note.AbsoluteSize.X / UI.scale
		self.note.Position = px(if x + 12 + w > b.x1 then x - 12 - w else x + 12, math.max(2, math.min(y - 10, b.y1 - self.note.AbsoluteSize.Y / UI.scale)))
	end
end

--- A titled graph inside a panel section.
function Chart.block(parent, title, spec, o)
	local s = UI.section(parent, title, o)
	if o and o.about then
		UI.note(s, o.about)
	end
	return Chart.new(s, spec), s
end

return Chart
