-- Moves a slider inside a tab that scrolls sideways: the value must follow, and the tab must hold still until the pointer lets go.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Fake = require("./fake")
Fake.setViewport(800, 541)
Fake.start({ cars = false })
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local App, Store = Fake.module("App"), Fake.module("Store")
	App.open("circuit")
	Fake.until_(function()
		return type(Store.S.a) == "table" and not Store.S.busy
	end, 60, "the lap")
	Fake.press("Race distance")
	Fake.wait(0.3)
	Fake.layout()
	local slider = Fake.find("Time lost per stop")[1].Parent
	local roll = slider:FindFirstAncestorWhichIsA("ScrollingFrame")
	while roll.ScrollingDirection.Name == "Y" do
		roll = roll:FindFirstAncestorWhichIsA("ScrollingFrame")
	end
	assert(roll.ScrollingEnabled == true, "the tab should scroll sideways in a small window")
	local box = slider:FindFirstChildWhichIsA("TextBox")
	local before, moved = box.Text, false
	for _, b in slider:GetDescendants() do
		if b:IsA("GuiObject") and not b:IsA("TextBox") and not moved then
			local p, s = b.AbsolutePosition, b.AbsoluteSize
			if s.X > 60 and b ~= Fake.find("Time lost per stop")[1] then
				b.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.MouseButton1, Position = roblox.Vector3.new(p.X + s.X * 0.9, p.Y + 2, 0) })
				moved = box.Text ~= before
			end
		end
	end
	assert(moved, "the slider did not follow the pointer")
	assert(roll.ScrollingEnabled == false, "the tab has to hold still under the slider")
	Fake.env.game:GetService("UserInputService").InputEnded:Fire({ UserInputType = roblox.Enum.UserInputType.MouseButton1, Position = roblox.Vector3.zero })
	assert(roll.ScrollingEnabled == true, "the tab has to scroll again afterwards")
	print("PASS: slider moved from", before, "to", box.Text)
	Fake.setViewport(1920, 1040)
	for _ = 1, 4 do
		Fake.wait(0.2)
		Fake.layout()
	end
	print("in a large window: bar", roll.ScrollBarThickness, "still used", roll.Parent ~= nil, "width", roll.AbsoluteSize.X, "scale", Fake.module("UI").scale, "needs 820")
	assert(roll.ScrollBarThickness == 0, "a large window needs no scroll bar")
end, function(e)
	return `{e}\n{debug.traceback()}`
end)
print(ok, err)
Fake.stopped = true
process.exit(if ok then 0 else 1)
