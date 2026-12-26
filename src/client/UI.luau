-- The interface kit: AERO's colours and controls rebuilt from Roblox objects.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UI = {}
local C = {
	obsidian = "#101010",
	pit = "#171716",
	panel = "#1e1e1d",
	raise = "#282827",
	lift = "#32322f",
	line = "#2e2e2c",
	field = "#2a2a29", -- boxes to type in or open
	pick = "#3b3b38", -- the chosen one of several
	line2 = "#4c4c48",
	ink = "#e9e7e2",
	ink2 = "#b8b5ae",
	ink3 = "#918e87",
	white = "#ffffff",
	scarlet = "#e2231a",
	scarletDark = "#8f1812",
	cyan = "#66b7d3",
	amber = "#dfa53a",
	green = "#62b27f",
	bad = "#f0705f",
	violet = "#9d94d8",
}
for k, v in C do
	C[k] = Color3.fromHex(v)
end
UI.C = C
local family = "rbxasset://fonts/families/TitilliumWeb.json"
UI.F = {
	text = Font.new(family, Enum.FontWeight.Regular),
	head = Font.new(family, Enum.FontWeight.SemiBold),
	bold = Font.new(family, Enum.FontWeight.Bold),
	-- numbers use the same typeface: its digits are all equally wide, so columns still line up
	num = Font.new(family, Enum.FontWeight.Regular),
}
local F = UI.F

--- Makes an object. Numbers in props are children; "Parent" is set last.
local function new(class, props, children)
	local o = Instance.new(class)
	local parent
	if o:IsA("GuiObject") then
		o.BorderSizePixel = 0
		if not (props and props.BackgroundColor3) then
			o.BackgroundTransparency = 1
		end
	end
	if o:IsA("GuiButton") then
		o.AutoButtonColor = false
	end
	if props and props.TextSize then
		-- Roblox measures a whole line, and this font has tall lines
		props.TextSize = math.floor(props.TextSize * 1.3 + 0.5)
	end
	for k, v in props or {} do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end
UI.new = new
local function px(x, y)
	return UDim2.fromOffset(x, y)
end
UI.px = px

-- ---- the screen -------------------------------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "Aero"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 10
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
UI.gui = gui
local scale = new("UIScale", {})
local root = new("Frame", { Name = "Root", Size = UDim2.fromScale(1, 1), Parent = gui }, { scale })
local over = new("Frame", { Name = "Over", Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = root })
UI.root, UI.over = root, over
UI.scale = 1
UI.size = Vector2.new(1280, 720)
local resized = Instance.new("BindableEvent")
UI.resized = resized.Event
local function fit()
	local v = workspace.CurrentCamera.ViewportSize
	if v.X < 10 then
		return
	end
	-- text stays readable on small screens; large screens get a little more of everything
	local k = math.clamp(math.min(v.X / 1360, v.Y / 760), 0.74, 1.6)
	scale.Scale = k
	root.Size = UDim2.fromScale(1 / k, 1 / k)
	UI.scale, UI.size = k, v / k
	resized:Fire()
end
fit()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
-- Phones with a notch leave a strip free at each side (and one under the screen), where the 3D world would show beside the panels
-- and beside the opening screen. These pieces cover them.
local rim = Instance.new("ScreenGui")
rim.Name = "AeroEdges"
rim.ScreenInsets = Enum.ScreenInsets.None
rim.ResetOnSpawn = false
rim.DisplayOrder = 9
rim.Parent = gui.Parent
local whole = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = rim })
local rims, asked = {}, { true, true, true }
for i = 1, 3 do
	rims[i] = new("Frame", { BackgroundColor3 = if i == 3 then C.pit else C.panel, Parent = whole })
end
local function trim()
	local at, all = root.AbsolutePosition - whole.AbsolutePosition, whole.AbsoluteSize
	local w, h = UI.size.X * UI.scale, UI.size.Y * UI.scale
	local sides = { { 0, at.X }, { at.X + w, all.X - at.X - w } }
	for i, q in sides do
		rims[i].Position, rims[i].Size = px(q[1], 0), UDim2.new(0, math.max(0, q[2]), 1, 0)
		rims[i].Visible = asked[i] and q[2] >= 1
	end
	local low = all.Y - at.Y - h
	rims[3].Position, rims[3].Size = px(0, at.Y + h), UDim2.new(1, 0, 0, math.max(0, low))
	rims[3].Visible = asked[3] and low >= 1
end
whole:GetPropertyChangedSignal("AbsoluteSize"):Connect(trim)
UI.resized:Connect(trim)
--- Which strips are covered: left, right, bottom.
function UI.edges(left, right, bottom)
	asked = { left, right, bottom }
	trim()
end
trim()
--- Room at the top taken by Roblox's own buttons: left edge of the free part and the bar's height, in interface units.
function UI.topbar()
	local r = GuiService.TopbarInset
	return math.max(r.Min.X, 0) / UI.scale, math.max(r.Max.Y, 44) / UI.scale
end

-- ---- layout -----------------------------------------------------------------------------------------------------------------
local function list(parent, gap, horizontal, align, cross)
	return new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or 0),
		VerticalAlignment = if horizontal then (cross or Enum.VerticalAlignment.Center) else Enum.VerticalAlignment.Top,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		Parent = parent,
	})
end
UI.list = list
local function pad(parent, l, t, r, b)
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, l),
		PaddingTop = UDim.new(0, t or l),
		PaddingRight = UDim.new(0, r or l),
		PaddingBottom = UDim.new(0, b or t or l),
		Parent = parent,
	})
