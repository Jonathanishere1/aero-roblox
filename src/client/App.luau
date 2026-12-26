-- The frame around the labs: top bar, panels with tabs, the space for the 3D view, footer, and the shared windows.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Sources = require(Shared.data.Sources)
local Circuits = require(Shared.data.Circuits)
local Rules = require(Shared.engine.Rules).RULES
local Aero = require(Shared.engine.Aero)
local Config = require(Shared.data.Config)
local Store = require(script.Parent.Store)
local Stage = require(script.Parent.Stage)
local Sim = require(script.Parent.Sim)
local UI = require(script.Parent.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px
local S = Store.S

local App: any = { labs = {}, order = {}, startDrive = nil }
local shell = new("Frame", { Name = "Shell", Size = UDim2.fromScale(1, 1), Visible = false, Parent = UI.root })
App.shell = shell

-- ---- panels -----------------------------------------------------------------------------------------------------------------
--[[ A panel tab is { title, build = function(body, p) … end, keys = { "configs", … }, flush = true when it fills its own space, least = the width it needs }.
	build runs again when one of the named values changes. p.on(keys, fn) listens for the life of that build; p.every(fn) runs each
	frame; p.alive() tells whether the build is still on screen. ]]
local function panel(frame, tabs, main, tall)
	local bar = new("Frame", { BackgroundColor3 = if main then C.pit else C.panel, Size = UDim2.new(1, 0, 0, 29), Parent = frame })
	new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), Parent = bar })
	local slide = new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollingEnabled = false,
		Parent = bar,
	})
	local strip = new("Frame", { Size = UDim2.new(1, 0, 0, 29), Parent = slide })
	UI.list(strip, 0, true)
	UI.pad(strip, 3, 0, 0, 0)
	local holder = new("Frame", { Size = UDim2.new(1, 0, 1, -29), Position = px(0, 29), ClipsDescendants = true, Parent = frame })
	local self = { frame = frame, tab = 1, main = main }
	local body, cleanup, stopKeys, dirty = nil, {}, nil, false
	local roll -- holds a tab that needs more width, or charts that need more height, than a small window has, and scrolls
	local function spread()
		local least = roll and (tabs[self.tab].least or 0)
		local w, h = holder.AbsoluteSize.X / UI.scale, holder.AbsoluteSize.Y / UI.scale
		if not least or w < 40 then
			return
		end
		local over = w < least
		local need = if tall and w < 640 then 300 else tall -- a narrow panel stacks its charts in two rows
		local low = tabs[self.tab].flush and need and h < need
		local high = if low then need elseif over then h - 8 else h
		roll.CanvasSize = UDim2.fromScale(math.max(1, least / w), if low then high / math.max(1, h) else 0)
		roll.ScrollingEnabled = over or low or false
		roll.ScrollBarThickness = if over or low then 7 else 0
		roll.Slot.Size = px(math.max(if low then w - 8 else w, least), high)
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(spread)
	local buttons = {}
	local function clean()
		for _, f in cleanup do
			f()
		end
		cleanup = {}
	end
	local function build(keep)
		local spec = tabs[self.tab]
		local at = if keep and body and body:IsA("ScrollingFrame") then body.CanvasPosition else Vector2.zero
		local side = if keep and roll then roll.CanvasPosition else Vector2.zero
		clean()
		if body then
			body:Destroy()
		end
		if roll then
			roll:Destroy()
			roll = nil
		end
		local home = holder
		if spec.least or (tall and spec.flush) then
			roll = new("ScrollingFrame", {
				Size = UDim2.fromScale(1, 1),
				CanvasSize = UDim2.new(),
				ScrollBarThickness = 0,
				ScrollBarImageColor3 = Color3.fromHex("#66645e"),
				ScrollingDirection = Enum.ScrollingDirection.XY,
				ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
				Active = true,
				Parent = holder,
			})
			home = new("Frame", { Name = "Slot", Size = UDim2.fromScale(1, 1), Parent = roll })
			spread()
			roll.CanvasPosition = side
		end
		body = if spec.flush then new("Frame", { Size = UDim2.fromScale(1, 1), Parent = home }) else UI.scroll(home)
		if spec.three ~= nil or self.main then
			-- the 3D view shows through this tab
			frame.BackgroundTransparency, frame.Active, holder.ClipsDescendants = if spec.three then 1 else 0, not spec.three, not spec.three
			self.three = spec.three == true
		end
		local mine = body
		local p = {}
		function p.alive()
			return body == mine and mine.Parent ~= nil
		end
		function p.on(keys, fn)
			table.insert(
				cleanup,
				Store.on(keys, function()
					if p.alive() then
						fn(S)
					end
				end)
			)
		end
		function p.every(fn)
			local c = game:GetService("RunService").Heartbeat:Connect(fn)
			table.insert(cleanup, function()
				c:Disconnect()
			end)
		end
		function p.done(fn)
			table.insert(cleanup, fn)
		end
		function p.rebuild()
			self.refresh()
		end
		local ok, err = xpcall(spec.build, debug.traceback, body, p)
		if not ok then
			warn("AERO panel", spec.title, err)
			if p.alive() then
				UI.section(body, "This panel could not be drawn")
			end
		end
		if keep and body:IsA("ScrollingFrame") then
			task.defer(function()
				if p.alive() then
					mine.CanvasPosition = at
				end
			end)
		end
	end
	function self.refresh()
		if dirty or not tabs[self.tab] then
			return
		end
		dirty = true
		task.defer(function()
			-- a panel is not redrawn under a slider that is being moved
			while UI.isDragging() and self.held do
				task.wait()
			end
			dirty = false
			if frame.Parent and self.shown then
				build(true)
			end
		end)
	end
	holder.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.held = true
		end
	end)
	local released = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			task.defer(function()
				self.held = false
			end)
		end
	end)
	frame.Destroying:Connect(function()
		released:Disconnect()
	end)
	function self.pick(i)
		self.tab = i
		for k, b in buttons do
			b.TextColor3 = if k == i then C.white else C.ink3
			b.Bar.Visible = k == i and #tabs > 1
		end
		if stopKeys then
			stopKeys()
			stopKeys = nil
		end
		if tabs[i].keys then
			stopKeys = Store.on(tabs[i].keys, self.refresh)
		end
		if self.shown then
			build(false)
		end
	end
	function self.show(on)
		if on == self.shown then
			return
		end
		self.shown = on
		if on then
			build(false)
		else
			clean()
			if body then
				body:Destroy()
				body = nil
			end
			if roll then
				roll:Destroy()
				roll = nil
			end
		end
	end
	function self.destroy()
		clean()
		if stopKeys then
			stopKeys()
		end
		self.shown = false
		frame:Destroy()
	end
	for i, t in tabs do
		local b = new("TextButton", {
			Text = t.title,
			TextSize = 14.5,
			FontFace = F.head,
			BackgroundColor3 = C.panel,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			LayoutOrder = i,
			Parent = strip,
		}, {
			new("Frame", { Name = "Bar", BackgroundColor3 = C.ink2, Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2) }),
		})
		b.BackgroundTransparency = 1
		UI.pad(b, 11, 0)
		b.Activated:Connect(function()
			self.pick(i)
		end)
		buttons[i] = b
	end
	-- many tabs in a small window move closer together, so that all of them stay in reach
	local long = 0
	for _, t in tabs do
		long += #t.title * 6.8
	end
	local function fit()
		local room = bar.AbsoluteSize.X / UI.scale - 3
		if room < 40 then
			return
		end
		local size = if long + #tabs * 22 <= room then 14.5 else math.clamp(14.5 * (room - #tabs * 12) / long, 10.5, 14.5)
		local gap = math.clamp((room - long * size / 14.5) / #tabs / 2, 3, 11)
		for _, b in buttons do
			b.TextSize = math.floor(size * 1.3 + 0.5) -- the scale UI.new gives this font
			local q = b:FindFirstChildOfClass("UIPadding")
			q.PaddingLeft, q.PaddingRight = UDim.new(0, gap), UDim.new(0, gap)
		end
		-- on the smallest phones even that is too long, and the names can be moved sideways
		local total = long * size / 14.5 + #tabs * gap * 2
		slide.ScrollingEnabled = total > room + 2
		strip.Size = if total > room + 2 then px(math.ceil(total) + 14, 29) else UDim2.new(1, 0, 0, 29)
		slide.CanvasSize = if total > room + 2 then px(math.ceil(total) + 14, 0) else UDim2.new()
	end
	bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	self.pick(1)
	return self
end

-- ---- layout -----------------------------------------------------------------------------------------------------------------
local FOOT = 25
local view = new("Frame", { Name = "View", Parent = shell })
App.view = view
local current, open = nil, {}
local top = new("Frame", { Name = "Top", BackgroundColor3 = C.pit, Active = true, ZIndex = 3, Parent = shell })
local foot = new("Frame", {
	Name = "Foot",
	BackgroundColor3 = C.pit,
	Size = UDim2.new(1, 0, 0, FOOT),
	Position = UDim2.new(0, 0, 1, -FOOT),
	Active = true,
	ZIndex = 3,
	Parent = shell,
})
new("Frame", { BackgroundColor3 = C.line, Size = UDim2.new(1, 0, 0, 1), Parent = foot })

local function place()
	if not current then
		return
	end
	local _, bar = UI.topbar()
	local W, H = UI.size.X, UI.size.Y
	local narrow = W < 1180
	local showing = S.panels
	local L = if open.left and showing then math.min(current.leftWidth or 214, math.max(W * 0.2, 196)) else 0
	local R = if open.right and showing then math.min(current.rightWidth or 330, math.max(W * (if narrow then 0.26 else 0.235), 270)) else 0
	local B = if open.bottom and showing then math.min(current.bottomHeight or 158, (H - bar - FOOT) * 0.35) else 0 -- the 3D view keeps most of the height
	local function put(p, x, y, w, h)
		if p then
			p.frame.Visible = showing
			p.frame.Position, p.frame.Size = px(x, y), px(w, h)
			p.show(showing)
		end
	end
	-- each reaches one unit under its neighbour, because a gap of a fraction of a pixel would let the 3D view shine through
	put(open.left, 0, bar - 1, L, H - bar - FOOT + 2)
	put(open.right, W - R, bar - 1, R, H - bar - FOOT + 2)
	put(open.bottom, L - 1, H - FOOT - B - 1, W - L - R + 2, B + 2)
	view.Position, view.Size = px(L, bar), px(W - L - R, H - bar - FOOT - B)
	local k, T = UI.scale, bar
	if open.main then
		T += 29
		open.main.frame.Position, open.main.frame.Size = view.Position, view.Size
		open.main.show(true)
	end
	Stage.setView(L * k, T * k, (W - R) * k, (H - FOOT - B) * k)
	if shell.Visible and App.ready then
		UI.edges(L > 0 or open.main ~= nil, R > 0 or open.main ~= nil, true)
	end
	if current.resized then
		task.defer(current.resized)
	end
end
App.place = place

--- Finds out how much of the 3D view is under buttons and labels, so that the camera keeps the car clear of them. Labels that
--- come and go with the pointer have the attribute Loose and do not count, because the car would jump.
local function measure()
	if not current or open.main then
		Stage.setOver(0, 0)
		return
	end
	local at, size = view.AbsolutePosition, view.AbsoluteSize
	local above, below = 0, 0
	for _, f in view:GetChildren() do
		if f:IsA("GuiObject") and f.Visible then
			if f.Name == "Strip" then
				above = math.max(above, f.AbsoluteSize.Y)
			elseif f.AnchorPoint.Y == 1 then
				local right, high = 0, 0
				local kids = if f.BackgroundTransparency < 1 then { f } else f:GetChildren()
				for _, c in kids do
					if c:IsA("GuiObject") and c.Visible and not c:GetAttribute("Loose") then
						right = math.max(right, c.AbsolutePosition.X + c.AbsoluteSize.X - at.X)
						high = math.max(high, at.Y + size.Y - c.AbsolutePosition.Y)
					end
				end
				-- a small label in the corner is beside the car; a wide one is in front of it
				below = math.max(below, high * math.clamp((right / math.max(1, size.X) - 0.2) / 0.22, 0, 1))
			end
		end
	end
	if Stage.setOver(above, below) and current.resized then
		current.resized()
	end
end
task.spawn(function()
	while true do
		task.wait(0.15)
		measure()
	end
end)

local function edge(frame, sides)
	for _, s in sides do
		new("Frame", {
			BackgroundColor3 = Color3.new(),
			ZIndex = 5,
			Size = if s == "l" or s == "r" then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1),
			Position = if s == "r" then UDim2.new(1, -1, 0, 0) else UDim2.new(),
			Parent = frame,
		})
	end
