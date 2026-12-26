--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/sources.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.Parent.engine.JS)

local function S(id, title, publisher, url, used, read)
	if read == nil then
		read = "2026-12-22"
	end
	return { id = id, title = title, publisher = publisher, url = url, used = used, read = read }
end
local function W(id, page)
	return S(id, page, "Wikipedia", "https://en.wikipedia.org/wiki/" .. (string.gsub(page, " ", "_")), "Chassis name, power unit and suspension layout.")
end
-- Every external source behind a value marked as verified.
local SOURCES = JS.concat(
	{
		S(
			"fia-c",
			"2026 F1 Regulations, Section C (Technical), Issue 21",
			"FIA",
			"https://www.fia.com/regulation/category/110",
			"Geometry limits, mass, fuel flow, electrical limits, gear count, active aero rules."
		),
		S(
			"fia-pu",
			"Power Unit Information documents, 2026 events",
			"FIA",
			"https://www.fia.com/documents/championships/fia-formula-one-world-championship-14/season/season-2026-2072",
			"Energy per lap, deployment curve and alternative sectors for each circuit."
		),
		S(
			"fia-maps",
			"Circuit maps, 2026 events",
			"FIA",
			"https://www.fia.com/documents/championships/fia-formula-one-world-championship-14/season/season-2026-2072",
			"Corner positions, sector lines and straight mode zones, read as facts from the maps. No map is shipped."
		),
		S(
			"fia-cps",
			"Car Presentation Submissions, 2026 events",
			"FIA",
			"https://www.fia.com/documents/championships/fia-formula-one-world-championship-14/season/season-2026-2072",
			"What each team said it changed and why."
		),
		S(
			"photo-a",
			"2026 pre-season testing technical analysis: Mercedes, Ferrari, Red Bull",
			"PlanetF1",
			"https://www.planetf1.com/features/f1-pre-season-testing-technical-analysis-mercedes-ferrari-red-bull",
			"Photographs studied for the look of the exhaust, bodywork joints and suspension. None is stored or shown.",
			"2026-12-23"
		),
		S(
			"photo-b",
			"2026 Australian Grand Prix technical photographs",
			"PlanetF1",
			"https://www.planetf1.com/features/f1-2026-uncovered-australian-grand-prix-revealed-key-design-innovations",
			"Photographs studied for the look of small parts. None is stored or shown.",
			"2026-12-23"
		),
		S("f1-cal", "2026 race calendar", "Formula 1", "https://www.formula1.com/en/racing/2026", "Rounds, dates, circuit lengths and lap counts."),
		S(
			"f1-res",
			"2026 results",
			"Formula 1",
			"https://www.formula1.com/en/results/2026/races",
			"Pole and fastest lap times used to check the model. Never used to tune one circuit."
		),
		S(
			"wiki-season",
			"2026 Formula One World Championship",
			"Wikipedia",
			"https://en.wikipedia.org/wiki/2026_Formula_One_World_Championship",
			"Calendar changes and entry list."
		),
		S(
			"circuits-mit",
			"f1-circuits (MIT licence)",
			"Tomislav Bacinger",
			"https://github.com/bacinger/f1-circuits",
			"Centreline coordinates, resampled and scaled to the official length."
		),
		S("terrain", "Terrain Tiles", "Mapzen, AWS Open Data", "https://registry.opendata.aws/terrain-tiles/", "Ground elevation along each lap, smoothed."),
		S(
			"commons-sf26",
			"Openly licensed SF-26 photographs",
			"Wikimedia Commons",
			"https://commons.wikimedia.org/wiki/Category:Ferrari_SF-26",
			"Shape and colour study only. No photograph is shipped."
		),
		W("wiki-sf26", "Ferrari SF-26"),
		W("wiki-w17", "Mercedes W17"),
		W("wiki-mcl40", "McLaren MCL40"),
		W("wiki-rb22", "Red Bull RB22"),
		W("wiki-amr26", "Aston Martin AMR26"),
		W("wiki-fw48", "Williams FW48"),
		W("wiki-vf26", "Haas VF-26"),
		W("wiki-vcarb03", "Racing Bulls VCARB 03"),
		W("wiki-r26", "Audi R26"),
		W("wiki-mac26", "Cadillac MAC-26"),
		W("wiki-a526", "Alpine A526"),
	},
	JS.map(
		{
			{ "mercedes", "Mercedes", "https://www.mercedesamgf1.com/partners" },
			{ "mclaren", "McLaren", "https://www.mclaren.com/racing/partners/" },
			{ "redbull", "Red Bull Racing", "https://www.redbullracing.com/int-en/partners" },
			{ "aston", "Aston Martin", "https://www.astonmartinf1.com/en-GB/partners" },
			{ "alpine", "Alpine", "https://www.alpinef1.com/partners" },
			{ "williams", "Williams", "https://www.williamsf1.com/partners" },
			{ "haas", "Haas", "https://www.haasf1team.com/partners" },
			{ "rb", "Racing Bulls", "https://www.visacashapprb.com/int-en/partners" },
			{ "audi", "Audi", "https://www.audif1.com/partners" },
			{ "cadillac", "Cadillac", "https://www.cadillacf1team.com/partners" },
		},
		function(_a1)
			local id = _a1[1]
			local n = _a1[2]
			local u = _a1[3]
			return S("team-" .. id, n .. " partners", n, u, "Partner names shown on the car. Typeset by AERO; no logos.")
		end
	)
)
local SOURCE = JS.fromEntries(JS.map(SOURCES, function(s)
	return { s.id, s }
end))
-- What teams have said publicly about their own parts (FIA Car Presentation Submissions unless noted). Paraphrased.
local DOCUMENTED = {
	ferrari = {
		front_wing = { { t = "Narrower span and longer chord than before. One centreline actuator turns both flaps together.", src = "fia-cps" } },
		floor = { { t = "Flatter floor to suit the 2026 rules.", src = "fia-cps" } },
		rear_wing = { { t = "Three elements, with the straight mode effect named as a design focus.", src = "fia-cps" } },
		front_suspension = { { t = "Push rod.", src = "wiki-sf26" } },
		rear_suspension = { { t = "Push rod.", src = "wiki-sf26" } },
		power_unit = { { t = "Ferrari 067/6, also used by Haas and Cadillac.", src = "wiki-season" } },
		wheels = { { t = "Smaller front brake duct exit from Japan and larger rear corner cooling from Britain.", src = "fia-cps" } },
	},
	mercedes = {
		sidepods = { { t = "Bodywork with more downwash in side view and a high inlet.", src = "fia-cps" } },
		front_wing = { { t = "More camber and no strake under the wing.", src = "fia-cps" } },
		rear_wing = { { t = "More camber than the first specification.", src = "fia-cps" } },
		front_suspension = { { t = "Push rod.", src = "wiki-w17" } },
		rear_suspension = { { t = "Push rod.", src = "wiki-w17" } },
		power_unit = { { t = "Mercedes M17, also used by McLaren, Alpine and Williams.", src = "wiki-season" } },
	},
	mclaren = {
		floor = { { t = "New floor edge to control flow around the rear tyres.", src = "fia-cps" } },
		rear_suspension = { { t = "Rear suspension fairing shaped to help the diffuser.", src = "fia-cps" } },
		rear_wing = { { t = "New mainplane and flaps for the first race.", src = "fia-cps" } },
		wheels = { { t = "Revised front brake duct and floor board in Britain.", src = "fia-cps" } },
		power_unit = { { t = "Uses the Mercedes M17.", src = "wiki-season" } },
	},
	redbull = {
		front_wing = { { t = "Attached at the first element so both flaps can move.", src = "fia-cps" } },
		nose = { { t = "All front wing adjusters sit inside the nose.", src = "fia-cps" } },
		rear_wing = { { t = "Actuator on the centreline.", src = "fia-cps" } },
		sidepods = { { t = "Inlet revised in Japan to take in higher pressure air.", src = "fia-cps" } },
		front_suspension = { { t = "Pull rod.", src = "wiki-rb22" } },
		rear_suspension = { { t = "Push rod.", src = "wiki-rb22" } },
		power_unit = { { t = "Red Bull Ford DM01, also used by Racing Bulls.", src = "wiki-season" } },
	},
	aston = {
		front_wing = {
			{ t = "Mounted from the second element, so only the third element moves.", src = "fia-cps" },
			{ t = "Endplate dive plane and a channelled outboard foot.", src = "fia-cps" },
		},
		nose = { { t = "High nose, separated from the wing by pylons.", src = "fia-cps" } },
		sidepods = { { t = "High inlet facing upwards over a large undercut.", src = "fia-cps" } },
		engine_cover = { { t = "Sloping deck with central exits.", src = "fia-cps" } },
		diffuser = { { t = "One fence.", src = "fia-cps" } },
		power_unit = { { t = "Honda RA626H, used only by Aston Martin.", src = "wiki-season" } },
	},
	alpine = {
		front_wing = { { t = "All-new wing for the new rules.", src = "fia-cps" } },
		sidepods = { { t = "New bodywork around the new power unit.", src = "fia-cps" } },
		rear_wing = { { t = "Lower endplate redesigned in Japan.", src = "fia-cps" } },
		front_suspension = { { t = "Pull rod.", src = "wiki-a526" } },
		rear_suspension = { { t = "Push rod.", src = "wiki-a526" } },
		power_unit = { { t = "Uses the Mercedes M17.", src = "wiki-season" } },
	},
	williams = {
		front_wing = { { t = "New profiles and endplates in Britain.", src = "fia-cps" } },
		front_suspension = { { t = "Pull rod.", src = "wiki-fw48" } },
		rear_suspension = { { t = "Push rod with a multi-link layout.", src = "wiki-fw48" } },
		power_unit = { { t = "Uses the Mercedes M17.", src = "wiki-season" } },
	},
	haas = {
		front_wing = {
			{ t = "Low camber mainplane with aggressive flaps, both moved by an adjuster under the nose.", src = "fia-cps" },
			{ t = "High dive plane and a channelled foot.", src = "fia-cps" },
		},
		floor = { { t = "Many slots along the edge with an upper fence, and a board with one large vertical vane and stacked slats.", src = "fia-cps" } },
		diffuser = { { t = "One fence per side.", src = "fia-cps" } },
		power_unit = { { t = "Uses the Ferrari 067/6.", src = "wiki-season" } },
	},
	racingbulls = {
		floor = { { t = "Keel and floor leading edge devices.", src = "fia-cps" } },
		engine_cover = { { t = "Reshaped top deck with extra louvre options.", src = "fia-cps" } },
		diffuser = { { t = "Revised with the floor corner in Britain.", src = "fia-cps" } },
		power_unit = { { t = "Uses the Red Bull Ford DM01.", src = "wiki-season" } },
	},
	audi = {
		front_wing = { { t = "A separate actuator for each side of the front flap.", src = "fia-cps" } },
		sidepods = { { t = "Unusual inlet shape and strongly downwashing sides.", src = "fia-cps" } },
		front_suspension = { { t = "Push rod.", src = "wiki-r26" } },
		rear_suspension = { { t = "Push rod.", src = "wiki-r26" } },
		power_unit = { { t = "Audi AFR 26 Hybrid, used only by Audi.", src = "wiki-season" } },
	},
	cadillac = {
		front_wing = { { t = "Flap loading varied along the span.", src = "fia-cps" } },
		rear_wing = { { t = "Behaviour in yaw named as a design aim.", src = "fia-cps" } },
		diffuser = { { t = "Lower fence and a new central trailing edge in Japan.", src = "fia-cps" } },
		power_unit = { { t = "Uses the Ferrari 067/6.", src = "wiki-season" } },
	},
}

return require(script.Parent.Real).sources({
	SOURCES = SOURCES,
	SOURCE = SOURCE,
	DOCUMENTED = DOCUMENTED,
})
