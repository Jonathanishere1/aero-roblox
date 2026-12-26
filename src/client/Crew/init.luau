-- Simulates many cars at once on other processor threads, with Roblox Actors. When those do not start, the same work is done
-- here a few milliseconds at a time, so results never depend on them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local Sim = require(script.Parent.Sim)

local Crew = { size = 3, state = "none" }
local AHEAD = 2 -- jobs given to a worker at once, so that it never waits for a frame between two
local workers, queue, sent = {}, {}, {}
local nextId = 0

local function finish(job, ok, result)
	if not job.done then
		job.done = true
		job.back(ok, result)
	end
end
local here = false
local function pump()
	while queue[1] and queue[1].stopped() do
		finish(table.remove(queue, 1), true, nil)
	end
	if #queue == 0 then
		return
	end
	if Crew.state == "ready" then
		for _ = 1, AHEAD do
			for _, w in workers do
				if #queue > 0 and w.load < AHEAD then
					local job = table.remove(queue, 1)
					nextId += 1
					w.load += 1
					sent[nextId] = { job = job, worker = w }
					w.actor:SendMessage("go", nextId, job.kind, job.args)
				end
			end
		end
	elseif Crew.state == "off" and not here then
		here = true
		task.spawn(function()
			while #queue > 0 do
				local job = table.remove(queue, 1)
				if job.stopped() then
					finish(job, true, nil)
				else
					finish(job, pcall(Sim.work, job.kind, job.args, job.tell))
				end
			end
			here = false
		end)
	end
end

local function start()
	Crew.state = "starting"
	task.spawn(function()
		local made, why = pcall(function()
			for i = 1, Crew.size do
				local actor = script.Worker:Clone()
				actor.Name = `Worker{i}`
				local w = { actor = actor, load = 0 }
				local back = Instance.new("BindableEvent")
				back.Name = "Back"
				back.Parent = actor
				back.Event:Connect(function(id, what, ok, result)
					local q = sent[id]
					if not q then
						return
					end
					if what == "progress" then
						if q.job.tell and not q.job.stopped() then
							q.job.tell(ok)
						end
						return
					end
					sent[id] = nil
					w.load -= 1
					finish(q.job, ok, result)
					pump()
				end)
				actor.Parent = script.Parent
				actor.Run.Enabled = true
				workers[i] = w
			end
		end)
		local t0 = os.clock()
		local function up()
			for _, w in workers do
				if not w.actor:GetAttribute("Ready") then
					return false
				end
			end
			return true
		end
		while made and not up() and os.clock() - t0 < 6 do
			task.wait()
		end
		if made and up() then
			Crew.state = "ready"
		else
			warn("AERO: the worker threads did not start, so searches run on the main thread.", why or "")
			for _, w in workers do
				w.actor:Destroy()
			end
			table.clear(workers)
			Crew.state = "off"
		end
		pump()
	end)
end

--[[ Runs jobs { { kind, args } … } and returns their results in the same order, or nil when stopped() says so.
	each(i, result) is called as they finish, tell(i, share) while one is under way. ]]
function Crew.run(jobs, stopped, each, tell)
	stopped = stopped or function()
		return false
	end
	local out, left, bad = table.create(#jobs), #jobs, nil
	if left == 0 then
		return out
	end
	if Crew.state == "none" then
		start()
	end
	local thread, waiting = coroutine.running(), false
	for i, q in jobs do
		table.insert(queue, {
			kind = q[1],
			args = q[2],
			stopped = function()
				return bad ~= nil or stopped()
			end,
			tell = tell and function(share)
				tell(i, share)
			end,
			back = function(ok, r)
				left -= 1
				if not ok then
					bad = bad or tostring(r)
				elseif r ~= nil then
					out[i] = r
					if each and not stopped() then
						each(i, r)
					end
				end
				if left == 0 and waiting then
					waiting = false
					task.spawn(thread)
				end
			end,
		})
	end
	pump()
	if left > 0 then
		waiting = true
		coroutine.yield()
	end
	if bad then
		error(bad, 0)
	end
	return if stopped() then nil else out
end

--- Figures of many cars. o: circuits, compound, fuel, conds. Returns one result per car, in order.
function Crew.cars(cars, o, stopped, each)
	local size = math.clamp(math.ceil(#cars / (Crew.size * 3)), 1, 6)
	local jobs = {}
	for i = 1, #cars, size do
		local part = {}
		for k = i, math.min(#cars, i + size - 1) do
			table.insert(part, { parts = cars[k].parts, setup = cars[k].setup })
		end
		table.insert(jobs, {
			"cars",
			{
				cars = part,
				circuits = o.circuits,
				compound = o.compound,
				fuel = o.fuel,
				race = o.race,
				conds = o.conds,
			},
		})
	end
	local n = 0
	local r = Crew.run(jobs, stopped, function(_, list)
		n += #list
		if each then
			each(n)
		end
	end)
	if not r then
		return nil
	end
	local out = {}
	for _, list in r do
		for _, m in list do
			table.insert(out, m)
		end
	end
	return out
end
Crew.weather = function(id)
	return Circuits.defaultWeather(id, Circuits.load(id).zMin)
end
return Crew
