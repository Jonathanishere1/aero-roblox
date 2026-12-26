-- A titled drawing with its own shapes: a still picture on a Canvas and a few moving marks on top.
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Hud = require(Client.Hud)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px

local Plot = {}
local TOP = 58

--- Straight marks made of frames, reused from one frame to the next.
local function marks(parent)
	local pool, n = {}, 0
	local self = {}
	function self.start()
		n = 0
	end
	local function take()
		n += 1
		local f = pool[n]
		if not f then
			f = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 6, Parent = parent })
			pool[n] = f
		end
		f.Visible = true
		return f
	end
	function self.line(x0, y0, x1, y1, color, width, alpha)
		local f = take()
		local dx, dy = x1 - x0, y1 - y0
		f.Size = px(math.max(1, math.sqrt(dx * dx + dy * dy)), width or 1.5)
		f.Position = px((x0 + x1) / 2, (y0 + y1) / 2)
		f.Rotation = math.deg(math.atan2(dy, dx))
		f.BackgroundColor3, f.BackgroundTransparency = color or C.white, 1 - (alpha or 1)
	end
	--- The last stretch before point i of a list of points, in at most 26 pieces.
	function self.trail(pts, i, back, color, width)
		local from = math.max(1, i - back)
		local step = math.max(1, math.ceil((i - from) / 26))
		local k = i
		while k - step >= from do
			local a, b = pts[k - step], pts[k]
			if a and b then
				self.line(a[1], a[2], b[1], b[2], color or C.white, width or 1.6, 0.75)
			end
			k -= step
		end
	end
	function self.finish()
		for k = n + 1, #pool do
			pool[k].Visible = false
		end
	end
	return self
end

--[[ o: size, title, about, draw(g, W, H) → points { { x, y, i } } , live(m, W, H, i, points), say(i) → text, pick(i), at() → i,
	spin(dx, dy) when the drawing can be turned by dragging. Returns { gui, redraw, move } ]]
function Plot.new(parent, o)
	local gui = new("Frame", {
		BackgroundColor3 = C.raise,
		Size = o.size or UDim2.new(1, 0, 0, 300),
		Position = o.position or UDim2.new(),
		LayoutOrder = UI.order(parent),
		ClipsDescendants = true,
		Parent = parent,
	})
	new("TextLabel", {
		Text = o.title,
		TextSize = 16,
		FontFace = F.bold,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -20, 0, 20),
		Position = px(10, 5),
		Parent = gui,
	})
	new("TextLabel", {
		Text = o.about,
		TextSize = 13,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Size = UDim2.new(1, -20, 0, 34),
		Position = px(10, 24),
		Parent = gui,
	})
	local word = new("TextLabel", {
		Text = "",
		TextSize = 12.5,
		FontFace = F.num,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, -20, 0, 18),
		Position = px(10, 6),
		Parent = gui,
	})
	local area = new("TextButton", {
		Text = "",
		Size = UDim2.new(1, 0, 1, -TOP),
		Position = px(0, TOP),
		ClipsDescendants = true,
		Parent = gui,
	})
	local layer = new("Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = area })
	local dot = new("Frame", {
		BackgroundColor3 = C.scarlet,
		Size = px(9, 9),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 8,
		Visible = false,
		Parent = area,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		new("UIStroke", { Color = C.white, Thickness = 1.3 }),
	})
	local m = marks(layer)
	local canvas, W, H, pts, byIndex = nil, 0, 0, {}, {}
	local self = { gui = gui }
	function self.move()
		if not canvas then
			return
		end
		local i = if o.at then o.at() else nil
		m.start()
		if i then
			if o.live then
				o.live(m, W, H, i, pts)
			end
			local q = byIndex[i]
			dot.Visible = q ~= nil and o.dot ~= false
			if q then
				dot.Position = px(q[1], q[2])
			end
			if o.say then
				word.Text = o.say(i)
			end
		else
			dot.Visible = false
		end
		m.finish()
	end
	function self.redraw()
		if W < 60 or H < 40 or not gui.Parent then
			return
		end
		if canvas and canvas.w == W and canvas.h == H then
			canvas:clear()
		else
			if canvas then
				canvas:destroy()
			end
			canvas = Canvas.new(area, W, H)
		end
		pts = o.draw(canvas, W, H) or {}
		table.clear(byIndex)
		for _, q in pts do
			if not byIndex[q[3]] then
				byIndex[q[3]] = q
			end
		end
		canvas:flush()
		self.move()
	end
	Hud.sized(area, function(w, h)
		W, H = w, h
		self.redraw()
	end)
	local function pick(x, y)
		if not o.pick then
			return
		end
		local px_, py = (x - area.AbsolutePosition.X) / UI.scale, (y - area.AbsolutePosition.Y) / UI.scale
		local best, at = 900, nil
		for _, q in pts do
			local d = (q[1] - px_) ^ 2 + (q[2] - py) ^ 2
			if d < best then
				best, at = d, q[3]
			end
		end
		if at then
			o.pick(at)
		end
	end
	local press, waiting
	UI.drag(area, function(q)
		if not press then
			press = { q.X, q.Y, q.X, q.Y, false }
			return
		end
		if math.abs(q.X - press[3]) + math.abs(q.Y - press[4]) > 5 then
			press[5] = true
		end
		if o.spin and press[5] then
			o.spin((q.X - press[1]) / UI.scale, (q.Y - press[2]) / UI.scale)
			if not waiting then
				waiting = true
				task.defer(function()
					waiting = false
					self.redraw()
				end)
			end
		elseif press[5] then
			pick(q.X, q.Y)
		end
		press[1], press[2] = q.X, q.Y
	end, function()
		if press and not press[5] then
			pick(press[1], press[2])
		end
		press = nil
	end)
	area.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
			canvas = nil
		end
	end)
	return self
