-- Opens the built place and checks that everything the game asks for is inside it. Usage: lune run tests/place
local fs, roblox, process, luau = require("@lune/fs"), require("@lune/roblox"), require("@lune/process"), require("@lune/luau")
local place = roblox.deserializePlace(fs.readFile("build/AERO.rbxl"))
local bad, scripts, size, assets, assetSize = 0, 0, 0, 0, 0
local function fail(text)
	bad += 1
	print("PROBLEM", text)
end
local function want(service, ...)
	local at = place:GetService(service)
	for _, name in { ... } do
		local nextOne = at and at:FindFirstChild(name)
		if not nextOne then
			fail(`{service}: {table.concat({ ... }, ".")} is missing`)
			return nil
		end
		at = nextOne
	end
	return at
end
for _, d in place:GetDescendants() do
	if d:IsA("LuaSourceContainer") then
		scripts += 1
		local source = d.Source
		size += #source
		local ok, err = pcall(luau.compile, source)
		if not ok then
			fail(`{d:GetFullName()} does not compile: {err}`)
		end
		if #source > 200000 and not string.find(d:GetFullName(), "Assets") then
			print("  large script", d:GetFullName(), #source)
		end
	elseif d:IsA("StringValue") then
		assets += 1
		assetSize += #d.Value
	end
end
local shared = want("ReplicatedStorage", "Aero")
for _, dir in { "engine", "data", "circuits" } do
	local here = want("ReplicatedStorage", "Aero", dir)
	local n = 0
	for _, f in fs.readDir(`src/shared/{dir}`) do
		local name = string.match(f, "^(.+)%.luau$")
		if name then
			n += 1
			if here and not here:FindFirstChild(name) then
				fail(`{dir}/{name} is missing`)
			end
		end
	end
	print(`  {dir}: {n} modules`)
end
print(`  {scripts} scripts, {math.floor(size / 1024)} KB of code; {assets} text values, {math.floor(assetSize / 1024)} KB`)
for _, name in { "StarterPlayer", "ServerScriptService", "ServerStorage", "Lighting", "Workspace" } do
	local list = {}
	for _, c in place:GetService(name):GetChildren() do
		table.insert(list, `{c.Name} ({c.ClassName})`)
	end
	print(`  {name}: {table.concat(list, ", ", 1, math.min(#list, 8))}`)
end
local _ = shared
-- the client: every module on disk has to be in the place too
local client = want("StarterPlayer", "StarterPlayerScripts", "AeroClient")
local function walk(dir, at)
	for _, f in fs.readDir(dir) do
		local path = `{dir}/{f}`
		local name = string.match(f, "^([%w]+)%.")
		if fs.isDir(path) then
			name = f
		end
		if name and name ~= "init" and at then
			local c = at:FindFirstChild(name)
			if not c then
				fail(`{path} is missing`)
			elseif fs.isDir(path) then
				walk(path, c)
			end
		end
	end
end
walk("src/client", client)
local worker = client and client:FindFirstChild("Crew") and client.Crew:FindFirstChild("Worker")
if not worker or worker.ClassName ~= "Actor" or worker.Run.ClassName ~= "LocalScript" or not worker.Run.Disabled then
	fail("the search worker is not an Actor with a switched-off script")
end
local newest = 0
for _, dir in { "src/client", "src/client/Labs", "src/client/Crew", "src/server", "src/shared/engine", "src/shared/data" } do
	for _, f in fs.readDir(dir) do
		newest = math.max(newest, fs.metadata(`{dir}/{f}`).modifiedAt.unixTimestamp)
	end
end
if newest > fs.metadata("build/AERO.rbxl").modifiedAt.unixTimestamp then
	fail("the place is older than the source: run tools/build.sh")
end
print(if bad == 0 then "PASS: the place is complete" else `FAIL: {bad} problems`)
process.exit(if bad == 0 then 0 else 1)
