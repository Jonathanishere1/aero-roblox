--!native
-- Searches for better cars and explains them. Counterpart of aero/src/state/develop.ts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Circuits = require(Shared.data.Circuits)
local Config = require(Shared.data.Config)
local Optimize = require(Shared.engine.Optimize)
local Params = require(Shared.data.Params)
local Teams = require(Shared.data.Teams).TEAMS
local Types = require(Shared.data.Types)
local Variants = require(Shared.data.Variants)
local Crew = require(script.Parent.Crew)
local Sim = require(script.Parent.Sim)
local Store = require(script.Parent.Store)
local S = Store.S

local Develop = {}
-- `of` is always lower-is-better so every optimiser works the same way
local function ratio(m, b)
	local a = 0
	for i, t in m.lap do
		a += t / b.lap[i]
	end
	return a / #m.lap
end
local GOALS: any = {
	lap = {
		label = "Fastest lap",
		axis = "Lap time, s",
		short = "Lap time",
		of = function(m)
			return m.lap[1]
		end,
		show = function(m)
			return m.lap[1]
		end,
		dp = 3,
	},
	multi = {
		label = "Balanced over several circuits",
		axis = "Lap time against the start, %",
		short = "Average lap",
		of = ratio,
		show = function(m, b)
			return (ratio(m, b) - 1) * 100
		end,
		dp = 3,
	},
	eff = {
		label = "Highest downforce for its drag",
		axis = "Downforce over drag",
		short = "Downforce/drag",
		of = function(m)
			return 1 / m.ld
		end,
		show = function(m)
			return m.ld
		end,
		dp = 3,
		up = true,
	},
	corner = {
		label = "Fastest cornering",
		axis = "Cornering at 230 km/h, g",
		short = "Cornering",
		of = function(m)
			return 1 / m.corner
		end,
		show = function(m)
			return m.corner
		end,
		dp = 3,
		up = true,
	},
	drag = {
		label = "Least drag on the straights",
		axis = "Drag area on straights, m²",
		short = "Straight drag",
		of = function(m)
			return m.cdaStraight
		end,
		show = function(m)
			return m.cdaStraight
		end,
		dp = 3,
	},
	wear = {
		label = "Least tyre wear",
		axis = "Tyre wear per lap, %",
		short = "Tyre wear",
		of = function(m)
			return m.wear
		end,
		show = function(m)
			return m.wear * 100
		end,
		dp = 2,
	},
	energy = {
		label = "Least energy per lap",
		axis = "Energy per lap, MJ",
		short = "Energy",
		of = function(m)
			return m.work
		end,
		show = function(m)
			return m.work
		end,
		dp = 2,
	},
}
Develop.GOALS = GOALS
Develop.GOAL_ORDER = { "lap", "multi", "eff", "corner", "drag", "wear", "energy" }
Develop.METHODS = {
	evolution = { "Evolutionary search", "Mixes good cars to find better ones. The best choice when parts can change." },
	cmaes = { "CMA-ES", "Learns how settings interact. The best choice when only the setup changes." },
	nsga2 = { "NSGA-II trade-off", "Finds the whole curve of best compromises between two goals." },
	grid = { "Grid search", "Tries every combination of two settings and draws the result as a map." },
	latin = {
		"Even sampling",
		"Spreads trials evenly to show which settings matter. It does not home in on a best car.",
	},
} :: any
Develop.METHOD_ORDER = { "evolution", "cmaes", "nsga2", "grid", "latin" }
Develop.GROUPS = { "Aero", "Platform", "Suspension", "Alignment", "Systems", "Tyres", "Energy" }
Develop.PART_CATS = {}
for _, c in Types.CATEGORIES do
	if c ~= "wheels" then
		table.insert(Develop.PART_CATS, c)
	end
end

local function all(list)
	local o = {}
	for _, v in list do
		o[v] = true
	end
	return o