end
UI.pad = pad
local function stroke(parent, color, thickness)
	return new("UIStroke", {
		Color = color or C.line,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end
UI.stroke = stroke
--- Takes the hard edge off a control.
local function round(o, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 3), Parent = o })
end
UI.round = round
local counter = setmetatable({}, { __mode = "k" })
local function order(parent)
	counter[parent] = (counter[parent] or 0) + 1
	return counter[parent]
end
UI.order = order
--- A row or column that grows with what is put in it.
function UI.box(parent, o)
	o = o or {}
	local f = new("Frame", {
		Size = o.size or UDim2.new(1, 0, 0, 0),
		AutomaticSize = o.auto or Enum.AutomaticSize.Y,
		LayoutOrder = order(parent),
		Parent = parent,
	})
	if o.bg then
		f.BackgroundColor3, f.BackgroundTransparency = o.bg, o.alpha or 0
	end
	list(f, o.gap or 6, o.row, o.align, o.cross)
	if o.wrap then
		(f:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Wraps = true
	end
	if o.pad then
		pad(f, table.unpack(o.pad))
	end
	return f
end
--- The strip along the top of a 3D view that holds its controls. It grows by a line when they do not fit side by side.
function UI.strip(view, gap)
	local f = new("Frame", {
		Name = "Strip",
		BackgroundColor3 = C.pit,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = true,
		ZIndex = 3,
		Parent = view,
	})
	pad(f, 9, 6)
	local l = list(f, gap or 5, true, nil, Enum.VerticalAlignment.Top)
	l.Wraps = true
	return f
end
--- Keeps something just below a strip, however many lines it has.
function UI.below(strip, o, gap)
	local function at()
		if o.Parent then
			o.Position = UDim2.new(o.Position.X.Scale, o.Position.X.Offset, 0, strip.AbsoluteSize.Y / UI.scale + gap)
		end
	end
	strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(at)
	at()
end
--- True on a phone or tablet, where words such as "click" and "scroll" are wrong.
function UI.touch()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end
--- The same sentence for fingers.
function UI.words(text)
	return if UI.touch() then (string.gsub(string.gsub(text, "Click", "Tap"), "click", "tap")) else text
end
--- A remark at the end of a row of controls. It takes the room they leave, on two lines if it must, and goes when there is none.
function UI.rest(bar, text, o)
	o = o or {}
	local t = new("TextLabel", {
		Text = text,
		TextSize = o.size or 14,
		FontFace = F.text,
		TextColor3 = o.color or C.ink3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LineHeight = 0.9,
		Size = UDim2.new(0, 0, 1, 0),
		Visible = false,
		LayoutOrder = order(bar),
		Parent = bar,
	})
	local rows = bar:FindFirstChildOfClass("UIListLayout")
	local function fit()
		if t.Parent ~= bar then
			return
		end
		local room = bar.AbsoluteSize.X / UI.scale
		for _, c in bar:GetChildren() do
			if c ~= t and c:IsA("GuiObject") and c.Visible then
				room -= c.AbsoluteSize.X / UI.scale + rows.Padding.Offset
			end
		end
		local size = UDim2.new(0, math.max(0, math.floor(room)), 1, 0)
		if t.Size ~= size then
			t.Visible = room >= 70
			t.Size = size
		end
	end
	for _, c in bar:GetChildren() do
		if c ~= t and c:IsA("GuiObject") then
			c:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		end
	end
	bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	task.defer(fit)
	return t
end
--- Keeps a message in the middle of what can be seen. In a small window a panel is taller than its frame, so the middle of the
--- panel itself can be out of sight.
function UI.middle(o)
	local roll = o:FindFirstAncestorOfClass("ScrollingFrame")
	if not roll or o.Parent.Parent ~= roll:FindFirstChild("Slot") then
		return o
	end
	local body, at, size = o.Parent, o.Position, o.Size
	local function place()
		if o.Parent ~= body then
			return -- already replaced by what it was waiting for
		end
		local seen, all = roll.AbsoluteSize.Y / UI.scale, body.AbsoluteSize.Y / UI.scale
		local cut = if seen > 40 and all > seen + 1 then seen else nil
		if o.AnchorPoint.Y == 0.5 then
			o.Position = if cut then UDim2.new(at.X.Scale, at.X.Offset, 0, cut / 2) else at
		else
			o.Size = if cut then UDim2.new(size.X.Scale, size.X.Offset, 0, cut) else size
		end
	end
	roll:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
	return o
end
function UI.clear(f)
	for _, c in f:GetChildren() do
		if not (c:IsA("UICorner") or c:IsA("UILayout") or c:IsA("UIPadding") or c:IsA("UIStroke") or c:IsA("UIGradient")) then
			c:Destroy()
		end
	end
	counter[f] = 0
end

-- ---- text -------------------------------------------------------------------------------------------------------------------
--- Plain text. o: size, color, font, align, wrap (default true when it has the full width), width.
function UI.text(parent, text, o)
	o = o or {}
	local wrap = o.wrap ~= false
	return new("TextLabel", {
		Text = text,
		TextSize = o.size or 15,
		TextColor3 = o.color or C.ink,
		FontFace = o.font or F.text,
		RichText = o.rich or false,
		TextXAlignment = o.align or Enum.TextXAlignment.Left,
		TextYAlignment = o.valign or Enum.TextYAlignment.Center,
		TextWrapped = wrap,
		TextTruncate = if o.cut then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		AutomaticSize = if wrap then Enum.AutomaticSize.Y elseif o.width then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		Size = o.sizing or (if wrap then UDim2.new(1, 0, 0, 0) else px(o.width or 0, 0)),
		LineHeight = o.line or 0.95,
		LayoutOrder = order(parent),
		Parent = parent,
	})
end
function UI.note(parent, text, o)
	o = o or {}
	return UI.text(parent, text, { size = o.size or 14, color = o.color or C.ink3, rich = o.rich })
end

-- ---- controls ---------------------------------------------------------------------------------------------------------------
local function hover(b, fn)
	b.MouseEnter:Connect(function()
		fn(true)
	end)
	b.MouseLeave:Connect(function()
		fn(false)
	end)
	b.SelectionGained:Connect(function()
		fn(true)
	end)
	b.SelectionLost:Connect(function()
		fn(false)
	end)
end
UI.hover = hover

--- A push button. o: go (red), on (pressed look), quiet (only words until it is on), small, width (or "fill"), tip.
function UI.button(parent, label, onClick, o)
	o = o or {}
	local b = new("TextButton", {
		Text = label,
		TextSize = if o.small then 14 else 16,
		FontFace = F.head,
		TextColor3 = C.ink,
		BackgroundColor3 = C.white,
		Size = if o.width == "fill" then UDim2.new(1, 0, 0, if o.small then 25 else 30) else px(o.width or 0, if o.small then 25 else 30),
		AutomaticSize = if o.width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = order(parent),
		Parent = parent,
	})
	pad(b, if o.quiet then 8 else 11, 0)
	round(b)
	local api = { gui = b, on = o.on or false, go = o.go or false, enabled = true }
	local over = false
	local function paint()
		local fill, ink
		b.BackgroundTransparency = if o.quiet and not api.on then 1 else 0
		if o.quiet then
			fill, ink = C.pick, if not api.enabled then Color3.fromHex("#6f6c66") elseif api.on or over then C.white else C.ink2
		elseif not api.enabled then
			fill, ink = C.raise, Color3.fromHex("#6f6c66")
		elseif api.go then
			fill, ink = Color3.fromHex(if over then "#e2362a" else "#cd241b"), C.white
		elseif api.on then -- pressed in: light, with dark letters
			fill, ink = Color3.fromHex(if over then "#f2f0eb" else "#d9d6cf"), Color3.fromHex("#1a1a18")
		else
			fill, ink = Color3.fromHex(if over then "#4a4a46" else "#3a3a37"), C.ink
		end
		b.BackgroundColor3, b.TextColor3 = fill, ink
	end
	hover(b, function(v)
		over = v
		paint()
	end)
	b.Activated:Connect(function()
		if api.enabled then
			onClick(api)
		end
	end)
	function api:set(p)
		if p.on ~= nil then
			api.on = p.on
		end
		if p.go ~= nil then
			api.go = p.go
		end
		if p.enabled ~= nil then
			api.enabled = p.enabled
		end
		if p.text then
			b.Text = p.text
		end
		paint()
	end
	paint()
	return api
end

--- One choice out of a few, side by side. options: { { value, label } … }
function UI.seg(parent, options, value, onPick, o)
	o = o or {}
	local f = new("Frame", {
		BackgroundColor3 = C.pit,
		BackgroundTransparency = if o.width == "fill" then 0 else 1,
		Size = if o.width == "fill" then UDim2.new(1, 0, 0, 27) else px(0, 27),
		AutomaticSize = if o.width == "fill" then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		LayoutOrder = order(parent),
		Parent = parent,
	})
	round(f)
	local l = list(f, 0, true)
	if o.width == "fill" then
		l.Wraps = true
	end
	local api = { gui = f, value = value, buttons = {} }
	local function paint()
		for v, b in api.buttons do
			local on = v == api.value
			b.BackgroundTransparency = if on then 0 else 1
			b.TextColor3 = if on then C.white else C.ink2
		end
	end
	local n = #options
	for i, q in options do
		local b = new("TextButton", {
			Text = q[2],
			TextSize = 14,
			FontFace = F.head,
			BackgroundColor3 = C.pick,
			Size = if o.width == "fill" and not o.flow then UDim2.new(1 / n, 0, 0, 27) else px(0, 27),
			AutomaticSize = if o.width == "fill" and not o.flow then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
			LayoutOrder = i,
			Parent = f,
		})
		if not (o.width == "fill" and not o.flow) then
			pad(b, 9, 0)
		end
		round(b)
		api.buttons[q[1]] = b
		b.Activated:Connect(function()
			if api.value ~= q[1] then
				api.value = q[1]
				paint()
				onPick(q[1])
			end
		end)
		hover(b, function(v)
			if q[1] ~= api.value then
				b.TextColor3 = if v then C.white else C.ink2
			end
		end)
	end
	function api:set(v)
		api.value = v
		paint()
	end
	paint()
	return api
end

function UI.check(parent, label, value, onChange)
	local b = new("TextButton", { Text = "", Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order(parent), Parent = parent })
	local box = new("Frame", {
		BackgroundColor3 = C.pit,
		Size = px(14, 14),
		Position = UDim2.new(0, 1, 0.5, -7),
		Parent = b,
	})
	stroke(box, Color3.fromHex("#5a5852"))
	round(box, 2)
	local dot = new("Frame", { BackgroundColor3 = C.ink, Size = UDim2.new(1, -4, 1, -4), Position = px(2, 2), Parent = box })
	new("TextLabel", {
		Text = label,
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -24, 1, 0),
		Position = px(24, 0),
		Parent = b,
	})
	local api = { gui = b, value = value }
	dot.Visible = value
	b.Activated:Connect(function()
		api.value = not api.value
		dot.Visible = api.value
		onChange(api.value)
	end)
	function api:set(v)
		api.value = v
		dot.Visible = v
	end
	return api
