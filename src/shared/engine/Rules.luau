--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/rules.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Published 2026 power unit limits. Source: FIA 2026 F1 Regulations, Section C, Issue 21 (19 Oct 2026).

local deployLimit

local RULES = {
	fuelMJh = 3000,
	fuelRev = 10500,
	revLimit = 15000,
	ersPower = 350000,
	ersTorque = 500,
	esWindow = 4000000,
	minMass = 768,
	tyreFrontMin = 0.44,
	rearMin = 0.54,
	gears = 8,
	actuation = 0.4,
}
local kph = 3.6
-- Fuel energy flow limit in watts at an engine speed.
local function fuelPower(rpm)
	return math.min(RULES.fuelMJh, 0.27 * rpm + 165) * 1000000 / 3600
end
-- Electrical deployment limit in watts at a speed in m/s. overtake = the curve also used in qualifying.
deployLimit = function(v, curve, overtake)
	local k = v * kph
	if (curve == "rev1") or (curve == "alt2") then
		if overtake then
			return 1000 * (if k <= 200 then 350 elseif k <= 300 then 350 - (k - 200) * 2 elseif k <= 310 then 150 - (k - 300) * 15 else 0)
		end
		local p = (if k <= 200 then 350 elseif k <= 300 then 350 - (k - 200) * 3.5 else 0)
		return 1000 * (if curve == "alt2" then math.min(250, p) else p)
	end
	if overtake then
		return 1000 * math.max(0, math.min(350, 7100 - 20 * k))
	end
	local std = (if k <= 290 then 350 elseif k <= 340 then 1800 - 5 * k elseif k <= 345 then 6900 - 20 * k else 0)
	return 1000 * (if (curve == "alt1") and (k < 310) then math.min(250, std) else std)
end

return {
	RULES = RULES,
	fuelPower = fuelPower,
	deployLimit = deployLimit,
}