end
-- the search: which goal, how, and what may change. Chosen things are kept as sets.
Develop.spec = {
	goal = "lap",
	goal2 = "drag",
	method = "evolution",
	groups = all({ "Aero", "Platform" }),
	cats = all({ "front_wing", "sidepods", "floor", "diffuser", "rear_wing" }),
	teams = all(Types.TEAM_IDS),
	variants = true,
	budget = 600,
	seed = 2026,
	guard = 0.3,
	circuits = all({ "monza", "monaco", "suzuka", "spa", "hungaroring" }),
	gx = "rwAngle",
	gy = "fwFlap",
} :: any
local R: any = { hist = {}, cands = {}, top = {}, front = {}, checked = {}, ms = 0, circuit = "" }
Develop.run = R
-- counters in the store tell the panels what has changed
S.devSpec, S.devRun, S.devSel, S.devAbl, S.devDiag, S.devMatrix, S.devMc = 0, 0, 0, 0, 0, 0, 0
S.devBusy, S.devProgress, S.devError = false, 0, false
local function tell(...)
	local patch = {}
	for _, k in { ... } do
		patch[k] = S[k] + 1
	end
	Store.set(patch)
end
function Develop.set(patch)
	for k, v in patch do
		Develop.spec[k] = v
	end
	tell("devSpec")
end

local function slim(c)
	return { parts = c.parts, setup = c.setup }
end
function Develop.asCar(c)
	return {
		id = "candidate",
		name = "Candidate",
		notes = "",
		created = 0,
		updated = 0,
		parts = c.parts,
		setup = c.setup,
	}
end
local function copy(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = copy(v)
	end
	return o
end
local function quant(d, v)
	local q = d.min + math.round((v - d.min) / d.step) * d.step
	return math.round(math.clamp(q, d.min, d.max) * 1e4) / 1e4
end
local function setups()
	local out = {}
	for _, d in Params.PARAMS do
		if d.key ~= "activeAero" then
			table.insert(out, d)
		end
	end
	return out
end
Develop.setups = setups

local token = 0
local function stopped(me)
	return function()
		return me ~= token
	end
end
function Develop.stop()
	token += 1
	Store.set({ devBusy = false })
end
local function fail(e)
	warn("AERO development:", e)
	Store.set({ devBusy = false, devError = tostring(e) })
end
--- Figures of many cars on some circuits, under the weather chosen for the current one.
local function evaluate(cars, circuits, stop, each)
	return Crew.cars(cars, {
		circuits = circuits,
		compound = S.compound,
		fuel = S.fuel,
		conds = if #circuits == 1 and circuits[1] == S.circuit then { [S.circuit] = S.cond } else nil,
	}, stop, each)
end

local function rank(list)
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		return if a.s[1] == b.s[1] then a.i < b.i else a.s[1] < b.s[1]
	end)
	local seen, out = {}, {}
	for _, c in sorted do
		local h = Config.configHash(Develop.asCar(c.car))
		if not seen[h] then
			seen[h] = true
			table.insert(out, c)
			if #out >= 24 then
				break
			end
		end
	end
	return out
