--!native
-- Instruments drawn over the 3D view and in panels: the flat circuit map, the telemetry strip, the pedal graph and the g-force ball.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Client = script.Parent
local Canvas = require(Client.Canvas)
local Store = require(Client.Store)
local UI = require(Client.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S
local _ = Shared

local Hud = {}
local GREEN, RED, DARK = Color3.fromHex("#55a630"), Color3.fromHex("#e5383b"), Color3.fromHex("#32322f")
local VIOLET, CYAN = Color3.fromHex("#8f7bff"), Color3.fromHex("#45d0f2")
Hud.GREEN, Hud.RED, Hud.DARK, Hud.CYAN = GREEN, RED, DARK, CYAN

local function round(parent)
	return new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = parent })
end
--- Runs fn again whenever the element gets a new size (interface units), until it is destroyed.
function Hud.sized(gui, fn)
	local last, queued = Vector2.zero, false
	local function go()
		if queued then
			return
		end
		queued = true
		task.defer(function()
			queued = false
			if not gui.Parent then
				return
			end
			local s = gui.AbsoluteSize / UI.scale
			if s.X > 20 and s.Y > 20 and (s - last).Magnitude > 1 then
				last = s
				fn(s.X, s.Y)
			end
		end)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(go)
	go()
end

--[[ Plan view of a circuit. o: size (UDim2), corners, color(i 0-based, n) → Color3, onPick(s), dots = number of moving dots,
	highlight = { from, to }. Returns { gui, set(k, s), redraw(patch) } ]]
