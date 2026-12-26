-- A small stand-in for Roblox, so that the client can be run and its screens laid out without Studio.
-- It covers what this project uses: instances with default values, signals, timing, input, and the layout rules for the interface.
-- It does not draw 3D. What it shows is close to Roblox but not the same, so Studio remains the real check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local ltask = require("@lune/task")
local db = roblox.getReflectionDatabase()

local Fake = { k = 1, warnings = {}, viewport = roblox.Vector2.new(1360, 760), images = {} }
local V2 = roblox.Vector2

-- ---- signals ----------------------------------------------------------------------------------------------------------------
local function signal()
	local s = { list = {} }
	function s.Connect(_, fn)
		local c = { fn = fn, Connected = true }
		function c.Disconnect()
			c.Connected = false
			local i = table.find(s.list, c)
			if i then
				table.remove(s.list, i)
			end
		end
		table.insert(s.list, c)
		return c
	end
	function s.Once(self, fn)
		local c
		c = s:Connect(function(...)
			c.Disconnect()
			fn(...)
		end)
		return c
	end
	function s.Wait()
		local co = coroutine.running()
		s:Once(function(...)
			ltask.spawn(co, ...)
		end)
		return coroutine.yield()
	end
	function s.Fire(_, ...)
		for _, c in table.clone(s.list) do
			if c.Connected then
				ltask.spawn(c.fn, ...)
			end
		end
	end
	return s
end
Fake.signal = signal

-- ---- instances --------------------------------------------------------------------------------------------------------------
local defaults = {}
local function defaultsOf(class)
	if defaults[class] then
		return defaults[class]
	end
	local out, chain = {}, {}
	local ok, c = pcall(db.GetClass, db, class)
	if ok and c then
		for k, v in c.DefaultProperties do
			out[k] = v
		end
		local at = c
		while at do
			chain[at.Name] = true
			at = at.Superclass and select(2, pcall(db.GetClass, db, at.Superclass)) or nil
			if type(at) == "string" then
				at = nil
			end
		end
	end
	chain[class], chain.Instance = true, true
	defaults[class] = { out, chain }
	return defaults[class]
end
local methods = {}
local meta = {}
local store = setmetatable({}, { __mode = "k" }) -- the data behind every fake instance
Fake.store = store
local SIGNALS = {
	Changed = 1,
	Activated = 1,
	MouseEnter = 1,
	MouseLeave = 1,
	MouseMoved = 1,
	MouseWheelForward = 1,
	MouseWheelBackward = 1,
	MouseButton1Down = 1,
	MouseButton1Up = 1,
	InputBegan = 1,
	WindowFocusReleased = 1,
	MenuOpened = 1,
	InputChanged = 1,
	InputEnded = 1,
	FocusLost = 1,
	Focused = 1,
	Destroying = 1,
	SelectionGained = 1,
	SelectionLost = 1,
	Heartbeat = 1,
	RenderStepped = 1,
	PreRender = 1,
	Stepped = 1,
	Event = 1,
	OnClientEvent = 1,
	PlayerAdded = 1,
	PlayerRemoving = 1,
	Ended = 1,
	Completed = 1,
	GamepadConnected = 1,
	GamepadDisconnected = 1,
	LastInputTypeChanged = 1,
	WindowFocused = 1,
	WindowFocusReleased = 1,
	ChildAdded = 1,
}
local layoutDirty = true
meta.__index = function(self, k)
	local d = store[self]
	if methods[k] then
		return methods[k]
	end
	if SIGNALS[k] then
		d.signals[k] = d.signals[k] or signal()
		return d.signals[k]
	end
	if k == "Position" and d.chain.BasePart then
		return (d.p.CFrame or roblox.CFrame.new()).Position
	end
	if (k == "AbsoluteSize" or k == "AbsolutePosition" or k == "TextBounds" or k == "AbsoluteContentSize") and layoutDirty then
		Fake.layout()
	end
	local v = d.p[k]
	if v ~= nil then
		-- the layout is kept in interface units; Roblox reports screen pixels, with every UIScale included
		if Fake.k ~= 1 and (k == "AbsoluteSize" or k == "AbsolutePosition") and d.class ~= "ScreenGui" and d.chain.GuiObject then
			return v * Fake.k
		end
		return v
	end
	if k == "Parent" then
		return d.parent
	elseif k == "ClassName" then
		return d.class
	end
	if (k == "AbsoluteSize" or k == "AbsolutePosition") and d.chain.GuiBase2d then
		return Fake.zero -- not laid out yet, or destroyed
	end
	v = d.defaults[k]
	if v ~= nil then
		return v
	end
	for _, c in d.children do
		if store[c].p.Name == k then
			return c
		end
	end
	return nil
end
local GEOMETRY = { Text = 1, TextSize = 1, Size = 1, Position = 1, Visible = 1, LayoutOrder = 1, AutomaticSize = 1, Scale = 1, FontFace = 1, Parent = 1, AnchorPoint = 1, PaddingLeft = 1, CellSize = 1, CanvasPosition = 1 }
meta.__newindex = function(self, k, v)
	local d = store[self]
	if k == "Scale" and d.class == "UIScale" then
		Fake.k = v -- the app has one, on its root frame
	end
	if k == "Parent" then
		if d.dead and v ~= nil then
			error(`The Parent property of {d.p.Name} is locked`, 2)
		end
		if d.parent == v then
			return
		end
		if d.parent then
			local list = store[d.parent].children
			table.remove(list, table.find(list, self) :: number)
		end
		d.parent = v
		if v then
			table.insert(store[v].children, self)
		end
		layoutDirty = true
		return
	end
	if k == "OnServerInvoke" or k == "OnInvoke" then
		d.p[k] = v
		return
	end
	local old = self[k]
	if SIGNALS[k] or methods[k] then
		error(`{k} cannot be assigned to`, 2)
	end
	if old ~= nil and v ~= nil and typeof(old) ~= typeof(v) and type(old) ~= type(v) and typeof(v) ~= "EnumItem" and typeof(old) ~= "Content" then
		error(`{d.class}.{k} takes a {typeof(old)}, not a {typeof(v)}`, 2)
	end
	d.p[k] = v
	if k == "Enabled" and v and d.class == "LocalScript" and not Fake.noActors then
		Fake.launch(d.path, self)
	end
	if GEOMETRY[k] then
		layoutDirty = true
	end
	if old ~= v and d.changed[k] then
		d.changed[k]:Fire()
	end
end
meta.__tostring = function(self)
	return store[self] and store[self].p.Name or "?"
end
meta.__type = "Instance"
Fake.zero = roblox.Vector2.zero
function Fake.new(class, props)
	local q = defaultsOf(class)
	local self = setmetatable({}, meta)
	store[self] = { class = class, p = { Name = class }, defaults = q[1], chain = q[2], children = {}, signals = {}, changed = {} }
	for k, v in props or {} do
		self[k] = v
	end
	return self
end
local function each(self, fn)
	for _, c in table.clone(store[self].children) do
		fn(c)
		each(c, fn)
	end
end
function methods.IsA(self, c)
	return store[self].chain[c] == true
end
function methods.GetChildren(self)
	return table.clone(store[self].children)
end
function methods.GetDescendants(self)
	local out = {}
	each(self, function(c)
		table.insert(out, c)
	end)
	return out
end
function methods.FindFirstChild(self, n)
	for _, c in store[self].children do
		if store[c].p.Name == n then
			return c
		end
	end
	return nil
