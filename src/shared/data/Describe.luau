--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/describe.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.Parent.engine.JS)
local GeometryM = require(script.Parent.Shape)
local MetricsM = require(script.Parent.Sizes)
local TeamsM = require(script.Parent.Teams)
local VariantsM = require(script.Parent.Variants)
local ComponentsM = require(script.Parent.Components)
local modelFacts, modelText

local G = GeometryM
local M = MetricsM
local CATEGORY_LABEL = {
	nose = "Nose",
	front_wing = "Front wing",
	front_suspension = "Front suspension",
	sidepods = "Sidepods and inlets",
	engine_cover = "Engine cover and intake",
	floor = "Floor and boards",
	diffuser = "Diffuser",
	rear_wing = "Rear wing",
	rear_suspension = "Rear suspension",
	power_unit = "Power unit",
	wheels = "Wheels",
}
local function partName(c, r)
	return TeamsM.TEAMS[r.team].chassis
		.. " "
		.. string.lower(CATEGORY_LABEL[c])
		.. (if r.variant == "standard" then "" else ", " .. string.lower(VariantsM.VARIANT_LABEL[r.variant]))
end
local function avg(p)
	local a = p
	return (
		if type(a[1]) == "table"
			then JS.reduce(a, function(s, q)
				return s + q[2]
			end, 0) / #a
			else JS.reduce(p, function(s, q)
				return s + q
			end, 0) / #p
	)
end
local function mm(v)
	return JS.str(math.floor(v * 1000 + 0.5)) .. " mm"