end

--- Closes the open lab, for example while driving.
function App.close()
	UI.closePopup()
	if current then
		if current.leave then
			-- a fault in one lab must not keep the player from the others
			local ok, err = xpcall(current.leave, debug.traceback)
			if not ok then
				warn("AERO lab", current.id, "leaving:", err)
			end
		end
		for _, p in open do
			p.destroy()
		end
		UI.clear(view)
	end
	current, App.current, open = nil, nil, {}
	Stage.onClick, Stage.onHover, Stage.onFrame = nil, nil, nil
	-- the part under the pointer would keep its outline in the next lab
	if Store.S.hover then
		Store.set({ hover = false })
	end
end
local loading, wanted = false, nil
--- Opens a lab by name.
function App.open(id)
	if loading then
		wanted = id -- chosen while another lab was still being set up
		return
	end
	if current and current.id == id then
		return
	end
	loading = true
	App.close()
	current = App.labs[id]
	App.current = current
	for _, side in { "main", "left", "right", "bottom" } do
		if current[side] then
			local f = new("Frame", { Name = side, BackgroundColor3 = C.panel, Active = true, Parent = shell })
			edge(f, if side == "left" then { "r" } elseif side == "right" then { "l" } elseif side == "main" then {} else { "t" })
			f.ZIndex = if side == "left" or side == "right" then 2 else 1
			open[side] = panel(f, current[side], side == "main", if side == "bottom" then 190 else nil)
		end
	end
	App.panels = open
	place()
	local ok, err = xpcall(function()
		if current.enter then
			current.enter()
		end
		if current.hud then
			current.hud(view)
		end
	end, debug.traceback)
	if not ok then
		warn("AERO lab", id, err)
		UI.toast("This lab could not be opened completely.", true)
	end
	loading = false
	Store.set({ lab = id })
	App.mark()
	local nextOne = wanted
	wanted = nil
	if nextOne and nextOne ~= id then
		App.open(nextOne)
	end