end
function methods.WaitForChild(self, n)
	for _ = 1, 200 do
		local c = methods.FindFirstChild(self, n)
		if c then
			return c
		end
		ltask.wait(0.02)
	end
	error(`{self}.{n} never appeared`, 2)
end
function methods.FindFirstChildOfClass(self, n)
	for _, c in store[self].children do
		if store[c].class == n then
			return c
		end
	end
	return nil
end
function methods.FindFirstChildWhichIsA(self, n)
	for _, c in store[self].children do
		if store[c].chain[n] then
			return c
		end
	end
	return nil
end
function methods.FindFirstAncestorOfClass(self, c)
	local at = store[self].parent
	while at and store[at].class ~= c do
		at = store[at].parent
	end
	return at
end
function methods.FindFirstAncestorWhichIsA(self, c)
	local at = store[self].parent
	while at do
		if store[at].chain[c] then
			return at
		end
		at = store[at].parent
	end
	return nil
end
function methods.IsDescendantOf(self, a)
	local at = store[self].parent
	while at do
		if at == a then
			return true
		end
		at = store[at].parent
	end
	return false
end
function methods.Destroy(self)
	local d = store[self]
	if d.dead then
		return
	end
	if d.signals.Destroying then
		d.signals.Destroying:Fire()
	end
	for _, c in table.clone(d.children) do
		methods.Destroy(c)
	end
	self.Parent = nil
	d.dead = true
	d.signals, d.changed = {}, {}
end
function methods.Clone(self)
	local d = store[self]
	local o = Fake.new(d.class)
	for k, v in d.p do
		store[o].p[k] = v
	end
	store[o].geo, store[o].path = d.geo, d.path
	for _, c in d.children do
		methods.Clone(c).Parent = o
	end
	return o
end
function methods.GetActor(self)
	local at = self
	while at and store[at].class ~= "Actor" do
		at = store[at].parent
	end
	return at
end
function methods.BindToMessage(self, topic, fn)
	store[self].topics = store[self].topics or {}
	store[self].topics[topic] = fn
end
function methods.SendMessage(self, topic, ...)
	ltask.defer(Fake.wrap(store[self].topics[topic]), ...)
end
function methods.GetPropertyChangedSignal(self, k)
	local d = store[self]
	d.changed[k] = d.changed[k] or signal()
	return d.changed[k]
end
function methods.SetAttribute(self, k, v)
	store[self].attributes = store[self].attributes or {}
	store[self].attributes[k] = v
end
function methods.GetAttribute(self, k)
	return store[self].attributes and store[self].attributes[k]
end
function methods.Fire(self, ...)
	local s = store[self].signals.Event
	if s then
		s:Fire(...)
	end
end
--- The sun by the clock and the latitude, as on a day of equal length (x east, z south). Roblox's own formula differs a little.
function methods.GetSunDirection(self)
	local h, l = ((self.ClockTime or 14) - 12) / 12 * math.pi, math.rad(self.GeographicLatitude or 0)
	return roblox.Vector3.new(-math.sin(h), math.cos(l) * math.cos(h), math.sin(l) * math.cos(h))
end
function methods.CaptureFocus() end
function methods.ReleaseFocus() end
function methods.IsFocused()
	return false
end
function methods.Play(self)
	store[self].p.Playing = true
end
function methods.Stop(self)
	store[self].p.Playing = false
end
function methods.Pause(self)
	store[self].p.Playing = false
end
function methods.Emit() end
function methods.ClearAllChildren(self)
	for _, c in table.clone(store[self].children) do
		c:Destroy()
	end
end
function methods.PivotTo(self, cf)
	store[self].p.WorldPivot = cf
end
function methods.InvokeServer(self, ...)
	ltask.wait()
	return store[self].p.OnServerInvoke(Fake.player, ...)
end
function methods.FireServer(self, ...)
	local fn = store[self].p.OnServerEvent or store[self].p.OnServerInvoke
	if fn then
		fn("player", ...)
	end
end
function methods.SetControlPoints(self, list)
	store[self].p.points = list
end

-- ---- layout -----------------------------------------------------------------------------------------------------------------
local widths = serde.decode("json", fs.readFile("tests/ui/widths.json"))
local function textWidth(text, size, font)
	local bold = font and font.Weight.Value >= 600
	local w = if font and string.find(font.Family, "Mono") then widths.mono.w elseif bold then widths.bold.w else widths.text.w
	local sum = 0
	for _, c in utf8.codes(text) do
		sum += w[tostring(c)] or 0.56
	end
	return sum * size
end
-- Roblox's text size is the height of a line, not the size of an em
local function em(font, size)
	local f = if font and string.find(font.Family, "Mono") then widths.mono else widths.text
	return size / f.line
end
Fake.em = em
local function plain(node)
	local t = store[node].p.Text or ""
	if node.RichText then
		t = string.gsub(t, "<[^>]+>", "")
	end
	return t
end
local function wrap(text, size, font, limit)
	local lines, w = 0, 0
	local e = em(font, size)
	for _, para in string.split(text, "\n") do
		local x = 0
		lines += 1
		for word in string.gmatch(para, "%S+") do
			local k = textWidth(word, e, font)
			local sp = if x > 0 then textWidth(" ", e, font) else 0
			if x > 0 and x + sp + k > limit + 0.5 then
				lines += 1
				w = math.max(w, x)
				x = k
			else
				x += sp + k
			end
		end
		w = math.max(w, x)
	end
	return math.min(w, limit), lines
end
local function isGui(c)
	return store[c].chain.GuiObject
end
local function auto(node)
	local a = node.AutomaticSize
	local n = a and a.Name or "None"
	return n == "X" or n == "XY", n == "Y" or n == "XY"
end
local function padding(node)
	local p = methods.FindFirstChildOfClass(node, "UIPadding")
	if not p then
		return 0, 0, 0, 0
	end
	return p.PaddingLeft.Offset, p.PaddingTop.Offset, p.PaddingRight.Offset, p.PaddingBottom.Offset
end
local function round(x)
	return math.floor(x + 0.5)
