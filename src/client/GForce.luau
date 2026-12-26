--!native
-- G-force around the circuit: fins on the map, the driver's view, and the lap in a line.
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Hud = require(Client.Hud)
local L = require(Client.Labs.Shared)
local Replay = require(Client.Replay)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local TOP = 6

local GForce = {}
local kind = "all"
local function tot(c, i)
	return math.sqrt(c.ax[i] ^ 2 + c.ay[i] ^ 2)
end
local function value(k, c, i)
	return if k == "all" then tot(c, i) elseif k == "side" then math.abs(c.ay[i]) else c.ax[i]
end
local function colour(k, c, i)
	return if k == "all"
		then Canvas.color(Canvas.seq, tot(c, i) / TOP)
		elseif k == "side" then Canvas.color(Canvas.seq, math.abs(c.ay[i]) / TOP)
		else Canvas.color(Canvas.div, 0.5 - c.ax[i] / 10)
end

local function title(parent, text, about)
	local t = new("TextLabel", {
		Text = text,
		TextSize = 16,
		FontFace = F.bold,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -20, 0, 20),
		Position = px(10, 5),
		Parent = parent,
	})
	new("TextLabel", {
		Text = about,
		TextSize = 13.5,
		FontFace = F.text,
		TextColor3 = C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Size = UDim2.new(1, -20, 0, 34),
		Position = px(10, 25),
		Parent = parent,
	})
	return t
end
local function readout(parent)
	return new("TextLabel", {
		Text = "",
		TextSize = 13,
		FontFace = F.num,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, -20, 0, 18),
		Position = px(10, 6),
		ZIndex = 6,
		Parent = parent,
	})
end
local function dot(parent)
	return new("Frame", {
		BackgroundColor3 = C.scarlet,
		Size = px(11, 11),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 8,
		Parent = parent,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		new("UIStroke", { Color = C.white, Thickness = 1.5 }),
	})
end

