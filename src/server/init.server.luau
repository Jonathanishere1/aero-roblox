-- Sends the packed model files to players who ask for them, and keeps their saved cars and best laps.
local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

Players.CharacterAutoLoads = false

local folder = ServerStorage:WaitForChild("Assets")
local files = {}
local function open(name)
	if files[name] == nil then
		local first = folder:FindFirstChild(name)
		if not first then
			files[name] = false
			return false
		end
		local text = { first.Value }
		local i = 2
		while folder:FindFirstChild(`{name}~{i}`) do
			table.insert(text, folder[`{name}~{i}`].Value)
			i += 1
		end
		local all = table.concat(text)
		local cut = string.find(all, "\n", 1, true)
		files[name] = {
			head = HttpService:JSONDecode(string.sub(all, 1, cut - 1)),
			packed = EncodingService:Base64Decode(buffer.fromstring(string.sub(all, cut + 1))),
		}
	end
	return files[name]
end

local fetch = Instance.new("RemoteFunction")
fetch.Name = "AeroFetch"
fetch.OnServerInvoke = function(_, names)
	local out = {}
	if type(names) ~= "table" then
		return out
	end
	for i, n in names do
		if type(i) ~= "number" or i > 8 or type(n) ~= "string" or #n > 60 then
			break
		end
		out[n] = open(n)
	end
	return out
end
fetch.Parent = ReplicatedStorage

-- ---- saved cars and laps ----------------------------------------------------------------------------------------------------
-- One record per player and name. Names: "cars", "drive", and "lap:<circuit>:<dry|wet>". Values are JSON text made by the client.
local DataStoreService = game:GetService("DataStoreService")
local LIMIT = { cars = 60000, drive = 2000, lap = 160000 }
local ok, store = pcall(DataStoreService.GetDataStore, DataStoreService, "AeroSaves1")
local waiting = {} -- player → name → text not written yet
local writing = {}
local function kind(name)
	if type(name) ~= "string" then
		return nil
	end
	if name == "cars" or name == "drive" then
		return name
	end
	return if #name < 48 and string.match(name, "^lap:[%l%-]+:%l+$") then "lap" else nil
end
local function keyOf(player, name)
	return `{player.UserId}/{name}`
end
local function write(player)
	if writing[player] or not ok then
		return
	end
	writing[player] = true
	while waiting[player] and next(waiting[player]) do
		local name, text = next(waiting[player])
		waiting[player][name] = nil
		for attempt = 1, 3 do
			local done, err = pcall(store.SetAsync, store, keyOf(player, name), text, { player.UserId })
			if done then
				break
			end
			if attempt == 3 then
				warn("AERO could not save", name, err)
			end
			task.wait(2 * attempt)
		end
		-- Roblox asks for some room between writes to the same record
		task.wait(1)
	end
	writing[player] = nil
end

local load = Instance.new("RemoteFunction")
load.Name = "AeroLoad"
load.OnServerInvoke = function(player, name)
	if not ok or not kind(name) then
		return false
	end
	local held = waiting[player] and waiting[player][name]
	if held then
		return true, held
	end
	-- a busy moment at Roblox must not cost the player their saved cars for the whole visit
	for attempt = 1, 3 do
		local done, value = pcall(function()
			return (store:GetAsync(keyOf(player, name)))
		end)
		if done then
			return true, value
		end
		if attempt == 3 or string.find(tostring(value), "Studio") or not player.Parent then
			warn("AERO could not read", name, value)
			break
		end
		task.wait(attempt)
	end
	return false
end
load.Parent = ReplicatedStorage
local save = Instance.new("RemoteEvent")
save.Name = "AeroSave"
save.OnServerEvent:Connect(function(player, name, text)
	local k = kind(name)
	if not ok or not k or type(text) ~= "string" or #text > LIMIT[k] then
		return
	end
	-- only text that really is JSON is kept
	if not pcall(HttpService.JSONDecode, HttpService, text) then
		return
	end
	waiting[player] = waiting[player] or {}
	waiting[player][name] = text
	task.delay(4, write, player)
end)
save.Parent = ReplicatedStorage
Players.PlayerRemoving:Connect(function(player)
	write(player)
	-- a write that was already under way also takes what came in after it began
	while writing[player] do
		task.wait(0.2)
	end
	waiting[player] = nil
end)
game:BindToClose(function()
	for player in waiting do
		task.spawn(write, player)
	end
	local t = os.clock()
	while next(writing) and os.clock() - t < 20 do
		task.wait(0.2)
	end
end)