end

--- Lowest and highest value of one or more lists, with a margin.
function Plot.span(lists, pad)
	local lo, hi = math.huge, -math.huge
	for _, l in lists do
		for _, v in l do
			lo, hi = math.min(lo, v), math.max(hi, v)
		end
	end
	local d = (if hi - lo > 0 then hi - lo else 1) * (pad or 0)
	return lo - d, hi + d
end
--- Axes with numbers. box { x0, y0, x1, y1 }, X and Y { lo, hi, label }. Returns the two scales.
function Plot.axes(g, b, X, Y, grid)
	local function x(v)
		return b.x0 + (v - X[1]) / (X[2] - X[1]) * (b.x1 - b.x0)
	end
	local function y(v)
		return b.y1 - (v - Y[1]) / (Y[2] - Y[1]) * (b.y1 - b.y0)
	end
	local Chart = require(Client.Chart)
	local sx, sy = Chart.nice(X[2] - X[1], (b.x1 - b.x0) / 62), Chart.nice(Y[2] - Y[1], (b.y1 - b.y0) / 34)
	local line = Color3.fromHex("#32322f")
	for v = math.ceil(X[1] / sx - 1e-6) * sx, X[2] + sx * 1e-6, sx do
		if grid ~= false then
			g:line(x(v), b.y0, x(v), b.y1, line, 1)
		end
		g:text(Chart.short(v, sx), x(v), b.y1 + 10, "center", C.ink3, 12)
	end
	for v = math.ceil(Y[1] / sy - 1e-6) * sy, Y[2] + sy * 1e-6, sy do
		if grid ~= false then
			g:line(b.x0, y(v), b.x1, y(v), line, 1)
		end
		g:text(Chart.short(v, sy), b.x0 - 5, y(v), "right", C.ink3, 12)
	end
	g:text(X[3], b.x1, b.y1 + 24, "right", C.ink2, 12.5)
	g:text(Y[3], b.x0 + 5, b.y0 + 9, "left", C.ink, 12.5)
	return x, y
end
--- A path through points { x, y }.
function Plot.path(g, pts, color, width, alpha, closed)
	local xs, ys = table.create(#pts), table.create(#pts)
	for i, q in pts do
		xs[i], ys[i] = q[1], q[2]
	end
	g:path(xs, ys, color, width or 1.2, alpha, closed)
end
return Plot