--- The map with fins.
local function track(parent, p, c, file)
	local area = new("TextButton", { Text = "", Size = UDim2.new(1, 0, 1, -58), Position = px(0, 58), Parent = parent })
	local N = #c.s
	local bend, P = table.create(N), {}
	for i = 1, N do
		local function at(s)
			return math.floor(s / file.ds + 0.5) % file.n + 1
		end
		local a, b, d = at(c.s[i] - 14), at(c.s[i]), at(c.s[i] + 14)
		local z = (file.x[b] - file.x[a]) * (file.y[d] - file.y[b]) - (file.y[b] - file.y[a]) * (file.x[d] - file.x[b])
		bend[i] = if z < 0 then -1 else 1
	end
	local function wrap(i)
		return (i - 1) % N + 1
	end
	local canvas
	local mark = dot(area)
	local function move()
		local i = Store.indexAt(S.a, S.t)
		if P[i] then
			mark.Position = px(P[i][1], P[i][2])
		end
	end
	Hud.sized(area, function(W, H)
		if canvas then
			canvas:destroy()
		end
		canvas = Canvas.new(area, W, H)
		local fin = math.min(58, math.min(W, H) * 0.115)
		local pad = fin + 16
		local best = nil
		for a = 0, 17 do
			local r = a * math.pi / 18
			local co, si = math.cos(r), math.sin(r)
			local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
			for i = 1, file.n, 10 do
				local x, y = file.x[i] * co - file.y[i] * si, file.x[i] * si + file.y[i] * co
				x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
			end
			local k = math.min((W - 2 * pad) / (x1 - x0), (H - 2 * pad) / (y1 - y0))
			if not best or k > best.k * 1.04 then
				best = { k = k, co = co, si = si, x = (x0 + x1) / 2, y = (y0 + y1) / 2 }
			end
		end
		for i = 1, N do
			local j = math.floor(c.s[i] / file.ds + 0.5) % file.n + 1
			local x, y = file.x[j] * best.co - file.y[j] * best.si, file.x[j] * best.si + file.y[j] * best.co
			P[i] = { W / 2 + (x - best.x) * best.k, H / 2 - (y - best.y) * best.k }
		end
		local function normal(i)
			local a, d = P[wrap(i - 3)], P[wrap(i + 3)]
			local l = math.max(1e-6, math.sqrt((d[1] - a[1]) ^ 2 + (d[2] - a[2]) ^ 2))
			return -(d[2] - a[2]) / l * bend[i], (d[1] - a[1]) / l * bend[i]
		end
		local function tip(i)
			local x, y = normal(i)
			local h = 5 + math.abs(value(kind, c, i)) / TOP * fin
			return P[i][1] + x * h, P[i][2] + y * h
		end
		for i = 1, N do
			local u = math.abs(value(kind, c, i))
			if u >= 0.15 then
				local x, y = tip(i)
				canvas:line(P[i][1], P[i][2], x, y, colour(kind, c, i), 1.3, 0.25 + 0.6 * math.min(1, u / 4.5))
			end
		end
		local xs, ys = table.create(N), table.create(N)
		for i = 1, N do
			local j = wrap(i + 1)
			local ax, ay = tip(i)
			local dx, dy = tip(j)
			if bend[i] == bend[j] and (ax - dx) ^ 2 + (ay - dy) ^ 2 < 81 then
				canvas:line(ax, ay, dx, dy, colour(kind, c, i), 1.1)
			end
			xs[i], ys[i] = P[i][1], P[i][2]
		end
		canvas:path(xs, ys, Color3.fromHex("#121211"), 7, 1, true)
		canvas:path(xs, ys, function(i)
			return colour(kind, c, i)
		end, 4.2)
		local nx, ny = normal(1)
		canvas:line(P[1][1] - nx * 9, P[1][2] - ny * 9, P[1][1] + nx * 9, P[1][2] + ny * 9, C.white, 2)
		-- local peaks
		local peaks, w = {}, math.floor(70 / (file.length / N) + 0.5)
		for i = 1, N do
			local v = math.abs(value(kind, c, i))
			if v >= 1.8 then
				local top = true
				for k = -w, w do
					local u = math.abs(value(kind, c, wrap(i + k)))
					if u > v or (u == v and k < 0) then
						top = false
						break
					end
				end
				if top then
					table.insert(peaks, i)
				end
			end
		end
		table.sort(peaks, function(a, d)
			return math.abs(value(kind, c, a)) > math.abs(value(kind, c, d))
		end)
		local used = {}
		local function free(x, y, dx, dy)
			for _, u in used do
				if math.abs(u[1] - x) < dx and math.abs(u[2] - y) < dy then
					return false
				end
			end
			table.insert(used, { x, y })
			return true
		end
		for _, i in peaks do
			local x, y = tip(i)
			local a, b = normal(i)
			x, y = x + a * 12, y + b * 10
			if free(x, y, 26, 14) then
				canvas:text(string.format("%.1f", math.abs(value(kind, c, i))), x, y, "center", C.ink, 13)
			end
		end
		for _, q in file.corners do
			local i = math.floor(q.s / file.length * N + 0.5) % N + 1
			local a, b = normal(i)
			local x, y = P[i][1] - a * 13, P[i][2] - b * 13
			if free(x, y, 18, 13) then
				canvas:text(tostring(q.n), x, y, "center", C.ink3, 12.5)
			end
		end
		canvas:flush()
		move()
	end)
	area.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local x, y = (input.Position.X - area.AbsolutePosition.X) / UI.scale, (input.Position.Y - area.AbsolutePosition.Y) / UI.scale
			local best, at = 1600, nil
			for i = 1, #P do
				local d = (P[i][1] - x) ^ 2 + (P[i][2] - y) ^ 2
				if d < best then
					best, at = d, i
				end
			end
			if at then
				Store.seekS(c.s[at])
			end
		end
	end)
	p.on({ "t" }, move)
	area.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
		end
	end)