end

local dragging
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		dragging.move(input.Position)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		local d = dragging
		dragging = nil
		if d.roll and d.roll.Parent then
			d.roll.ScrollingEnabled = true
		end
		if d.done then
			d.done()
		end
	end
end)
--- Follows the pointer from a press on b until it is let go.
function UI.drag(b, move, done)
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			-- a tab that scrolls sideways has to hold still while a slider in it is moved
			local roll = b:FindFirstAncestorWhichIsA("ScrollingFrame")
			while roll and roll.ScrollingDirection == Enum.ScrollingDirection.Y do
				roll = roll:FindFirstAncestorWhichIsA("ScrollingFrame")
			end
			if roll and roll.ScrollingEnabled then
				roll.ScrollingEnabled = false
			else
				roll = nil
			end
			dragging = { move = move, done = done, roll = roll }
			move(input.Position)
		end
	end)
end
function UI.isDragging()
	return dragging ~= nil
end

--- A slider with its value. o: label, min, max, step, value, unit, def, format, tip, onChange, onDone.
function UI.slider(parent, o)
	local step = o.step or 1
	local places = if step >= 1 then 0 elseif step >= 0.1 then 1 else 2
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, 40), LayoutOrder = order(parent), Parent = parent })
	local name = new("TextButton", {
		Text = o.label,
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -76, 0, 20),
		Parent = f,
	})
	local box = new("TextBox", {
		TextSize = 14,
		FontFace = F.num,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Right,
		ClearTextOnFocus = true,
		Size = px(76, 20),
		Position = UDim2.new(1, -76, 0, 0),
		Parent = f,
	})
	local hit = new("TextButton", { Text = "", Size = UDim2.new(1, 0, 0, 20), Position = px(0, 20), Parent = f })
	local track = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#3a3a37"),
		Size = UDim2.new(1, 0, 0, 3),
		Position = UDim2.new(0, 0, 0.5, -1),
		Parent = hit,
	})
	local fill = new("Frame", { BackgroundColor3 = Color3.fromHex("#7a828c"), Size = UDim2.fromScale(0, 1), Parent = track })
	local knob = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#dfe2e5"),
		Size = px(8, 16),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Parent = track,
	})
	round(knob, 2)
	local api = { gui = f, value = o.value }
	local function paint()
		local k = math.clamp((api.value - o.min) / math.max(1e-9, o.max - o.min), 0, 1)
		fill.Size = UDim2.fromScale(k, 1)
		knob.Position = UDim2.fromScale(k, 0.5)
		if not box:IsFocused() then
			box.Text = (if o.format then o.format(api.value) else string.format(`%.{places}f`, api.value))
				.. (if o.unit and o.unit ~= "" then ` {o.unit}` else "")
		end
		name.TextColor3 = if o.def ~= nil and math.abs(api.value - o.def) > step / 2 then C.amber else C.ink2
	end
	local function push(v, now)
		v = math.clamp(math.floor((v - o.min) / step + 0.5) * step + o.min, o.min, o.max)
		if math.abs(v - api.value) > step * 1e-3 or now then
			api.value = v
			paint()
			o.onChange(v)
		end
	end
	UI.drag(hit, function(p)
		local x = (p.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X)
		push(o.min + math.clamp(x, 0, 1) * (o.max - o.min))
	end, function()
		if o.onDone then
			o.onDone(api.value)
		end
	end)
	box.FocusLost:Connect(function()
		local typed = string.gsub(string.gsub(box.Text, "\u{2212}", "-"), ",", ".")
		local v = tonumber(string.match(typed, "%-?%d*%.?%d+"))
		if v then
			push(v)
			if o.onDone then
				o.onDone(api.value)
			end
		end
		paint()
	end)
	-- a double click on the name puts the starting value back
	local last = 0
	name.Activated:Connect(function()
		if os.clock() - last < 0.4 and o.def ~= nil then
			push(o.def, true)
			if o.onDone then
				o.onDone(api.value)
			end
		end
		last = os.clock()
	end)
	if o.tip then
		UI.tip(name, o.tip)
	end
	function api:set(v)
		api.value = v
		paint() -- also for the same value, because its starting value may be another one now
	end
	paint()
	return api
