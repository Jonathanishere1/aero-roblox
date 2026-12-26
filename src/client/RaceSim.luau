-- Race distance for the active and the comparison car under the same conditions. Counterpart of aero/src/state/race.ts.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local Config = require(Shared.data.Config)
local Client = script.Parent
local Sim = require(Client.Sim)
local Store = require(Client.Store)
local S = Store.S

local Race = {}
local function fresh(id)
	local laps = Circuits.CIRCUIT[id] and Circuits.CIRCUIT[id].laps or 57
	return {
		laps = laps,
		start = "medium",
		stops = { { lap = math.floor(laps * 0.45 + 0.5), compound = "hard" } },
		pitLoss = 21.5,
		weather = {},
		fuelMargin = 0.4,
		seed = 2026,
		noise = 1,
	}
end
Store.set({ race = { plan = fresh(S.circuit), options = {}, ran = "", busy = false, progress = 0 } })
local function put(patch)
	local r = table.clone(S.race)
	for k, v in patch do
		r[k] = v
	end
	Store.set({ race = r })
end
Race.put = put
local job = 0
Store.on({ "circuit" }, function()
	job += 1 -- a race or a search for the circuit before this one is of no use any more
	Store.set({ race = { plan = fresh(S.circuit), options = {}, ran = "", busy = false, progress = 0 } })
end)
--- Puts the stops in order, each on a lap of its own. A stop for which no lap is left goes.
local function tidy(stops, laps)
	local list = table.clone(stops)
	table.sort(list, function(a, b)
		return a.lap < b.lap
	end)
	local out, last = {}, 0
	for i, q in list do
		local lap = math.min(math.max(q.lap, last + 1), laps - 1 - (#list - i))
		if lap > last then
			local n = table.clone(q)
			n.lap = lap
			table.insert(out, n)
			last = lap
		end
	end
	return out
end
Race.tidy = tidy
function Race.setPlan(patch)
	local plan = table.clone(S.race.plan)
	for k, v in patch do
		plan[k] = v
	end
	if patch.stops or patch.laps then
		plan.stops = tidy(plan.stops, plan.laps)
	end
	put({ plan = plan })
end
--- The rain of a plan: 0 none, 4 a shower in the middle, 2 a wet finish.
function Race.rain(kind, laps)
	local function at(k)
		return math.floor(laps * k + 0.5)
	end
	return if kind == 4
		then {
			{ lap = at(0.35), wetness = 0 },
			{ lap = at(0.42), wetness = 0.5 },
			{ lap = at(0.62), wetness = 0.5 },
			{ lap = at(0.75), wetness = 0 },
		}
		elseif kind == 2 then { { lap = at(0.55), wetness = 0 }, { lap = at(0.65), wetness = 0.7 } }
		else {}
end
function Race.key()
	local cond = table.clone(S.cond)
	cond.wetness = 0 -- the plan sets the rain
	return table.concat({
		Config.configHash(Store.active()),
		Config.configHash(Store.other()),
		S.circuit,
		HttpService:JSONEncode(cond),
		HttpService:JSONEncode(S.race.plan),
	}, "|")
end
function Race.run()
	job += 1
	local mine = job
	local A, B, circuit, cond, plan, key = Store.active(), Store.other(), S.circuit, S.cond, S.race.plan, Race.key()
	local same = Config.configHash(A) == Config.configHash(B)
	cond = table.clone(cond)
	cond.wetness = 0 -- the plan sets the rain, as Race.key says
	put({ busy = "race", progress = 0, error = false })
	task.wait()
	local function go(car, from, share)
		return Sim.race(car, circuit, cond, plan, function(k)
			if mine ~= job then
				error("stopped", 0)
			end
			put({ progress = from + k * share })
		end)
	end
	local ok, err = pcall(function()
		local a = go(A, 0, if same then 1 else 0.5)
		local b = if same then a else go(B, 0.5, 0.5)
		if mine ~= job then
			return
		end
		put({ a = a, b = b, names = { A.name, B.name }, busy = false, ran = key, progress = 1 })
	end)
	if not ok and mine == job then
		put({ busy = false, error = tostring(err) })
	end
end
function Race.find()
	job += 1
	local mine = job
	put({ busy = "plan", error = false })
	task.wait(0.05)
	local p = S.race.plan
	local ok, out = pcall(Sim.plan, Store.active(), S.circuit, S.cond, p.laps, p.pitLoss)
	if mine == job then
		put(if ok then { options = out, busy = false } else { busy = false, error = tostring(out) })
	end
end
--- Loads one lap of the finished race into the shared replay with its fuel, tyre wear and track water.
function Race.replay(k)
	local r = S.race.a
	if not r then
		return
	end
	local l, p = r.laps[k], r.laps[k - 1]
	local starts = not p or p.pit
	local cond = table.clone(S.cond)
	cond.wetness = l.wetness
	Store.set({
		mode = "race",
		tyre = {
			wearF = if starts then 0 else p.wearF,
			wearR = if starts then 0 else p.wearR,
			tF = if starts then l.tF - 6 else p.tF,
			tR = if starts then l.tR - 6 else p.tR,
		},
		lapNote = `Race lap {k} of {#r.laps}`,
		compound = l.compound,
		fuel = math.floor((if p then p.fuel else r.startFuel) * 10 + 0.5) / 10,
		cond = cond,
		s = 0,
		t = 0,
	})
end
return Race
