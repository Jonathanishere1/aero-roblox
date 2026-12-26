--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/race.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.JS)
local MathM = require(script.Parent.Math)
local LapM = require(script.Parent.Lap)
local VehicleM = require(script.Parent.Vehicle)
local simulateRace, planStrategies, monteCarlo

local function wetAt(w, lap)
	if not (#w ~= 0) then
		return 0
	end
	local s = JS.sort(table.clone(w), function(a, b)
		return a.lap - b.lap
	end)
	if lap <= s[1].lap then
		return s[1].wetness
	end
	for i = 1, #s - 1 do
		if lap <= s[i + 1].lap then
			return MathM.lerp(s[i].wetness, s[i + 1].wetness, (lap - s[i].lap) / math.max(1, s[i + 1].lap - s[i].lap))
		end
	end
	return s[#s].wetness
end
local function fresh(c)
	return { wearF = 0, wearR = 0, tF = VehicleM.COMPOUNDS[c].tOpt - 14, tR = VehicleM.COMPOUNDS[c].tOpt - 12 }
end
-- Simulates every lap of a race: fuel burns off, tyres heat and wear, the track can get wet, and stops cost pit-lane time.
simulateRace = function(V, T, cond, p, onLap)
	local probe = LapM.simulateLap(V, T, { mode = "race", compound = p.start, cond = cond, fuel = 55, iters = 4 })
	local startFuel = probe.fuelUsed * p.laps * 1.01 + p.fuelMargin
	local r = MathM.rng(p.seed)
	local fuel = startFuel
	local tyre = fresh(p.start)
	local comp = p.start
	local age = 0
	local total = 0
	local best = 1000000000
	local worst = 0
	local warning = nil
	local laps = {}
	do
		local k = 1
		while k <= p.laps do
			local wet = wetAt(p.weather, k)
			local c = JS.merge(cond, { wetness = wet, evolution = cond.evolution * (0.985 + 0.015 * math.min(1, k / (p.laps * 0.6))) })
			local q = LapM.simulateLap(V, T, { mode = "race", compound = comp, cond = c, fuel = math.max(0.5, fuel), tyre = tyre, iters = 4 })
			age += 1
			local stop = JS.find(p.stops, function(s)
				return (s.lap == k and (k < p.laps))
			end)
			local t = q.time + p.noise * r.n() * 0.18
			if k == 1 then
				t += 5.2
			end
			if stop then
				t += p.pitLoss
			end
			total += t
			fuel -= q.fuelUsed
			if (k > 1) and not stop then
				best = math.min(best, t)
				worst = math.max(worst, t)
			end
			table.insert(
				laps,
				{
					lap = k,
					time = t,
					total = total,
					compound = comp,
					age = age,
					wearF = q.tyre.wearF,
					wearR = q.tyre.wearR,
					fuel = math.max(0, fuel),
					tF = q.tyre.tF,
					tR = q.tyre.tR,
					wetness = wet,
					pit = not not stop,
					vMax = q.vMax,
					deployed = q.energy.deployed,
				}
			)
			tyre = q.tyre
			if (math.max(tyre.wearF, tyre.wearR) >= 0.97) and not (JS.truthy(warning)) then
				warning = "The "
					.. string.lower(VehicleM.COMPOUNDS[comp].label)
					.. " tyres are worn out on lap "
					.. JS.str(k)
					.. ". Stop earlier or start on a harder compound."
			end
			if stop then
				comp = stop.compound
				tyre = fresh(comp)
				age = 0
			end
			if onLap then
				onLap(k)
			end
			k += 1
		end
	end
	return {
		laps = laps,
		total = total,
		startFuel = startFuel,
		fuelUsed = startFuel - fuel,
		best = best,
		worst = worst,
		stops = #JS.filter(p.stops, function(s)
			return s.lap < p.laps
		end),
		warning = warning,
	}
end
-- Finds the quickest dry one and two stop plans from a small table of simulated laps (fuel by wear), then ranks them.
planStrategies = function(V, T, cond, laps, pitLoss)
	local C = { "soft", "medium", "hard" }
	local W = { 0, 0.35, 0.7, 1 }
	local dry = JS.merge(cond, { wetness = 0 })
	local tab = JS.map(C, function(c)
		return JS.map(W, function(w)
			return JS.map({ 5, 95 }, function(fuel)
				local q = LapM.simulateLap(
					V,
					T,
					{ mode = "race", compound = c, cond = dry, fuel = fuel, tyre = JS.merge(fresh(c), { wearF = w, wearR = w }), iters = 4 }
				)
				return { t = q.time, w = math.max(q.tyre.wearF, q.tyre.wearR) - w, f = q.fuelUsed }
			end)
		end)
	end)
	local function at(c, w, fuel)
		local i = 0
		while (i < #W - 2) and (W[i + 2] < w) do
			i += 1
		end
		local a = math.min(1.6, (w - W[i + 1]) / (W[i + 2] - W[i + 1]))
		local b = (fuel - 5) / 90
		local function g(k)
			return MathM.lerp(
				MathM.lerp(tab[c + 1][i + 1][1][k], tab[c + 1][i + 2][1][k], a),
				MathM.lerp(tab[c + 1][i + 1][2][k], tab[c + 1][i + 2][2][k], a),
				b
			)
		end
		return { t = g("t"), w = g("w") }
	end
	local burn = (tab[2][1][1].f + tab[2][1][2].f) / 2
	local function stint(c, from, len)
		local w = 0
		local t = 0
		for k = 0, len - 1 do
			local q = at(c, w, burn * (laps - from - k))
			t += q.t + (if w > 0.85 then (w - 0.85) * 14 else 0)
			w += q.w
		end
		return (if w > 1.08 then 1000000000 else t)
	end
	local memo = {}
	local function S(c, f, l)
		local k = JS.str(c) .. "," .. JS.str(f) .. "," .. JS.str(l)
		local v = memo[k]
		if v == nil then
			v = stint(c, f, l)
			memo[k] = v
		end
		return v
	end
	local out = {}
	local st = math.max(1, math.floor(laps / 30 + 0.5))
	for a = 0, 2 do
		for b = 0, 2 do
			if a ~= b then
				local best = 1000000000
				local at1 = 0
				for x = math.ceil(laps * 0.15), math.ceil(laps * 0.85) - 1, st do
					local t = S(a, 0, x) + S(b, x, laps - x) + pitLoss
					if t < best then
						best = t
						at1 = x
					end
				end
				if best < 100000000 then
					table.insert(out, { start = C[a + 1], stops = { { lap = at1, compound = C[b + 1] } }, total = best })
				end
			end
			for c = 0, 2 do
				if (a == b) and (b == c) then
					continue
				end
				local best = 1000000000
				local x1 = 0
				local x2 = 0
				for x = math.ceil(laps * 0.12), math.ceil(laps * 0.6) - 1, st * 2 do
					for y = x + math.ceil(laps * 0.15), math.ceil(laps * 0.9) - 1, st * 2 do
						local t = S(a, 0, x) + S(b, x, y - x) + S(c, y, laps - y) + 2 * pitLoss
						if t < best then
							best = t
							x1 = x
							x2 = y
						end
					end
				end
				if best < 100000000 then
					table.insert(out, { start = C[a + 1], stops = { { lap = x1, compound = C[b + 1] }, { lap = x2, compound = C[c + 1] } }, total = best })
				end
			end
		end
	end
	return JS.slice(
		JS.sort(out, function(p, q)
			return p.total - q.total
		end),
		0,
		6
	)
end
-- Monte Carlo over model and track uncertainty. Reports the spread and which uncertainty drives it.
monteCarlo = function(V, T, cond, compound, n, seed, sig, onStep)
	local r = MathM.rng(seed)
	local times = {}
	local vMax = {}
	local X = {}
	for k = 0, n - 1 do
		local x = { 1 + r.n() * 0.012, 1 + r.n() * sig.lift, 1 + r.n() * sig.drag, r.n() * 3.5, math.max(0, 1.6 + r.n() * 1.2), r.u() * 360, r.n() * 0.0022 }
		local q = LapM.simulateLap(
			V,
			T,
			{
				mode = "qualifying",
				compound = compound,
				cond = JS.merge(cond, { trackTemp = cond.trackTemp + x[4], wind = cond.wind + x[5], windDir = x[6] }),
				fuel = 6,
				iters = 3,
				grip = x[1],
				lift = x[2],
				drag = x[3],
			}
		)
		table.insert(times, (q.time * (1 + x[7])))
		table.insert(vMax, (q.vMax * 3.6))
		table.insert(X, x)
		if (JS.rem(k, 10)) == 9 then
			if onStep then
				onStep(k + 1)
			end
		end
	end
	local m = JS.reduce(times, function(a, b)
		return a + b
	end, 0) / n
	local sd = math.sqrt(JS.reduce(times, function(a, b)
		return a + (b - m) ^ 2
	end, 0) / (n - 1))
	local s = JS.sort(table.clone(times), function(a, b)
		return a - b
	end)
	local function q(p)
		return s[(math.min(n - 1, math.floor(p * (n - 1) + 0.5))) + 1]
	end
	local function corr(i)
		local a = JS.map(X, function(x)
			return x[i + 1]
		end)
		local ma = JS.reduce(a, function(p, c)
			return p + c
		end, 0) / n
		local c = 0
		local v = 0
		for k = 0, n - 1 do
			c += (a[k + 1] - ma) * (times[k + 1] - m)
			v += (a[k + 1] - ma) ^ 2
		end
		return c / math.sqrt((if (v * sd * sd * (n - 1)) ~= 0 then v * sd * sd * (n - 1) else 1))
	end
	return {
		times = times,
		vMax = vMax,
		mean = m,
		sd = sd,
		p5 = q(0.05),
		p50 = q(0.5),
		p95 = q(0.95),
		seed = seed,
		drivers = JS.sort(
			JS.map({ "Tyre grip", "Downforce model", "Drag model", "Track temperature", "Wind strength", "Wind direction", "Driver" }, function(name, i)
				return { name = name, corr = corr(i) }
			end),
			function(a, b)
				return math.abs(b.corr) - math.abs(a.corr)
			end
		),
	}
end

return {
	wetAt = wetAt,
	simulateRace = simulateRace,
	planStrategies = planStrategies,
	monteCarlo = monteCarlo,
}
