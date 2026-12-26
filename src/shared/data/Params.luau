--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/params.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.Parent.engine.JS)

local function p(key, label, unit, min, max, step, def, group, help)
	return { key = key, label = label, unit = unit, min = min, max = max, step = step, def = def, group = group, help = help }
end
-- Virtual setup parameters. Defaults are AERO baselines, not team data.
local PARAMS = {
	p("fwAngle", "Front wing angle", "deg", -3, 5, 0.25, 0, "Aero", "Rotates the whole front flap assembly. More angle adds front load and drag."),
	p("fwFlap", "Front flap position", "deg", -4, 6, 0.25, 0, "Aero", "Trims the last front element only. The usual fine balance adjustment."),
	p("rwAngle", "Rear wing angle", "deg", -4, 6, 0.25, 0, "Aero", "Rotates the rear mainplane and flaps. The main downforce and drag trade."),
	p("rwFlap", "Rear flap position", "deg", -6, 8, 0.25, 0, "Aero", "Trims the last rear element only."),
	p("floorSeal", "Floor edge sealing", "%", 0, 100, 1, 55, "Aero", "How well the edge wing and vortices stop outside air leaking under the floor."),
	p("diffuserKick", "Diffuser expansion", "%", 0, 100, 1, 50, "Aero", "Roof height of the diffuser. More expansion pulls harder until it separates."),
	p("activeAero", "Straight mode", "", 0, 1, 1, 1, "Aero", "Allow the flaps to flatten inside the permitted zones."),
	p("rhF", "Front ride height", "mm", 15, 50, 0.5, 27, "Platform", "Static floor gap at the front axle."),
	p("rhR", "Rear ride height", "mm", 25, 90, 0.5, 54, "Platform", "Static floor gap at the rear axle. Rear minus front is rake."),
	p("massDist", "Front mass share", "%", 44, 47, 0.1, 45.4, "Platform", "Set with ballast. The rules require at least 44 % front and 54 % rear."),
	p("springF", "Front heave rate", "N/mm", 220, 800, 10, 460, "Suspension", "Wheel-rate stiffness of the front axle against aero load."),
	p("springR", "Rear heave rate", "N/mm", 160, 600, 10, 340, "Suspension", "Wheel-rate stiffness of the rear axle against aero load."),
	p("dampF", "Front damping", "% crit", 25, 120, 1, 70, "Suspension", "Damper force as a share of critical damping."),
	p("dampR", "Rear damping", "% crit", 25, 120, 1, 65, "Suspension", "Damper force as a share of critical damping."),
	p("arbF", "Front anti-roll", "kNm/deg", 2, 22, 0.25, 8.5, "Suspension", "Roll stiffness at the front. More moves the car towards understeer."),
	p("arbR", "Rear anti-roll", "kNm/deg", 1, 16, 0.25, 6.5, "Suspension", "Roll stiffness at the rear. More moves the car towards oversteer."),
	p("camberF", "Front camber", "deg", -4.5, -1.5, 0.1, -3.2, "Alignment", "Negative camber loads the inner shoulder on straights and evens it in corners."),
	p("camberR", "Rear camber", "deg", -3, -0.5, 0.1, -1.7, "Alignment", "Helps cornering, costs traction and heats the inner shoulder."),
	p("toeF", "Front toe", "deg", -0.4, 0.3, 0.01, -0.1, "Alignment", "Negative is toe-out: sharper turn-in, more drag and wear."),
	p("toeR", "Rear toe", "deg", -0.1, 0.5, 0.01, 0.15, "Alignment", "Toe-in steadies the rear under power and adds drag."),
	p("cooling", "Cooling opening", "%", 0, 100, 1, 45, "Systems", "Louvre and exit area. Opens visibly on the bodywork. More air costs drag and rear load."),
	p("brakeBias", "Brake balance", "% front", 50, 64, 0.1, 57.8, "Systems", "Share of friction braking on the front axle."),
	p("tyrePressF", "Front tyre pressure", "psi", 21, 30, 0.1, 25.5, "Tyres", "Lower pressure gives a larger patch and more heat."),
	p("tyrePressR", "Rear tyre pressure", "psi", 18, 28, 0.1, 22.5, "Tyres", "Lower pressure gives a larger patch and more heat."),
	p(
		"deployBias",
		"Deployment bias",
		"%",
		0,
		100,
		1,
		85,
		"Energy",
		"0 spends energy evenly on every straight, 100 spends it only where it gains the most time."
	),
	p("harvest", "Harvest effort", "%", 0, 100, 1, 70, "Energy", "How hard the car recharges at part throttle and at the end of straights."),
}
local PARAM = JS.fromEntries(JS.map(PARAMS, function(q)
	return { q.key, q }
end))
local function defaultSetup()
	return JS.fromEntries(JS.map(PARAMS, function(q)
		return { q.key, q.def }
	end))
end

return {
	PARAMS = PARAMS,
	PARAM = PARAM,
	defaultSetup = defaultSetup,
}
