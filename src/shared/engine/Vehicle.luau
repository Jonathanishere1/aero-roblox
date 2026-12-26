--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/vehicle.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.JS)
local AeroM = require(script.Parent.Aero)
local ComponentsM = require(script.Parent.Parent.data.Components)
local TypesM = require(script.Parent.Parent.data.Types)
local MathM = require(script.Parent.Math)
local RulesM = require(script.Parent.Rules)
local wetFactor, attitude, buildVehicle, icePower, gearFor, cooling

local WB = 3.4
local TRACK = 1.62
local H_CG = 0.272
local RW = 0.355
-- Air density from pressure, temperature and humidity.
local function airDensity(c)
	local T = c.airTemp + 273.15
	local es = 610.94 * math.exp(17.625 * c.airTemp / (c.airTemp + 243.04)) * c.humidity / 100
	return (c.pressure * 100 - es) / (287.05 * T) + es / (461.5 * T)
end
-- Relative grip, working range and wear rate. AERO estimates, scaled so one dry step is worth roughly 0.5 to 0.7 s a lap.
local COMPOUNDS = {
	soft = { label = "Soft", mu = 1, tOpt = 102, tW = 44, wear = 1.75, wet = { 1, 0.56, 0.3 }, color = "#e3241c" },
	medium = { label = "Medium", mu = 0.985, tOpt = 106, tW = 50, wear = 1, wet = { 1, 0.56, 0.3 }, color = "#f2c511" },
	hard = { label = "Hard", mu = 0.97, tOpt = 111, tW = 56, wear = 0.62, wet = { 1, 0.55, 0.29 }, color = "#e9e9e6" },
	intermediate = { label = "Intermediate", mu = 0.915, tOpt = 72, tW = 46, wear = 1.5, wet = { 1, 0.86, 0.58 }, color = "#37a447" },
	wet = { label = "Wet", mu = 0.855, tOpt = 58, tW = 46, wear = 1.7, wet = { 1, 0.9, 0.76 }, color = "#2a6fd6" },
}
-- Grip multiplier for a compound at a wetness of 0 (dry) to 1 (standing water).
wetFactor = function(c, w)
	local q = COMPOUNDS[c].wet
	return (if w <= 0.5 then q[1] + (q[2] - q[1]) * MathM.smooth(0, 0.5, w) else q[2] + (q[3] - q[2]) * (w - 0.5) * 2)
end
-- Fixed calibration, chosen once against dry 2026 pole times and never tuned per circuit or per team.
local TUNE = { mu = 1.89, load = 0.13, front = 1.03, driver = 0.985, cd = 1, cl = 1, driveEff = 0.955 }
-- Sets the reference car's porpoising index to 0.33.
local HEAVE_K = 0.54
local V_STEP = 3
local V_N = 38
attitude = function(map, cfg, rho, m)
	local s = cfg.setup
	local kF = s.springF * 1000
	local kR = s.springR * 1000
	local ad = math.min(0.8, map.model.t.antidive * 9)
	local as = math.min(0.8, map.model.t.antisquat * 9)
	local o = { lF = 0, lR = 0, d = 0 }
	local sg = 0.0042
	local hi = { lF = 0, lR = 0, d = 0 }
	local lo = { lF = 0, lR = 0, d = 0 }
	local function avg(f, r, mode)
		AeroM.readMap(map, f + sg, r + sg, mode, hi)
		AeroM.readMap(map, f - sg, r - sg, mode, lo)
		o.lF = (hi.lF + lo.lF) / 2
		o.lR = (hi.lR + lo.lR) / 2
		o.d = (hi.d + lo.d) / 2
	end
	return JS.map({ 0, 1 }, function(mode)
		return JS.map({ -4.2, 0, 1.15 }, function(ax0)
			local q = { lF = table.create(V_N, 0), lR = table.create(V_N, 0), d = table.create(V_N, 0), hF = table.create(V_N, 0), hR = table.create(V_N, 0) }
			local hF = s.rhF / 1000
			local hR = s.rhR / 1000
			for i = 0, V_N - 1 do
				local v = i * V_STEP
				local dyn = 0.5 * rho * v * v
				local ax = (if ax0 < 0 then math.min(1, 0.35 + v / 70) else math.max(0.15, 1 - v / 95)) * ax0
				local wt = m * ax * H_CG / WB * MathM.G
				local pF = -wt * (if ax < 0 then 1 - ad else 1) / (kF * 1.6)
				local pR = -wt * (if ax > 0 then 1 - as else 1) / (kR * 1.6)
				for it = 0, 3 do
					avg(hF, hR, mode)
					local a = s.rhF / 1000 - dyn * o.lF / kF - pF
					local b = s.rhR / 1000 - dyn * o.lR / kR + pR
					local function lim(h)
						return (if h > 0.01 then h else 0.01 - 0.006 * (1 - math.exp((h - 0.01) / 0.006)))
					end
					hF = 0.5 * hF + 0.5 * lim(a)
					hR = 0.5 * hR + 0.5 * lim(b)
				end
				avg(hF, hR, mode)
				q.lF[i + 1] = o.lF * TUNE.cl
				q.lR[i + 1] = o.lR * TUNE.cl
				q.d[i + 1] = o.d * TUNE.cd
				q.hF[i + 1] = hF
				q.hR[i + 1] = hR
			end
			return q
		end)
	end)