end
--- Starts driving once the lab that is being set up is complete.
local leaving = false
function App.drive()
	if leaving or not App.startDrive then
		return
	end
	leaving = true
	while loading do
		task.wait()
	end
	leaving = false
	App.startDrive()
end
function App.refresh(side)
	if open[side] then
		open[side].refresh()
	end
end
--- Shows a tab of a panel by its title.
function App.tab(side, title)
	if open[side] then
		for i, t in current[side] do
			if t.title == title then
				open[side].pick(i)
			end
		end
	end
end

-- ---- top bar ----------------------------------------------------------------------------------------------------------------
local tabButtons, carSelect, circuitSelect, undoButton = {}, nil, nil, nil
local function drawTop()
	UI.clear(top)
	local left, bar = UI.topbar()
	local W = UI.size.X
	top.Size = px(W, bar)
	new("Frame", {
		BackgroundColor3 = C.line,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		Parent = top,
	})
	local wide = W - left >= 1190
	local l = new("Frame", { Position = px(left + 12, 0), Size = px(W, bar), Parent = top })
	UI.list(l, 0, true)
	local brand = new("TextLabel", {
		Text = "AERO",
		TextSize = 23,
		FontFace = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.Bold),
		TextColor3 = C.white,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		LayoutOrder = 0,
		Parent = l,
	})
	UI.pad(brand, 0, 0, 16, 0)
	tabButtons = {}
	if wide then
		for i, id in App.order do
			local lab = App.labs[id]
			local b = new("TextButton", {
				Text = lab.short,
				TextSize = 15.5,
				FontFace = F.head,
				BackgroundColor3 = C.lift,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.new(0, 0, 1, 0),
				LayoutOrder = i,
				Parent = l,
			}, {
				new("Frame", {
					Name = "Bar",
					BackgroundColor3 = C.scarlet,
					Size = UDim2.new(1, 0, 0, 2),
					Position = UDim2.new(0, 0, 1, -2),
				}),
			})
			UI.pad(b, 10, 0)
			UI.tip(b, `{lab.label}. {lab.about}.`)
			b.Activated:Connect(function()
				App.open(id)
			end)
			tabButtons[id] = b
		end
	else
		local opts = {}
		for i, id in App.order do
			opts[i] = { id, App.labs[id].label }
		end
		App.labSelect = UI.select(l, opts, S.lab, App.open, { width = 186 })
	end
	local r = new("Frame", { Size = UDim2.fromScale(1, 1), Parent = top })
	UI.list(r, 5, true, Enum.HorizontalAlignment.Right)
	UI.pad(r, 0, 0, 10, 0)
	carSelect = UI.select(
		r,
		function()
			local o = {}
			for i, c in S.configs do
				o[i] = { c.id, c.name }
			end
			return o
		end,
		S.activeId,
		function(id)
			Store.set({ activeId = id })
		end,
		{ width = if wide then 158 else 130, listWidth = 250 }
	)
	UI.tip(carSelect.gui, "The car every lab works on")
	UI.button(r, "Cars", function()
		App.cars()
	end, { small = true, quiet = true })
	undoButton = UI.button(r, "Undo", function()
		Store.undoLast()
	end, { small = true, quiet = true })
	circuitSelect = UI.select(r, App.circuitOptions, S.circuit, Store.setCircuit, { width = if wide then 140 else 120, listWidth = 286 })
	UI.tip(circuitSelect.gui, "The circuit used for lap times and driving")
	UI.button(r, "Drive", App.drive, { small = true, go = true })
	local pb
	pb = UI.button(r, if S.panels then "Hide panels" else "Panels", function()
		Store.set({ panels = not S.panels })
		pb:set({ text = if S.panels then "Hide panels" else "Panels" })
	end, { small = true, quiet = true })
	UI.tip(pb.gui, "Show or hide the panels around the 3D view")
	App.mark()
