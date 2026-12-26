-- AERO for Roblox. Starts the interface, loads saved cars, and opens the garage.
local StarterGui = game:GetService("StarterGui")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

ReplicatedFirst:RemoveDefaultLoadingScreen()
for _, k in { "PlayerList", "Health", "Backpack", "EmotesMenu", "Chat" } do
	task.spawn(function()
		for _ = 1, 20 do
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType[k], false) then
				break
			end
			task.wait(0.2)
		end
	end)
end

local t0 = os.clock()
local UI = require(script.UI)
local C, F, new, px = UI.C, UI.F, UI.new, UI.px

-- the opening screen
local cover = new("Frame", { BackgroundColor3 = C.obsidian, Size = UDim2.fromScale(1, 1), ZIndex = 100, Parent = UI.over })
new("TextLabel", {
	Text = "AERO",
	TextSize = 92,
	FontFace = F.bold,
	TextColor3 = C.white,
	TextXAlignment = Enum.TextXAlignment.Left,
	Size = px(600, 90),
	Position = UDim2.new(0, 64, 1, -220),
	ZIndex = 101,
	Parent = cover,
})
new("TextLabel", {
	Text = "Formula 1 engineering and driving",
	TextSize = 22,
	FontFace = F.text,
	TextColor3 = C.ink2,
	TextXAlignment = Enum.TextXAlignment.Left,
	Size = px(600, 28),
	Position = UDim2.new(0, 68, 1, -126),
	ZIndex = 101,
	Parent = cover,
})
local track = new("Frame", {
	BackgroundColor3 = C.line,
	Size = UDim2.new(1, -136, 0, 3),
	Position = UDim2.new(0, 68, 1, -72),
	ZIndex = 101,
	Parent = cover,
})
local bar = new("Frame", { BackgroundColor3 = C.scarlet, Size = UDim2.fromScale(0.02, 1), ZIndex = 102, Parent = track })
local word = new("TextLabel", {
	Text = "Starting",
	TextSize = 16,
	FontFace = F.text,
	TextColor3 = C.ink3,
	TextXAlignment = Enum.TextXAlignment.Left,
	Size = px(600, 22),
	Position = UDim2.new(0, 68, 1, -60),
	ZIndex = 101,
	Parent = cover,
})
local function say(k, text)
	bar.Size = UDim2.fromScale(math.clamp(k, 0.02, 1), 1)
	if text then
		word.Text = text
	end
end
task.wait()

local Store = require(script.Store)
local Stage = require(script.Stage)
local Rig = require(script.Rig)
local App = require(script.App)
Store.toast = UI.toast
say(0.05, "Lighting the garage")
Stage.light("studio")

for _, name in { "Garage", "Circuit", "Telemetry", "Library", "Aero", "Power", "Dynamics", "Develop" } do
	require(script.Labs[name])
	task.wait()
end

require(script.Drive)
task.wait()

say(0.1, "Building the car")
local first = true
Rig.progress = function(k)
	if first then
		say(0.1 + 0.88 * k)
	end
end
Rig.changed = nil
App.start("garage")
Rig.changed = nil
while Rig.isLoading() or not Rig.car() do
	task.wait()
	if os.clock() - t0 > 60 then
		break
	end
end
first = false
App.ready = true -- keys work from here on, not behind the opening screen
Store.start()
task.spawn(require(script.Save).start)
print(string.format("AERO ready in %.1f s", os.clock() - t0))
UI.tween(cover, 0.5, { BackgroundTransparency = 1 })
for _, c in cover:GetDescendants() do
	if c:IsA("TextLabel") then
		UI.tween(c, 0.35, { TextTransparency = 1 })
	elseif c:IsA("Frame") then
		UI.tween(c, 0.35, { BackgroundTransparency = 1 })
	end
end
App.place()
task.delay(0.6, function()
	cover:Destroy()
end)