end
-- Dimensions of the AERO model itself: exact for the geometry shown, not measurements of the real car.
modelFacts = function(c, t)
	local g = G[t][c]
	local wet
	wet = JS.reduce(JS.values((JS.either((if M[t] and M[t][c] then M[t][c].parts else nil), {}))), function(a, p)
		return a + p.wet
	end, 0)
	local out = {}
	if c == "nose" then
		JS.push(out, { "Tip width", mm(g.tip_w * 2) }, { "Tip height", mm(g.tip_z) }, { "Reach ahead of the axle", mm(-g.tip_x) })
	end
	if c == "front_wing" then
		JS.push(
			out,
			{ "Mainplane chord", mm(avg(g.chord)) },
			{ "Moving flaps", (if (t ~= "aston") and (t ~= "mercedes") then "both" else "last only") },
			{ "Under-wing strakes", JS.str(g.strakes) .. " per side" },
			{ "Foot half-width", mm(g.foot) }
		)
	end
	if c == "sidepods" then
		JS.push(
			out,
			{ "Inlet area", JS.fixed((g.derived.inletArea * 10000), 0) .. " cm² a side" },
			{ "Undercut depth", mm(g.derived.undercut) },
			{ "Deck drop", mm(g.derived.deckDrop) },
			{ "Waist half-width", mm(g.derived.waist) }
		)
	end
	if c == "engine_cover" then
		JS.push(out, { "Fin area", JS.str(JS.fixed(g.derived.finArea, 2)) .. " m²" }, { "Steps in the spine", "" .. JS.str(#g.steps) })
	end
	if c == "floor" then
		JS.push(out, { "Edge slots", JS.str(g.slots) .. " a side" }, { "Floor board", require(script.Parent.Real).board(g.board_style) })
	end
	if c == "diffuser" then
		JS.push(
			out,
			{ "Fences", JS.str(g.fences) .. " a side" },
			{ "Winglets", JS.str(g.wlets) .. " a side" },
			{ "Mousehole", (if g.mouse > 0 then "yes" else "no") }
		)
	end
	if c == "rear_wing" then
		JS.push(
			out,
			{ "Mainplane chord", mm(g.main[1]) },
			{ "Mainplane angle", JS.str(JS.fixed(g.main[2], 1)) .. "°" },
			{ "Pylons", (if g.pylon == "swan" then "swan neck" else "from below") }
		)
	end
	if c == "front_suspension" then
		JS.push(
			out,
			{ "Actuation", (if g.rod == "push" then "push rod" else "pull rod") },
			{ "Anti-dive", JS.str(math.floor(g.antidive * (if g.antidive < 2 then 100 else 1) + 0.5)) .. " %" }
		)
	end
	if c == "rear_suspension" then
		JS.push(
			out,
			{ "Actuation", (if g.rod == "push" then "push rod" else "pull rod") },
			{ "Anti-squat", JS.str(math.floor(g.antisquat * (if g.antisquat < 2 then 100 else 1) + 0.5)) .. " %" }
		)
	end
	if c == "power_unit" then
		local p = ComponentsM.PU[ComponentsM.PU_OF[t]]
		JS.push(
			out,
			{ "Maker", p.makers },
			{ "Peak efficiency", JS.fixed((p.eta * 100), 1) .. " %" },
			{ "Best speed", JS.str(p.nBest) .. " rpm" },
			{ "Heat rejection", JS.str(math.floor(p.heat * 100 + 0.5)) .. " %" }
		)
	end
	if wet ~= 0 then
		table.insert(out, { "Surface area", JS.fixed(wet, 2) .. " m²" })
	end
	return out
end
modelText = function(c, r)
	local T = TeamsM.TEAMS[r.team]
	local g = G[r.team][c]
	local f = G.ferrari[c]
	local function rel(a, b, up, dn)
		return (if math.abs(a / b - 1) < 0.015 then nil elseif a > b then up else dn)
	end
	local w = {}
	if c == "front_wing" then
		JS.push(
			w,
			rel(avg(g.chord), avg(f.chord), "a longer mainplane", "a shorter mainplane"),
			rel(g.foot, f.foot, "a wider foot", "a narrower foot"),
			(
				if g.strakes ~= f.strakes
					then JS.str((if JS.truthy(g.strakes) then g.strakes else "no")) .. (if g.strakes == 1 then " strake" else " strakes")
					else nil
			)
		)
	end
	if c == "sidepods" then
		JS.push(
			w,
			rel(g.derived.inletArea, f.derived.inletArea, "a larger inlet", "a smaller inlet"),
			rel(g.derived.undercut, f.derived.undercut, "a deeper undercut", "a shallower undercut"),
			rel(g.derived.deckDrop, f.derived.deckDrop, "more downwash", "less downwash")
		)
	end
	if c == "floor" then
		table.insert(w, rel(g.slots, f.slots, "more edge slots", "fewer edge slots"))
	end
	if c == "diffuser" then
		JS.push(w, rel(g.fences, f.fences, "more fences", "fewer fences"), rel(g.wlets, f.wlets, "more corner winglets", "fewer corner winglets"))
	end
	if c == "rear_wing" then
		JS.push(
			w,
			rel(g.main[1], f.main[1], "a longer mainplane", "a shorter mainplane"),
			rel(g.main[2], f.main[2], "a steeper mainplane", "a flatter mainplane")
		)
	end
	if c == "nose" then
		JS.push(w, rel(g.tip_w, f.tip_w, "a wider tip", "a narrower tip"), rel(g.tip_z, f.tip_z, "a higher tip", "a lower tip"))
	end
	local d = JS.compact(w)
	local v = (if r.variant == "standard" then "" else " " .. VariantsM.VARIANT_USE[r.variant])
	if c == "power_unit" then
		return ComponentsM.PU[ComponentsM.PU_OF[r.team]].note
	end
	if c == "wheels" then
		return "18-inch wheels in the " .. T.name .. " colours. The design follows photographs of the car and does not change performance."
	end
	if r.team == "ferrari" then
		return "Reference component for every comparison." .. v
	end
	return (
		if #d ~= 0
			then "Next to the SF-26 part it has " .. JS.join(JS.slice(d, 0, -1), ", ") .. (if #d > 1 then " and " else "") .. JS.str(d[#d]) .. "."
			else "Close to the SF-26 part in size, with different detail shapes."
	) .. v
end

return {
	CATEGORY_LABEL = CATEGORY_LABEL,
	partName = partName,
	modelFacts = modelFacts,
	modelText = modelText,
}