end
local place
-- Lays out the children of a node inside a content box w by h. Returns how far they reach.
local function children(node, w, h, x0, y0, growX, growY)
	local d = store[node]
	local listing, grid
	local items = {}
	for i, c in d.children do
		local k = store[c].class
		if k == "UIListLayout" then
			listing = c
		elseif k == "UIGridLayout" then
			grid = c
		elseif isGui(c) and c.Visible then
			table.insert(items, { c, c.LayoutOrder, i })
		end
	end
	table.sort(items, function(a, b)
		return if a[2] ~= b[2] then a[2] < b[2] else a[3] < b[3]
	end)
	local mx, my = 0, 0
	if grid then
		local cs, cp = grid.CellSize, grid.CellPadding
		local cw, ch = cs.X.Scale * w + cs.X.Offset, cs.Y.Scale * h + cs.Y.Offset
		local px, py = cp.X.Scale * w + cp.X.Offset, cp.Y.Scale * h + cp.Y.Offset
		local per = math.max(1, math.floor((w + px + 0.5) / (cw + px)))
		for i, q in items do
			local cx, cy = (i - 1) % per, (i - 1) // per
			local X, Y = cx * (cw + px), cy * (ch + py)
			place(q[1], x0 + X, y0 + Y, cw, ch, cw, ch, true)
			mx, my = math.max(mx, X + cw), math.max(my, Y + ch)
		end
	elseif listing then
		local hor = listing.FillDirection.Name == "Horizontal"
		local gap = listing.Padding.Offset
		local rows, row, used = {}, {}, 0
		for _, q in items do
			local sw, sh = place(q[1], 0, 0, nil, nil, w, h, false, growX, growY)
			local along = if hor then sw else sh
			if listing.Wraps and #row > 0 and used + gap + along > (if hor then w else h) + 0.5 then
				table.insert(rows, row)
				row, used = {}, 0
			end
			table.insert(row, { q[1], sw, sh })
			used += along + (if #row > 1 then gap else 0)
		end
		table.insert(rows, row)
		local cross = 0
		local totalCross = 0
		for _, r in rows do
			local m = 0
			for _, q in ipairs(r) do
				m = math.max(m, if hor then q[3] else q[2])
			end
			r.m = m
			totalCross += m + gap
		end
		totalCross -= gap
		for _, r in rows do
			local along = -gap
			for _, q in ipairs(r) do
				along += (if hor then q[2] else q[3]) + gap
			end
			local ha, va = listing.HorizontalAlignment.Name, listing.VerticalAlignment.Name
			local at = if hor
				then (if growX then 0 elseif ha == "Right" then w - along elseif ha == "Center" then (w - along) / 2 else 0)
				else (if growY then 0 elseif va == "Bottom" then h - along elseif va == "Center" then (h - along) / 2 else 0)
			local boxCross = if #rows > 1 then r.m elseif hor then (if growY then r.m else h) else (if growX then r.m else w)
			for _, q in ipairs(r) do
				local X, Y
				if hor then
					X = at
					Y = cross + (if va == "Center" then (boxCross - q[3]) / 2 elseif va == "Bottom" then boxCross - q[3] else 0)
					at += q[2] + gap
				else
					Y = at
					X = cross + (if ha == "Center" then (boxCross - q[2]) / 2 elseif ha == "Right" then boxCross - q[2] else 0)
					at += q[3] + gap
				end
				place(q[1], x0 + X, y0 + Y, q[2], q[3], w, h, true)
				mx, my = math.max(mx, X + q[2]), math.max(my, Y + q[3])
			end
			cross += r.m + gap
		end
		_ = totalCross
	else
		for _, q in items do
			local c = q[1]
			local sw, sh = place(c, 0, 0, nil, nil, w, h, false, growX, growY)
			local p, a = c.Position, c.AnchorPoint
			local X, Y = p.X.Scale * w + p.X.Offset - a.X * sw, p.Y.Scale * h + p.Y.Offset - a.Y * sh
			place(c, x0 + X, y0 + Y, sw, sh, w, h, true)
			if p.X.Scale == 0 then
				mx = math.max(mx, X + sw)
			end
			if p.Y.Scale == 0 then
				my = math.max(my, Y + sh)
			end
		end
	end
	return mx, my
end
-- Sizes a node (and, when final, puts it at x, y). w and h are given once known.
function place(node, x, y, w, h, pw, ph, final, looseX, looseY)
	local d = store[node]
	local s = node.Size
	local ax, ay = auto(node)
	local l, t, r, b = padding(node)
	if not w then
		w = (if looseX and s.X.Scale > 0 then 0 else s.X.Scale * pw) + s.X.Offset
		h = (if looseY and s.Y.Scale > 0 then 0 else s.Y.Scale * ph) + s.Y.Offset
		if (ax or ay) and d.sized and d.sized[1] == w and d.sized[2] == h and d.sized[3] == pw and d.sized[4] == Fake.pass then
			return d.sized[5], d.sized[6]
		end
		local w0, h0 = w, h
		local cap = methods.FindFirstChildOfClass(node, "UISizeConstraint")
		if ax or ay then
			local cw, ch = 0, 0
			if d.chain.TextLabel or d.chain.TextButton or d.chain.TextBox then
				local limit = if not node.TextWrapped then math.huge elseif ax then (if cap then cap.MaxSize.X else math.huge) else w - l - r
				local tw, lines = wrap(plain(node), node.TextSize, node.FontFace, limit)
				cw, ch = tw, lines * node.TextSize * node.LineHeight
			end
			if not d.chain.ScrollingFrame then
				local kw, kh = children(node, math.max(0, w - l - r), math.max(0, h - t - b), 0, 0, ax, ay)
				cw, ch = math.max(cw, kw), math.max(ch, kh)
			end
			if ax then
				w = math.max(w, cw + l + r)
			end
			if ay then
				h = math.max(h, ch + t + b)
			end
		end
		if cap then
			w, h = math.min(w, cap.MaxSize.X), math.min(h, cap.MaxSize.Y)
		end
		d.sized = { w0, h0, pw, Fake.pass, w, h }
	end
	if final then
		local oldS, oldP = d.p.AbsoluteSize, d.p.AbsolutePosition
		d.p.AbsoluteSize, d.p.AbsolutePosition = V2.new(w, h), V2.new(x, y)
		if (not oldS or oldS ~= d.p.AbsoluteSize) and d.changed.AbsoluteSize then
			table.insert(Fake.fire, d.changed.AbsoluteSize)
		end
		_ = oldP
		if d.chain.ScrollingFrame then
			local bar = if node.VerticalScrollBarInset and node.VerticalScrollBarInset.Name ~= "None" then node.ScrollBarThickness else 0
			local cp = node.CanvasPosition
			local iw = w - l - r
			local _, my = children(node, iw, h - t - b, x + l - cp.X, y + t - cp.Y, false, true)
			if my + t + b > h and bar > 0 then
				_, my = children(node, iw - bar, h - t - b, x + l - cp.X, y + t - cp.Y, false, true)
			end
			d.p.canvas = my + t + b
		else
			children(node, math.max(0, w - l - r), math.max(0, h - t - b), x + l, y + t, false, false)
		end
	end
	return w, h
end
Fake.pass = 0
function Fake.layout()
	if not layoutDirty or Fake.laying then
		return
	end
	Fake.laying = true
	layoutDirty = false
	Fake.pass += 1
	Fake.fire = {}
	for _, g in store[Fake.playerGui].children do
		if store[g].class == "ScreenGui" then
			store[g].p.AbsoluteSize, store[g].p.AbsolutePosition = Fake.viewport, V2.zero
			children(g, Fake.viewport.X, Fake.viewport.Y, 0, 0, false, false)
		end
	end
	Fake.laying = false
	for _, s in Fake.fire do
		s:Fire()
	end
end

-- ---- services ---------------------------------------------------------------------------------------------------------------
local services = {}
local game_ = Fake.new("DataModel")
Fake.game = game_
local function service(name)
	if not services[name] then
		local s = Fake.new(name)
		store[s].p.Name = name
		services[name] = s
		s.Parent = game_
	end
	return services[name]
end
Fake.service = service
function methods.GetService(_, name)
	return service(name)
end
-- methods that belong to one service only
local special = {}
local index = meta.__index
meta.__index = function(self, k)
	local d = store[self]
	local s = d and special[d.class]
	if s and s[k] ~= nil then
		return s[k]
	end
	return index(self, k)
end
local content = {}
content.__index = content
special.AssetService = {
	CreateEditableImage = function(_, o)
		local W, H = o.Size.X, o.Size.Y
		if W > 1024 or H > 1024 then
			error("EditableImage too large", 2)
		end
		local img = Fake.new("EditableImage")
		store[img].p.Size = o.Size
		Fake.images[img] = true
		return img
	end,
	CreateEditableMesh = function()
		local em = Fake.new("EditableMesh")
		store[em].geo = { v = {}, n = {}, c = {}, u = {}, f = {}, fn = {}, fc = {}, fu = {} }
		return em
	end,
	CreateDataModelContentAsync = function(_, c)
		return roblox.Enum.CreateContentResult.Success, c
	end,
	CreateMeshPartAsync = function(_, content)
		local part = Fake.new("MeshPart")
		local geo = content.Object and store[content.Object].geo
		if geo then
			local V = geo.v
			assert(#geo.f // 3 <= 20000, `a mesh has {#geo.f // 3} triangles; Roblox allows 20,000`)
			local a, b = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
			for i = 1, #V, 3 do
				for k = 1, 3 do
					local q = V[i + k - 1]
					a[k], b[k] = math.min(a[k], q), math.max(b[k], q)
				end
			end
			local size = roblox.Vector3.new(b[1] - a[1], b[2] - a[2], b[3] - a[3])
			assert(math.max(size.X, size.Y, size.Z) <= 2048, `a mesh is {size} studs; Roblox allows 2048`)
			store[part].p.Size, store[part].p.MeshSize, store[part].geo = size, size, geo
			for k = 1, 3 do
				assert(math.abs(a[k] + b[k]) < 0.1, "the mesh is not centred on its own middle")
			end
		end
		return part
	end,
	CreateSurfaceAppearanceAsync = function()
		return Fake.new("SurfaceAppearance")
	end,
}
special.Beam = {
	SetTextureOffset = function(self, v)
		store[self].offset = v
	end,
}
special.WireframeHandleAdornment = {
	Clear = function(self)
		store[self].paths = {}
	end,
	AddPath = function(self, points, loop)
		assert(#points > 1, "a path needs two points")
		local d = store[self]
		d.paths = d.paths or {}
		table.insert(d.paths, table.clone(points))
	end,
}
special.EditableImage = {
	WritePixelsBuffer = function(self, at, size, b)
		assert(buffer.len(b) == size.X * size.Y * 4, "the buffer does not match the size")
		_ = at
		store[self].p.pixels = buffer.create(buffer.len(b))
		buffer.copy(store[self].p.pixels, 0, b)
	end,
}
local function add(key, parts)
	return function(self, value)
		local list = store[self].geo[key]
		local k = #list
		for i, p in parts do
			local q = value[p]
			if q ~= q or math.abs(q) == math.huge then
				error(`{key} is not a number`, 2)
			end
			list[k + i] = q
		end
		return k // #parts + 1
	end
end
local function face(key)
	return function(self, f, ids)
		assert(ids[1] and ids[2] and ids[3], "a face needs three corners")
		local list = store[self].geo[key]
		list[f * 3 - 2], list[f * 3 - 1], list[f * 3] = ids[1], ids[2], ids[3]
	end
end
special.EditableMesh = {
	AddVertex = add("v", { "X", "Y", "Z" }),
	AddNormal = add("n", { "X", "Y", "Z" }),
	AddColor = add("c", { "R", "G", "B" }),
	AddUV = add("u", { "X", "Y" }),
	AddTriangle = function(self, a, b, c)
		assert(a and b and c, "a triangle needs three points")
		local list = store[self].geo.f
		local k = #list
		list[k + 1], list[k + 2], list[k + 3] = a, b, c
		return k // 3 + 1
	end,
	SetFaceNormals = face("fn"),
	SetFaceColors = face("fc"),
	SetFaceUVs = face("fu"),
}
special.EncodingService = {
	DecompressBuffer = function(_, b)
		return buffer.fromstring(serde.decompress("zstd", buffer.tostring(b)))
	end,
	Base64Decode = function(_, b)
		return b
	end,
}
special.HttpService = {
	JSONDecode = function(_, s)
		return serde.decode("json", s)
	end,
	JSONEncode = function(_, t)
		return serde.encode("json", t)
	end,
}
special.GuiService = {
	GetGuiInset = function()
		return V2.new(0, 58), V2.zero
	end,
	IsTenFootInterface = function()
		return false
	end,
}
store[service("GuiService")].p.TopbarInset = roblox.Rect.new(110, 0, 1350, 58)
store[service("GuiService")].p.ReducedMotionEnabled = false
Fake.keys = {}
special.UserInputService = {
	GetMouseLocation = function()
		return V2.new(700, 400)
	end,
	IsKeyDown = function(_, k)
		return Fake.keys[k] == true
	end,
	GetFocusedTextBox = function()
		return nil
	end,
	GetGamepadState = function()
		return {}
	end,
	GetConnectedGamepads = function()
		return {}
	end,
	GetLastInputType = function()
		return roblox.Enum.UserInputType.Keyboard
	end,
}
store[service("UserInputService")].p.MouseEnabled = true
store[service("UserInputService")].p.TouchEnabled = false
store[service("UserInputService")].p.KeyboardEnabled = true
store[service("UserInputService")].p.GamepadEnabled = false
--- A phone: fingers, no mouse and no keys. Call it before start.
function Fake.touch()
	local p = store[service("UserInputService")].p
	p.MouseEnabled, p.TouchEnabled, p.KeyboardEnabled = false, true, false
end
special.TweenService = {
	Create = function(_, o, _, props)
		return {
			Play = function()
				for k, v in props do
					if not store[o].dead then
						o[k] = v
					end
				end
			end,
			Cancel = function() end,
			Completed = signal(),
		}
	end,
}
local steps = {}
special.RunService = {
	BindToRenderStep = function(_, name, order, fn)
		steps[name] = { order, fn }
	end,
	UnbindFromRenderStep = function(_, name)
		steps[name] = nil
	end,
	IsStudio = function()
		return true
	end,
	IsClient = function()
		return true
	end,
	IsServer = function()
		return true
	end,
}
special.StarterGui = { SetCoreGuiEnabled = function() end, SetCore = function() end }
special.ReplicatedFirst = { RemoveDefaultLoadingScreen = function() end }
special.ContextActionService = { BindAction = function() end, BindActionAtPriority = function() end, UnbindAction = function() end }
special.Camera = {
	ViewportPointToRay = function(self, x, y)
		local cf, s = self.CFrame, Fake.viewport
		local k = math.tan(math.rad(self.FieldOfView / 2))
		local d = (cf.LookVector + cf.RightVector * ((x / s.X * 2 - 1) * k * s.X / s.Y) + cf.UpVector * ((1 - y / s.Y * 2) * k)).Unit
		return { Origin = cf.Position, Direction = d }
	end,
	WorldToViewportPoint = function(self, p)
		local q = self.CFrame:PointToObjectSpace(p)
		local k = math.tan(math.rad(self.FieldOfView / 2))
		local s = Fake.viewport
		return roblox.Vector3.new((q.X / -q.Z / k / (s.X / s.Y) + 1) / 2 * s.X, (1 - q.Y / -q.Z / k) / 2 * s.Y, -q.Z), q.Z < 0
	end,
}
local world = service("Workspace")
special.Workspace = {
	BulkMoveTo = function(_, parts, frames)
		assert(#parts == #frames, "BulkMoveTo needs as many frames as parts")
		for i, p in parts do
			store[p].p.CFrame = frames[i]
		end
	end,
	Raycast = function()
		return nil
	end,
}
local camera = Fake.new("Camera")
store[camera].p.CFrame, store[camera].p.ViewportSize, store[camera].p.FieldOfView, store[camera].p.CameraType = roblox.CFrame.new(), Fake.viewport, 70, roblox.Enum.CameraType.Custom
store[world].p.CurrentCamera = camera
camera.Parent = world
-- Roblox's own water is drawn as plain blocks here
local terrain
special.Terrain = {
	FillBlock = function(_, cf, size, material)
		local p = Fake.new("Part")
		p.Size, p.CFrame, p.Anchored = size, cf, true
		p.Color, p.Reflectance, p.CastShadow, p.Material = roblox.Color3.fromRGB(38, 74, 84), 0.4, false, material
		p.Parent = store[world].p.Terrain
	end,
	Clear = function()
		-- only what was filled in; the clouds are kept, as in Roblox
		for _, c in table.clone(store[store[world].p.Terrain].children) do
			if store[c].class == "Part" then
				c:Destroy()
			end
		end
	end,
}
store[world].p.Terrain = Fake.new("Terrain")
store[world].p.Terrain.Parent = world
Fake.camera = camera
--- Another screen size; call it before the app starts.
function Fake.setViewport(x, y)
	Fake.viewport = V2.new(x, y)
	store[camera].p.ViewportSize = Fake.viewport
	layoutDirty = true
	if store[camera].changed.ViewportSize then
		store[camera].changed.ViewportSize:Fire()
	end
end
local players = service("Players")
Fake.player = Fake.new("Player")
store[Fake.player].p.UserId = 1
store[players].p.LocalPlayer = Fake.player
Fake.player.Parent = players
Fake.playerGui = Fake.new("PlayerGui")
Fake.playerGui.Parent = Fake.player
special.Players = {
	GetPlayers = function()
		return { Fake.player }
	end,
}
local kept = {}
special.DataStoreService = {
	GetDataStore = function()
		return {
			GetAsync = function(_, k)
				return kept[k]
			end,
			UpdateAsync = function(_, k, fn)
				kept[k] = fn(kept[k])
				return kept[k]
			end,
			SetAsync = function(_, k, v)
				kept[k] = v
			end,
		}
	end,
}

-- ---- scripts ----------------------------------------------------------------------------------------------------------------
local env
local loaded = {}
local function wrapTask(fn)
	-- errors in a thread are recorded instead of ending the whole run
	return function(...)
		local r = table.pack(xpcall(fn, function(e)
			return `{e}\n{debug.traceback()}`
		end, ...))
		if not r[1] then
			table.insert(Fake.warnings, "ERROR " .. tostring(r[2]))
			print("ERROR", r[2])
		end
	end
end
local function run(path, script)
	local fn = luau.load(fs.readFile(path), { debugName = path, environment = setmetatable({ script = script }, { __index = env }), injectGlobals = false, codegenEnabled = true })
	return fn
end
Fake.wrap = wrapTask
function Fake.launch(path, node)
	ltask.defer(wrapTask(function()
		run(path, node)()
	end))
end
-- The engine is loaded by lune itself, because code with a changed environment runs about ten times slower.
local native = {}
for _, dir in { "engine", "data" } do
	for _, f in fs.readDir(`src/shared/{dir}`) do
		local name = string.match(f, "^(.+)%.luau$")
		if name and name ~= "Circuits" then
			local text = fs.readFile(`src/shared/{dir}/{f}`)
			text = string.gsub(text, "require%(script%.Parent%.Parent%.(%w+)%.(%w+)%)", 'require("../%1/%2")')
			text = string.gsub(text, "require%(script%.Parent%.(%w+)%)", 'require("./%1")')
			local at = `build/ui/lua/{dir}`
			if not fs.isDir(at) then
				fs.writeDir(at)
			end
			if not fs.isFile(`{at}/{f}`) or fs.readFile(`{at}/{f}`) ~= text then
				fs.writeFile(`{at}/{f}`, text)
			end
			native[`src/shared/{dir}/{f}`] = function()
				return require(`../../build/ui/lua/{dir}/{name}`)
			end
		end
	end
end
env = {
	game = game_,
	workspace = world,
	Instance = {
		new = function(class, parent)
			local o = Fake.new(class)
			if parent then
				o.Parent = parent
			end
			return o
		end,
	},
	Content = {
		none = { kind = "none" },
		fromObject = function(o)
			return { Object = o }
		end,
		fromUri = function(u)
			return { Uri = u }
		end,
	},
	Path2DControlPoint = {
		new = function(p)
			return { Position = p }
		end,
	},
	require = function(m)
		if loaded[m] == nil then
			local path = store[m].path
			loaded[m] = if native[path] then native[path]() else run(path, m)()
		end
		return loaded[m]
	end,
	print = function(...)
		print(...)
		if string.find(tostring((...)), "AERO ready") then
			Fake.ready = true
		end
	end,
	warn = function(...)
		local t = {}
		for i, v in { ... } do
			t[i] = tostring(v)
		end
		local s = table.concat(t, " ")
		table.insert(Fake.warnings, s)
		print("WARN", s)
	end,
	task = {
		spawn = function(f, ...)
			return ltask.spawn(if type(f) == "function" then wrapTask(f) else f, ...)
		end,
		defer = function(f, ...)
			return ltask.defer(if type(f) == "function" then wrapTask(f) else f, ...)
		end,
		delay = function(t, f, ...)
			return ltask.delay(t, wrapTask(f), ...)
		end,
		wait = ltask.wait,
		cancel = function(t)
			pcall(ltask.cancel, t)
		end,
		synchronize = function() end,
		desynchronize = function() end,
	},
	RaycastParams = {
		new = function()
			return {}
		end,
	},
	TweenInfo = {
		new = function(...)
			return { ... }
		end,
	},
	Random = Random,
	typeof = function(v)
		return typeof(v)
	end,
}
for k, v in roblox do
	if env[k] == nil and k ~= "Instance" then
		env[k] = v
	end
end
env.Random = {
	new = function(seed)
		-- a small generator; Roblox's own gives other numbers for the same seed
		local x = (seed or 1) * 2654435761 % 4294967296
		local r = {}
		function r:NextNumber(a, b)
			x = (x * 1664525 + 1013904223) % 4294967296
			local v = x / 4294967296
			return if a then a + (b - a) * v else v
		end
		function r:NextInteger(a, b)
			return a + math.floor(r:NextNumber() * (b - a + 1))
		end
		return r
	end,
}
env.Vector3, env.Vector2 = roblox.Vector3, roblox.Vector2
-- named one by one: getfenv would switch off Luau's optimisations for the whole run
for k, v in {
	math = math,
	table = table,
	string = string,
	bit32 = bit32,
	buffer = buffer,
	coroutine = coroutine,
	os = os,
	debug = debug,
	utf8 = utf8,
	pcall = pcall,
	xpcall = xpcall,
	assert = assert,
	error = error,
	type = type,
	tostring = tostring,
	tonumber = tonumber,
	setmetatable = setmetatable,
	getmetatable = getmetatable,
	ipairs = ipairs,
	pairs = pairs,
	next = next,
	select = select,
	rawget = rawget,
	rawset = rawset,
	rawequal = rawequal,
	unpack = unpack,
} :: any do
	env[k] = v
end
env.table = table.clone(table)
Fake.env = env

local function tree(path, name, parent)
	local node
	if fs.isDir(path) then
		local main
		for _, m in { "init.luau", "init.client.luau", "init.server.luau" } do
			if fs.isFile(`{path}/{m}`) then
				main = m
			end
		end
		-- an Actor and other classes are named in init.meta.json, like Rojo does
		local class = fs.isFile(`{path}/init.meta.json`) and serde.decode("json", fs.readFile(`{path}/init.meta.json`)).className
		node = Fake.new(if main then "ModuleScript" else class or "Folder")
		if main then
			store[node].path = `{path}/{main}`
		end
		for _, f in fs.readDir(path) do
			if string.find(f, "%.client%.luau$") then
				local s = tree(`{path}/{f}`, string.gsub(f, "%.client%.luau$", ""), node)
				store[s].class, store[s].p.Enabled = "LocalScript", false
			elseif not string.find(f, "^init%.") and not string.find(f, "^%.") and not string.find(f, "%.meta%.json$") then
				tree(`{path}/{f}`, string.gsub(f, "%.luau$", ""), node)
			end
		end
	else
		node = Fake.new("ModuleScript")
		store[node].path = path
	end
	store[node].p.Name = name
	node.Parent = parent
	return node
end
--- Loads the project and starts the client. options.cars = false leaves the real models out, which is much faster.
function Fake.start(options)
	options = options or {}
	tree("src/shared", "Aero", service("ReplicatedStorage"))
	-- saves: kept in memory, as text, like the server does
	Fake.saves = options.saves or {}
	local load, save = Fake.new("RemoteFunction"), Fake.new("RemoteEvent")
	store[load].p.Name, store[save].p.Name = "AeroLoad", "AeroSave"
	store[load].p.OnServerInvoke = function(_, name)
		return true, Fake.saves[name]
	end
	store[save].p.OnServerEvent = function(_, name, text)
		Fake.saves[name] = text
	end
	load.Parent, save.Parent = service("ReplicatedStorage"), service("ReplicatedStorage")
	local remote = Fake.new("RemoteFunction")
	store[remote].p.Name = "AeroFetch"
	store[remote].p.OnServerInvoke = function(_, names)
		local out = {}
		for _, name in names do
			local parts, i = {}, 1
			while true do
				local p = if i == 1 then `src/assets/{name}.txt` else `src/assets/{name}~{i}.txt`
				if not fs.isFile(p) then
					break
				end
				table.insert(parts, fs.readFile(p))
				i += 1
			end
			if #parts > 0 then
				local all = table.concat(parts)
				local cut = string.find(all, "\n", 1, true) :: number
				local head = serde.decode("json", string.sub(all, 1, cut - 1))
				if options.cars == false and not string.find(name, "^skin_") and not string.find(name, "^land_") then
					if head.m then
						head.m = {}
					else
						head.w, head.h = 1, 1
					end
				end
				out[name] = { head = head, packed = Fake.base64(string.sub(all, cut + 1)) }
			end
		end
		return out
	end
	remote.Parent = service("ReplicatedStorage")
	for name, o in options.remotes or {} do
		local r = Fake.new(o[1])
		store[r].p.Name = name
		store[r].p.OnServerInvoke = o[2]
		r.Parent = service("ReplicatedStorage")
	end
	local client = tree("src/client", "AeroClient", service("StarterPlayer"))
	Fake.client = client
	-- time
	local last = os.clock()
	ltask.spawn(function()
		while not Fake.stopped do
			ltask.wait(1 / 60)
			local now = os.clock()
			local dt = now - last
			last = now
			-- a test may ask for several frames of a fixed length in place of real time
			if Fake.batch then
				dt = 1 / 60
				for _ = 2, Fake.batch do
					for _, q in steps do
						wrapTask(q[2])(dt)
					end
				end
			end
			local list = {}
			for _, q in steps do
				table.insert(list, q)
			end
			table.sort(list, function(a, b)
				return a[1] < b[1]
			end)
			for _, q in list do
				wrapTask(q[2])(dt)
			end
			local r = service("RunService")
			r.PreRender:Fire(dt)
			r.RenderStepped:Fire(dt)
			r.Heartbeat:Fire(dt)
			Fake.layout()
		end
	end)
	if not options.only then
		ltask.spawn(wrapTask(run(store[client].path, client)))
	end
end
local B64 = {}
for i, c in { string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", 1, -1) } do
	B64[c] = i - 1
end
function Fake.base64(s)
	local b = buffer.fromstring(s)
	local len = #s
	while len > 0 and B64[buffer.readu8(b, len - 1)] == nil do
		len -= 1
	end
	local out = buffer.create(len * 3 // 4)
	local o = 0
	for i = 0, len - 1, 4 do
		local v = 0
		for j = 0, 3 do
			v = v * 64 + (if i + j < len then B64[buffer.readu8(b, i + j)] else 0)
		end
		for j = 0, 2 do
			if o < buffer.len(out) then
				buffer.writeu8(out, o, v // 256 ^ (2 - j) % 256)
				o += 1
			end
		end
	end
	return out
end
function Fake.module(name)
	local at = Fake.client
	for _, p in string.split(name, ".") do
		at = methods.FindFirstChild(at, p)
	end
	return env.require(at)
end
--- A module under src/shared, such as "engine.Drive".
function Fake.shared(name)
	local at = methods.FindFirstChild(service("ReplicatedStorage"), "Aero")
	for _, p in string.split(name, ".") do
		at = methods.FindFirstChild(at, p)
	end
	return env.require(at)
end
Fake.wait = ltask.wait

--- Waits until fn returns something true, or fails after a number of seconds.
function Fake.until_(fn, seconds, what)
	local t = os.clock()
	while os.clock() - t < seconds do
		local r = fn()
		if r then
			return r
		end
		ltask.wait(0.02)
	end
	error(`waited {seconds} s for {what}`, 2)
end
--- Every visible object with this text.
function Fake.find(text, class)
	Fake.layout()
	local out = {}
	local function walk(o)
		for _, c in store[o].children do
			if store[c].class == "ScreenGui" or (isGui(c) and c.Visible) then
				if store[c].p.Text == text and (not class or store[c].class == class) then
					table.insert(out, c)
				end
				walk(c)
			end
		end
	end
	walk(Fake.playerGui)
	return out
end
--- Words and buttons that stick out sideways from the panel that cuts them off, or from the screen.
function Fake.outside()
	Fake.layout()
	local out = {}
	local function walk(o, x0, x1, y0, y1)
		for _, c in store[o].children do
			local d = store[c]
			if d.class == "ScreenGui" then
				walk(c, x0, x1, y0, y1)
			elseif isGui(c) and c.Visible and d.p.AbsoluteSize then
				local top, low = d.p.AbsolutePosition.Y, d.p.AbsolutePosition.Y + d.p.AbsoluteSize.Y
				local a, b = d.p.AbsolutePosition.X, d.p.AbsolutePosition.X + d.p.AbsoluteSize.X
				local text = d.p.Text
				if text and text ~= "" and d.class ~= "TextBox" then
					-- where the words themselves are; a cut or wrapped text stays inside its box
					local w = textWidth(plain(c), em(c.FontFace, c.TextSize), c.FontFace)
					if (c.TextWrapped or c.TextTruncate == roblox.Enum.TextTruncate.AtEnd) and w > b - a then
						w = b - a
					end
					local at = if c.TextXAlignment == roblox.Enum.TextXAlignment.Left then a elseif c.TextXAlignment == roblox.Enum.TextXAlignment.Right then b - w else (a + b - w) / 2
					a, b = at, at + w
				end
				if text and text ~= "" and d.p.AbsoluteSize.X > 0 and (d.p.TextTransparency or 0) < 1 and (a < x0 - 2 or b > x1 + 2) and b > x0 and a < x1 then
					table.insert(out, string.format("%q %d..%d in %d..%d", text, a, b, x0, x1))
				end
				-- cut through its middle by a frame that does not scroll
				if text and text ~= "" and d.p.AbsoluteSize.X > 1 and low - top < c.TextSize * 0.6 and b > x0 and a < x1 then
					table.insert(out, string.format("%q has no height", text))
				end
				if text and text ~= "" and low > top and math.abs((top + low) / 2 - math.clamp((top + low) / 2, y0, y1)) > 1 and low > y0 and top < y1 and (d.p.TextTransparency or 0) < 1 then
					table.insert(out, string.format("%q is cut at the top or bottom, %d..%d in %d..%d", text, top, low, y0, y1))
				end
				local l, r, t, q = x0, x1, y0, y1
				if d.class == "ScrollingFrame" and c.ScrollingDirection == roblox.Enum.ScrollingDirection.X then
					t, q = math.max(t, top), math.min(q, low)
				elseif d.class == "ScrollingFrame" then
					t, q = -1e9, 1e9
				elseif c.ClipsDescendants then
					t, q = math.max(t, top), math.min(q, low)
				end
				if d.class == "ScrollingFrame" and c.ScrollingEnabled ~= false and c.CanvasSize.X.Scale * d.p.AbsoluteSize.X + c.CanvasSize.X.Offset > d.p.AbsoluteSize.X + 1 then
					l, r = -1e9, 1e9 -- can be moved sideways
				elseif c.ClipsDescendants or d.class == "ScrollingFrame" then
					l, r = math.max(l, a), math.min(r, b)
				end
				walk(c, l, r, t, q)
			end
		end
	end
	walk(Fake.playerGui, 0, Fake.viewport.X / Fake.k, 0, Fake.viewport.Y / Fake.k) -- positions are kept in the units of the interface
	return out
end
--- Presses a button by its text.
function Fake.press(text, i)
	local list = {}
	for _, o in Fake.find(text) do
		local at = o
		while at and store[at].class ~= "TextButton" do
			at = store[at].parent
		end
		if at and not table.find(list, at) then
			table.insert(list, at)
		end
	end
	local b = list[i or 1]
	if not b then
		error(`no button "{text}" on screen`, 2)
	end
	b.Activated:Fire({}, 1)
	ltask.wait(0.05)
	return b
end
function Fake.key(name)
	service("UserInputService").InputBegan:Fire({ KeyCode = roblox.Enum.KeyCode[name], UserInputType = roblox.Enum.UserInputType.Keyboard, Position = roblox.Vector3.zero }, false)
	ltask.wait(0.05)
end

-- ---- picture ----------------------------------------------------------------------------------------------------------------
local ENC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function encode(b)
	local len = buffer.len(b)
	local out = table.create(len // 3 + 1)
	for i = 0, len - 1, 3 do
		local v, m = 0, 0
		for j = 0, 2 do
			v = v * 256
			if i + j < len then
				v += buffer.readu8(b, i + j)
				m += 1
			end
		end
		local s = ""
		for j = 3, 0, -1 do
			local q = v // 64 ^ j % 64
			s ..= if 3 - j <= m then string.sub(ENC, q + 1, q + 1) else "="
		end
		table.insert(out, s)
	end
	return table.concat(out)
end
--- Writes the current screen as a web page.
function Fake.html(path, background)
	Fake.layout()
	local out = {}
	local pics = {}
	local function css(c, t)
		return string.format("rgba(%d,%d,%d,%.3f)", c.R * 255, c.G * 255, c.B * 255, 1 - (t or 0))
	end
	local function draw(o, ox, oy)
		local list = {}
		for i, c in store[o].children do
			if isGui(c) and c.Visible and store[c].p.AbsoluteSize then
				table.insert(list, { c, c.ZIndex, i })
			end
		end
		table.sort(list, function(a, b)
			return if a[2] ~= b[2] then a[2] < b[2] else a[3] < b[3]
		end)
		for _, q in list do
			local c = q[1]
			local d = store[c]
			local s, p = d.p.AbsoluteSize, d.p.AbsolutePosition
			local st = string.format("left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;", p.X - ox, p.Y - oy, s.X, s.Y)
			local grad = methods.FindFirstChildOfClass(c, "UIGradient")
			if c.BackgroundTransparency < 1 then
				if grad then
					local k = grad.Color.Keypoints
					local list = {}
					for i, q in k do
						list[i] = string.format("%s %.1f%%", css(q.Value), q.Time * 100)
					end
					st ..= string.format("background:linear-gradient(%ddeg,%s);", 90 + (grad.Rotation or 0), table.concat(list, ","))
				else
					st ..= `background:{css(c.BackgroundColor3, c.BackgroundTransparency)};`
				end
			end
			local line = methods.FindFirstChildOfClass(c, "UIStroke")
			if line and line.Enabled ~= false then
				st ..= string.format("box-shadow:0 0 0 %.1fpx %s;", line.Thickness, css(line.Color, line.Transparency))
			end
			local round_ = methods.FindFirstChildOfClass(c, "UICorner")
			if round_ then
				local r = round_.CornerRadius
				st ..= string.format("border-radius:%.1fpx;", r.Offset + r.Scale * math.min(s.X, s.Y))
			end
			if c.Rotation and c.Rotation ~= 0 then
				st ..= string.format("transform:rotate(%.1fdeg);", c.Rotation)
			end
			if c.ClipsDescendants or d.chain.ScrollingFrame then
				st ..= "overflow:hidden;"
			end
			table.insert(out, `<div style="{st}">`)
			local img = d.p.ImageContent
			if type(img) == "table" and img.Object and store[img.Object].p.pixels then
				local e = store[img.Object].p
				table.insert(pics, encode(e.pixels))
				table.insert(out, `<canvas width={e.Size.X} height={e.Size.Y} data-i={#pics - 1} style="left:0;top:0;width:{s.X}px;height:{s.Y}px"></canvas>`)
			end
			local text = d.p.Text
			if (not text or text == "") and d.class == "TextBox" then
				text = d.p.PlaceholderText
			end
			if text and text ~= "" and (d.chain.TextLabel or d.chain.TextButton or d.chain.TextBox) and c.TextTransparency < 1 then
				local l, t, r, b = padding(c)
				local e = em(c.FontFace, c.TextSize)
				local fam = if string.find(c.FontFace.Family, "Mono") then "M" else "T"
				if not c.RichText then
					text = string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;")
				else
					text = string.gsub(text, "<font color=\"([^\"]+)\">", "<span style='color:%1'>")
					text = string.gsub(text, "</font>", "</span>")
				end
				table.insert(
					out,
					string.format(
						'<p style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;font:%d %.2fpx/%.2fpx %s;color:%s;justify-content:%s;align-items:%s;text-align:%s;white-space:%s;%s"><span>%s</span></p>',
						l,
						t,
						s.X - l - r + 0.6,
						s.Y - t - b,
						if c.FontFace.Weight.Value >= 600 then 700 else 400,
						e,
						c.TextSize * c.LineHeight,
						fam,
						css(c.TextColor3, c.TextTransparency),
						if c.TextXAlignment.Name == "Left" then "flex-start" elseif c.TextXAlignment.Name == "Right" then (if c.TextTruncate.Name ~= "None" then "safe flex-end" else "flex-end") else "center",
						if c.TextYAlignment.Name == "Top" then "flex-start" elseif c.TextYAlignment.Name == "Bottom" then "flex-end" else "center",
						string.lower(c.TextXAlignment.Name),
						if c.TextWrapped then "pre-wrap" else "pre",
						if c.TextTruncate.Name ~= "None" then "overflow:hidden;" else "",
						text
					)
				)
			end
			draw(c, p.X, p.Y)
			table.insert(out, "</div>")
		end
	end
	for _, g in store[Fake.playerGui].children do
		if store[g].class == "ScreenGui" and g.Enabled ~= false then
			draw(g, 0, 0)
		end
	end
	local D = "file:///Applications/RobloxStudio.app/Contents/Resources/content/fonts/"
	fs.writeFile(
		path,
		`<!doctype html><meta charset=utf8><style>@font-face\{font-family:T;src:url({D}TitilliumWeb-Regular.ttf)}@font-face\{font-family:T;font-weight:700;src:url({D}TitilliumWeb-Bold.ttf)}@font-face\{font-family:M;src:url({D}RobotoMono-Regular.ttf)}body\{margin:0;background:{background or "#16181b"};overflow:hidden;zoom:{Fake.k}}div,canvas,p\{position:absolute;margin:0;box-sizing:border-box}p\{display:flex;pointer-events:none}</style>`
			.. table.concat(out)
			.. `<script>const P={serde.encode("json", pics)};document.querySelectorAll('canvas').forEach(c=>\{const s=atob(P[+c.dataset.i]),a=new Uint8ClampedArray(s.length);for(let i=0;i<s.length;i++)a[i]=s.charCodeAt(i);c.getContext('2d').putImageData(new ImageData(a,c.width,c.height),0,0)})</script>`
	)
end

--- Writes everything in the 3D world for tests/ui/scene.html: one text file with the parts and one with the numbers.
function Fake.scene(name)
	local meshes, count, images, icount = {}, 0, {}, 0
	local parts, chunks, at = {}, {}, 0
	local info, pics = {}, {}
	local function push(b)
		table.insert(chunks, buffer.tostring(b))
		at += buffer.len(b)
	end
	local tris = 0
	local function picture(t)
		if type(t) == "table" and t.Object and store[t.Object].p.pixels then
			if not images[t.Object] then
				images[t.Object] = icount
				icount += 1
				local e = store[t.Object].p
				table.insert(pics, { at, e.Size.X, e.Size.Y })
				push(e.pixels)
			end
			return images[t.Object]
		end
		return -1
	end
	local ribbons, boards, marks = {}, {}, {}
	local function walk(o)
		for _, c in store[o].children do
			local d = store[c]
			if d.class == "Beam" and c.Enabled ~= false and c.Attachment0 and c.Attachment1 then
				local base = c.Attachment0.Parent.CFrame
				local a, b = base * c.Attachment0.CFrame, base * c.Attachment1.CFrame
				local p0, p3 = a.Position, b.Position
				local p1, p2 = p0 + a.XVector * c.CurveSize0, p3 - b.XVector * c.CurveSize1
				local col, tr = {}, {}
				for _, k in c.Color.Keypoints do
					table.insert(col, { k.Time, k.Value.R, k.Value.G, k.Value.B })
				end
				for _, k in c.Transparency.Keypoints do
					table.insert(tr, { k.Time, k.Value })
				end
				table.insert(ribbons, {
					p = { p0.X, p0.Y, p0.Z, p1.X, p1.Y, p1.Z, p2.X, p2.Y, p2.Z, p3.X, p3.Y, p3.Z },
					w = c.Width0,
					n = c.Segments,
					z = c.ZOffset,
					l = c.TextureLength,
					o = d.offset or 0,
					x = picture(d.p.TextureContent),
					c = col,
					t = tr,
				})
			elseif d.chain.HandleAdornment and c.Visible and c.Adornee then
				local list
				for _, path in d.paths or {} do
					local flat = {}
					for _, q in path do
						table.insert(flat, q.X)
						table.insert(flat, q.Y)
						table.insert(flat, q.Z)
					end
					list = list or {}
					table.insert(list, flat)
				end
				table.insert(marks, {
					k = d.class,
					f = { (c.Adornee.CFrame * c.CFrame):GetComponents() },
					r = d.p.Radius or d.defaults.Radius,
					i = d.p.InnerRadius or d.defaults.InnerRadius,
					h = d.p.Height or d.defaults.Height,
					c = { c.Color3.R, c.Color3.G, c.Color3.B },
					t = c.Transparency,
					z = c.ZIndex,
					top = c.AlwaysOnTop,
					paths = list,
				})
			elseif d.class == "SurfaceGui" then
				for _, im in d.children do
					if store[im].class == "ImageLabel" then
						local host = store[c].parent or o
						table.insert(boards, {
							f = { host.CFrame:GetComponents() },
							s = { host.Size.X, host.Size.Y, host.Size.Z },
							face = c.Face.Name,
							x = picture(im.ImageContent),
							flip = im.ImageRectSize.X < 0,
						})
					end
				end
			end
			if d.chain.BasePart and d.class ~= "Terrain" and c.Transparency < 1 then
				local geo, m = d.geo, -1
				if geo then
					if not meshes[geo] then
						meshes[geo] = count
						count += 1
						local n = #geo.f
						local b = buffer.create(n * 11 * 4)
						for i = 1, n do
							local v, nn, cc, uu = geo.f[i], geo.fn[i], geo.fc[i], geo.fu[i]
							local k = (i - 1) * 44
							for q = 0, 2 do
								buffer.writef32(b, k + q * 4, geo.v[v * 3 - 2 + q])
								buffer.writef32(b, k + 12 + q * 4, nn and geo.n[nn * 3 - 2 + q] or 0)
								buffer.writef32(b, k + 24 + q * 4, cc and geo.c[cc * 3 - 2 + q] or 1)
							end
							buffer.writef32(b, k + 36, uu and geo.u[uu * 2 - 1] or 0)
							buffer.writef32(b, k + 40, uu and geo.u[uu * 2] or 0)
						end
						table.insert(info, { at, n })
						push(b)
					end
					m = meshes[geo]
					tris += #geo.f // 3
				else
					tris += 12
				end
				local cf, s = c.CFrame, c.Size
				local tex = picture(d.p.TextureContent)
				local ms = d.p.MeshSize
				table.insert(parts, {
					m = m,
					f = { cf:GetComponents() },
					s = if ms then { s.X / math.max(ms.X, 1e-6), s.Y / math.max(ms.Y, 1e-6), s.Z / math.max(ms.Z, 1e-6) } else { s.X, s.Y, s.Z },
					c = { c.Color.R, c.Color.G, c.Color.B },
					t = c.Transparency,
					r = c.Reflectance,
					k = c.Material.Name,
					x = tex,
					d = c.DoubleSided == true,
					h = c.CastShadow ~= false,
					y = if d.p.Shape then d.p.Shape.Name else nil,
				})
			end
			walk(c)
		end
	end
	walk(world)
	local cam = camera.CFrame
	fs.writeFile(name .. ".bin", table.concat(chunks))
	fs.writeFile(
		name .. ".json",
		serde.encode("json", { parts = parts, ribbons = ribbons, boards = boards, marks = marks, meshes = info, images = pics, camera = { cam:GetComponents() }, fov = camera.FieldOfView, mood = Fake.mood, w = Fake.viewport.X, h = Fake.viewport.Y })
	)
	return #parts, tris
end

return Fake