function Hud.map(parent, file, o)
	o = o or {}
	local gui = new("TextButton", {
		Text = "",
		Size = o.size or UDim2.fromScale(1, 1),
		Position = o.position or UDim2.new(),
		LayoutOrder = UI.order(parent),
		Active = o.onPick ~= nil,
		Interactable = o.onPick ~= nil,
		Parent = parent,
	})
	local self = { gui = gui, file = file }
	local canvas, T
	local function pt(i)
		local x, y = file.x[i + 1], file.y[i + 1]
		return T.x + (x * T.c - y * T.s) * T.k, T.y - (x * T.s + y * T.c) * T.k
	end
	local dots, at = {}, {}
	local colors = { Color3.fromHex("#ff4a38"), Color3.fromHex("#c3c8ce") }
	for k = 1, o.dots or 1 do
		local d = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#121211"),
			Size = px(if k == 1 then 13 else 11, if k == 1 then 13 else 11),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			ZIndex = 9 - k,
			Parent = gui,
		})
		round(d)
		round(new("Frame", {
			BackgroundColor3 = colors[k],
			Size = UDim2.new(1, -3, 1, -3),
			Position = px(1.5, 1.5),
			ZIndex = 9 - k,
			Parent = d,
		}))
		dots[k] = d
	end
	local function draw(W, H)
		if canvas then
			canvas:destroy()
		end
		local best, bb = 0, nil
		local pad = if o.corners then 26 else 10
		local rot = 0
		for a = 0, 11 do
			local t = a * math.pi / 12
			local c, s = math.cos(t), math.sin(t)
			local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
			for i = 1, file.n, 12 do
				local x, y = file.x[i] * c - file.y[i] * s, file.x[i] * s + file.y[i] * c
				x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
			end
			local k = math.min((W - 2 * pad) / (x1 - x0), (H - 2 * pad) / (y1 - y0)) * (if a == 0 then 1.12 else 1)
			if k > best then
				best, rot, bb = k, t, { x0, x1, y0, y1 }
			end
		end
		local k = math.min((W - 2 * pad) / (bb[2] - bb[1]), (H - 2 * pad) / (bb[4] - bb[3]))
		T = {
			k = k,
			c = math.cos(rot),
			s = math.sin(rot),
			x = W / 2 - (bb[1] + bb[2]) / 2 * k,
			y = H / 2 + (bb[3] + bb[4]) / 2 * k,
		}
		canvas = Canvas.new(gui, W, H)
		self.canvas = canvas
		local xs, ys = {}, {}
		for i = 0, file.n - 1, 3 do
			local x, y = pt(i)
			table.insert(xs, x)
			table.insert(ys, y)
		end
		canvas:path(xs, ys, Color3.fromHex("#3a3a37"), 8, 1, true)
		canvas:path(xs, ys, Color3.fromHex("#121211"), 6, 1, true)
		if o.color then
			local x0, y0 = pt(0)
			for i = 0, file.n - 1, 5 do
				local x1, y1 = pt((i + 5) % file.n)
				canvas:line(x0, y0, x1, y1, o.color(i, file.n), 4)
				x0, y0 = x1, y1
			end
		else
			canvas:path(xs, ys, C.ink2, 2.5, 1, true)
		end
		local h = o.highlight
		if h then
			for sd = -1, 1, 2 do
				local hx, hy = {}, {}
				for s = h.from, h.to, 5 do
					local i = math.floor(s / file.ds + 0.5) % file.n
					local ax, ay = pt(i)
					local bx, by = pt((i + 3) % file.n)
					local l = math.max(1e-6, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2))
					table.insert(hx, ax + sd * (by - ay) / l * 7)
					table.insert(hy, ay - sd * (bx - ax) / l * 7)
				end
				canvas:path(hx, hy, C.white, 1.2)
			end
		end
		-- start line
		local ax, ay = pt(0)
		local bx, by = pt(4)
		local l = math.max(1e-6, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2))
		local nx, ny = -(by - ay) / l, (bx - ax) / l
		canvas:line(ax - nx * 8, ay - ny * 8, ax + nx * 8, ay + ny * 8, C.white, 2)
		if o.corners then
			local used = {}
			for _, c in file.corners do
				local i = math.floor(c.s / file.ds + 0.5) % file.n
				local x0, y0 = pt((i - 8) % file.n)
				local x1, y1 = pt((i + 8) % file.n)
				local mx, my = pt(i)
				local q = math.max(1e-6, math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2))
				local sd = if c.dir == "L" then 1 else -1
				-- beside the turn, on whichever side and as far out as it takes to stay off the road
				local x, y, room = mx, my, -1
				for _, off in { 14, -14, 18, -18, 22, -22 } do
					local ax_, ay_ = mx + (y1 - y0) / q * off * sd, my + (x1 - x0) / q * off * sd
					local near = 1e9
					for j = 1, #xs do
						near = math.min(near, (xs[j] - ax_) ^ 2 + (ys[j] - ay_) ^ 2)
					end
					if near > room + 1 then
						x, y, room = ax_, ay_, near
					end
					if room > 132 then
						break
					end
				end
				local clear = true
				for _, u in used do
					if (u[1] - x) ^ 2 + (u[2] - y) ^ 2 < 121 then
						clear = false
						break
					end
				end
				if clear then
					table.insert(used, { x, y })
					canvas:text(tostring(c.n), x, y, "center", C.ink2, 12.5, F.head)
				end
			end
		end
		canvas:flush()
		for d, s in at do
			self.set(d, s)
		end
	end
	function self.set(k, s)
		at[k] = s
		local d = dots[k]
		if not s or not T then
			d.Visible = false
			return
		end
		d.Visible = true
		d.Position = px(pt(math.floor(s / file.ds + 0.5) % file.n))
	end
	function self.redraw(patch)
		for k, v in patch or {} do
			o[k] = v
		end
		if canvas then
			draw(canvas.w, canvas.h)
		end
	end
	gui.Destroying:Connect(function()
		if canvas then
			canvas:destroy()
		end
	end)
	if o.onPick then
		gui.InputBegan:Connect(function(input)
			if T and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				local x, y = (input.Position.X - gui.AbsolutePosition.X) / UI.scale, (input.Position.Y - gui.AbsolutePosition.Y) / UI.scale
				local m, best = 900, nil
				for i = 0, file.n - 1, 4 do
					local a, b = pt(i)
					local d = (a - x) ^ 2 + (b - y) ^ 2
					if d < m then
						m, best = d, i
					end
				end
				if best then
					o.onPick(best * file.ds)
				end
			end
		end)
	end
	Hud.sized(gui, draw)
	return self
end

--- A map tied to the shared lap: the active car in red, the comparison car in grey.
function Hud.lapMap(parent, p, o)
	local file = S.file
	o.dots = 2
	local m = Hud.map(parent, file, o)
	local function move()
		m.set(1, S.s)
		local b = S.b
		if b and b ~= S.a and S.file == file then
			local i, f = Store.indexAt(b, math.min(S.t, b.time))
			m.set(2, Store.at(b, "s", i, f))
		else
			m.set(2, nil)
		end
	end
	p.on({ "s", "t" }, move)
	move()
	return m