end

-- ---- floating things --------------------------------------------------------------------------------------------------------
local tipBox = new("Frame", {
	BackgroundColor3 = Color3.fromHex("#232322"),
	AutomaticSize = Enum.AutomaticSize.XY,
	Visible = false,
	ZIndex = 90,
	Parent = over,
})
stroke(tipBox, C.line2)
pad(tipBox, 9, 6)
local tipText = new("TextLabel", {
	TextSize = 14,
	FontFace = F.text,
	TextColor3 = C.ink,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	AutomaticSize = Enum.AutomaticSize.XY,
	ZIndex = 91,
	Parent = tipBox,
}, { new("UISizeConstraint", { MaxSize = Vector2.new(280, 400) }) })
local tipFor
local function moveTip()
	local m = UserInputService:GetMouseLocation() / UI.scale
	local s = tipBox.AbsoluteSize / UI.scale
	tipBox.Position = px(math.clamp(m.X + 14, 4, UI.size.X - s.X - 4), math.clamp(m.Y + 18, 4, UI.size.Y - s.Y - 4))
end
local function hideTip()
	tipFor = nil
	tipBox.Visible = false
end
--- Explains a control when the pointer rests on it.
function UI.tip(b, text)
	b.MouseEnter:Connect(function()
		if not UserInputService.MouseEnabled then
			return
		end
		tipFor = b
		task.delay(0.45, function()
			if tipFor == b and b:IsDescendantOf(gui) then
				tipText.Text = if type(text) == "function" then text() else text
				tipBox.Visible = true
				moveTip()
			end
		end)
	end)
	local function gone()
		if tipFor == b then
			hideTip()
		end
	end
	b.MouseLeave:Connect(gone)
	b.Destroying:Connect(gone)
