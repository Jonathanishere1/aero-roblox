--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/dynamics.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Time-domain vehicle model for the dynamics laboratory: planar motion, roll, pitch, heave and four tyres, fourth-order Runge-Kutta at 1 ms.
local JS = require(script.Parent.JS)
local MathM = require(script.Parent.Math)
local VehicleM = require(script.Parent.Vehicle)
local RulesM = require(script.Parent.Rules)
local simulateDynamics, metricsFor

local SCENARIOS = {
	accelerate = {
		label = "Acceleration",
		text = "Full throttle from the chosen speed in a straight line, with electrical deployment.",
		param = "Start speed",
		unit = "km/h",
		min = 20,
		max = 250,
		step = 5,
		def = 60,
		dur = 9,
	},
	brake = {
		label = "Braking",
		text = "Threshold braking in a straight line from the chosen speed.",
		param = "Start speed",
		unit = "km/h",
		min = 100,
		max = 345,
		step = 5,
		def = 310,
		dur = 3.6,
	},
	skidpad = {
		label = "Steady cornering",
		text = "Steering winds on slowly at constant speed until an axle saturates. The slope shows understeer or oversteer.",
		param = "Speed",
		unit = "km/h",
		min = 60,
		max = 290,
		step = 5,
		def = 180,
		dur = 8,
	},
	step = {
		label = "Step steer",
		text = "A sudden steering input at constant speed. Shows response time, overshoot and damping.",
		param = "Speed",
		unit = "km/h",
		min = 80,
		max = 310,
		step = 5,
		def = 240,
		dur = 2.6,
	},
	stability = {
		label = "High-speed stability",
		text = "A side gust hits the car at speed with the steering held straight. A stable car settles by itself.",
		param = "Speed",
		unit = "km/h",
		min = 150,
		max = 340,
		step = 5,
		def = 300,
		dur = 3,
	},
	kerb = {
		label = "Kerb strike",
		text = "The right-hand wheels cross a 45 mm kerb. Shows suspension travel and tyre load variation.",
		param = "Speed",
		unit = "km/h",
		min = 60,
		max = 280,
		step = 5,
		def = 150,
		dur = 1.8,
	},
}
local DYN = {
	"t",
	"v",
	"ax",
	"ay",
	"yaw",
	"beta",
	"steer",
	"roll",
	"pitch",
	"hF",
	"hR",
	"zFL",
	"zFR",
	"zRL",
	"zRR",
	"xFL",
	"xFR",
	"xRL",
	"xRR",
	"fxF",
	"fxR",
	"fyF",
	"fyR",
	"uF",
	"uR",
	"aeroF",
	"aeroR",
	"drag",
	"us",
	"x",
	"y",
	"psi",
	"power",
}
simulateDynamics = function(V, sc, param, cond, compound, fuel, wear)
	if wear == nil then
		wear = 0
	end
	local D = SCENARIOS[sc]
	local s = V.cfg.setup
	local rho = VehicleM.airDensity(cond)
	local m = V.mass + fuel
	local wF = V.wdF
	local a = VehicleM.WB * (1 - wF)
	local b = VehicleM.WB * wF
	local Iz = 980 + fuel * 1.1
	local Ixx = 118
	local Iyy = 760
	local ms = m - 118
	local C = VehicleM.COMPOUNDS[compound]
	local mu = VehicleM.TUNE.mu
		* C.mu
		* VehicleM.wetFactor(compound, cond.wetness)
		* cond.evolution
		* (1 - 0.042 * wear - 0.3 * math.max(0, wear - 0.55) ^ 2)
		* 0.985
	local kF = s.springF * 1000
	local kR = s.springR * 1000
	local cF = 2 * s.dampF / 100 * math.sqrt(kF * ms * wF) * 0.8
	local cR = 2 * s.dampR / 100 * math.sqrt(kR * ms * (1 - wF)) * 0.8
	local krF = (s.arbF * 1000 + kF * 0.25 * VehicleM.TRACK ^ 2 / 2 * MathM.D2R) / MathM.D2R * 0.5
	local krR = (s.arbR * 1000 + kR * 0.25 * VehicleM.TRACK ^ 2 / 2 * MathM.D2R) / MathM.D2R * 0.5
	local crF = krF * 0.034 * s.dampF / 70
	local crR = krR * 0.034 * s.dampR / 65
	local function aero(v, hf, hr)
		local x = math.min(v / VehicleM.V_STEP, VehicleM.V_N - 1.001)
		local i = math.floor(x)
		local f = x - i
		local A = V.att[1][2]
		local q = 0.5 * rho * v * v
		local function g(k)
			return A[k][i + 1] + (A[k][i + 2] - A[k][i + 1]) * f
		end
		local dF = MathM.clamp((g("hF") - hf) * 9, -0.12, 0.1)
		local dR = MathM.clamp((g("hR") - hr) * 5, -0.12, 0.1)
		return { F = q * g("lF") * (1 + dF), R = q * g("lR") * (1 + dR), D = q * g("d") }
	end
	local hT = VehicleM.H_CG - 0.06
	local v0 = param / 3.6
	local kt = 270000
	local X = { v0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
	local st0 = aero(v0, s.rhF / 1000, s.rhR / 1000)
	X[6] = -st0.F / kF
	X[8] = -st0.R / kR
	local dt = 0.001
	local N = math.floor(D.dur / dt + 0.5)
	local keep = 5
	local M = math.floor(N / keep)
	local ch = JS.fromEntries(JS.map(DYN, function(k)
		return { k, table.create(M, 0) }
	end))
	local function road(t, axleX, right)
		if (sc ~= "kerb") or not right then
			return 0
		end
		local d = (t - 0.35) * v0 - axleX
		return (if (d > 0) and (d < 4.2) then 0.045 * MathM.smooth(0, 0.5, d) * (1 - MathM.smooth(3.7, 4.2, d)) else 0)
	end
	local ax = 0
	local ay = 0
	local L = {}
	local nl = { delta = 0 }
	local function steer(t)
		return (
			if sc == "skidpad"
				then math.max(0, t - 0.3) * 1.05 * MathM.D2R * MathM.clamp((55 / math.max(v0, 12)) ^ 1.3, 0.35, 3)
				elseif sc == "step" then MathM.smooth(0.25, 0.33, t) * 0.95 * MathM.D2R * MathM.clamp((60 / v0) ^ 1.6, 0.3, 3)
				else 0
		)
	end
	local function deriv(x, t)
		local u = math.max(x[1], 2)
		local vy = x[2]
		local r = x[3]
		local ph = x[4]
		local zf = x[6]
		local zr = x[8]
		local hf = s.rhF / 1000 + zf
		local hr = s.rhR / 1000 + zr
		local A = aero(u, hf, hr)
		local d = steer(t)
		nl.delta = d
		local wt = m * ax * hT / VehicleM.WB
		local function bump(h)
			return (if h < 0.009 then (0.009 - h) * 9000000 else 0)
		end
		local FF = m * MathM.G * wF + A.F
		local FR = m * MathM.G * (1 - wF) + A.R
		local q1 = road(t, 0, true) / VehicleM.TRACK
		local q2 = road(t, VehicleM.WB, true) / VehicleM.TRACK
		local rf = krF * (ph + q1) + crF * x[5]
		local rr = krR * (ph + q2) + crR * x[5]
		local gF = m * ay * wF * 0.062 / VehicleM.TRACK
		local gR = m * ay * (1 - wF) * 0.07 / VehicleM.TRACK
		local kb = { road(t, 0, false), road(t, 0, true), road(t, VehicleM.WB, false), road(t, VehicleM.WB, true) }
		local zd = {
			(FF - wt) / 2 - rf / VehicleM.TRACK - gF + kb[1] * kt * 0.55,
			(FF - wt) / 2 + rf / VehicleM.TRACK + gF + kb[2] * kt * 0.55,
			(FR + wt) / 2 - rr / VehicleM.TRACK - gR + kb[3] * kt * 0.55,
			(FR + wt) / 2 + rr / VehicleM.TRACK + gR + kb[4] * kt * 0.55,
		}
		local Z = JS.map(zd, function(z)
			return math.max(0, z)
		end)
		local function lim(z, z0, k)
			return math.max(0.2 * z, z * (1 - VehicleM.TUNE.load * (z - z0) / z0)) * mu * k
		end
		local mf = V.muFy
		local mr = V.muRy
		local capF = lim(Z[1], 3600, mf) + lim(Z[2], 3600, mf)
		local capR = lim(Z[3], 5000, mr) + lim(Z[4], 5000, mr)
		local gust = 0
		if sc == "stability" then
			gust = MathM.smooth(0.3, 0.36, t) * (1 - MathM.smooth(0.75, 0.85, t)) * 14
		end
		local af = d - math.atan2(vy + a * r, u)
		local ar = -math.atan2(vy - b * r, u)
		local function P(al, B)
			return math.sin(1.55 * math.atan(B * al))
		end
		local Bf = 15.5
		local Br = 17.5
		local fF = 0
		local fR = 0
		local pow = 0
		if sc == "accelerate" then
			pow = VehicleM.icePower(V.pu, math.max(4200, VehicleM.gearFor(V, u).rpm)) * VehicleM.TUNE.driveEff
				+ RulesM.deployLimit(u, "base", true) * V.pu.ersEta * VehicleM.TUNE.driveEff
			fR = math.min(pow / u, capR * 0.96)
		elseif (sc == "brake") and (u > 6) then
			local T = math.min(capF * 0.97 / V.bias, capR * 0.97 / (1 - V.bias))
			local k = MathM.smooth(0, 0.12, t)
			fF = -T * V.bias * k
			fR = -T * (1 - V.bias) * k
		elseif sc ~= "brake" then
			fR = MathM.clamp(A.D + V.crr * (FF + FR) + (v0 - u) * m * 2.2, 0, capR * 0.9)
		end
		local ef = math.sqrt(math.max(0.05, 1 - (fF / math.max(1, capF)) ^ 2))
		local er = math.sqrt(math.max(0.05, 1 - (fR / math.max(1, capR)) ^ 2))
		local sl = 0.16
		local yf = capF * ef * P(x[13], Bf)
		local yr = capR * er * P(x[14], Br)
		local side = gust * u * rho * 1.35
		local X_ = fF * math.cos(d) - yf * math.sin(d) + fR - A.D - V.crr * (FF + FR)
		local Y = yf * math.cos(d) + fF * math.sin(d) + yr + side
		local du = X_ / m + vy * r
		local dv = Y / m - u * r
		local dr = (a * (yf * math.cos(d) + fF * math.sin(d)) - b * yr - side * 0.28) / Iz
		ax = X_ / m
		ay = Y / m
		local roll2 = (ms * ay * hT - krF * (ph + q1) - krR * (ph + q2) - (crF + crR) * x[5]) / Ixx
		local jF = (kb[1] + kb[2]) * 0.5 * kF * 0.55
		local jR = (kb[3] + kb[4]) * 0.5 * kR * 0.55
		local fz = (-A.F - kF * zf - cF * x[7] - m * ax * hT / VehicleM.WB * -1 * (if ax < 0 then -0.6 else -0.64) * -1 + bump(hf) + jF) / (ms * wF)
		local rz = (-A.R - kR * zr - cR * x[9] - m * ax * hT / VehicleM.WB * 0.62 + bump(hr) + jR) / (ms * (1 - wF))
		L = JS.merge({
			Z0 = Z[1],
			Z1 = Z[2],
			Z2 = Z[3],
			Z3 = Z[4],
			fF = fF,
			fR = fR,
			yf = yf,
			yr = yr,
			uF = JS.hypot(fF, yf) / math.max(1, capF),
			uR = JS.hypot(fR, yr) / math.max(1, capR),
			aF = A.F,
			aR = A.R,
			D = A.D,
			pow = fR * u,
		})
		return {
			du,
			dv,
			dr,
			x[5],
			roll2,
			x[7],
			fz,
			x[9],
			rz,
			u * math.cos(x[12]) - vy * math.sin(x[12]),
			u * math.sin(x[12]) + vy * math.cos(x[12]),
			r,
			(af - x[13]) * u / sl,
			(ar - x[14]) * u / (sl * 1.1),
		}
	end
	local function add(x, k, h)
		return JS.map(x, function(v, i)
			return v + k[i + 1] * h
		end)
	end
	for i = 0, N - 1 do
		JS.rest()
		local t = i * dt
		local k1 = deriv(X, t)
		if (JS.rem(i, keep)) == 0 then
			local j = i / keep
			if j < M then
				local o = ch
				o.t[j + 1] = t
				o.v[j + 1] = X[1] * 3.6
				o.ax[j + 1] = ax / MathM.G
				o.ay[j + 1] = ay / MathM.G
				o.yaw[j + 1] = X[3] / MathM.D2R
				o.beta[j + 1] = math.atan2(X[2], math.max(X[1], 2)) / MathM.D2R
				o.steer[j + 1] = nl.delta / MathM.D2R
				o.roll[j + 1] = X[4] / MathM.D2R
				o.hF[j + 1] = s.rhF + X[6] * 1000
				o.hR[j + 1] = s.rhR + X[8] * 1000
				o.pitch[j + 1] = math.atan2(X[8] - X[6], VehicleM.WB) / MathM.D2R
				o.zFL[j + 1] = L.Z0
				o.zFR[j + 1] = L.Z1
				o.zRL[j + 1] = L.Z2
				o.zRR[j + 1] = L.Z3
				local tr = VehicleM.TRACK / 2 * math.tan(X[4]) * 1000
				o.xFL[j + 1] = -X[6] * 1000 - tr
				o.xFR[j + 1] = -X[6] * 1000 + tr
				o.xRL[j + 1] = -X[8] * 1000 - tr
				o.xRR[j + 1] = -X[8] * 1000 + tr
				o.fxF[j + 1] = L.fF
				o.fxR[j + 1] = L.fR
				o.fyF[j + 1] = L.yf
				o.fyR[j + 1] = L.yr
				o.uF[j + 1] = L.uF
				o.uR[j + 1] = L.uR
				o.aeroF[j + 1] = L.aF
				o.aeroR[j + 1] = L.aR
				o.drag[j + 1] = L.D
				o.x[j + 1] = X[10]
				o.y[j + 1] = X[11]
				o.psi[j + 1] = X[12]
				o.power[j + 1] = L.pow / 1000
				o.us[j + 1] = (
					if math.abs(ay) > 1 then (nl.delta - VehicleM.WB * X[3] / math.max(X[1], 5)) / MathM.D2R / math.max(0.1, math.abs(ay) / MathM.G) else 0
				)
			end
		end
		local k2 = deriv(add(X, k1, dt / 2), t + dt / 2)
		local k3 = deriv(add(X, k2, dt / 2), t + dt / 2)
		local k4 = deriv(add(X, k3, dt), t + dt)
		X = JS.map(X, function(v, q)
			return v + dt / 6 * (k1[q + 1] + 2 * k2[q + 1] + 2 * k3[q + 1] + k4[q + 1])
		end)
		if X[1] < 2 then
			X[1] = 2
			if sc == "brake" then
				for j = math.ceil(i / keep), M - 1 do
					for _, k in DYN do
						ch[k][j + 1] = (
							if k == "t"
								then j * keep * dt
								elseif k == "v" then 0
								else ch[k][math.max(0, math.ceil(i / keep) - 1) + 1] * (if k == "ax" then 0 else 1)
						)
					end
				end
				break
			end
		end
	end
	return { ch = ch, dt = dt * keep, scenario = sc, metrics = metricsFor(sc, ch, V) }
end
metricsFor = function(sc, c, V)
	local n = #c.t
	local function at(v, up)
		for i = 0, n - 1 do
			if if up then c.v[i + 1] >= v else c.v[i + 1] <= v then
				return c.t[i + 1]
			end
		end
		return nil
	end
	local function max(a)
		local m = -1000000000
		for _, x in a do
			m = math.max(m, x)
		end
		return m
	end
	local function min(a)
		local m = 1000000000
		for _, x in a do
			m = math.min(m, x)
		end
		return m
	end
	local function f(x, d, u)
		if d == nil then
			d = 2
		end
		if u == nil then
			u = ""
		end
		return (if x == nil then "not reached" else JS.fixed(x, d) .. u)
	end
	if sc == "accelerate" then
		local t0 = at(100, true)
		local t2 = at(200, true)
		local t3 = at(300, true)
		return {
			{
				label = "100 to 200 km/h",
				value = (if (t0 ~= nil) and (t2 ~= nil) then f(t2 - t0, 2, " s") else "start below 100"),
				note = "traction then power limited",
			},
			{ label = "200 to 300 km/h", value = (if (t2 ~= nil) and (t3 ~= nil) then f(t3 - t2, 2, " s") else "not reached"), note = "power against drag" },
			{ label = "Peak acceleration", value = f(max(c.ax), 2, " g"), note = "rear axle limited" },
			{ label = "Rear squat", value = f(c.hR[1] - min(c.hR), 1, " mm"), note = "includes aero load" },
		}
	end
	if sc == "brake" then
		local i = 0
		while (i < n - 1) and (c.v[i + 1] > 80) do
			i += 1
		end
		return {
			{
				label = "Distance to 80 km/h",
				value = (if c.v[i + 1] <= 80 then f(c.x[i + 1] - c.x[1], 1, " m") else "not reached"),
				note = "from pedal application",
			},
			{ label = "Peak deceleration", value = f(-min(c.ax), 2, " g"), note = "falls with speed as downforce goes" },
			{ label = "Front dive", value = f(c.hF[1] - min(c.hF), 1, " mm"), note = "anti-dive reduces this" },
			{
				label = "First axle to saturate",
				value = (if max(c.uF) > max(c.uR) then "Front" else "Rear"),
				note = "brake balance " .. JS.fixed((V.bias * 100), 1) .. " % front",
			},
		}
	end
	if sc == "skidpad" then
		local pk = max(c.ay)
		local i = 0
		while (i < n - 1) and (c.ay[i + 1] < pk * 0.995) do
			i += 1
		end
		local j = 0
		while (j < n - 1) and (c.ay[j + 1] < pk * 0.6) do
			j += 1
		end
		local lateral = c.us[j + 1]
		return {
			{ label = "Peak lateral grip", value = f(pk, 2, " g"), note = "at this speed, with aero load" },
			{
				label = "Understeer gradient",
				value = f(lateral, 3, " deg/g"),
				note = (if lateral > 0.02 then "understeer" elseif lateral < -0.02 then "oversteer" else "close to neutral"),
			},
			{ label = "Limiting axle", value = (if c.uF[i + 1] > c.uR[i + 1] then "Front" else "Rear"), note = "at peak grip" },
			{ label = "Roll at peak", value = f(math.abs(c.roll[i + 1]), 2, " deg"), note = "" },
		}
	end
	if sc == "step" then
		local end_ = c.yaw[n]
		local pk = max(c.yaw)
		local i = 0
		while (i < n - 1) and (c.t[i + 1] < 0.25) do
			i += 1
		end
		local j = i
		while (j < n - 1) and (c.yaw[j + 1] < end_ * 0.9) do
			j += 1
		end
		return {
			{ label = "Yaw response time", value = f(c.t[j + 1] - c.t[i + 1], 3, " s"), note = "to 90 % of the final yaw rate" },
			{ label = "Yaw overshoot", value = f(math.max(0, (pk / math.max(end_, 0.01) - 1) * 100), 1, " %"), note = "lower is calmer" },
			{ label = "Steady lateral", value = f(c.ay[n], 2, " g"), note = "" },
			{ label = "Peak body slip", value = f(math.max(max(c.beta), -min(c.beta)), 2, " deg"), note = "" },
		}
	end
	if sc == "stability" then
		local pk = math.max(max(c.yaw), -min(c.yaw))
		local i = n - 1
		while (i > 0) and (math.abs(c.yaw[i + 1]) < pk * 0.1) do
			i -= 1
		end
		return {
			{ label = "Peak yaw rate", value = f(pk, 2, " deg/s"), note = "after a 14 m/s side gust" },
			{
				label = "Settling time",
				value = (if i >= n - 2 then "does not settle" else f(math.max(0, c.t[i + 1] - 0.85), 2, " s")),
				note = "to 10 % after the gust ends",
			},
			{ label = "Lateral drift", value = f(math.abs(c.y[n]), 2, " m"), note = "steering held straight" },
			{ label = "Front ride height", value = f(c.hF[n], 1, " mm"), note = "at this speed" },
		}
	end
	local function sp(k)
		return max(c[k]) - min(c[k])
	end
	return {
		{ label = "Front load swing", value = f(sp("zFR") / 1000, 2, " kN"), note = "right front tyre" },
		{ label = "Rear load swing", value = f(sp("zRR") / 1000, 2, " kN"), note = "right rear tyre" },
		{ label = "Lowest front height", value = f(min(c.hF), 1, " mm"), note = "plank contact below about 8 mm" },
		{ label = "Peak roll", value = f(math.max(max(c.roll), -min(c.roll)), 2, " deg"), note = "" },
	}
end

return {
	SCENARIOS = SCENARIOS,
	DYN = DYN,
	simulateDynamics = simulateDynamics,
}