end

-- ---- telemetry strip --------------------------------------------------------------------------------------------------------
local function lamp(rpm, k)
	return if rpm > 9200 + k * 260 then (if k < 5 then GREEN elseif k < 10 then RED else VIOLET) else DARK
end
local function text(parent, x, y, w, align, size, color, font)
	return new("TextLabel", {
		Text = "",
		TextSize = size,
		FontFace = font or F.head,
		TextColor3 = color or C.white,
		TextXAlignment = align,
		Size = px(w, size * 1.25),
		AnchorPoint = Vector2.new(if align == Enum.TextXAlignment.Right then 1 elseif align == Enum.TextXAlignment.Center then 0.5 else 0, 0.5),
		Position = px(x, y),
		ZIndex = 3,
		Parent = parent,
	})
end
local LEFT, RIGHT, MID = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
local function frame(parent, w, h)
	local f = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#181817"),
		BackgroundTransparency = 0.1,
		Size = px(w, h),
		LayoutOrder = UI.order(parent),
		Parent = parent,
	})
	UI.round(f, 4)
	return f
end
Hud.text, Hud.frame = text, frame
local function set(l, v)
	if l.Text ~= v then
		l.Text = v
	end
end
Hud.write = set
--- Speed, gear, pedals and electrical energy. Returns a function(q) that shows new numbers:
--- v, rpm, gear, throttle, brake (0 to 1), ers (kW), soc (MJ), left and right (last line).
function Hud.instruments(parent)
	local f = frame(parent, 452, 88)
	local lamps = {}
	for k = 0, 14 do
		lamps[k] = new("Frame", { BackgroundColor3 = DARK, Size = px(10, 5), Position = px(10 + k * 12.6, 8), Parent = f })
	end
	local speed, gear, rpm = text(f, 78, 42, 74, RIGHT, 32), text(f, 106, 42, 40, MID, 35), text(f, 159, 73, 70, MID, 12.5, C.ink2, F.text)
	text(f, 78, 73, 60, RIGHT, 12.5, C.ink2, F.text).Text = "km/h"
	text(f, 106, 73, 40, MID, 12.5, C.ink2, F.text).Text = "gear"
	local function pedal(x, col)
		local b = new("Frame", { BackgroundColor3 = DARK, Size = px(13, 38), Position = px(x, 23), Parent = f })
		return new("Frame", {
			BackgroundColor3 = col,
			Size = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Parent = b,
		})
	end
	local th, br = pedal(143, GREEN), pedal(161, RED)
	local X = 208
	local ersName, ersVal = text(f, X, 15, 120, LEFT, 13.5, C.ink2, F.text), text(f, 440, 15, 100, RIGHT, 13.5)
	local ersBar = new("Frame", { BackgroundColor3 = DARK, Size = px(232, 5), Position = px(X, 25), Parent = f })
	local ersFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = CYAN, Parent = ersBar })
	new("Frame", { BackgroundColor3 = C.ink3, Size = px(1, 9), Position = UDim2.new(0.5, 0, 0, -2), Parent = ersBar })
	text(f, X, 42, 120, LEFT, 13.5, C.ink2, F.text).Text = "Battery"
	local socVal = text(f, 440, 42, 100, RIGHT, 13.5)
	local socBar = new("Frame", { BackgroundColor3 = DARK, Size = px(232, 5), Position = px(X, 52), Parent = f })
	local socFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = CYAN, Parent = socBar })
	local a, b = text(f, X, 73, 120, LEFT, 13.5, C.ink2, F.text), text(f, 440, 73, 170, RIGHT, 13.5)
	return function(q)
		for k = 0, 14 do
			local c = lamp(q.rpm, k)
			if lamps[k].BackgroundColor3 ~= c then
				lamps[k].BackgroundColor3 = c
			end
		end
		set(speed, string.format("%.0f", math.max(0, q.v * 3.6)))
		set(gear, if q.gear == 0 then "N" elseif q.gear < 0 then "R" else tostring(math.floor(q.gear + 0.5)))
		set(rpm, string.format("%.1fk rpm", q.rpm / 1000))
		th.Size, br.Size = UDim2.fromScale(1, math.clamp(q.throttle, 0, 1)), UDim2.fromScale(1, math.clamp(q.brake, 0, 1))
		set(ersName, if q.ers < -2 then "Recovering" elseif q.boost then "Boost" else "Electric drive")
		set(ersVal, string.format("%.0f kW", math.abs(q.ers)))
		local w = math.min(1, math.abs(q.ers) / 350) / 2
		ersFill.Size = UDim2.fromScale(w, 1)
		ersFill.Position = UDim2.fromScale(if q.ers < 0 then 0.5 - w else 0.5, 0)
		ersFill.BackgroundColor3 = if q.ers < 0 then Color3.fromHex("#5fd17c") else CYAN
		set(socVal, if q.percent then string.format("%.0f %%", q.soc / 4 * 100) else string.format("%.2f MJ", q.soc))
		socFill.Size = UDim2.fromScale(math.clamp(q.soc / 4, 0, 1), 1)
		set(a, q.left or "")
		set(b, q.right or "")
		b.TextColor3 = q.rightColor or C.ink
	end,
		f
