-- Development aid: writes a test copy of the place that hides the screens and steps through camera views, one per click.
-- Usage: lune run tools/look <in.rbxl> <out.rbxl> <file with Luau that returns a list of { eye x y z, target x y z, fov, [function to run] }>
-- A view without a target keeps the camera of the game, and shows its screens unless its ninth entry is true.
local fs, process, roblox = require("@lune/fs"), require("@lune/process"), require("@lune/roblox")
local from, to, views = process.args[1], process.args[2], process.args[3]
local game = roblox.deserializePlace(fs.readFile(from))
local s = roblox.Instance.new("LocalScript")
s.Name = "Look"
s.Source = `local VIEWS = (function() {fs.readFile(views)} end)()\n`
	.. [[
local Run, Input, Player = game:GetService("RunService"), game:GetService("UserInputService"), game:GetService("Players").LocalPlayer
while not workspace:FindFirstChild("AeroWorld") do task.wait(0.2) end
task.wait(8)
local gui = Instance.new("ScreenGui") gui.DisplayOrder = 99 gui.IgnoreGuiInset = true gui.Name = "LookText" gui.Parent = Player.PlayerGui
local text = Instance.new("TextLabel") text.Size = UDim2.fromOffset(330, 20) text.Position = UDim2.new(0, 0, 1, -20) text.TextSize = 13 text.BackgroundColor3 = Color3.new() text.TextColor3 = Color3.new(1, 1, 1) text.Parent = gui
local at, frames, since = 0, 0, os.clock()
local function go()
	at = at % #VIEWS + 1
	if VIEWS[at][8] then VIEWS[at][8]() end
end
go()
Input.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then go() end end)
Run:BindToRenderStep("Look", 2001, function()
	for _, g in Player.PlayerGui:GetChildren() do if g:IsA("ScreenGui") and g ~= gui then g.Enabled = not VIEWS[at][4] and not VIEWS[at][9] end end
	local v, c = VIEWS[at], workspace.CurrentCamera
	if v[4] then
		c.FieldOfView = v[7]
		c.CFrame = CFrame.lookAt(Vector3.new(v[1], v[2], v[3]) / 0.28, Vector3.new(v[4], v[5], v[6]) / 0.28)
	end
	frames += 1
	if os.clock() - since > 2 then
		local ok, q = pcall(function() return settings().Rendering.QualityLevel.Name end) if not ok then q = "?" end
		text.Text = `view {at} of {#VIEWS}, {math.round(frames / (os.clock() - since))} frames/s, quality {q}`
		-- what the picture costs, for tools/log.sh
		local st, out = game:GetService("Stats"), {}
		for _, k in { "RenderCPUFrameTime", "RenderGPUFrameTime", "HeartbeatTime", "SceneDrawcallCount", "SceneTriangleCount" } do
			local good, v = pcall(function() return st[k] end)
			table.insert(out, `{k} {if good then string.format("%.4g", v) else "?"}`)
		end
		print(`LOOK view {at}: {math.round(frames / (os.clock() - since))} frames/s, {table.concat(out, ", ")}, memory {math.round(st:GetTotalMemoryUsageMb())} MB, scripts {math.round(gcinfo() / 1024)} MB`)
		frames, since = 0, os.clock()
	end
end)
]]
local player = game:GetService("StarterPlayer")
local home = player:FindFirstChildOfClass("StarterPlayerScripts")
if not home then
	home = roblox.Instance.new("StarterPlayerScripts")
	home.Parent = player
end
s.Parent = home
fs.writeFile(to, roblox.serializePlace(game))
