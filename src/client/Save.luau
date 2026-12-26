-- Keeps cars, driving settings and best laps on Roblox's servers. When that is not possible, everything still works until the player leaves.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Store = require(script.Parent.Store)
local S = Store.S

local Save = {}
local load, save
local unread = {} -- names whose record could not be read; writing one could wipe out what is in it
local function remotes()
	load = load or ReplicatedStorage:WaitForChild("AeroLoad", 5)
	save = save or ReplicatedStorage:WaitForChild("AeroSave", 5)
	return load and save
end

--- The saved value, or nil. Waits for the server.
function Save.get(name)
	local lap = string.find(name, "^lap:") ~= nil
	if not remotes() then
		unread[name] = true
		Store.set({ savesOff = true, lapsOff = true })
		return nil
	end
	local sent, ok, text = pcall(load.InvokeServer, load, name)
	if not sent or not ok then
		unread[name] = true
		-- each record stands alone: one best lap that will not load does not stop the cars from being kept
		if name == "cars" then
			Store.set({ savesOff = true })
		elseif lap then
			Store.set({ lapsOff = true })
		end
		return nil
	end
	unread[name] = nil
	if lap then
		Store.set({ lapsOff = false })
	end
	if type(text) ~= "string" then
		return nil
	end
	local good, value = pcall(HttpService.JSONDecode, HttpService, text)
	return if good then value else nil
end
function Save.put(name, value)
	if unread[name] or not remotes() then
		return
	end
	local good, text = pcall(HttpService.JSONEncode, HttpService, value)
	if good then
		save:FireServer(name, text)
	end
end

-- cars, shortly after the last change. The server groups what arrives, so this can be quick for a player who is about to leave.
local pending = 0
local function cars()
	pending += 1
	local mine = pending
	task.delay(1, function()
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
	local circuit = S.circuit
	local got = Save.get("cars")
	local App = require(script.Parent.App)
	while App.driving do
		task.wait(0.2) -- a late answer does not change the car and the circuit under a driver
	end
	-- cars made while the saved ones were on their way stay
	local early = {}
	for _, c in S.configs do
		if c.id ~= Config.BASELINE_ID then
			table.insert(early, c)
		end
	end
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
		for _, c in early do
			if not known[c.id] and #list < 24 then
				known[c.id] = true
				table.insert(list, c)
			end
		end
		local busy = #early > 0
		Store.set({
			configs = list,
			activeId = if busy and known[S.activeId] then S.activeId elseif known[got.active] then got.active else Config.BASELINE_ID,
			compareId = if busy and known[S.compareId] then S.compareId elseif known[got.compare] then got.compare else Config.BASELINE_ID,
		})
		if type(got.circuit) == "string" and got.circuit ~= S.circuit and S.circuit == circuit then
			Store.setCircuit(got.circuit)
		end
	end
	Store.dirty:Connect(cars)
	Store.on({ "activeId", "compareId", "circuit" }, cars)
	if #early > 0 then
		cars()
	end
end

return Save