end

local popup
function UI.closePopup()
	if popup then
		popup:Destroy()
		popup = nil
	end
end
UI.resized:Connect(UI.closePopup) -- its button has moved
--- A drop-down list. With menu, it is a list of things to do: it keeps its own name and every line works each time. options: { { value, label, small? } … } or a function returning them. Returns an object with :set(value).
function UI.select(parent, options, value, onPick, o)
	o = o or {}
	local function get()
		return if type(options) == "function" then options() else options
	end
	local b = new("TextButton", {
		Text = "",
		BackgroundColor3 = C.field,
		Size = if o.width then px(o.width, 27) else UDim2.new(1, 0, 0, 27),
		LayoutOrder = order(parent),
		Parent = parent,
	})
	round(b)
	local label = new("TextLabel", {
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -30, 1, 0),
		Position = px(8, 0),
		Parent = b,
	})
	-- a small chevron from two lines
	for i = -1, 1, 2 do
		new("Frame", {
			BackgroundColor3 = C.ink2,
			Size = px(7, 1.5),
			Rotation = 45 * i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -14 - 2.3 * i, 0.5, 0),
			Parent = b,
		})
	end
	hover(b, function(v)
		b.BackgroundColor3 = if v then C.pick else C.field
	end)
	local api = { gui = b, value = value }
	local function paint()
		label.Text = o.placeholder or ""
		for _, q in get() do
			if q[1] == api.value then
				label.Text = (if o.prefix then o.prefix else "") .. q[2]
			end
		end
	end
	b.Activated:Connect(function()
		if popup then
			UI.closePopup()
			return
		end
		local opts = get()
		hideTip() -- it would lie over the list
		popup = new("TextButton", { Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 80, Parent = over })
		popup.Activated:Connect(UI.closePopup)
		local at, size = (b.AbsolutePosition - root.AbsolutePosition) / UI.scale, b.AbsoluteSize / UI.scale
		local h = math.min(#opts * 27 + 2, 380, UI.size.Y - 60)
		local w = math.max(size.X, o.listWidth or 0)
		local below = at.Y + size.Y + h < UI.size.Y - 6
		local f = new("ScrollingFrame", {
			BackgroundColor3 = Color3.fromHex("#1e1e1d"),
			Size = px(w, h),
			Position = px(math.clamp(at.X, 4, UI.size.X - w - 4), if below then at.Y + size.Y + 2 else math.max(4, at.Y - h - 2)),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 5,
			ScrollBarImageColor3 = C.line2,
			ZIndex = 81,
			Active = true,
			Parent = popup,
		})
		stroke(f, C.line2)
		round(f)
		list(f, 0)
		local chosen = 0
		for i, q in opts do
			local on = q[1] == api.value
			if on then
				chosen = i
			end
			local r = new("TextButton", {
				Text = "",
				BackgroundColor3 = C.pick,
				BackgroundTransparency = if on then 0 else 1,
				Size = UDim2.new(1, 0, 0, 27),
				LayoutOrder = i,
				ZIndex = 82,
				Parent = f,
			})
			new("TextLabel", {
				Text = q[2],
				TextSize = 15,
				FontFace = F.text,
				TextColor3 = if on then C.white else C.ink,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(1, if q[3] then -80 else -18, 1, 0),
				Position = px(10, 0),
				ZIndex = 83,
				Parent = r,
			})
			if q[3] then
				new("TextLabel", {
					Text = q[3],
					TextSize = 13,
					FontFace = F.text,
					TextColor3 = C.ink3,
					TextXAlignment = Enum.TextXAlignment.Right,
					Size = UDim2.new(0, 70, 1, 0),
					Position = UDim2.new(1, -78, 0, 0),
					ZIndex = 83,
					Parent = r,
				})
			end
			hover(r, function(v)
				if not on then
					r.BackgroundTransparency = if v then 0 else 1
					r.BackgroundColor3 = C.lift
				end
			end)
			r.Activated:Connect(function()
				UI.closePopup()
				if o.menu then
					onPick(q[1])
				elseif q[1] ~= api.value then
					api.value = q[1]
					paint()
					onPick(q[1])
				end
			end)
		end
		-- a long list opens at the line that is chosen now
		if chosen * 27 > h - 27 then
			task.spawn(function()
				-- the list gets its full height a moment after it is made
				for _ = 1, 3 do
					task.wait()
					if not f.Parent then
						return
					end
					f.CanvasPosition = Vector2.new(0, math.clamp(chosen * 27 - h / 2, 0, #opts * 27 + 2 - h) * UI.scale)
				end
			end)
		end
	end)
	function api:set(v)
		api.value = v
		paint()
	end
	paint()
	return api
end

local toasts = new("Frame", {
	Size = px(420, 200),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -44),
	ZIndex = 85,
	Parent = over,
})
do
	local l = list(toasts, 6)
	l.VerticalAlignment = Enum.VerticalAlignment.Bottom
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
end
function UI.toast(text, bad)
	local f = new("Frame", {
		BackgroundColor3 = Color3.fromHex(if bad then "#2b1513" else "#232322"),
		AutomaticSize = Enum.AutomaticSize.XY,
		ZIndex = 86,
		LayoutOrder = order(toasts),
		Parent = toasts,
	})
	stroke(f, if bad then C.scarlet else C.line2)
	pad(f, 12, 8)
	new("TextLabel", {
		Text = text,
		TextSize = 15,
		FontFace = F.text,
		TextColor3 = C.ink,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.XY,
		ZIndex = 87,
		Parent = f,
	}, { new("UISizeConstraint", { MaxSize = Vector2.new(390, 200) }) })
	task.delay(if bad then 8 else 4.2, function()
		f:Destroy()
	end)
end

--- A window over everything. Returns its body and a function that closes it.
--- True while a dialog lies over everything else.
function UI.busy()
	return UI.veil ~= nil and UI.veil.Parent ~= nil
end
function UI.dialog(title, width, height)
	UI.closePopup()
	hideTip()
	local veil = new("TextButton", {
		Text = "",
		BackgroundColor3 = Color3.fromHex("#040506"),
		BackgroundTransparency = 0.38,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 60,
		Parent = over,
	})
	UI.veil = veil
	local w, h = math.min(width, UI.size.X - 24), math.min(height, UI.size.Y - 24)
	local f = new("TextButton", {
		Text = "",
		BackgroundColor3 = Color3.fromHex("#1e1e1d"),
		Size = px(w, h),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 61,
		Parent = veil,
	})
	stroke(f, C.line2)
	round(f, 4)
	new("TextLabel", {
		Text = title,
		TextSize = 19,
		FontFace = F.bold,
		TextColor3 = C.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -60, 0, 42),
		Position = px(16, 2),
		ZIndex = 62,
		Parent = f,
	})
	local closed = Instance.new("BindableEvent")
	local refit = UI.resized:Connect(function()
		f.Size = px(math.min(width, UI.size.X - 24), math.min(height, UI.size.Y - 24))
	end)
	local function close()
		if veil.Parent then
			refit:Disconnect()
			closed:Fire()
			veil:Destroy()
		end
	end
	local x = new("TextButton", { Text = "", Size = px(40, 40), Position = UDim2.new(1, -42, 0, 3), ZIndex = 64, Parent = f })
	for i = -1, 1, 2 do
		new("Frame", {
			BackgroundColor3 = C.ink2,
			Size = px(16, 1.6),
			Rotation = 45 * i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = 65,
			Parent = x,
		})
	end
	x.Activated:Connect(close)
	veil.Activated:Connect(close)
	local body = UI.scroll(f, UDim2.new(1, 0, 1, -44), px(0, 44))
	body.ZIndex = 62
	pad(body, 16, 6, 16, 16)
	return body, close, closed.Event
end

--- A scrolling column.
function UI.scroll(parent, size, position)
	local f = new("ScrollingFrame", {
		Size = size or UDim2.fromScale(1, 1),
		Position = position or UDim2.new(),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Color3.fromHex("#4c4c48"),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		LayoutOrder = order(parent),
		Active = true,
		Parent = parent,
	})
	list(f, 0)
	return f
end

-- ---- panel contents ---------------------------------------------------------------------------------------------------------
UI.PROV = {
	verified = { "Verified", C.green, "Taken from a published source listed in Sources." },
	estimated = { "Estimated", C.amber, "An AERO assumption. Teams do not publish this value." },
	procedural = { "Procedural", C.violet, "Geometry generated by AERO from public dimensions and photographs." },
	observed = { "Observed", Color3.fromHex("c9b48a"), "Read from photographs of the 2026 car. Not data from the team." },
	calculated = { "Calculated", C.cyan, "Output of an AERO simulation with the inputs shown." },
	illustrative = { "Illustrative", C.ink3, "Drawn to explain an idea, not measured or solved." },
}
--- Tells where numbers come from. Nearly all are calculated, so those say nothing: Sources explains that an unmarked number is AERO's own
--- calculation. Every other kind is named. full: named with its colour, for the list in Sources.
function UI.prov(parent, kind, full)
	local p = UI.PROV[kind]
	local f = new("Frame", { AutomaticSize = Enum.AutomaticSize.X, Size = px(0, 18), LayoutOrder = order(parent), Parent = parent })
	if full then
		new("Frame", { BackgroundColor3 = p[2], Size = px(7, 7), Position = UDim2.new(0, 0, 0.5, -3), Parent = f })
	end
	local t = new("TextLabel", {
		Text = p[1],
		TextSize = 13,
		FontFace = F.text,
		TextColor3 = C.ink3,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		Position = px(if full then 13 else 0, 0),
		Parent = f,
	})
	f.Visible = full or kind ~= "calculated"
	UI.tip(t, p[3])
	return f
end
--- A titled block. Returns the frame its contents go in. right: function(parent) that adds something at the end of the title line.
function UI.section(parent, title, o)
	o = o or {}
	local f = UI.box(parent, { gap = o.gap or 5, pad = { 14, 11, 14, 13 } })
	if title then
		local h = new("Frame", { Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order(f), Parent = f })
		local l = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = h })
		list(l, 9, true)
		local name = new("TextLabel", {
			Text = title,
			TextSize = 16,
			FontFace = F.head,
			TextColor3 = C.ink,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			LayoutOrder = order(l),
			Parent = l,
		})
		if o.prov then
			local mark = UI.prov(l, o.prov)
			if mark.Visible then
				-- a narrow panel may have no room for it
				local function fit()
					local w = h.AbsoluteSize.X / UI.scale
					local fits = w < 1 or name.AbsoluteSize.X / UI.scale + 9 + #UI.PROV[o.prov][1] * 6.4 <= w
					if mark.Visible ~= fits then
						mark.Visible = fits
					end
				end
				h:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
				name:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
				task.defer(fit)
			end
		end
		if o.right then
			local r = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = h })
			list(r, 6, true, Enum.HorizontalAlignment.Right)
			o.right(r)
		end
	end
	new("Frame", {
		Name = "Rule",
		BackgroundColor3 = C.line,
		Size = UDim2.new(1, 0, 0, 1),
		LayoutOrder = order(parent),
		Parent = parent,
	})
	return f
