-- Runs the engine for the labs. Counterpart of aero/src/workers/sim.worker.ts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Circuits = require(Shared.data.Circuits)
local Aero = require(Shared.engine.Aero)
local Vehicle = require(Shared.engine.Vehicle)
local Lap = require(Shared.engine.Lap)
local Dynamics = require(Shared.engine.Dynamics)
local JS = require(Shared.engine.JS)
local Race = require(Shared.engine.Race)

local Sim = {}
Sim.slice = 0.008 -- seconds of calculation before the next frame gets its turn

-- A lap is solved in slices of a few milliseconds, one lap at a time because the solver reuses its working memory.
local resumed, solving, worker = 0, false, false
JS.rest = function()
	if os.clock() - resumed > Sim.slice then
		task.wait()
		if worker then
			task.desynchronize()
		end
		resumed = os.clock()
	end
end
--- Called in a worker thread of the crew, which must ask to run beside the others again after every pause.
function Sim.parallel()
	worker = true
end
local solve = Lap.simulateLap
Lap.simulateLap = function(...)
	while solving do
		task.wait()
	end
	solving = true
	resumed = os.clock()
	local ok, r = pcall(solve, ...)
	solving = false
	if not ok then
		error(r, 0)
	end
	return r
end

local function keeper(size)
	local map, order = {}, {}
	return function(key, make)
		local v = map[key]
		if v == nil then
			v = make()
			map[key] = v
			table.insert(order, key)
			if #order > size then
				map[table.remove(order, 1)] = nil
			end
		end
		return v
	end
end
local models, maps, cars, tracks = keeper(16), keeper(16), keeper(16), keeper(8)

function Sim.model(c)
	return models(Config.configHash(c), function()
		return Aero.buildAero(c)
	end)
end
-- The ride heights at which the lap's downforce table is worked out, metres. Downforce falls away steeply once the rear is below 28 mm,
-- and the original's table has two points there: it is 5 % out on average and up to 48 %. These keep within 1.3 % (tests/ui/table).
local HF, HR = { 0.003, 0.009, 0.014, 0.02, 0.03, 0.06 }, { 0.01, 0.016, 0.018, 0.02, 0.022, 0.024, 0.026, 0.028, 0.031, 0.035, 0.045, 0.06, 0.1 }
Sim.HF, Sim.HR = HF, HR
function Sim.map(c)
	return maps(Config.configHash(c), function()
		local m = Sim.model(c)
		local o = { hF = HF, hR = HR, lF = { {}, {} }, lR = { {}, {} }, d = { {}, {} }, model = m }
		for q = 1, 2 do
			local lF, lR, d, k = o.lF[q], o.lR[q], o.d[q], 0
			for _, f in HF do
				for _, r in HR do
					local e = Aero.evalAero(m, { hF = f, hR = r, mode = q - 1 })
					k += 1
					lF[k], lR[k], d[k] = e.lF, e.lR, e.d
				end
			end
		end
		-- the cooling air is read where the original reads it
		local air = Aero.evalAero(m, { hF = 0.031, hR = 0.038, mode = 0 }).cooling
		o.cool = { ca = air.inlet * air.vr, exit = air.exit }
		return o
	end)
end
function Sim.vehicle(c, rho)
	rho = rho or 1.18
	return cars(string.format("%s:%.3f", Config.configHash(c), rho), function()
		return Vehicle.buildVehicle(c, rho, Sim.map(c))
	end)
end
function Sim.track(id, step)
	return tracks(`{id}:{step}`, function()
		return Lap.buildTrack(Circuits.load(id), Circuits.CIRCUIT[id], Circuits.traitsOf(id), step)
	end)