end
function App.circuitOptions()
	local o = {}
	for _, c in Circuits.CIRCUITS do
		table.insert(o, { c.id, c.venue, if c.round then `round {c.round}` else "" })
	end
	return o
end
function App.mark()
	for id, b in tabButtons do
		local on = id == (current and current.id)
		b.TextColor3 = if on then C.white else C.ink2
		b.BackgroundTransparency = 1
		b.Bar.Visible = on
	end
	if undoButton then
		undoButton.gui.Visible = Store.canUndo() -- it only takes up room when there is something to undo
	end
end
Store.on({ "lab" }, function()
	App.mark()
	if App.labSelect and App.labSelect.gui.Parent then
		App.labSelect:set(S.lab)
	end
end)
Store.on({ "configs", "activeId" }, function()
	if carSelect then
		carSelect:set(S.activeId)
	end
	App.mark()
end)
Store.on({ "circuit" }, function()
	if circuitSelect then
		circuitSelect:set(S.circuit)
	end
end)
Store.on({ "panels" }, function()
	place()
end)

-- ---- footer -----------------------------------------------------------------------------------------------------------------
do
	local l = new("Frame", { Size = UDim2.fromScale(1, 1), Position = px(12, 0), Parent = foot })
	UI.list(l, 18, true)
	local function t(color)
		return new("TextLabel", {
			Text = "",
			TextSize = 13.5,
			FontFace = F.text,
			TextColor3 = color or C.ink3,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			LayoutOrder = UI.order(l),
			Parent = l,
		})
	end
	local lap, versus, state = t(C.ink2), t(), t()
	local function paint()
		local info = Circuits.CIRCUIT[S.circuit]
		local a, b = S.a, S.b
		lap.Text = `{info.gp}  {UI.lapText(a and a.time)}  {if S.yours then "driven" else S.mode}`
		versus.Text = if S.simError
			then "The lap could not be simulated for this car."
			elseif a and b then (if a == b then "" else `{UI.signed(a.time - b.time, 3)} s against {select(2, Store.lapNames())}`)
			else ""
		versus.TextColor3 = if S.simError then C.bad else C.ink3
		versus.Visible = versus.Text ~= ""
		state.Text = if S.busy then "Calculating the lap" else ""
	end
	Store.on({ "a", "b", "busy", "simError", "cond", "circuit", "mode", "compareId", "configs", "yours" }, paint)
	paint()
	local r = new("Frame", { Size = UDim2.new(1, -12, 1, 0), Parent = foot })
	UI.list(r, 14, true, Enum.HorizontalAlignment.Right)
	local function link(text, fn)
		local b = new("TextButton", {
			Text = text,
			TextSize = 13.5,
			FontFace = F.text,
			TextColor3 = C.ink2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			LayoutOrder = UI.order(r),
			Parent = r,
		})
		UI.hover(b, function(v)
			b.TextColor3 = if v then C.white else C.ink2
		end)
		b.Activated:Connect(fn)
	end
	link("Sources", function()
		App.sources()
	end)
	link("Controls", function()
		App.help()
	end)