end
--- Name and value lines. rows: { { name, value, color?, onClick? } … }
function UI.kv(parent, rows, o)
	o = o or {}
	local f = UI.box(parent, { gap = 0 })
	local api = { gui = f, cells = {} }
	for i, r in rows do
		local line = new(if r[4] then "TextButton" else "Frame", { Size = UDim2.new(1, 0, 0, 23), LayoutOrder = i, Parent = f })
		if r[4] then
			line.Text = ""
			line.Activated:Connect(r[4])
		end
		local v = new("TextLabel", {
			Text = tostring(r[2]),
			TextSize = 14,
			FontFace = if o.plain then F.text else F.num,
			TextColor3 = r[3] or C.ink,
			TextXAlignment = Enum.TextXAlignment.Right,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Parent = line,
		})
		local n = new("TextLabel", {
			Text = r[1],
			TextSize = 14.5,
			FontFace = F.text,
			TextColor3 = if r[4] then C.ink else C.ink2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, 0, 1, 0),
			Parent = line,
		})
		local function fitName()
			n.Size = UDim2.new(1, -v.AbsoluteSize.X / UI.scale - 8, 1, 0)
		end
		v:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitName)
		task.defer(fitName)
		api.cells[i] = v
	end
	function api:set(i, text, color)
		local v = api.cells[i]
		if v.Text ~= text then
			v.Text = text
		end
		if color then
			v.TextColor3 = color
		end
	end
	return api