end
--- The point on a trade-off curve furthest from the line between its two ends.
local function knee(cands, f)
	if #f < 3 then
		return f[1] or 0
	end
	local a, b = cands[f[1] + 1].s, cands[f[#f] + 1].s
	local dx, dy = b[1] - a[1], b[2] - a[2]
	dx, dy = if dx == 0 then 1e-9 else dx, if dy == 0 then 1e-9 else dy
	local k, m = f[1], -1e9
	for _, i in f do
		local s = cands[i + 1].s
		local d = (s[2] - a[2]) / dy - (s[1] - a[1]) / dx
		if d > m then
			m, k = d, i
		end
	end
	return k
end

function Develop.candidate()
	return R.sel and R.cands[R.sel + 1]
end
--- The car to show: the best so far while a search runs, else the chosen one.
function Develop.shown()
	if S.devBusy == "search" then
		return R.top[1]
	end
	return Develop.candidate()
end

function Develop.search(patch)
	if patch then
		Develop.set(patch)
	end
	token += 1
	local me = token
	local stop = stopped(me)
	local spec, start = copy(Develop.spec), copy(Store.active())
	local here = S.circuit
	local chosen = {}
	for _, c in Circuits.SEASON do
		if spec.circuits[c.id] then
			table.insert(chosen, c.id)
		end
	end
	local multi = spec.goal == "multi" or (spec.method == "nsga2" and spec.goal2 == "multi")
	local circuits = { here }
	if multi and #chosen > 0 then
		circuits = chosen
		if not table.find(chosen, here) and spec.goal ~= "multi" then
			table.insert(circuits, 1, here)
		end
	end
	local defs, cats = {}, {}
	if spec.method == "grid" then
		defs = { Params.PARAM[spec.gx], Params.PARAM[spec.gy] }
	else
		for _, d in setups() do
			if spec.groups[d.group] then
				table.insert(defs, d)
			end
		end
		if spec.method ~= "cmaes" then
			for _, c in Develop.PART_CATS do
				if spec.cats[c] then
					table.insert(cats, c)
				end
			end
		end
	end
	if #defs == 0 and #cats == 0 then
		Store.set({ devError = "Choose at least one group of settings or parts to change." })
		return
	end
	local teams = {}
	for _, t in Types.TEAM_IDS do
		if spec.teams[t] then
			table.insert(teams, t)
		end
	end
	local teamOf, vars, sizes, c0 = {}, {}, {}, {}
	for k, c in cats do
		local r = start.parts[c]
		teamOf[k] = table.clone(teams)
		if not table.find(teams, r.team) then
			table.insert(teamOf[k], 1, r.team)
		end
		vars[k] = if spec.variants and Variants.HAS_VARIANTS(c) then Types.VARIANTS else { r.variant }
		table.insert(sizes, #teamOf[k])
		table.insert(sizes, #vars[k])
		table.insert(c0, table.find(teamOf[k], r.team) :: number - 1)
		table.insert(c0, (table.find(vars[k], r.variant) or 1) - 1)
	end
	local space = { n = #defs, cats = sizes }
	local x0 = {}
	for i, d in defs do
		x0[i] = (start.setup[d.key] - d.min) / (d.max - d.min)
	end
	local p0 = { x = x0, c = c0 }
	local function decode(q)
		local setup, parts = table.clone(start.setup), table.clone(start.parts)
		for i, d in defs do
			setup[d.key] = quant(d, d.min + q.x[i] * (d.max - d.min))
		end
		for k, c in cats do
			parts[c] = { team = teamOf[k][q.c[2 * k - 1] + 1], variant = vars[k][q.c[2 * k] + 1] }
		end
		return { parts = parts, setup = setup }
	end
	local res = math.clamp(math.round(math.sqrt(spec.budget)), 5, 31)
	local opt = if spec.method == "grid"
		then Optimize.gridSearch(space, res)
		elseif spec.method == "latin" then Optimize.latin(space, spec.budget, spec.seed)
		elseif spec.method == "cmaes" then Optimize.cmaes(space, x0, spec.budget, spec.seed)
		elseif spec.method == "nsga2" then Optimize.nsga2(space, p0, spec.budget, spec.seed)
		else Optimize.evolution(space, p0, spec.budget, spec.seed)
	local total = if spec.method == "grid" then res * res else spec.budget
	local t0 = os.clock()
	table.clear(R)
	R.hist, R.cands, R.top, R.front, R.checked, R.ms, R.circuit = {}, {}, {}, {}, {}, 0, here
	R.start, R.spec, R.circuits = start, spec, circuits
	Store.set({ devBusy = "search", devProgress = 0, devError = false })
	tell("devRun", "devSel", "devAbl")
	task.spawn(function()
		local ok, e = pcall(function()
			local first = evaluate({ start }, circuits, stop)
			if not first then
				return
			end
			local base = first[1]
			local goals = if spec.method == "nsga2" then { spec.goal, spec.goal2 } else { spec.goal }
			local b0 = {}
			for i, g in goals do
				b0[i] = GOALS[g].of(base, base)
			end
			R.base = base
			-- goals other than lap time may only cost the allowed amount of lap time; new rule or porpoising problems are penalised
			local function isLap(g)
				return g == "lap" or g == "multi"
			end
			local function score(m)
				local slow = if isLap(spec.goal) then 0 else 40 * math.max(0, m.mean - base.mean - spec.guard) / base.mean
				local bad = 0.006 * math.max(0, m.problems - base.problems)
				local out = {}
				for i, g in goals do
					out[i] = GOALS[g].of(m, base) / b0[i] + bad + (if isLap(g) then 0 else slow)
				end
				return out
			end
			local cands = { { i = 0, gen = 0, car = slim(start), m = base, s = score(base) } }
			local best, last = cands[1], 0
			R.cands, R.top = cands, { best }
			table.insert(R.hist, { 1, 1, 1 })
			while not opt.done() do
				local pts = opt.ask()
				if #pts == 0 then
					break
				end
				local cars = {}
				for i, q in pts do
					cars[i] = decode(q)
				end
				local had = #cands
				local ms = evaluate(cars, circuits, stop, function(n)
					Store.set({ devProgress = math.min(1, (had + n) / total) })
				end)
				if not ms then
					return
				end
				local scores, mids = {}, {}
				for i, m in ms do
					scores[i] = score(m)
					mids[i] = scores[i][1]
				end
				opt.tell(scores)
				for i, m in ms do
					local c = { i = #cands, gen = opt.generation, car = cars[i], m = m, s = scores[i] }
					table.insert(cands, c)
					if c.s[1] < best.s[1] - 1e-9 then
						best = c
					end
				end
				table.sort(mids)
				table.insert(R.hist, { #cands, best.s[1], mids[#mids // 2 + 1] })
				if os.clock() - last > 0.9 then
					last = os.clock()
					R.top, R.ms = rank(cands), os.clock() - t0
					tell("devRun")
				end
			end
			R.top, R.ms = rank(cands), os.clock() - t0
			if spec.method == "nsga2" then
				-- the cars that no other car beats on both goals
				local order, low = table.clone(cands), math.huge
				table.sort(order, function(a, b)
					return if a.s[1] ~= b.s[1] then a.s[1] < b.s[1] elseif a.s[2] ~= b.s[2] then a.s[2] < b.s[2] else a.i < b.i
				end)
				for _, c in order do
					if c.s[2] < low then
						low = c.s[2]
						table.insert(R.front, c.i)
					end
				end
			end
			Store.set({ devBusy = false, devProgress = 1 })
			tell("devRun")
			Develop.select(if spec.method == "nsga2" then knee(cands, R.front) else R.top[1].i)
			-- the search stops refining each lap early; the leaders are run again in full
			if circuits[1] == S.circuit then
				local list = { cands[1] }
				for i = 1, math.min(5, #R.top) do
					table.insert(list, R.top[i])
				end
				for _, c in list do
					local r = Sim.lap(c.car, circuits[1], { mode = "qualifying", compound = S.compound, cond = S.cond, fuel = S.fuel })
					if stop() then
						return
					end
					R.checked[c.i] = r.time
				end
				tell("devRun", "devSel")
			end
		end)
		if not ok and me == token then
			fail(e)
		end
	end)
end

local function short(v)
	local text = string.gsub(string.gsub(string.format("%.2f", v), "0+$", ""), "%.$", "")
	return (string.gsub(text, "^%-", "\u{2212}"))
end
local function show(d, v)
	return short(v) .. if d.unit and d.unit ~= "" then ` {d.unit}` else ""
end
function Develop.partLabel(r)
	return Teams[r.team].name .. if r.variant == "standard" then "" else `, {string.lower(Variants.VARIANT_LABEL[r.variant])}`
end

function Develop.select(i)
	if not R.cands[i + 1] then
		return
	end
	R.sel, R.ablation = i, nil
	tell("devSel", "devAbl")
	Develop.explain(i)
end
--- Undoes one change at a time to find what each is worth in the finished car.
function Develop.explain(i)
	local c, st, run = R.cands[i + 1], R.start, R.cands
	if not c or not st then
		return
	end
	local D = Config.diffConfigs(Develop.asCar(c.car), st)
	local jobs, cars = {}, { st, c.car }
	for _, k in D.parts do
		local parts = table.clone(c.car.parts)
		parts[k] = st.parts[k]
		table.insert(jobs, { key = k, part = true })
		table.insert(cars, { parts = parts, setup = c.car.setup })
	end
	for _, k in D.setup do
		local setup = table.clone(c.car.setup)
		setup[k] = st.setup[k]
		table.insert(jobs, { key = k, part = false })
		table.insert(cars, { parts = c.car.parts, setup = setup })
	end
	if #jobs == 0 then
		R.ablation = { i = i, items = {}, rest = 0 }
		tell("devAbl")
		return
	end
	task.spawn(function()
		local ok, r = pcall(evaluate, cars, { R.circuit }, function()
			return R.sel ~= i or R.cands ~= run
		end)
		if not ok then
			fail(r)
			return
		end
		if not r then
			return
		end
		local t0, t1 = r[1].lap[1], r[2].lap[1]
		local items, sum = {}, 0
		for k, j in jobs do
			local d = Params.PARAM[j.key]
			items[k] = {
				key = j.key,
				part = j.part,
				label = if j.part then nil else d.label,
				from = if j.part then Develop.partLabel(st.parts[j.key]) else show(d, st.setup[j.key]),
				to = if j.part then Develop.partLabel(c.car.parts[j.key]) else show(d, c.car.setup[j.key]),
				dt = t1 - r[k + 2].lap[1],
			}
			sum += items[k].dt
		end
		table.sort(items, function(a, b)
			return a.dt < b.dt
		end)
		R.ablation = { i = i, items = items, rest = t1 - t0 - sum }
		tell("devAbl")
	end)
end
--- Drops changes worth less than three thousandths, then measures the simpler car.
function Develop.simplify()
	local a, st, c = R.ablation, R.start, Develop.candidate()
	if not a or not st or not c or not R.base then
		return
	end
	local car, n = copy(c.car), 0
	for _, q in a.items do
		if q.dt > -0.003 then
			n += 1
			if q.part then
				car.parts[q.key] = st.parts[q.key]
			else
				car.setup[q.key] = st.setup[q.key]
			end
		end
	end
	if n == 0 then
		Store.toast("Every change is worth keeping.")
		return
	end
	local run = R.cands
	task.spawn(function()
		local ok, r = pcall(evaluate, { car }, R.circuits, function()
			return R.cands ~= run
		end)
		if not ok then
			fail(r)
			return
		end
		if not r then
			return
		end
		local spec, s = R.spec, {}
		local goals: { any } = { spec.goal, if spec.method == "nsga2" then spec.goal2 else nil }
		for i, g in goals do
			s[i] = GOALS[g].of(r[1], R.base) / GOALS[g].of(R.base, R.base)
		end
		local cand = { i = #R.cands, gen = -1, car = car, m = r[1], s = s }
		table.insert(R.cands, cand)
		R.top = rank(R.cands)
		tell("devRun")
		Develop.select(cand.i)
		Store.toast(`{n} change{if n > 1 then "s" else ""} removed that made no useful difference.`)
	end)
end
function Develop.place(id)
	local c = Circuits.CIRCUIT[id]
	return if c then (string.gsub(c.gp, " Grand Prix", "")) else id
end
--- Adds the candidate to the garage and makes it the active car, with the starting car as comparison.
function Develop.adopt()
	local c, st = Develop.candidate(), R.start
	if not c or not st then
		return
	end
	local car, spec = Develop.asCar(copy(c.car)), R.spec
	car.notes = `Found by {Develop.METHODS[spec.method][1]} for {string.lower(GOALS[spec.goal].label)}, seed {spec.seed}, {#R.cands} cars tried.`
	local n = Store.newFrom(car, `{GOALS[spec.goal].label}, {Develop.place(R.circuit)}`)
	if not n then
		return
	end
	for _, q in S.configs do
		if q.id == st.id then
			Store.set({ compareId = st.id })
		end
	end
	Store.toast(`{n.name} added to your cars.`)
end

--- Tries one change at a time on the active car.
function Develop.diagnose()
	token += 1
	local me, car, id = token, copy(Store.active()), S.circuit
	Store.set({ devBusy = "diagnose", devProgress = 0, devError = false })
	local defs = setups()
	local trials: { any }, cars = {}, { car }
	for _, d in defs do
		for _, g in { 1, -1 } do
			local v = quant(d, car.setup[d.key] + g * math.max(d.step, (d.max - d.min) * 0.1))
			local setup = table.clone(car.setup)
			setup[d.key] = v
			table.insert(trials, {
				kind = "setup",
				label = d.label,
				note = `{show(d, car.setup[d.key])} to {show(d, v)}`,
				setup = { [d.key] = v },
				same = v == car.setup[d.key], -- the setting is at its limit already
			})
			table.insert(cars, { parts = car.parts, setup = setup })
		end
	end
	for _, c in Develop.PART_CATS do
		local mine = car.parts[c]
		for _, t in Types.TEAM_IDS do
			local kinds: { any } = if Variants.HAS_VARIANTS(c) and t == mine.team then Types.VARIANTS else { "standard" }
			for _, v in kinds do
				if t ~= mine.team or v ~= mine.variant then
					local parts = table.clone(car.parts)
					parts[c] = { team = t, variant = v }
					table.insert(trials, { kind = "part", label = c, note = Develop.partLabel(parts[c]), part = { c, parts[c] } })
					table.insert(cars, { parts = parts, setup = car.setup })
				end
			end
		end
	end
	task.spawn(function()
		local ok, m = pcall(evaluate, cars, { id }, stopped(me), function(n)
			Store.set({ devProgress = n / #cars })
		end)
		if me ~= token then
			return
		end
		if not ok then
			fail(m)
			return
		end
		local matrix = {}
		for i, t in trials do
			t.m = m[i + 1]
			t.dt = m[i + 1].lap[1] - m[1].lap[1]
		end
		for i, d in defs do
			matrix[i] = { key = d.key, step = trials[2 * i - 1].setup[d.key] - car.setup[d.key], m = m[2 * i] }
		end
		Develop.diag = { key = `{Config.configHash(car)}:{id}`, base = m[1], trials = trials, matrix = matrix }
		Store.set({ devBusy = false })
		tell("devDiag")
	end)
end

--- Runs the saved cars and four ready-made wing packages of the active car on the whole calendar.
function Develop.everywhere()
	token += 1
	local me, A = token, Store.active()
	local names, cars = { A.name }, { slim(A) }
	for _, c in S.configs do
		if c.id ~= A.id and #cars < 4 then
			table.insert(names, c.name)
			table.insert(cars, slim(c))
		end
	end
	for _, q in
		{
			{ "high_downforce", "High-downforce kit" },
			{ "low_drag", "Low-drag kit" },
			{ "street", "Street kit" },
			{ "high_speed", "High-speed kit" },
		}
	do
		local parts = table.clone(A.parts)
		for _, c in Types.CATEGORIES do
			if Variants.HAS_VARIANTS(c) then
				parts[c] = { team = A.parts[c].team, variant = q[1] }
			end
		end
		table.insert(names, q[2])
		table.insert(cars, { parts = parts, setup = A.setup })
	end
	local ids, jobs = {}, {}
	for i, c in Circuits.SEASON do
		ids[i] = c.id
		jobs[i] = { "cars", { cars = cars, circuits = { c.id }, compound = "soft", fuel = 5 } }
	end
	Store.set({ devBusy = "circuits", devProgress = 0, devError = false })
	task.spawn(function()
		local n = 0
		local ok, r = pcall(Crew.run, jobs, stopped(me), function()
			n += 1
			Store.set({ devProgress = n / #jobs })
		end)
		if me ~= token then
			return
		end
		if not ok then
			fail(r)
			return
		end
		local t = {}
		for i, list in r do
			t[i] = {}
			for k, m in list do
				t[i][k] = m.lap[1]
			end
		end
		Develop.matrix = { names = names, ids = ids, t = t }
		Store.set({ devBusy = false })
		tell("devMatrix")
	end)
end

--- Repeats the lap with uncertain inputs, for both cars under exactly the same conditions.
function Develop.monteCarlo(n, seed)
	token += 1
	local me, A, B, id = token, Store.active(), Store.other(), S.circuit
	local same = Config.configHash(A) == Config.configHash(B)
	local jobs, share = {}, { 0, if same then 1 else 0 }
	local pair: { any } = { A, if same then nil else B }
	for i, c in pair do
		jobs[i] = {
			"mc",
			{ car = slim(c), circuit = id, cond = S.cond, compound = S.compound, n = n, seed = seed },
		}
	end
	Store.set({ devBusy = "mc", devProgress = 0, devError = false })
	task.spawn(function()
		local function step(i, k)
			share[i] = k
			Store.set({ devProgress = (share[1] + share[2]) / 2 })
		end
		local ok, r = pcall(Crew.run, jobs, stopped(me), function(i)
			step(i, 1)
		end, step)
		if me ~= token then
			return
		end
		if not ok then
			fail(r)
			return
		end
		Develop.mc = { a = r[1], b = r[2], an = A.name, bn = B.name, circuit = id }
		Store.set({ devBusy = false })
		tell("devMc")
	end)
end

return Develop