end

-- ---- windows ----------------------------------------------------------------------------------------------------------------
function App.cars()
	local body, close, closed = UI.dialog("Cars", 860, 560)
	local pickTeam = "mclaren"
	local rows
	local asking, naming
	local function draw()
		if rows then
			rows:Destroy()
		end
		rows = UI.box(body, { gap = 0 })
		for i, c in S.configs do
			local f = new("Frame", {
				BackgroundColor3 = if c.id == S.activeId then C.raise else C.panel,
				BackgroundTransparency = 0,
				Size = UDim2.new(1, 0, 0, 38),
				LayoutOrder = i,
				Parent = rows,
			})
			new("Frame", {
				BackgroundColor3 = C.line,
				Size = UDim2.new(1, 0, 0, 1),
				Position = UDim2.new(0, 0, 1, -1),
				Parent = f,
			})
			if naming == c.id then
				local t = new("TextBox", {
					Text = c.name,
					BackgroundColor3 = Color3.fromHex("#181817"),
					TextSize = 16,
					FontFace = F.text,
					TextColor3 = C.ink,
					TextXAlignment = Enum.TextXAlignment.Left,
					ClearTextOnFocus = false,
					Size = UDim2.new(0.42, 0, 0, 28),
					Position = px(6, 5),
					Parent = f,
				})
				UI.pad(t, 6, 0)
				UI.stroke(t, C.line2)
				t:CaptureFocus()
				t.FocusLost:Connect(function()
					naming = nil
					Store.rename(c.id, t.Text)
					draw()
				end)
			else
				new("TextLabel", {
					Text = c.name,
					TextSize = 16,
					FontFace = F.head,
					TextColor3 = C.ink,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Size = UDim2.new(0.42, -10, 1, 0),
					Position = px(12, 0),
					Parent = f,
				})
			end
			local r = new("Frame", { Size = UDim2.new(1, -8, 1, 0), Parent = f })
			UI.list(r, 5, true, Enum.HorizontalAlignment.Right)
			if asking == c.id then
				UI.text(r, "Delete this car?", { wrap = false, color = C.amber })
				UI.button(r, "Delete", function()
					asking = nil
					Store.remove(c.id)
				end, { small = true, go = true })
				UI.button(r, "Keep", function()
					asking = nil
					draw()
				end, { small = true })
			else
				local own = c.id ~= Config.BASELINE_ID
				UI.button(r, "Use", function()
					Store.set({ activeId = c.id })
				end, { small = true, on = c.id == S.activeId })
				UI.button(r, "Compare with", function()
					Store.set({ compareId = c.id })
				end, { small = true, on = c.id == S.compareId })
				UI.button(r, "Duplicate", function()
					Store.newFrom(c, `{c.name} copy`)
				end, { small = true })
				UI.button(r, "Rename", function()
					naming = c.id
					draw()
				end, { small = true }):set({ enabled = own })
				UI.button(r, "Delete", function()
					asking = c.id
					draw()
				end, { small = true }):set({ enabled = own })
			end
		end
		UI.note(
			rows,
			if S.savesOff
				then "Saving is not available in this session, so your cars will be lost when you leave."
				else "Your cars are saved to your Roblox account for this game."
		).LayoutOrder = #S.configs
			+ 1
	end
	local bar = UI.box(body, { row = true, gap = 8 })
	local opts = {}
	for i, t in Types.TEAM_IDS do
		opts[i] = { t, `{Teams[t].name} {Teams[t].chassis}` }
	end
	UI.select(bar, opts, pickTeam, function(v)
		pickTeam = v
	end, { width = 240 })
	UI.button(bar, "New car from this team", function()
		local n = `{Teams[pickTeam].name} {Teams[pickTeam].chassis}`
		Store.newFrom(Config.teamConfig(pickTeam, n), n)
	end, { go = true })
	new("Frame", { Size = UDim2.new(1, 0, 0, 10), LayoutOrder = UI.order(body), Parent = body })
	draw()
	local stop = Store.on({ "configs", "activeId", "compareId" }, draw)
	closed:Connect(stop)
	return close