end
--- A table. cols: { { title, width share, align left? } … }; rows: lists of texts, or { text, color } cells.
function UI.table(parent, cols, rows, o)
	o = o or {}
	local f = UI.box(parent, { gap = 0 })
	local total = 0
	for _, c in cols do
		total += c[2]
	end
	local function row(cells, head, i, click)
		local h = if head then (if o.tall then 40 else 26) else o.height or (if o.wrap then 38 else 23)
		local r = new(if click then "TextButton" else "Frame", {
			BackgroundColor3 = C.raise,
			Size = UDim2.new(1, 0, 0, h),
			LayoutOrder = i,
			Parent = f,
		})
		if click then
			r.Text = ""
			r.Activated:Connect(click)
			hover(r, function(v)
				r.BackgroundTransparency = if v or r:GetAttribute("On") then 0 else 1
			end)
		end
		r.BackgroundTransparency = 1
		local x = 0
		for k, c in cols do
			local cell = cells[k]
			local text, color = cell, nil
			if type(cell) == "table" then
				text, color = cell[1], cell[2]
			end
			local w = c[2] / total
			new("TextLabel", {
				Text = tostring(text or ""),
				TextSize = if head then 14 else 13.5,
				FontFace = if head then F.text elseif c[3] or (o.wrap and not string.find(tostring(text), "%d")) then F.text else F.num,
				TextColor3 = color or (if head then C.ink3 else C.ink),
				TextXAlignment = if c[3] then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
				TextWrapped = o.wrap or (head and o.tall) or false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(w, if o.tall then -6 else -10, 1, 0),
				Position = UDim2.new(x, if c[3] then 8 else 2, 0, 0),
				Parent = r,
			})
			x += w
		end
		if head then
			new("Frame", {
				BackgroundColor3 = C.line2,
				Size = UDim2.new(1, 0, 0, 1),
				Position = UDim2.new(0, 0, 1, -1),
				Parent = r,
			})
		end
		return r
	end
	local heads = {}
	for i, c in cols do
		heads[i] = c[1]
	end
	row(heads, true, 0)
	local made = {}
	for i, r in rows do
		made[i] = row(r, false, i, o.onClick and function()
			o.onClick(i)
		end)
	end
	return f, made
