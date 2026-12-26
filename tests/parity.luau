-- Compares the translated engine with the original's answers in build/test/expected.json (made by tests/cases.mjs).
-- Run through tests/run.sh, which copies the modules to build/test/lua with plain file paths. Pass group names to run only those.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local E = "./lua/engine/"
local JS, MathM, Lap, Vehicle, Aero = require("./lua/engine/JS"), require("./lua/engine/Math"), require("./lua/engine/Lap"), require("./lua/engine/Vehicle"), require("./lua/engine/Aero")
local Drive, Dyn, Race, Opt, Cmp, Hand, Wav, PathM = require("./lua/engine/Drive"), require("./lua/engine/Dynamics"), require("./lua/engine/Race"), require("./lua/engine/Optimize"), require("./lua/engine/Compare"), require("./lua/engine/Handling"), require("./lua/engine/Wavelet"), require("./lua/engine/Path")
local Config, Circuits, Types, Parts = require("./lua/data/Config"), require("./lua/data/Circuits"), require("./lua/data/Types"), require("./lua/data/Parts")

local want = serde.decode("json", fs.readFile("build/test/expected.json"))
local only = {}
for _, a in process.args do
	only[a] = true
end
local checks, bad, worst, worstAt = 0, 0, 0, ""
--- Numbers must agree within rel, or within abs near zero. Text must be identical.
local function same(path: string, got: any, exp: any, rel: number, abs: number)
	if type(exp) == "table" then
		if type(got) ~= "table" then
			bad += 1
			print("  differs", path, "got", got, "want a table")
			return
		end
		for k, v in exp do
			same(path .. "." .. tostring(k), got[k], v, rel, abs)
		end
		return
	end
	checks += 1
	if type(exp) == "number" and type(got) == "number" then
		local d = math.abs(got - exp)
		local r = d / math.max(math.abs(exp), abs / rel)
		if r > worst then
			worst, worstAt = r, path
		end
		if d <= abs or d <= rel * math.abs(exp) then
			return
		end
	elseif got == exp then
		return
	elseif type(exp) == "string" and type(got) == "string" then
		-- a printed number may differ by one in its last digit: the original keeps channels as 32-bit numbers, so exact halves can round the other way
		local a, b = string.match(got, "^(-?[%d.]+)(.*)$"), string.match(exp, "^(-?[%d.]+)(.*)$")
		local digits = string.match(exp, "^-?%d+%.(%d+)")
		if a and b and #a == #b and string.gsub(got, "^-?[%d.]+", "") == string.gsub(exp, "^-?[%d.]+", "") and math.abs(tonumber(a) - tonumber(b)) <= 1.001 * 10 ^ -(if digits then #digits else 0) then
			print(`     {path}: {got} and {exp} (last digit)`)
			return
		end
	end
	bad += 1
	if bad <= 25 then
		print("  differs", path, "got", got, "want", exp)
	end
end
local function group(name: string, f: () -> any, rel: number?, abs: number?)
	if next(only) and not only[name] then
		return
	end
	checks, worst, worstAt = 0, 0, ""
	local b0, t0 = bad, os.clock()
	local ok, res = pcall(f)
	if not ok then
		bad += 1
		print(`FAIL {name}: {res}`)
		return
	end
	same(name, res, want[name], rel or 1e-6, abs or 1e-6)
	print(string.format("%s %-13s %5d values, largest difference %.1e %s (%.2f s)", if bad == b0 then "ok  " else "FAIL", name, checks, worst, if worst > 1e-9 then worstAt else "", os.clock() - t0))
end

local function file(id: string)
	return serde.decode("json", require("./lua/circuits")[id])
end
local base = Config.baseline()
local function wx(f)
	return Circuits.defaultWeather(f.id, f.zMin)
end
local function T(f, step: number?)
	return Lap.buildTrack(f, Circuits.CIRCUIT[f.id], Circuits.traitsOf(f.id), step or 1)
end
local function lapSum(r)
	return { time = r.time, sectors = r.sectors, vMax = r.vMax, vMin = r.vMin, vMean = r.vMean }