end
--- The strip for the replay, following the shared lap.
function Hud.telemetry(parent, p)
	local show = Hud.instruments(parent)
	local function paint()
		local a = S.a
		if not a or not a.ch then
			return
		end
		local i, f = Store.indexAt(a, S.t)
		local function L(k)
			return Store.at(a, k, i, f)
		end
		local d = if S.delta and S.b ~= a then S.delta[i] else nil
		show({
			v = L("v"),
			rpm = L("rpm"),
			gear = a.ch.gear[i],
			throttle = L("throttle") / 100,
			brake = L("brake") / 100,
			ers = L("ers"),
			soc = L("soc"),
			left = if a.ch.mode[i] > 0.5 then "Straight mode" else "Corner mode",
			right = if d then `{UI.signed(d, 3)} s to comparison` else string.format("%.1f g side, %s g long.", math.abs(L("ay")), UI.signed(L("ax"), 1)),
			rightColor = if d then (if d < 0 then Color3.fromHex("#62d48a") else Color3.fromHex("#ff7a6b")) else C.ink,
		})
	end
	p.on({ "t", "a", "b", "delta" }, paint)
	paint()
end

-- ---- pedal graph ------------------------------------------------------------------------------------------------------------
--- Scrolling throttle and brake. sample(i 0 to 1) → throttle, brake. Returns { gui, canvas, paint(sample, marker) }.
function Hud.pedalTrace(parent, w, h)
	local canvas = Canvas.new(parent, w, h)
	local self = { canvas = canvas }
	function self.paint(sample, marker)
		canvas:clear()
		local y0, y1 = 2, h - 2
		for _, k in { 0, 0.5, 1 } do
			canvas:rect(0, y1 - k * (y1 - y0), w, 1, DARK)
		end
		local n = math.min(150, math.floor(w / 2))
		local xs, t, b = table.create(n + 1), table.create(n + 1), table.create(n + 1)
		for i = 0, n do
			local u, v = sample(i / n)
			xs[i + 1], t[i + 1], b[i + 1] = i / n * w, y1 - math.clamp(u, 0, 1) * (y1 - y0), y1 - math.clamp(v, 0, 1) * (y1 - y0)
		end
		canvas:path(xs, t, GREEN, 1.5)
		canvas:path(xs, b, RED, 1.5)
		if marker then
			canvas:rect(math.min(w - 1.5, marker * w), 0, 1.5, h, C.white)
		end
		canvas:flush()
	end
	return self