end

--- The driver's view: where the lap spends its time.
local function ball(parent, p, c)
	local area = new("Frame", { Size = UDim2.new(1, 0, 1, -58), Position = px(0, 58), Parent = parent })
	local canvas
	local mark = dot(area)
	local X, Y, K = 0, 0, 0
	local B = 40
	local heat, m = table.create(B * B, 0), 0
	for i = 2, #c.s do
		local x, y = math.floor((c.ay[i] / TOP + 1) / 2 * B), math.floor((c.ax[i] / TOP + 1) / 2 * B)
		if x >= 0 and y >= 0 and x < B and y < B then
			heat[y * B + x + 1] += c.t[i] - c.t[i - 1]
			m = math.max(m, heat[y * B + x + 1])
		end
	end
	local function move()
		local i, f = Store.indexAt(S.a, S.t)
		mark.Position = px(X + Store.at(S.a, "ay", i, f) * K, Y + Store.at(S.a, "ax", i, f) * K)
	end
	Hud.sized(area, function(W, H)
		if canvas then
			canvas:destroy()
		end
		canvas = Canvas.new(area, W, H)
		local R = math.min(W / 2 - 42, H / 2 - 20)
		if R < 20 then
			return
		end
		X, Y, K = W / 2, H / 2, R / TOP
		local q = 2 * R / B
		for j = 0, B - 1 do
			for i = 0, B - 1 do
				local v = heat[j * B + i + 1]
				if v > 0 then
					canvas:rect(X - R + i * q + 0.5, Y - R + j * q + 0.5, q - 1, q - 1, Canvas.color(Canvas.seq, 0.15 + 0.85 * math.sqrt(v / m)), 0.9)
				end
			end
		end
		for r = 1, TOP do
			canvas:dot(X, Y, r * K, if r == TOP then C.line2 else C.white, if r == TOP then 1 else 0.1, 1)
			if r % 2 == 0 then
				canvas:text(tostring(r), X + r * K * 0.7071 + 3, Y - r * K * 0.7071 - 3, "left", C.ink3, 12)
			end
		end
		canvas:line(X - R, Y, X + R, Y, C.white, 1, 0.12)
		canvas:line(X, Y - R, X, Y + R, C.white, 1, 0.12)
		canvas:text("forward", X, Y - R - 9, "center", C.ink2)
		canvas:text("back", X, Y + R + 10, "center", C.ink2)
		canvas:text("left", X - R - 6, Y, "right", C.ink2)
		canvas:text("right", X + R + 6, Y, "left", C.ink2)
		canvas:flush()
		move()
	end)
	p.on({ "t" }, move)
	area.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
		end
	end)
end

