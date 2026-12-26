-- Everything the labs share: the cars, the selected part, the session, and the simulated lap.
-- Counterpart of aero/src/state/{store,sim,aero,clock}.ts.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Params = require(Shared.data.Params)
local Circuits = require(Shared.data.Circuits)
local Aero = require(Shared.engine.Aero)
local Compare = require(Shared.engine.Compare)
local Derived = require(script.Parent.Derived)
local Sim = require(script.Parent.Sim)

local Store = {}

local function clone(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = clone(v)
	end
	return o
end
Store.clone = clone

local S = {
	lab = "garage",
	configs = { Config.baseline() },
	activeId = Config.BASELINE_ID,
	compareId = Config.BASELINE_ID,
	selected = false,
	hover = false,
	compound = "soft",
	circuit = "albert-park",
	cond = Circuits.defaultWeather("albert-park", 0),
	fuel = 5,
	mode = "qualifying",
	tyre = false,
	lapNote = false,
	-- garage view
	explode = 0,
	xray = false,
	underfloor = false,
	bounce = false,
	compare = false,
	active = 0,
	autoActive = false,
	ferrariPaint = false,
	-- the shared lap
	busy = false,
	a = false,
	b = false,
	delta = false,
	corners = {},
	file = false,
	simError = false,
	simMs = 0,
	yours = false, -- a driven lap (see Driven) that stands in for the active car's simulated one
	-- replay cursor
	s = 0,
	t = 0,
	playing = false,
	rate = 1,
	panels = true,
	-- the 3D replay
	cam = "chase",
	overlay = "none",
	ghost = true,
	pedals = true,
	pedalSpan = "live",
	-- true when Roblox would not load or keep this player's data
	savesOff = false, -- the cars will not be kept
	lapsOff = false, -- nor the best laps of this circuit
	best = {}, -- best laps by circuit and weather
	flowVersion = 0, -- counts changes of the airflow on show
}
Store.S = S

-- ---- change notices ---------------------------------------------------------------------------------------------------------
local listeners = {}
--- Calls fn after any of the named values change. Returns a function that stops it.
function Store.on(keys: { string }, fn)
	local entry = { keys = {}, fn = fn }
	for _, k in keys do
		entry.keys[k] = true
	end
	table.insert(listeners, entry)
	return function()
		local i = table.find(listeners, entry)
		if i then
			table.remove(listeners, i)
		end
		entry.dead = true
	end
end
function Store.set(patch)
	local changed = {}
	for k, v in patch do
		if S[k] ~= v then
			S[k] = v
			changed[k] = true
		end
	end
	if not next(changed) then
		return
	end
	for _, e in table.clone(listeners) do
		if not e.dead then
			for k in changed do
				if e.keys[k] then
					task.spawn(e.fn, S)
					break
				end
			end
		end
	end
end

Store.toast = function(_text: string, _bad: boolean?) end -- set by the interface

-- ---- cars -------------------------------------------------------------------------------------------------------------------
function Store.find(id)
	for _, c in S.configs do
		if c.id == id then
			return c
		end
	end
	return S.configs[1]
end
function Store.active()
	return Store.find(S.activeId)
end
function Store.other()
	return Store.find(S.compareId)
end
--- What to call the two laps on show.
function Store.lapNames()
	if S.yours then
		return `Your lap {S.yours.number}`, `{Store.other().name}, simulated`
	end
	return Store.active().name, Store.other().name
end
local function unique(name, skip)
	local function taken(n)
		for _, c in S.configs do
			if c.name == n and c.id ~= skip then
				return true
			end
		end
		return false
	end
	local n, i = name, 2
	while taken(n) do
		n = `{name} {i}`
		i += 1
	end
	return n
end

local saveCars = Instance.new("BindableEvent")
Store.dirty = saveCars.Event
local undo = {}
function Store.canUndo()
	return #undo > 0
end
local function replace(next)
	local list = {}
	local seen = false
	for i, c in S.configs do
		list[i] = if c.id == next.id then next else c
		seen = seen or c.id == next.id
	end
	if not seen then
		table.insert(list, next)
	end
	return list
end
--- Changes the active car. The baseline is read-only, so the first change to it starts a new car.
function Store.edit(fn)
	local cur = Store.active()
	if cur.id == Config.BASELINE_ID then
		if #S.configs >= 24 then
			Store.toast("You have 24 cars. Remove one before starting another.", true)
			return
		end
		cur = clone(cur)
		cur.id, cur.name, cur.notes, cur.created = Config.uid(), unique("Ferrari development car"), "", os.time() * 1000
		Store.toast(`Editing a copy: {cur.name}. The baseline stays unchanged.`)
	end
	local last = undo[#undo]
	if not (last and last.id == cur.id and os.clock() - last.at < 0.6) then
		table.insert(undo, { id = cur.id, before = cur, at = os.clock() })
		if #undo > 40 then
			table.remove(undo, 1)
		end
	else
		last.at = os.clock()
	end
	local nextCar = clone(cur)
	fn(nextCar)
	nextCar.updated = os.time() * 1000
	Store.set({ configs = replace(nextCar), activeId = nextCar.id })
	saveCars:Fire()
end
function Store.undoLast()
	local l = table.remove(undo)
	if l then
		-- a name given since then stays
		local before = clone(l.before)
		for _, c in S.configs do
			if c.id == l.id then
				before.name = c.name
			end
		end
		Store.set({ configs = replace(before), activeId = l.id })
		saveCars:Fire()
	end
end
function Store.setPart(cat, team, variant)
	Store.edit(function(c)
		c.parts[cat] = { team = team, variant = variant or c.parts[cat].variant }
	end)
end
function Store.setSetup(patch)
	Store.edit(function(c)
		for k, v in patch do
			c.setup[k] = v
		end
	end)
end
function Store.newFrom(src, name)
	if #S.configs >= 24 then
		Store.toast("You have 24 cars. Remove one before starting another.", true)
		return nil
	end
	local c = clone(src)
	c.id, c.name, c.created, c.updated = Config.uid(), unique(name), os.time() * 1000, os.time() * 1000
	if c.notes == Config.BASELINE_NOTE then
		c.notes = "" -- a copy can be changed
	end
	local list = table.clone(S.configs)
	table.insert(list, c)
	Store.set({ configs = list, activeId = c.id })
	saveCars:Fire()
	return c
end
function Store.rename(id, name)
	name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
	if id == Config.BASELINE_ID or name == "" then
		return
	end
	local c = clone(Store.find(id))
	-- cut between two characters, because half of one could not be saved
	if not utf8.len(name) then
		return
	end
	local cut = utf8.offset(name, 61)
	c.name = unique(if cut then string.sub(name, 1, cut - 1) else name, id)
	Store.set({ configs = replace(c) })
	saveCars:Fire()
end
function Store.remove(id)
	if id == Config.BASELINE_ID then
		return
	end
	local list = {}
	for _, c in S.configs do
		if c.id ~= id then
			table.insert(list, c)
		end
	end
	for i = #undo, 1, -1 do
		if undo[i].id == id then
			table.remove(undo, i)
		end
	end
	Store.set({
		configs = list,
		activeId = if S.activeId == id then Config.BASELINE_ID else S.activeId,
		compareId = if S.compareId == id then Config.BASELINE_ID else S.compareId,
	})
	saveCars:Fire()
end

-- ---- figures ----------------------------------------------------------------------------------------------------------------
Store.aeroModel, Store.aeroMap, Store.vehicle = Sim.model, Sim.map, Sim.vehicle
--- Ride heights at speed: the springs settle where aero load and stiffness balance.
function Store.platform(c, v, rho, mode)
	rho, mode = rho or 1.2, mode or 0
	local m, q, o, s = Store.aeroMap(c), 0.5 * rho * v * v, { lF = 0, lR = 0, d = 0 }, c.setup
	local hF, hR = s.rhF / 1000, s.rhR / 1000
	for _ = 1, 60 do
		Aero.readMap(m, hF, hR, mode, o)
		local nF = math.max(0.009, s.rhF / 1000 - q * o.lF / (s.springF * 1000))
		local nR = math.max(0.010, s.rhR / 1000 - q * o.lR / (s.springR * 1000))
		hF += (nF - hF) * 0.28
		hR += (nR - hR) * 0.28
		if math.abs(nF - hF) + math.abs(nR - hR) < 2e-6 then
			break
		end
	end
	Aero.readMap(m, hF, hR, mode, o)
	return { hF = hF, hR = hR, lF = o.lF, lR = o.lR, d = o.d }
end
local figures, figureCount = {}, 0
--- Headline aero figures at the ride heights the car settles to at 250 km/h, and at 300 km/h in straight mode.
function Store.figures(c)
	local key = Config.configHash(c)
	if not figures[key] then
		local m = Store.aeroModel(c)
		local on = if c.setup.activeAero > 0.5 then 1 else 0
		local p, s = Store.platform(c, 250 / 3.6, 1.2), Store.platform(c, 300 / 3.6, 1.2, on)
		if figureCount > 24 then
			table.clear(figures)
			figureCount = 0
		end
		figureCount += 1
		figures[key] = {
			corner = Aero.evalAero(m, { hF = p.hF, hR = p.hR }),
			straight = Aero.evalAero(m, { hF = s.hF, hR = s.hR, mode = on }),
			pf = p,
			ps = s,
			V = Store.vehicle(c),
		}
	end
	return figures[key]
end

-- ---- the simulated lap ------------------------------------------------------------------------------------------------------
Store.FUEL = { flying = 12, qualifying = 5, race = 60 }
local seq, simKey = 0, ""
function Store.lapKey()
	local W = S.cond
	return table.concat({
		S.circuit,
		S.activeId,
		S.compound,
		S.fuel,
		S.mode,
		W.wetness,
		W.trackTemp,
		W.airTemp,
		W.pressure,
		W.humidity,
		W.evolution,
		W.wind,
		W.windDir,
	}, "|")
end
function Store.lapOptions()
	return {
		mode = S.mode,
		compound = S.compound,
		cond = S.cond,
		fuel = S.fuel,
		detail = true,
		tyre = if S.mode == "race" and S.tyre then S.tyre else nil,
	}
end
function Store.runLap()
	local yours = S.yours
	local A, B = Store.active(), Store.other()
	local opts = if yours then yours.opts else Store.lapOptions()
	local ha, hb = Config.configHash(A), Config.configHash(B)
	local key = table.concat({ if yours then yours.id else ha, hb, S.circuit, HttpService:JSONEncode(opts) }, "|")
	seq += 1
	local id = seq
	if key == simKey then
		-- this lap is already on show; one still being worked out for a change that was taken back is dropped
		Store.set({ busy = false, simError = false })
		return
	end
	Store.set({ busy = true, simError = false })
	local t0 = os.clock()
	local ok, err = pcall(function()
		local file = Circuits.load(S.circuit)
		task.wait()
		if id ~= seq then
			return
		end
		local a = if yours then yours.lap else Sim.lap(A, S.circuit, opts)
		task.wait()
		if id ~= seq then
			return
		end
		local b = if ha == hb and not yours then a else Sim.lap(B, S.circuit, opts)
		task.wait()
		if id ~= seq then
			return
		end
		Derived.fill(a, file)
		Derived.fill(b, file)
		simKey = key
		Store.set({
			busy = false,
			a = a,
			b = b,
			file = file,
			delta = Compare.deltaTrace(a.ch, b.ch),
			corners = Compare.cornerDeltas(file, a, b),
			simError = false,
			simMs = (os.clock() - t0) * 1000,
			s = if S.s > file.length then 0 else S.s,
			t = if S.s > file.length then 0 else math.min(S.t, a.time - 0.01),
		})
	end)
	if not ok and id == seq then
		warn("AERO lap:", err)
		Store.set({ busy = false, simError = tostring(err) })
	end
end
local pending = 0
function Store.later()
	pending += 1
	local mine = pending
	task.delay(0.12, function()
		if mine == pending then
			Store.runLap()
		end
	end)
end
function Store.setMode(mode)
	Store.set({ mode = mode, tyre = false, lapNote = false, fuel = Store.FUEL[mode] })
end
--- Changes circuit and loads its session weather.
function Store.setCircuit(id)
	if not Circuits.CIRCUIT[id] then
		return
	end
	local ok, file = pcall(Circuits.load, id)
	Store.set({
		circuit = id,
		tyre = false,
		lapNote = false,
		cond = Circuits.defaultWeather(id, if ok then file.zMin else 0),
		-- the new session is dry
		compound = if S.compound == "wet" or S.compound == "intermediate" then "soft" else S.compound,
		s = 0,
		t = 0,
		playing = false,
	})
end

-- ---- replay -----------------------------------------------------------------------------------------------------------------
function Store.timeAt(r, s)
	local c = r.ch
	local lo, hi = 1, #c.s
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if c.s[m] <= s then
			lo = m
		else
			hi = m
		end
	end
	return c.t[lo] + (c.t[hi] - c.t[lo]) * math.clamp((s - c.s[lo]) / math.max(1e-6, c.s[hi] - c.s[lo]), 0, 1)
end
--- Whole sample below time t and the fraction towards the next one.
function Store.indexAt(r, t)
	local c = r.ch.t
	local lo, hi = 1, #c
	if t >= c[hi] then
		return hi, 0
	end
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if c[m] <= t then
			lo = m
		else
			hi = m
		end
	end
	return lo, (t - c[lo]) / math.max(1e-9, c[hi] - c[lo])
end
function Store.at(r, name, i, f)
	local c = r.ch[name]
	return c[i] + (c[math.min(#c, i + 1)] - c[i]) * f
end
function Store.seekS(s)
	if S.a then
		Store.set({ s = s, t = Store.timeAt(S.a, s) })
	end
end
function Store.seekT(t)
	local a = S.a
	if a then
		local k = t % a.time
		local i, f = Store.indexAt(a, k)
		Store.set({ t = k, s = Store.at(a, "s", i, f) })
	end
end

--- Puts a driven lap in place of the simulated one, or takes it away again with false.
--- The car, circuit and weather go with it. The comparison car comes back afterwards.
local compared
function Store.showLap(entry)
	if entry then
		local o = entry.opts
		-- the car may have been removed since
		local id = Store.find(entry.carId).id
		if not S.yours then
			compared = S.compareId
		end
		Store.set({
			yours = false,
			circuit = entry.circuit,
			activeId = id,
			compareId = id,
			compound = o.compound,
			cond = o.cond,
			fuel = o.fuel,
			mode = o.mode,
			tyre = false,
			lapNote = false,
		})
		entry.key = Store.lapKey()
		entry.beside = id
	end
	local before = S.yours
	Store.set({ yours = entry, s = 0, t = 0, playing = false })
	if not entry and before and compared then
		if S.compareId == before.beside then
			Store.set({ compareId = Store.find(compared).id })
		end
		compared = nil
	end
end
function Store.start()
	-- a driven lap belongs to the circuit, car and weather it was driven in
	Store.on({ "activeId", "circuit", "cond", "compound", "fuel", "mode", "lab" }, function()
		if S.yours and (S.lab ~= "circuit" and S.lab ~= "telemetry" or S.yours.key ~= Store.lapKey()) then
			Store.showLap(false)
		end
	end)
	Store.on({ "configs", "activeId", "compareId", "circuit", "cond", "compound", "fuel", "mode", "tyre", "yours" }, Store.later)
	RunService.Heartbeat:Connect(function(dt)
		if S.playing and S.a then
			Store.seekT(S.t + math.min(dt, 0.1) * S.rate)
		end
	end)
	Store.later()
end

Store.Params = Params
Store.Config = Config
Store.Circuits = Circuits
return Store
