--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/components.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.Parent.engine.JS)
local VariantsM = require(script.Parent.Variants)
local MetricsM = require(script.Parent.Metrics)
local componentMass, PU_OF, PU

-- Assumed mass of one standard component set, kg. Teams do not publish component masses.
local BASE_MASS = {
	nose = 11,
	front_wing = 14,
	front_suspension = 31,
	sidepods = 15,
	engine_cover = 11,
	floor = 38,
	diffuser = 9,
	rear_wing = 16,
	rear_suspension = 34,
	power_unit = 185,
	wheels = 92,
}
-- Everything not offered as a swappable component: cell, halo, driver and seat, radiators and fluids, gearbox, brakes, electronics, wiring, rear structure.
local FIXED_MASS = 303
local MIN_MASS = 768
componentMass = function(c, team, variant)
	local M = MetricsM
	local function area(t)
		return JS.reduce(JS.values((JS.either((if M[t] and M[t][c] then M[t][c].parts else nil), {}))), function(a, p)
			return a + p.wet
		end, 0)
	end
	local wet = area(team)
	local ref = area("ferrari")
	local scale = (if (wet ~= 0) and (ref ~= 0) then 1 + 0.45 * (wet / ref - 1) else 1)
	return BASE_MASS[c] * scale + (VariantsM.modOf(c, variant).mass or 0) * 1.6 + (if c == "power_unit" then PU[PU_OF[team]].dm else 0)
end
PU_OF = {
	ferrari = "ferrari",
	haas = "ferrari",
	cadillac = "ferrari",
	mercedes = "mercedes",
	mclaren = "mercedes",
	alpine = "mercedes",
	williams = "mercedes",
	redbull = "redbullford",
	racingbulls = "redbullford",
	aston = "honda",
	audi = "audi",
}
-- Output is set by the same published fuel-flow limit for everyone. The differences below are AERO assumptions chosen to give each
-- unit a distinct trade-off with no overall winner; no manufacturer publishes these values.
PU = {
	ferrari = {
		id = "ferrari",
		name = "067/6",
		makers = "Ferrari",
		eta = 0.478,
		nBest = 11300,
		band = 5200,
		heat = 1,
		ersEta = 0.945,
		dm = 0,
		note = "Assumed wide efficient band: strong out of slow corners, average at peak.",
	},
	mercedes = {
		id = "mercedes",
		name = "M17",
		makers = "Mercedes",
		eta = 0.481,
		nBest = 11700,
		band = 4200,
		heat = 1.02,
		ersEta = 0.945,
		dm = 1,
		note = "Assumed high peak efficiency in a narrower band.",
	},
	redbullford = {
		id = "redbullford",
		name = "DM01",
		makers = "Red Bull Ford",
		eta = 0.477,
		nBest = 11600,
		band = 4700,
		heat = 1.03,
		ersEta = 0.955,
		dm = 0,
		note = "Assumed strong electrical efficiency, slightly higher heat rejection.",
	},
	honda = {
		id = "honda",
		name = "RA626H",
		makers = "Honda",
		eta = 0.476,
		nBest = 11500,
		band = 4800,
		heat = 0.96,
		ersEta = 0.95,
		dm = -2,
		note = "Assumed light, compact installation with lower heat rejection.",
	},
	audi = {
		id = "audi",
		name = "AFR 26 Hybrid",
		makers = "Audi",
		eta = 0.475,
		nBest = 11400,
		band = 5000,
		heat = 0.97,
		ersEta = 0.952,
		dm = 0,
		note = "Assumed cool-running unit with good recovery.",
	},
}

return {
	BASE_MASS = BASE_MASS,
	FIXED_MASS = FIXED_MASS,
	MIN_MASS = MIN_MASS,
	componentMass = componentMass,
	PU_OF = PU_OF,
	PU = PU,
}