end

function App.help()
	local body = UI.dialog("Controls", 560, 620)
	local function block(title, rows)
		UI.kv(UI.section(body, title), rows, { plain = true })
	end
	block("Looking around", {
		{ "Turn the view", "drag" },
		{ "Move the view", "right mouse button and drag" },
		{ "Zoom", "mouse wheel or pinch" },
		{ "Choose a part", "click" },
		{ "Take the car apart", "E" },
		{ "Previous or next part", "left and right arrow" },
		{ "Clear the chosen part", "Backspace" },
		{ "X-ray", "X" },
		{ "Side by side with the comparison car", "K" },
		{ "Labs", "1 to 8" },
		{ "Play or pause a lap, a test or the air", "Space" },
		{ "Hide the panels", "H" },
	})
	block("Driving", {
		{ "Steer", "A and D, or left and right arrow, or left stick" },
		{ "Throttle and brake", "W and S, or up and down arrow, or triggers" },
		{ "Boost", "Shift, or A on a controller" },
		{ "Gears, when they are not automatic", "Q and E, or bumpers" },
		{ "Camera", "C, or Y" },
		{ "Look back", "B, or X" },
		{ "Back on the road", "R, or D-pad down" },
		{ "Sound", "M" },
		{ "Pause", "P, or D-pad up" },
	})