local function build(body, p)
	local a, file = S.a, S.file
	if not a or not file then
		new("TextLabel", {
			Text = "Calculating the lap",
			TextSize = 16,
			FontFace = F.text,
			TextColor3 = C.ink3,
			Size = UDim2.fromScale(1, 1),
			Parent = body,
		})
		return
	end
	local c = a.ch
	local bar = new("Frame", { Size = UDim2.new(1, -16, 0, 42), Position = px(8, 3), Parent = body })
	UI.list(bar, 10, true)
	local tight = L.wide() < 700
	local t = new("Frame", { Size = px(L.span(if tight then 178 else 445), 36), LayoutOrder = UI.order(bar), Parent = bar })
	L.transport(t, p)
	local function pick(v)
		kind = v
		p.rebuild()
	end
	local kinds = { { "all", "Combined" }, { "side", "Cornering" }, { "fore", "Braking and power" } }
	if tight then
		UI.select(bar, kinds, kind, pick, { width = 156 })
	else
		UI.seg(bar, kinds, kind, pick)
	end
	local scale = Replay.scale(
		bar,
		if kind == "fore" then Canvas.div else Canvas.seq,
		if kind == "fore" then "power" else "0 g",
		if kind == "fore" then "braking" else "6 g"
	)
	scale.Visible = not tight
	local main = new("Frame", { Size = UDim2.new(1, 0, 1, -46), Position = px(0, 46), Parent = body })
	local left = new("Frame", { Size = UDim2.new(0.6, 0, 1, 0), Parent = main })
	title(
		left,
		if kind == "all" then "Combined g-force" elseif kind == "side" then "Cornering g-force" else "Braking and power g-force",
		"The fins show how hard the car pushes the driver, on the side they are thrown to. Numbers are local peaks."
	)
	track(left, p, c, file)
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Position = UDim2.fromScale(0.6, 0), Parent = main })
	local right = new("Frame", { Size = UDim2.new(0.4, 0, 1, -118), Position = UDim2.fromScale(0.6, 0), Parent = main })
	title(
		right,
		"What the driver feels",
		if L.wide() < 700
			then "Bright squares hold the most time."
			else "Up is thrown forward by braking, down is pushed back by power. Bright squares hold the most time."
	)
	ball(right, p, c)
	local stats = new("Frame", { Size = UDim2.new(0.4, -20, 0, 116), Position = UDim2.new(0.6, 10, 1, -118), Parent = main })
	UI.list(stats, 0)
	local n, T, hi = #c.s, c.t[#c.t], 0
	for i = 2, n do
		if tot(c, i) > 3 then
			hi += c.t[i] - c.t[i - 1]
		end
	end
	local function near(s)
		local best, d = nil, 1e9
		for _, q in file.corners do
			local r = math.abs(q.s - s)
			r = math.min(r, file.length - r)
			if r < d then
				best, d = q, r
			end
		end
		return best
	end
	local rows, tight = {}, L.wide() < 700
	for _, q in
		{
			{
				if tight then "Most g" else "Strongest overall",
				function(i)
					return tot(c, i)
				end,
			},
			{
				if tight then "Corner" else "Strongest cornering",
				function(i)
					return math.abs(c.ay[i])
				end,
			},
			{
				if tight then "Braking" else "Strongest braking",
				function(i)
					return -c.ax[i]
				end,
			},
			{
				if tight then "Power" else "Strongest push from power",
				function(i)
					return c.ax[i]
				end,
			},
		}
	do
		local k = 1
		for i = 2, n do
			if q[2](i) > q[2](k) then
				k = i
			end
		end
		table.insert(rows, {
			q[1],
			`{string.format("%.1f g", q[2](k))}, turn {near(c.s[k]).n}`,
			nil,
			function()
				Store.seekS(c.s[k])
			end,
		})
	end
	table.insert(rows, { if tight then "Over 3 g" else "Time above 3 g", string.format("%.1f s, %.0f %%", hi, hi / T * 100) })
	UI.kv(stats, rows)
	local now = readout(left)
	local short = false -- beside the heading there is room for the whole line only in a wide window
	local function say()
		local i, f = Store.indexAt(a, S.t)
		local ax = Store.at(a, "ax", i, f)
		if short then
			now.Text = string.format("%.1f g, %.0f km/h", math.sqrt(ax * ax + Store.at(a, "ay", i, f) ^ 2), Store.at(a, "v", i, f) * 3.6)
			return
		end
		now.Text = string.format(
			"%.0f m, %.1f g side, %.1f g %s, %.0f km/h",
			S.s,
			math.abs(Store.at(a, "ay", i, f)),
			math.abs(ax),
			if ax < 0 then "braking" else "power",
			Store.at(a, "v", i, f) * 3.6
		)
	end
	Hud.sized(left, function(W)
		short = W < 520
		say()
	end)
	p.on({ "t" }, say)
	say()
end
GForce.tab = { title = "G-force map", flush = true, three = false, build = build, keys = { "a", "file" } }
return GForce