end
--- The graph beside the replay: the last 12 seconds or the whole lap.
function Hud.pedals(parent, p)
	local W, H = 300, 104
	local f = frame(parent, W, H)
	local th, br = text(f, 10, 12, 130, LEFT, 13.5, GREEN), text(f, 122, 12, 120, LEFT, 13.5, RED)
	local seg = new("Frame", { Size = px(100, 22), Position = px(W - 98, 1), Parent = f })
	UI.seg(seg, { { "live", "Live" }, { "lap", "Lap" } }, S.pedalSpan, function(v)
		Store.set({ pedalSpan = v })
	end)
	local area = new("TextButton", { Text = "", Size = px(W - 12, H - 36), Position = px(6, 31), Parent = f })
	local tr = Hud.pedalTrace(area, W - 12, H - 36)
	local last = 0
	local function paint(now)
		local a = S.a
		if not a or not a.ch or (now ~= true and os.clock() - last < 0.045) then
			return
		end
		last = os.clock()
		local c, T = a.ch, a.time
		local function at(t)
			local i, q = Store.indexAt(a, t)
			local j = math.min(#c.s, i + 1)
			return (c.throttle[i] + (c.throttle[j] - c.throttle[i]) * q) / 100, (c.brake[i] + (c.brake[j] - c.brake[i]) * q) / 100
		end
		local u, v = at(S.t)
		set(th, string.format("Throttle %.0f %%", u * 100))
		set(br, string.format("Brake %.0f %%", math.min(1, v) * 100))
		if S.pedalSpan == "lap" then
			tr.paint(function(k)
				return at(k * T)
			end, S.t / T)
		else
			tr.paint(function(k)
				return at((S.t - 12 * (1 - k)) % T)
			end)
		end
	end
	p.on({ "t" }, paint)
	p.on({ "a", "pedalSpan" }, function()
		paint(true)
	end)
	UI.drag(area, function(q)
		if S.a and S.pedalSpan == "lap" then
			Store.seekT(math.clamp((q.X - area.AbsolutePosition.X) / math.max(1, area.AbsoluteSize.X), 0, 0.9999) * S.a.time)
		end
	end)
	p.done(function()
		tr.canvas:destroy()
	end)
	paint(true)
end

--- A round g-force meter. Returns a function(ax, ay) in g.
--- Heat of the four tyres, seen from above, with the wear and the fuel left. Returns set(surface, compound, wear, fuel, brakes).
local COLD, GOOD, HOT = Color3.fromHex("#2f7fc4"), Color3.fromHex("#3fae5a"), Color3.fromHex("#e2402f")
function Hud.tyres(parent)
	local f = frame(parent, 138, 146)
	local tyre, word = {}, {}
	for k = 1, 4 do
		local left, y = k % 2 == 1, if k < 3 then 12 else 56
		tyre[k] = new("Frame", {
			BackgroundColor3 = GOOD,
			Size = px(18, 36),
			Position = px(if left then 12 else 108, y),
			Parent = f,
		}, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
		word[k] = text(f, if left then 36 else 102, y + 18, 34, if left then LEFT else RIGHT, 15)
	end
	local out = {}
	for i, name in { "Wear", "Fuel", "Brakes" } do
		text(f, 12, 90 + i * 14, 60, LEFT, 12.5, C.ink3, F.text).Text = name
		out[i] = text(f, 126, 90 + i * 14, 80, RIGHT, 12.5, C.ink)
	end
	return f,
		function(surface, compound, wear, fuel, brakes)
			for k = 1, 4 do
				local q = (surface[k] - compound.tOpt) / compound.tW
				local way = math.clamp((math.abs(q) - 0.25) / 0.6, 0, 1)
				tyre[k].BackgroundColor3 = GOOD:Lerp(if q < 0 then COLD else HOT, way)
				Hud.write(word[k], string.format("%.0f", surface[k]))
			end
			Hud.write(out[1], string.format("%.1f %%", wear * 100))
			Hud.write(out[2], string.format("%.1f kg", fuel))
			Hud.write(out[3], string.format("%.0f °C", brakes))
		end
end
function Hud.ball(parent, R, max)
	local f = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#181817"),
		BackgroundTransparency = 0.15,
		Size = px(R * 2, R * 2),
		LayoutOrder = UI.order(parent),
		Parent = parent,
	})
	round(f)
	for k = 1, 3 do
		local c = new("Frame", {
			Size = UDim2.fromScale(k / 3, k / 3),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = f,
		})
		round(c)
		UI.stroke(c, if k == 3 then C.line2 else C.line)
	end
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromScale(0, 0.5), Parent = f })
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(0, 1, 1, 0), Position = UDim2.fromScale(0.5, 0), Parent = f })
	local d = new("Frame", {
		BackgroundColor3 = RED,
		Size = px(10, 10),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 3,
		Parent = f,
	})
	round(d)
	local n = text(f, R, R * 2 - 13, R * 1.4, MID, 13)
	return function(ax, ay)
		local g = math.sqrt(ax * ax + ay * ay)
		local k = math.min(1, max / math.max(max, g)) / max / 2
		-- the driver is thrown to the outside of the turn, and forward (up) under braking
		d.Position = UDim2.fromScale(0.5 + ay * k, 0.5 + ax * k)
		set(n, string.format("%.1f g", g))
	end,
		f
end

return Hud