end
--- Results as lines of a sheet, in one or more columns. figs: { { label, value, unit?, delta?, better? } … }. With lead, the first one is
--- set large on the left and the others stand beside it.
function UI.figures(parent, figs, columns, lead)
	local LINE, first = 27, if lead then 2 else 1
	-- a name, its change and its value need some room side by side
	local need = 118
	for _, q in figs do
		need = if q[4] then 176 else need
	end
	local across = parent.AbsoluteSize.X / UI.scale
	if not lead and across > 0 and across / columns < need then
		columns = math.max(1, math.floor(across / need))
	end
	local rows = math.ceil((#figs - first + 1) / columns)
	-- in a narrow panel the large figure goes above the others, so that their names fit
	local width = parent.AbsoluteSize.X / UI.scale
	local above = if lead and width > 0 and width < 610 then 40 else 0
	local f = new("Frame", { Size = UDim2.new(1, 0, 0, rows * LINE + 8 + above), LayoutOrder = order(parent), Parent = parent })
	local function delta(q)
		if not q[4] then
			return nil
		end
		local flat = math.abs(q[4]) < 5e-4
		return if flat then "same" else UI.signed(q[4]), if flat or not q[5] then C.ink3 elseif (q[4] > 0) == (q[5] == "up") then C.green else C.bad
	end
	-- inside a section the lines already stand clear of the edge
	local inset = if parent:FindFirstChildOfClass("UIPadding") or (parent.Parent and parent.Parent:FindFirstChildOfClass("UIPadding")) then 0 else 12
	local left = 0
	if lead then
		left = if above > 0 then 0 else 0.27
		local q = figs[1]
		local word, color = delta(q)
		local b = new("Frame", { Size = UDim2.fromScale(if above > 0 then 1 else left, 1), Parent = f })
		local function put(text, size, font, tone, y, h, x)
			new("TextLabel", {
				Text = text,
				TextSize = size,
				FontFace = font,
				TextColor3 = tone,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.new(1, -14, 0, h),
				Position = px(inset + (x or 0), y),
				Parent = b,
			})
		end
		if above > 0 then
			put(q[1], 14.5, F.text, C.ink2, 13, 20)
			put(q[2], 27, F.head, C.white, 4, 36, 72)
			if word then
				put(word, 15, F.num, color, 13, 20, 188)
			end
		else
			put(q[1], 14, F.text, C.ink2, 6, 20)
			put(q[2], 30, F.head, C.white, 24, 40)
			if word then
				put(word, 15, F.num, color, 63, 20)
			end
		end
	end
	local wide = (1 - left) / columns
	for i = first, #figs do
		local q = figs[i]
		local k = i - first
		local b = new("Frame", {
			Size = UDim2.new(wide, if inset > 0 then -24 else -9, 0, LINE),
			Position = UDim2.new(left + (k % columns) * wide, if inset > 0 then 12 else (k % columns) * 9, 0, above + 4 + k // columns * LINE),
			Parent = f,
		})
		local name = new("TextLabel", {
			Text = q[1],
			TextSize = 14.5,
			FontFace = F.text,
			TextColor3 = C.ink2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(0.56, 0, 1, 0),
			Parent = b,
		})
		local word, color = delta(q)
		local tail = if word then `<font color="#{color:ToHex()}">{word}</font>    ` else ""
		local value = new("TextLabel", {
			Text = `{tail}{q[2]}{if q[3] then " " .. q[3] else ""}`,
			RichText = true,
			TextSize = 14.5,
			FontFace = F.num,
			TextColor3 = C.ink,
			TextXAlignment = Enum.TextXAlignment.Right,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Parent = b,
		})
		-- the name gets all the room its value leaves
		local function fit()
			name.Size = UDim2.new(1, -value.AbsoluteSize.X / UI.scale - 8, 1, 0)
		end
		value:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		task.defer(fit)
	end
	new("Frame", {
		BackgroundColor3 = C.line,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		Parent = f,
	})
	return f
end

-- ---- words and numbers ------------------------------------------------------------------------------------------------------
local MINUS = "\u{2212}"
--- The comparison's own sentences in plainer words and with the signs used elsewhere. The engine keeps the original wording, which the parity
--- tests compare.
function UI.why(text)
	text = string.gsub(text, "Apex speed is ([+%-\u{2212}]?)([%d%.]+) km/h %(", function(sign, v)
		return `{v} km/h {if sign == "+" then "faster" else "slower"} at the apex (`
	end)
	-- two speeds that round to the same figure say nothing
	text = string.gsub(text, " %((%d+) against (%d+)%)", function(m, n)
		return if m == n then "" else nil
	end)
	text = string.gsub(text, "(%d)%% ", "%1 %% ")
	text = string.gsub(text, "(%d) C ", "%1 °C ")
	return (string.gsub(text, "up to %-", `up to {MINUS}`))
end
--- A number with d decimals: a true minus sign, no "minus zero", and a comma in five figures and more.
function UI.num(v, d)
	local text = string.format(`%.{d or 0}f`, math.abs(v))
	if v < 0 and tonumber(text) ~= 0 then
		return MINUS .. text
	end
	return if math.abs(v) >= 10000 then (string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2", 1)) else text
end
function UI.signed(v, d)
	local a = math.abs(v)
	d = d or (if a >= 100 then 0 elseif a >= 10 then 1 elseif a >= 1 then 2 else 3)
	local text = string.format(`%.{d}f`, a)
	if tonumber(text) == 0 then
		return text
	end
	return (if v > 0 then "+" else MINUS) .. text
end
function UI.lapText(t, d)
	if not t or t ~= t or t == math.huge then
		return "--"
	end
	d = d or 3
	-- rounded before it is split, or 59.9996 s would read 0:60.000
	t = math.floor(t * 10 ^ d + 0.5) / 10 ^ d
	local m = math.floor(t / 60)
	return string.format(`%d:%0{d + 3}.{d}f`, m, math.max(0, t - m * 60))
end
function UI.hms(t)
	t = math.floor(t * 10 + 0.5) / 10
	local h, m = math.floor(t / 3600), math.floor(t % 3600 / 60)
	local s = math.max(0, t - h * 3600 - m * 60)
	return if h > 0 then string.format("%d:%02d:%04.1f", h, m, s) else string.format("%d:%04.1f", m, s)
end
--- Makes a name that a player typed safe to put into text with formatting.
function UI.plain(text)
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

function UI.tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad), props)
	tw:Play()
	return tw
end

UI.RunService = RunService
return UI