end
-- Turn a configuration into everything the simulators need.
buildVehicle = function(cfg, rho, map)
	if rho == nil then
		rho = 1.18
	end
	if map == nil then
		map = AeroM.buildMap(cfg)
	end
	local s = cfg.setup
	local problems = {}
	local masses = JS.fromEntries(JS.map(TypesM.CATEGORIES, function(c)
		return { c, ComponentsM.componentMass(c, cfg.parts[c].team, cfg.parts[c].variant) }
	end))
	local dry = ComponentsM.FIXED_MASS
		+ JS.reduce(
			JS.values(
				masses,
				{
					"nose",
					"front_wing",
					"front_suspension",
					"sidepods",
					"engine_cover",
					"floor",
					"diffuser",
					"rear_wing",
					"rear_suspension",
					"power_unit",
					"wheels",
				}
			),
			function(a, b)
				return a + b
			end,
			0
		)
	local mass = math.max(ComponentsM.MIN_MASS, dry)
	local ballast = math.max(0, ComponentsM.MIN_MASS - dry)
	if dry > ComponentsM.MIN_MASS then
		table.insert(problems, ("Car is " .. JS.fixed((dry - ComponentsM.MIN_MASS), 1) .. " kg above the minimum mass, so there is no ballast left to place."))
	end
	local wdF = MathM.clamp(s.massDist / 100, 0.44, 0.46)
	if s.massDist > 46 then
		table.insert(problems, "Front mass share above 46 % breaks the 54 % rear minimum.")
	end
	local kSpF = s.springF * 0.5 * TRACK ^ 2 / 2 * 1000 * math.pi / 180 / 1000
	local kSpR = s.springR * 0.5 * TRACK ^ 2 / 2 * 1000 * math.pi / 180 / 1000
	local kF = s.arbF + kSpF * 0.55
	local kR = s.arbR + kSpR * 0.55
	local pushF = map.model.t.pushF
	local rollF = MathM.clamp(0.62 * kF / (kF + kR) + 0.38 * (0.47 + (if pushF then 0.004 else 0)), 0.3, 0.75)
	local function quad(x, o, c)
		return 1 - c * (x - o) ^ 2
	end
	local camF = quad(s.camberF, -3.35, 0.011)
	local camR = quad(s.camberR, -1.95, 0.016)
	local toeF = quad(s.toeF, -0.09, 0.12)
	local toeR = quad(s.toeR, 0.17, 0.14)
	local pF = quad(s.tyrePressF, 25, 0.0022)
	local pR = quad(s.tyrePressR, 22, 0.0025)
	local att = attitude(map, cfg, rho, mass + 5)
	local st = att[1][2]
	local heave = 0
	for _, i in { 18, 22, 26, 30 } do
		local e = AeroM.evalAero(map.model, { hF = st.hF[i + 1], hR = st.hR[i + 1] })
		heave = math.max(
			heave,
			HEAVE_K
				* 0.5
				* rho
				* (i * V_STEP) ^ 2
				* (e.comp.floor.l + e.comp.diffuser.l)
				/ (0.45 * (st.hF[i + 1] + st.hR[i + 1]))
				/ ((s.springF + s.springR) * 1000)
		)
	end
	local hMin = math.min(table.unpack(st.hF))
	local scrape = math.max(0, (0.0115 - hMin) / 0.0115)
	local pump = 0.55 * math.max(0, heave - 0.3) ^ 1.5 + 1.6 * math.max(0, heave - 0.36) ^ 1.5 + 0.22 * scrape ^ 1.3
	if scrape > 0.12 then
		table.insert(
			problems,
			(
				"The front runs "
				.. JS.fixed((hMin * 1000), 0)
				.. " mm from the road at speed, so the plank would hit it and wear past the legal limit. Raise or stiffen the front."
			)
		)
	end
	if heave > 0.42 then
		table.insert(
			problems,
			"Floor load rises faster than the springs can hold at high speed. Expect porpoising: raise the car, stiffen the heave springs or open the floor edge."
		)
	end
	local stiffF = s.springF / 460
	local stiffR = s.springR / 340
	local function damp(z)
		return 1 + 1.5 * (math.log(z / 72)) ^ 2
	end
	local vs = JS.map(JS.slice({ 0, 0.27, 0.355, 0.44, 0.535, 0.64, 0.755, 0.875, 1 }, 1), function(r)
		return r * 100.5
	end)
	return {
		cfg = cfg,
		map = map,
		pu = ComponentsM.PU[ComponentsM.PU_OF[cfg.parts.power_unit.team]],
		mass = mass,
		ballast = ballast,
		masses = masses,
		wdF = wdF,
		rollF = rollF,
		muFy = camF * toeF * pF * TUNE.front,
		muRy = camR * toeR * pR,
		muFx = pF * (1 - 0.006 * math.abs(s.camberF)),
		muRx = pR * (1 - 0.011 * math.abs(s.camberR)) * (1 - 0.05 * math.max(0, s.toeR - 0.15)),
		bias = s.brakeBias / 100,
		bumpF = 0.026 * stiffF ^ 0.8 * damp(s.dampF) + pump,
		bumpR = 0.028 * stiffR ^ 0.8 * damp(s.dampR) + pump,
		heave = heave,
		crr = 0.0115 * (1 + 0.012 * (25 - s.tyrePressF) + 0.01 * (22 - s.tyrePressR)) + 0.0035 * (math.abs(s.toeF) + math.abs(s.toeR)),
		ratios = JS.map(vs, function(v)
			return (12400 * 2 * math.pi / 60) * RW / v
		end),
		vShift = vs,
		att = att,
		heatF = 1 + 0.035 * (25 - s.tyrePressF) + 0.05 * math.abs(s.camberF + 3) + 0.5 * math.abs(s.toeF),
		heatR = 1 + 0.035 * (22 - s.tyrePressR) + 0.06 * math.abs(s.camberR + 1.7) + 0.4 * math.abs(s.toeR),
		wearF = 1 + 0.1 * math.max(0, -s.camberF - 3) + 0.6 * math.abs(s.toeF),
		wearR = 1 + 0.14 * math.max(0, -s.camberR - 1.6) + 0.5 * math.abs(s.toeR),
		problems = problems,
	}