end
local function pick(c, n: number)
	local o = {}
	for k, v in c do
		o[k] = JS.build(n, function(_, i)
			return v[math.floor((i + 0.5) / n * #v) + 1]
		end)
	end
	return o
end
local function s24(a)
	return JS.build(24, function(_, i)
		return a[math.floor((i + 0.5) / 24 * #a) + 1]
	end)
end

group("rng", function()
	local r, q, o = MathM.rng(12345), MathM.rng(4000000000), {}
	for _ = 1, 12 do
		table.insert(o, r.u())
	end
	for _ = 1, 6 do
		table.insert(o, q.n())
	end
	for _ = 1, 6 do
		table.insert(o, q.int(1000))
	end
	return o
end, 1e-12, 1e-12)
group("hash", function()
	local o = {}
	for _, t in Types.TEAM_IDS do
		o[t] = Config.configHash(Config.teamConfig(t, t, t))
	end
	return o
end)
group("laps", function()
	local o = {}
	for _, c in Circuits.CIRCUITS do
		local f = file(c.id)
		local w = wx(f)
		o[c.id] = lapSum(Lap.simulateLap(Vehicle.buildVehicle(base, Vehicle.airDensity(w)), T(f), { mode = "qualifying", compound = "soft", fuel = 5, cond = w }))
	end
	return o
end)
if not next(only) or only.teams or only.modes or only.channels or only.corners or only.delta then
	local f = file("silverstone")
	local w = wx(f)
	local rho, tr = Vehicle.airDensity(w), T(f)
	group("teams", function()
		local o = {}
		for _, t in Types.TEAM_IDS do
			local v = Vehicle.buildVehicle(Config.teamConfig(t, t, t), rho)
			o[t] = JS.merge(lapSum(Lap.simulateLap(v, tr, { mode = "race", compound = "medium", fuel = 60, cond = w })), { mass = v.mass })
		end
		return o
	end)
	local v = Vehicle.buildVehicle(base, rho)
	group("modes", function()
		local wet = JS.merge(w, { wetness = 0.5, wind = 6, windDir = 40 })
		return {
			flying = lapSum(Lap.simulateLap(v, tr, { mode = "flying", compound = "hard", fuel = 12, cond = w })),
			wet = lapSum(Lap.simulateLap(Vehicle.buildVehicle(base, Vehicle.airDensity(wet)), tr, { mode = "qualifying", compound = "intermediate", fuel = 5, cond = wet })),
		}
	end)
	local q = { mode = "qualifying", compound = "soft", fuel = 5, cond = w, detail = true }
	local A = Lap.simulateLap(v, tr, q)
	local B = Lap.simulateLap(Vehicle.buildVehicle(Config.teamConfig("mclaren", "m", "m"), rho), tr, q)
	group("channels", function()
		return pick(A.ch, 12)
	end, 1e-4, 1e-3)
	group("corners", function()
		return JS.map(Cmp.cornerDeltas(f, A, B), function(c)
			local all = {}
			for _, k in { "from", "why", "reasons", "notes" } do
				if type(c[k]) == "table" then
					for _, t in c[k] do
						table.insert(all, t)
					end
				end
			end
			return { n = c.n, dt = c.dt, vA = c.vA, vB = c.vB, text = serde.encode("json", all) }
		end)
	end, 1e-4, 1e-4)
	group("delta", function()
		return JS.filter(Cmp.deltaTrace(A.ch, B.ch), function(_, i)
			return i % 400 == 0
		end)
	end, 1e-4, 1e-4)
end
group("aero", function()
	local o = {}
	for _, t in Types.TEAM_IDS do
		local m = Aero.buildAero(Config.teamConfig(t, t, t))
		o[t] = JS.map({ { 22, 55, 0, 0 }, { 30, 80, 0, 3 }, { 28, 70, 1, 0 } }, function(p)
			local r = Aero.evalAero(m, { hF = p[1], hR = p[2], mode = p[3], yaw = p[4], detail = true })
			local comps = {}
			for k, q in r.comp or r.comps or r.parts or {} do
				comps[k] = { q.l, q.d, q.f }
			end
			return { cl = r.l or r.cl, cd = r.d or r.cd, comps = comps }
		end)
	end
	return o
end)
group("interactions", function()
	return Aero.interactions(Aero.buildAero(base), { hF = 25, hR = 60 })
end)
if not next(only) or only.dyn or only.hand then
	local w = Circuits.defaultWeather("silverstone", 0)
	local v = Vehicle.buildVehicle(base, Vehicle.airDensity(w))
	group("dyn", function()
		local o = {}
		for k, s in Dyn.SCENARIOS do
			local r = Dyn.simulateDynamics(v, k, s.def, w, "soft", 20)
			o[k] = { metrics = JS.map(r.metrics, function(m)
				return { m.label, m.value }
			end), ch = pick(r.ch, 6) }
		end
		return o
	end, 1e-4, 1e-3)
	group("hand", function()
		local st = { cond = w, compound = "soft", fuel = 20 }
		return { lat = JS.map({ 30, 60, 90 }, function(q)
			return Hand.lateralLimit(v, q, st)
		end), env = Hand.envelope(v, 60, st, 19) }
	end)
end
if not next(only) or only.race or only.mc or only.plans then
	local f = file("monza")
	local w = wx(f)
	local v, tr = Vehicle.buildVehicle(base, Vehicle.airDensity(w)), T(f, 4)
	group("race", function()
		local r = Race.simulateRace(v, tr, w, { laps = 12, start = "medium", stops = { { lap = 6, compound = "hard" } }, pitLoss = 21, weather = {}, fuelMargin = 0.5, seed = 7, noise = 0.08 })
		return { total = r.total, best = r.best, fuelUsed = r.fuelUsed, laps = JS.map(r.laps, function(q)
			return q.time
		end) }
	end)
	group("mc", function()
		return Race.monteCarlo(v, tr, w, "soft", 6, 11, { lift = 0.05, drag = 0.04 })
	end)
	group("plans", function()
		return JS.slice(Race.planStrategies(v, tr, w, Circuits.CIRCUIT.monza.laps, 21), 0, 4)
	end)
end
group("opt", function()
	local sp = { n = 4, cats = { 3, 5 } }
	local function goal(p)
		local a = 0
		for i, x in p.x do
			a += (x - 0.2 - 0.15 * (i - 1)) ^ 2
		end
		return { a + 0.1 * math.abs((p.c[1] or 0) - 1) + 0.05 * math.abs((p.c[2] or 0) - 3), p.x[1] + 0.2 * p.x[2] }
	end
	local start = { x = { 0.5, 0.5, 0.5, 0.5 }, c = { 0, 0 } }
	local o = {}
	for k, m in
		{
			grid = Opt.gridSearch({ n = 2, cats = {} }, 5),
			latin = Opt.latin(sp, 40, 3),
			cma = Opt.cmaes({ n = 4, cats = {} }, start.x, 240, 5),
			de = Opt.evolution(sp, start, 320, 9),
			nsga = Opt.nsga2(sp, start, 320, 13),
		}
	do
		local all, guard = {}, 0
		while not m.done() and guard < 60 do
			guard += 1
			local q = m.ask()
			if #q == 0 then
				break
			end
			local s = JS.map(q, goal)
			for i, p in q do
				table.insert(all, { p = p, s = s[i] })
			end
			m.tell(s)
		end
		local b = all[1]
		for _, q in all do
			if q.s[1] < b.s[1] then
				b = q
			end
		end
		o[k] = { n = #all, best = b.s[1], x = b.p.x, last = all[#all].p.x }
	end
	return o
end)
group("road", function()
	local o = {}
	for _, id in { "monaco", "spa", "suzuka" } do
		local P = PathM.Path.new(file(id))
		local R = PathM.roadOf(P, PathM.lookOf(id))
		o[id] = { n = P.n, x = s24(P.x), y = s24(P.y), h = s24(P.h), hw = s24(P.hw), bank = s24(P.bank), extL = s24(R.ext[1]), extR = s24(R.ext[2]), kerbL = s24(R.kerb[1]), gravelR = s24(R.gravel[2]) }
	end
	return o
end, 1e-5, 1e-4)
group("drive", function()
	local o = {}
	for _, id in { "albert-park", "monaco", "spa" } do
		local f = file(id)
		local w = wx(f)
		local rho = Vehicle.airDensity(w)
		local v, P = Vehicle.buildVehicle(base, rho), PathM.Path.new(f)
		local road = PathM.roadOf(P, PathM.lookOf(id))
		local lp = Lap.simulateLap(v, T(f), { mode = "qualifying", compound = "soft", fuel = 5, cond = w, detail = true })
		local c = Drive.DriveCar.new(road, Drive.driveSpec(v, rho, f, Circuits.CIRCUIT[id], Circuits.traitsOf(id), w, "soft", lp), Drive.HELP_ALL, f.sectors)
		c:roll()
		local t, at, t0 = 0, {}, os.clock()
		while c.last == nil and t < 200 do
			c:step(1 / 60, Drive.autopilot(c, lp, 0.96))
			t += 1 / 60
			if #at < 8 and t >= (#at + 1) * 5 then
				table.insert(at, { c.s, c.u, c.l, c.gear })
			end
		end
		print(string.format("     %s: %.2f s lap, %.0f times faster than real time", id, c.last or -1, t / (os.clock() - t0)))
		o[id] = { last = c.last, best = c.best, sim = lp.time, socMJ = c.soc / 1e6, at = at }
	end
	return o
end, 1e-3, 1e-2)
group("wavelet", function()
	local y = JS.build(512, function(_, i)
		return math.sin(i * 0.3) + 0.5 * math.sin(i * 0.05)
	end)
	return Wav.scalogram(y, 0.01, { 1, 2, 4, 8 }, 16)
end, 1e-5, 1e-5)
group("partOfNode", function()
	return Parts.PART_OF_NODE
end)
group("partCount", function()
	return #Parts.PARTS
end)
print(if bad == 0 then "PASS: the Luau engine matches the original" else `{bad} differences`)
process.exit(if bad == 0 then 0 else 1)