end
-- the published limits in Rules, in words
local LIMITS = {
	{ "Fuel energy flow", "fuelMJh", 1, "MJ/h" },
	{ "Full fuel flow from", "fuelRev", 1, "rpm" },
	{ "Engine speed limit", "revLimit", 1, "rpm" },
	{ "MGU-K power", "ersPower", 1e-3, "kW" },
	{ "MGU-K torque at the crankshaft", "ersTorque", 1, "Nm" },
	{ "Battery working range", "esWindow", 1e-6, "MJ" },
	{ "Least mass of the car, without fuel", "minMass", 1, "kg" },
	{ "Least share of the mass on the front wheels", "tyreFrontMin", 100, "%" },
	{ "Least share of the mass on the rear wheels", "rearMin", 100, "%" },
	{ "Forward gears", "gears", 1, "" },
	{ "Time for the wings to open or close", "actuation", 1, "s" },
}

local function validation(parent)
	local s = UI.section(parent, "Check against 2026 pole times")
	UI.text(
		s,
		"One set of coefficients is used everywhere. Nothing is adjusted for a single circuit. The best of three wing levels is compared with the real pole lap, so agreement here says the model is reasonable on average, not that it predicts any car or team.",
		{ color = C.ink2 }
	)
	local line = UI.box(s, { row = true, gap = 10 })
	local out = UI.box(parent, { gap = 0 })
	local note
	local b
	b = UI.button(line, "Run the check", function()
		b:set({ enabled = false, text = "Running" })
		local base, rows, sum, sq = Config.baseline(), {}, 0, 0
		for _, c in Circuits.CIRCUITS do
			if c.round and c.pole and not c.wetQ then
				local cond = Circuits.defaultWeather(c.id, Circuits.load(c.id).zMin)
				local best = math.huge
				for _, x in { -3, 0, 4 } do
					local car = Store.clone(base)
					car.setup.rwAngle, car.setup.fwFlap = x, x * 0.8
					best = math.min(best, Sim.lap(car, c.id, { mode = "qualifying", compound = "soft", cond = cond, fuel = 5 }).time)
					task.wait()
				end
				if not out.Parent then
					return
				end
				local e = (best / c.pole - 1) * 100
				sum += e
				sq += e * e
				table.insert(rows, { c.venue, UI.lapText(best), UI.lapText(c.pole), `{UI.signed(e, 2)} %` })
				note.Text = `{#rows} circuits, mean {UI.signed(sum / #rows, 2)} %, spread {string.format("%.2f", math.sqrt(sq / #rows))} % RMS`
				UI.clear(out)
				UI.table(out, { { "Circuit", 4, true }, { "Simulated", 2 }, { "2026 pole", 2 }, { "Difference", 2 } }, rows)
			end
		end
		b:set({ enabled = true, text = "Run again" })
	end, { go = true })
	note = UI.text(line, "", { wrap = false, font = F.num, size = 14 })