end
-- Crankshaft power of the combustion engine at an engine speed (full throttle), watts.
icePower = function(pu, rpm, derate)
	if derate == nil then
		derate = 1
	end
	local x = (rpm - pu.nBest) / pu.band
	return (if rpm > RulesM.RULES.revLimit then 0 else RulesM.fuelPower(rpm) * pu.eta * (1 - 0.16 * x * x) * derate)
end
-- Best gear and engine speed for a road speed: the gear giving the most power without passing the working limit.
gearFor = function(v, speed)
	local best = 0
	local bp = -1
	local br = 0
	for g = 0, 7 do
		local rpm = speed / RW * v.ratios[g + 1] * 60 / (2 * math.pi)
		if (rpm > 13200) and (g < 7) then
			continue
		end
		local p = icePower(v.pu, math.max(rpm, 4000)) * (if rpm < 4000 then rpm / 4000 else 1)
		if p > bp then
			bp = p
			best = g
			br = rpm
		end
	end
	return { gear = best + 1, rpm = br }
end
-- Coolant temperature from heat rejected and radiator airflow, and the power reduction above the safe limit.
cooling = function(v, vMean, rho, airTemp, load)
	local ca = v.map.cool.ca
	local flow = rho * (vMean * ca + 0.035 * math.sqrt(vMean))
	local q = 262000 * v.pu.heat * load
	local t = airTemp + q / (flow * 1006 * 0.7)
	return { coolant = t, derate = 1 - MathM.clamp((t - 118) * 0.0065, 0, 0.22), q = q, flow = flow }
end
local function mean(a)
	local s = 0
	for i = 0, #a - 1 do
		s += a[i + 1]
	end
	return s / #a
end

return {
	WB = WB,
	TRACK = TRACK,
	H_CG = H_CG,
	RW = RW,
	airDensity = airDensity,
	COMPOUNDS = COMPOUNDS,
	wetFactor = wetFactor,
	TUNE = TUNE,
	V_STEP = V_STEP,
	V_N = V_N,
	buildVehicle = buildVehicle,
	icePower = icePower,
	gearFor = gearFor,
	cooling = cooling,
	mean = mean,
}
