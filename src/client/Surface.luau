--!native
-- A response surface: height and colour over two settings, turned by dragging. Counterpart of aero/src/charts/Surface.tsx.
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Hud = require(Client.Hud)
local UI = require(Client.UI)
local C, new, px = UI.C, UI.new, UI.px

local Surface = {}
--- The ends of the scales, without idle decimals.
local function short(v)
	return (string.gsub(string.format("%.3g", v), "^%-", "\u{2212}"))
end
local function words(v)
	local a = math.abs(v)
	return UI.num(v, if a >= 100 then 0 elseif a >= 10 then 1 else 2)
end
local turned = { az = -0.75, el = 0.5 } -- kept while the tab is open

--- d: x, y (lists), z[row][column], xName, yName, zName, mark { x, y, label }
function Surface.new(parent, d)
	local area = new("TextButton", { Text = "", Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = parent })
	local note = new("TextLabel", {
		Text = "",
		TextSize = 13,
		FontFace = UI.F.num,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, -20, 0, 18),
		Position = px(10, 6),
		ZIndex = 6,
		Parent = area,
	})
	local nx, ny = #d.x, #d.y
	local lo, hi = math.huge, -math.huge
	for _, row in d.z do
		for _, v in row do
			lo, hi = math.min(lo, v), math.max(hi, v)
		end
	end
	local range = if hi - lo > 1e-9 then hi - lo else 1
	local function pz(v)
		return (v - lo) / range
	end
	local function px_(i)
		return (d.x[i] - d.x[1]) / (d.x[nx] - d.x[1])
	end
	local function py(j)
		return (d.y[j] - d.y[1]) / (d.y[ny] - d.y[1])
	end
	local canvas, W, H, quads = nil, 0, 0, {}
	local function draw()
		if W < 60 or H < 60 or not area.Parent then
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
		local g = canvas
		local k = math.min(W * 0.82, H * 1.12) * 0.58
		local ca, sa, ce, se = math.cos(turned.az), math.sin(turned.az), math.cos(turned.el), math.sin(turned.el)
		local function P(u, w, h)
			local x, y, z = u - 0.5, w - 0.5, (h - 0.5) * 0.62
			local X, Y = x * ca - y * sa, x * sa + y * ca
			return { W / 2 + X * k * 1.25, H * 0.52 - (z * ce * 1.1 + Y * se) * k, Y * ce - z * se }
		end
		local grid = Color3.fromHex("#32322f")
		local function seg(a, b, color, alpha)
			g:line(a[1], a[2], b[1], b[2], color or grid, 1, alpha)
		end
		local bx, by = if sa > 0 then 1 else 0, if ca > 0 then 1 else 0
		for i = 0, 4 do
			seg(P(i / 4, 0, 0), P(i / 4, 1, 0))
			seg(P(0, i / 4, 0), P(1, i / 4, 0))
			seg(P(bx, 0, i / 4), P(bx, 1, i / 4))
			seg(P(0, by, i / 4), P(1, by, i / 4))
		end
		quads = {}
		for i = 1, nx - 1 do
			for j = 1, ny - 1 do
				local a, b, c, e = d.z[j][i], d.z[j][i + 1], d.z[j + 1][i + 1], d.z[j + 1][i]
				local p = {
					P(px_(i), py(j), pz(a)),
					P(px_(i + 1), py(j), pz(b)),
					P(px_(i + 1), py(j + 1), pz(c)),
					P(px_(i), py(j + 1), pz(e)),
				}
				table.insert(quads, { d = p[1][3] + p[2][3] + p[3][3] + p[4][3], p = p, z = (a + b + c + e) / 4, i = i, j = j })
			end
		end
		table.sort(quads, function(a, b)
			return a.d > b.d
		end)
		local edge = Color3.fromHex("#101010")
		for _, q in quads do
			local xs, ys = {}, {}
			for i, p in q.p do
				xs[i], ys[i] = p[1], p[2]
			end
			g:fill(xs, ys, Canvas.color(Canvas.seq, pz(q.z)), 0.97)
			g:path(xs, ys, edge, 0.7, 0.55, true)
		end
		local function height(x, y)
			local a = math.clamp((x - d.x[1]) / (d.x[nx] - d.x[1]) * (nx - 1), 0, nx - 1.001)
			local b = math.clamp((y - d.y[1]) / (d.y[ny] - d.y[1]) * (ny - 1), 0, ny - 1.001)
			local i, j = math.floor(a) + 1, math.floor(b) + 1
			local f, h = a - i + 1, b - j + 1
			return (d.z[j][i] * (1 - f) + d.z[j][i + 1] * f) * (1 - h) + (d.z[j + 1][i] * (1 - f) + d.z[j + 1][i + 1] * f) * h
		end
		local m = d.mark
		if m then
			local u, w = (m.x - d.x[1]) / (d.x[nx] - d.x[1]), (m.y - d.y[1]) / (d.y[ny] - d.y[1])
			if u >= 0 and u <= 1 and w >= 0 and w <= 1 then
				local p, q = P(u, w, pz(height(m.x, m.y))), P(u, w, 0)
				seg(p, q, Color3.fromHex("#e9e7e2"), 0.7)
				g:dot(p[1], p[2], 5.5, Color3.fromHex("#1e1e1d"), 1)
				g:dot(p[1], p[2], 4, C.white, 1)
				-- on a dark plate, so that it can be read over the colours
				local text = `{m.label} {words(height(m.x, m.y))}`
				local wide = (utf8.len(text) or #text) * 7.4 + 12
				local left = if p[1] + 12 + wide > W - 4 then p[1] - 12 - wide else p[1] + 12
				local top = math.max(4, p[2] - 28)
				g:rect(left, top, wide, 19, Color3.fromHex("#1e1e1d"), 0.92)
				g:text(text, left + 6, top + 10, "left", C.white, 13, UI.F.head)
			end
		end
		local fx, fy = if sa > 0 then -0.1 else 1.1, if ca > 0 then -0.1 else 1.1
		local ends = {}
		for i = 0, 1 do
			local a, b = P(i, fy, 0), P(fx, i, 0)
			local a2, b2 = P(1 - i, fy, 0), P(fx, 1 - i, 0)
			table.insert(ends, { short(d.x[1] + (d.x[nx] - d.x[1]) * i), a[1], a[2] + 4, a2[1] })
			table.insert(ends, { short(d.y[1] + (d.y[ny] - d.y[1]) * i), b[1], b[2] + 4, b2[1] })
		end
		for i, q in ends do
			for j = i + 1, #ends do
				local r = ends[j]
				local gap = 38 - math.abs(q[2] - r[2])
				if gap > 0 and math.abs(q[3] - r[3]) < 15 then
					-- both axes end at the near corner: each number moves along its own axis
					local way = if q[4] < r[4] then -1 else 1
					q[2] += way * gap / 2
					r[2] -= way * gap / 2
				end
			end
		end
		for _, q in ends do
			g:text(q[1], q[2], q[3], "center", C.ink2, 12)
		end
		local a, b = P(0.5, fy, 0), P(fx, 0.5, 0)
		g:text(d.xName, a[1], a[2] + 5, "center", C.ink3, 13)
		g:text(d.yName, b[1], b[2] + 5, "center", C.ink3, 13)
		g:text(d.zName, 10, 15, "left", C.ink3, 13)
		local tall = math.min(110, H - 60)
		for i = 0, tall - 1, 2 do
			g:rect(10, 28 + i, 8, 2, Canvas.color(Canvas.seq, 1 - i / tall), 1)
		end
		g:text(words(hi), 24, 32, "left", C.ink2, 12)
		g:text(words(lo), 24, 26 + tall, "left", C.ink2, 12)
		g:flush()
	end
	Hud.sized(area, function(w, h)
		W, H = w, h
		draw()
	end)
	local function inside(q, x, y)
		local odd, p = false, q.p
		local j = 4
		for i = 1, 4 do
			local a, b = p[i], p[j]
			if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then
				odd = not odd
			end
			j = i
		end
		return odd
	end
	area.MouseMoved:Connect(function()
		local at = game:GetService("UserInputService"):GetMouseLocation() - game:GetService("GuiService"):GetGuiInset()
		local x, y = (at.X - area.AbsolutePosition.X) / UI.scale, (at.Y - area.AbsolutePosition.Y) / UI.scale
		local hit
		for _, q in quads do
			if inside(q, x, y) then
				hit = q -- the last one found is nearest, because they are drawn from back to front
			end
		end
		note.Text = if hit
			then `{d.xName} {words((d.x[hit.i] + d.x[hit.i + 1]) / 2)}   {d.yName} {words((d.y[hit.j] + d.y[hit.j + 1]) / 2)}   {d.zName} {words(hit.z)}`
			else ""
	end)
	area.MouseLeave:Connect(function()
		note.Text = ""
	end)
	local last, waiting
	UI.drag(area, function(p)
		if last then
			turned.az += (p.X - last.X) / UI.scale * 0.01
			turned.el = math.clamp(turned.el + (p.Y - last.Y) / UI.scale * 0.008, 0.08, 1.45)
			if not waiting then
				waiting = true
				task.defer(function()
					waiting = false
					draw()
				end)
			end
		end
		last = p
	end, function()
		last = nil
	end)
	area.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
			canvas = nil
		end
	end)
	return area
end
return Surface
