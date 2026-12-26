-- Keeps cars, driving settings and best laps on Roblox's servers. When that is not possible, everything still works until the player leaves.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Store = require(script.Parent.Store)
local S = Store.S

local Save = {}
local load, save
local function remotes()
	load = load or ReplicatedStorage:WaitForChild("AeroLoad", 5)
	save = save or ReplicatedStorage:WaitForChild("AeroSave", 5)
	return load and save
end

--- The saved value, or nil. Waits for the server.
function Save.get(name)
	if not remotes() then
		Store.set({ savesOff = true })
		return nil
	end
	local sent, ok, text = pcall(load.InvokeServer, load, name)
	if not sent or not ok then
		Store.set({ savesOff = true })
		return nil
	end
	if type(text) ~= "string" then
		return nil
	end
	local good, value = pcall(HttpService.JSONDecode, HttpService, text)
	return if good then value else nil
end
function Save.put(name, value)
	if S.savesOff or not remotes() then
		return
	end
	local good, text = pcall(HttpService.JSONEncode, HttpService, value)
	if good then
		save:FireServer(name, text)
	end
end

-- cars, a few seconds after the last change
local pending = 0
local function cars()
	pending += 1
	local mine = pending
	task.delay(3, function()
		if mine == pending then
			local list = {}
			for _, c in S.configs do
				if c.id ~= Config.BASELINE_ID then
					table.insert(list, c)
				end
			end
			Save.put("cars", { cars = list, active = S.activeId, compare = S.compareId, circuit = S.circuit })
		end
	end)
end
--- Brings back the player's cars, then keeps them up to date.
function Save.start()
	local got = Save.get("cars")
	if type(got) == "table" and type(got.cars) == "table" then
		local list, known = { Config.baseline() }, { [Config.BASELINE_ID] = true }
		for _, raw in got.cars do
			local good, c = pcall(Config.parseConfig, raw)
			if good and c and type(raw.id) == "string" and #raw.id < 40 then
				c.id = raw.id
			end
			if good and c and not known[c.id] and #list < 24 then
				known[c.id] = true
				table.insert(list, c)
			end
		end
		Store.set({
			configs = list,
			activeId = if known[got.active] then got.active else Config.BASELINE_ID,
			compareId = if known[got.compare] then got.compare else Config.BASELINE_ID,
		})
		if type(got.circuit) == "string" and got.circuit ~= S.circuit then
			Store.setCircuit(got.circuit)
		end
	end
	Store.dirty:Connect(cars)
	Store.on({ "activeId", "compareId", "circuit" }, cars)
end

return Save