end
--- Front grip over rear grip along a lap. The lap solver works it out for every corner but does not write the channel.
local function balance(r, V, T, o)
	local c, cond, rho = r.ch, o.cond, Vehicle.airDensity(o.cond)
	local C = Vehicle.COMPOUNDS[o.compound]
	local base = Vehicle.TUNE.mu * C.mu * (1 - 0.0055 * T.soft) * T.grip * cond.evolution * Vehicle.wetFactor(o.compound, cond.wetness)
	local m = V.mass + (if o.mode == "qualifying" then -2 else 0) + o.fuel
	local wx, wy = math.cos(math.rad(cond.windDir)) * cond.wind, math.sin(math.rad(cond.windDir)) * cond.wind
	local mF, mR = base * (1 - T.bumps * V.bumpF) * V.muFy, base * (1 - T.bumps * V.bumpR) * V.muRy
	local out, used = table.create(#c.s, 1), table.create(#c.s, 0)
	for i, u in c.v do
		local b, k = T.bank[i], math.abs(T.k[i])
		local w = math.max(u + wx * math.cos(T.heading[i]) + wy * math.sin(T.heading[i]), 5)
		local q = 0.5 * rho * w * w
		Lap.aeroAt(V, w, c.mode[i], 0)
		local Q = Lap.Q
		local N = m * (9.81 * math.cos(b) + u * u * (T.kz[i] + k * math.sin(b)))
		local zF, zR = N * V.wdF + q * Q.lF, N * (1 - V.wdF) + q * Q.lR
		local D = m * math.max(u * u * k * math.cos(b) - 9.81 * math.sin(b), 0) * Vehicle.H_CG / Vehicle.TRACK
		local cF, cR = Lap.axle(zF, D * V.rollF, Lap.Z0F) * mF, Lap.axle(zR, D * (1 - V.rollF), Lap.Z0R) * mR
		local pull = math.min(0.95, (q * Q.d + V.crr * (zF + zR)) / (cR * V.muRx / V.muRy))
		out[i] = (cF / V.wdF) / (cR * math.sqrt(1 - pull * pull) / (1 - V.wdF))
		-- how much of its grip the harder-worked axle uses, sideways and lengthways together
		local ax = c.ax[i] * 9.81
		local fx = m * (ax + 9.81 * T.grade[i]) + q * Q.d + V.crr * (zF + zR)
		local shift, side = m * ax * Vehicle.H_CG / Vehicle.WB, D * Vehicle.TRACK / Vehicle.H_CG
		cF = Lap.axle(math.max(200, zF - shift), D * V.rollF, Lap.Z0F) * mF
		cR = Lap.axle(math.max(200, zR + shift), D * (1 - V.rollF), Lap.Z0R) * mR
		local fF, fR = if fx < 0 then fx * V.bias else 0, if fx < 0 then fx * (1 - V.bias) else fx
		fF, fR = fF * V.muFy / V.muFx, fR * V.muRy / V.muRx
		-- between two samples the sum can pass the limit by a few per cent
		used[i] = math.min(100, 100 * math.max(math.sqrt(fF * fF + (side * V.wdF) ^ 2) / cF, math.sqrt(fR * fR + (side * (1 - V.wdF)) ^ 2) / cR))
	end
	c.bal, c.grip = out, used
end
function Sim.lap(c, circuit, opts)
	local V, T = Sim.vehicle(c, Vehicle.airDensity(opts.cond)), Sim.track(circuit, 1)
	local r = Lap.simulateLap(V, T, opts)
	if r.ch then
		balance(r, V, T, opts)
	end
	return r
end
function Sim.race(c, circuit, cond, plan, progress)
	return Race.simulateRace(Sim.vehicle(c, Vehicle.airDensity(cond)), Sim.track(circuit, 2), cond, plan, function(i)
		if i % 3 == 0 then
			if progress then
				progress(i / plan.laps)
			end
			task.wait()
		end
	end)
end
function Sim.plan(c, circuit, cond, laps, pitLoss)
	return Race.planStrategies(Sim.vehicle(c, Vehicle.airDensity(cond)), Sim.track(circuit, 2), cond, laps, pitLoss)
end
function Sim.monteCarlo(c, circuit, cond, compound, n, seed, progress)
	local V = Sim.vehicle(c, Vehicle.airDensity(cond))
	local r = Aero.evalAero(V.map.model, { hF = 0.02, hR = 0.036 })
	local u = Aero.aeroUncertainty(r)
	return Race.monteCarlo(V, Sim.track(circuit, 1), cond, compound, n, seed, { lift = u.l / r.l, drag = u.d / r.d }, function(k)
		if progress then
			progress(k / n)
		end
		JS.rest()
	end)
end
--- Lateral grip in g at 220 km/h on a flat road.
function Sim.cornerG(V)
	local v = 61.1
	local q, a, i = 0.5 * 1.17 * v * v, V.att[1][2], 21
	return 1.55 * (1 + q * (a.lF[i] + a.lR[i]) / (V.mass * 9.81)) * math.min(1, 1 - math.abs(V.rollF - 0.53) * 0.15)
end
--- Figures of one candidate car over several circuits.
function Sim.candidate(c, circuits, compound, fuel, race, conds)
	local W = {}
	for i, id in circuits do
		W[i] = conds and conds[id] or Circuits.defaultWeather(id, Circuits.load(id).zMin)
	end
	local V = Sim.vehicle(c, Vehicle.airDensity(W[1]))
	JS.rest()
	local a = Aero.evalAero(V.map.model, { hF = V.att[1][2].hF[21], hR = V.att[1][2].hR[21] })
	local on = if c.setup.activeAero > 0.5 then 1 else 0
	local s = Aero.evalAero(V.map.model, { hF = V.att[2][2].hF[29], hR = V.att[2][2].hR[29], mode = on })
	local out = { lap = {}, vMax = 0, wear = 0, energy = 0, balance = 0, derate = 1, work = 0 }
	local sum = 0
	for i, id in circuits do
		-- as many passes as the lap on the other screens, so that a car has the same time everywhere
		local r = Lap.simulateLap(V, Sim.track(id, 1), { mode = if race then "race" else "qualifying", compound = compound, cond = W[i], fuel = fuel })
		out.lap[i] = r.time
		sum += r.time
		out.work += r.fuelUsed * 20.6 + r.energy.deployed / 1e6
		out.vMax = math.max(out.vMax, r.vMax * 3.6)
		out.wear += r.wearLap
		out.energy += r.energy.deployed / 1e6
		out.balance += r.balance
		out.derate = math.min(out.derate, r.derate)
	end
	local n = #circuits
	out.mean, out.wear, out.energy, out.balance, out.work = sum / n, out.wear / n, out.energy / n, out.balance / n, out.work / n
	out.corner, out.cdaStraight, out.clCorner, out.ld, out.heave, out.mass, out.problems = Sim.cornerG(V), s.d, a.l, a.ld, V.heave, V.mass, #V.problems
	return out
end
--- One job of the crew: figures for some cars, or the spread of one car's lap times.
function Sim.work(kind, q, tell)
	if kind == "cars" then
		local out = {}
		for i, c in q.cars do
			out[i] = Sim.candidate(c, q.circuits, q.compound, q.fuel, q.race, q.conds)
			if tell then
				tell(i / #q.cars)
			end
		end
		return out
	elseif kind == "mc" then
		return Sim.monteCarlo(q.car, q.circuit, q.cond, q.compound, q.n, q.seed, tell)
	end
	error(`There is no job called {kind}`, 0)
end
--- Loads what a job needs from other modules.
function Sim.prepare(kind, q)
	if kind == "cars" then
		q.conds = q.conds or {}
		for _, id in q.circuits do
			q.conds[id] = q.conds[id] or Circuits.defaultWeather(id, Circuits.load(id).zMin)
			Sim.track(id, 1)
		end
	elseif kind == "mc" then
		Sim.track(q.circuit, 1)
	end
end
function Sim.dynamics(c, scenario, param, cond, compound, fuel)
	return Dynamics.simulateDynamics(Sim.vehicle(c, Vehicle.airDensity(cond)), scenario, param, cond, compound, fuel)
end
function Sim.interactions(c, hF, hR, mode, yaw)
	local m, p = Sim.model(c), { hF = hF, hR = hR, mode = mode, yaw = yaw }
	return Aero.interactions(m, p), Aero.aeroUncertainty(Aero.evalAero(m, p))
end

return Sim