end

function App.sources()
	local body = UI.dialog("Sources, assumptions and model checks", 880, 620)
	local area
	local function show(tab)
		UI.clear(area)
		if tab == "labels" then
			local s = UI.section(area)
			for _, k in { "verified", "observed", "estimated", "procedural", "calculated", "illustrative" } do
				local r = UI.box(s, { row = true, gap = 12 })
				local h = new("Frame", { Size = px(110, 22), LayoutOrder = 1, Parent = r })
				UI.prov(h, k, true)
				new("TextLabel", {
					Text = UI.PROV[k][3],
					TextSize = 15,
					FontFace = F.text,
					TextColor3 = C.ink2,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextWrapped = true,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.new(1, -130, 0, 0),
					LayoutOrder = 2,
					Parent = r,
				})
			end
			UI.text(s, "A number with no label beside it is calculated by AERO.", { color = C.ink })
			UI.text(
				s,
				"AERO is an independent study tool. Teams keep their CAD, aerodynamic maps and tyre data private, so every performance figure here comes from an AERO model built on public rules, public dimensions and stated assumptions. Lap times are estimates and not official results. Team, partner and circuit names belong to their owners, who are not affiliated with AERO. Partner names on the cars are typeset, not logos, and brands for nicotine, alcohol and gambling are left off.",
				{ color = C.ink2 }
			)
		elseif tab == "sources" then
			for _, q in Sources.SOURCES do
				local s = UI.section(area)
				UI.text(s, q.title, { font = F.head })
				UI.note(s, `{q.publisher}. Read {q.read}. {q.used}`)
			end
		elseif tab == "model" then
			local rows = {}
			for i, q in LIMITS do
				rows[i] = { q[1], `{math.round(Rules[q[2]] * q[3] * 100) / 100}{if q[4] ~= "" then ` {q[4]}` else ""}` }
			end
			UI.kv(UI.section(area, "Published limits", { prov = "verified" }), rows)
			rows = {}
			for k, v in Aero.AERO_SIGMA do
				local name = string.gsub(k, "_", " ")
				table.insert(rows, { string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2), string.format("±%.0f %%", v * 100) })
			end
			table.sort(rows, function(a, b)
				return a[1] < b[1]
			end)
			UI.kv(UI.section(area, "Aero uncertainty, one sigma", { prov = "estimated" }), rows)
		else
			validation(area)
		end
	end
	UI.seg(body, {
		{ "labels", "How to read values" },
		{ "sources", "Sources" },
		{ "model", "Model constants" },
		{ "check", "Check against real laps" },
	}, "labels", show)
	area = UI.box(body, { gap = 0 })
	show("labels")
end

-- ---- keys -------------------------------------------------------------------------------------------------------------------
local PLAYS = { circuit = true, telemetry = true, power = true } -- the labs that show the lap
local NUMBER = { One = 1, Two = 2, Three = 3, Four = 4, Five = 5, Six = 6, Seven = 7, Eight = 8 }
UserInputService.InputBegan:Connect(function(input, taken)
	if taken or not App.ready or UI.busy() or not shell.Visible or UserInputService:GetFocusedTextBox() then
		return
	end
	local k = input.KeyCode
	if NUMBER[k.Name] and App.order[NUMBER[k.Name]] then
		App.open(App.order[NUMBER[k.Name]])
	elseif k == Enum.KeyCode.H then
		Store.set({ panels = not S.panels })
		drawTop()
	elseif current and current.key and current.key(k) then
		return -- the lab has a use of its own for this key
	elseif k == Enum.KeyCode.Space and S.a and PLAYS[S.lab] then
		Store.set({ playing = not S.playing })
	end
end)

function App.add(lab)
	App.labs[lab.id] = lab
	table.insert(App.order, lab.id)
end
function App.start(id)
	drawTop()
	UI.resized:Connect(function()
		drawTop()
		place()
	end)
	game:GetService("GuiService"):GetPropertyChangedSignal("TopbarInset"):Connect(function()
		drawTop()
		place()
	end)
	shell.Visible = true
	App.open(id)
end
function App.hide(hidden)
	shell.Visible = not hidden
	if hidden then
		UI.edges(false, false, false) -- the drive fills the whole screen
	else
		place()
	end
end

return App
