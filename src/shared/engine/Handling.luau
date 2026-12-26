--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/handling.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Steady-state handling figures taken from the same load, aero and tyre functions as the lap simulator.
local JS = require(script.Parent.JS)
local LapM = require(script.Parent.Lap)
local MathM = require(script.Parent.Math)
local VehicleM = require(script.Parent.Vehicle)
local RulesM = require(script.Parent.Rules)
local lateralLimit, longLimit, envelope

local function tempGrip(c, t)
	local C = VehicleM.COMPOUNDS[c]
	return 1 - 0.1 * math.min(1.6, math.abs(t - C.tOpt) / C.tW) ^ 2 * (if t > C.tOpt then 1.15 else 1)
end
local function wearGrip(w)
	return 1 - 0.042 * w - 0.3 * math.max(0, w - 0.55) ^ 2
end
local function baseGrip(s)
	return VehicleM.TUNE.mu
		* VehicleM.COMPOUNDS[s.compound].mu
		* s.cond.evolution
		* VehicleM.wetFactor(s.compound, s.cond.wetness)
		* wearGrip((s.wear or 0))
		* (if s.temp == nil then 1 else tempGrip(s.compound, s.temp))
end
-- Largest lateral acceleration at a speed, with the share each axle could carry. Above 1 the balance is oversteer.
lateralLimit = function(V, v, s)
	local m = V.mass + s.fuel
	local rho = VehicleM.airDensity(s.cond)
	local q = 0.5 * rho * v * v
	local mu = baseGrip(s)
	LapM.aeroAt(V, v, (s.mode or 0), 0)
	local zF = m * MathM.G * V.wdF + q * LapM.Q.lF
	local zR = m * MathM.G * (1 - V.wdF) + q * LapM.Q.lR
	local fx = q * LapM.Q.d + V.crr * (zF + zR)
	local a = 20
	local aF = 0
	local aR = 0
	for k = 0, 23 do
		local D = m * a * VehicleM.H_CG / VehicleM.TRACK
		local cF = LapM.axle(zF, D * V.rollF, LapM.Z0F) * mu * V.muFy
		local cR = LapM.axle(zR, D * (1 - V.rollF), LapM.Z0R) * mu * V.muRy
		local r = math.min(0.95, fx / cR)
		aF = cF / (m * V.wdF)
		aR = cR * math.sqrt(1 - r * r) / (m * (1 - V.wdF))
		a = 0.5 * a + 0.5 * math.min(aF, aR)
	end
	return { g = a / MathM.G, front = aF / MathM.G, rear = aR / MathM.G, balance = aF / aR, zF = zF, zR = zR }
end
-- Braking and acceleration limits at a speed, in g.
longLimit = function(V, v, s)
	local m = V.mass + s.fuel
	local rho = VehicleM.airDensity(s.cond)
	local q = 0.5 * rho * v * v
	local mu = baseGrip(s)
	LapM.aeroAt(V, v, 0, -1)
	local b = 30
	local D = q * LapM.Q.d
	for k = 0, 19 do
		local t = m * b * VehicleM.H_CG / VehicleM.WB
		local zF = m * MathM.G * V.wdF + q * LapM.Q.lF + t
		local zR = math.max(0, m * MathM.G * (1 - V.wdF) + q * LapM.Q.lR - t)
		local cF = LapM.axle(zF, 0, LapM.Z0F) * mu * V.muFx
		local cR = LapM.axle(zR, 0, LapM.Z0R) * mu * V.muRx
		b = 0.5 * b + 0.5 * (math.min(cF / V.bias, cR / (1 - V.bias)) + D) / m
	end
	LapM.aeroAt(V, v, 0, 1)
	local a = 8
	local P = VehicleM.icePower(V.pu, math.max(4200, VehicleM.gearFor(V, v).rpm)) * VehicleM.TUNE.driveEff
		+ RulesM.deployLimit(v, "base", true) * V.pu.ersEta * VehicleM.TUNE.driveEff
	for k = 0, 19 do
		local zR = m * MathM.G * (1 - V.wdF) + q * LapM.Q.lR + m * a * VehicleM.H_CG / VehicleM.WB
		local c = LapM.axle(zR, 0, LapM.Z0R) * mu * V.muRx
		a = 0.5 * a + 0.5 * (math.min(c, P / v) - q * LapM.Q.d - V.crr * (m * MathM.G + q * (LapM.Q.lF + LapM.Q.lR))) / m
	end
	return { brake = b / MathM.G, accel = math.max(0, a) / MathM.G }
end
-- Combined acceleration limit around the friction ellipse at one speed.
envelope = function(V, v, s, n)
	if n == nil then
		n = 73
	end
	local y = lateralLimit(V, v, s).g
	local x = longLimit(V, v, s)
	return JS.build(n, function(_, i)
		local t = i / (n - 1) * 2 * math.pi
		local c = math.cos(t)
		local k = math.sin(t)
		return { y * c, (if k > 0 then math.min(x.accel, y * k * 1.05) else MathM.clamp(x.brake * k, -99, 0)) }
	end)
end
-- Load, temperature and wear laws of the tyre model, for plotting.
local function loadGrip(z, z0)
	return VehicleM.TUNE.mu * (1 - VehicleM.TUNE.load * (z - z0) / z0)
end
-- Lateral force against slip angle, the curve used by the time-domain model.
local function slipCurve(deg, B)
	return math.sin(1.55 * math.atan(B * deg * math.pi / 180))
end

return {
	tempGrip = tempGrip,
	wearGrip = wearGrip,
	baseGrip = baseGrip,
	lateralLimit = lateralLimit,
	longLimit = longLimit,
	envelope = envelope,
	loadGrip = loadGrip,
	slipCurve = slipCurve,
}
