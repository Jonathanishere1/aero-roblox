--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/variants.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.

local VARIANT_LABEL = { standard = "Standard", high_downforce = "High downforce", low_drag = "Low drag", street = "Street circuit", high_speed = "High speed" }
local VARIANT_USE = {
	standard = "All-round specification used at most circuits.",
	high_downforce = "More wing chord, camber and floor expansion for slow and medium corners.",
	low_drag = "Shorter, flatter elements and tighter bodywork for long straights.",
	street = "Maximum load with extra cooling for low average speed.",
	high_speed = "Low wing drag with a strong floor for fast, flowing corners.",
}
local VARIANT_MODS = {
	nose = {
		high_downforce = { tip = 0.6, mass = 0.2 },
		low_drag = { tip = -0.8, mass = -0.1 },
		street = { tip = 0.4, mass = 0.1 },
		high_speed = { tip = -0.4 },
	},
	front_wing = {
		high_downforce = { chord = 0.9, camber = 0.8, angle = 1.5, load = 0.6, mass = 0.5 },
		low_drag = { chord = -0.9, camber = -0.8, angle = -1.5, mass = -0.3 },
		street = { chord = 1.2, camber = 1.1, angle = 2.5, load = 1, mass = 0.7 },
		high_speed = { chord = -0.4, camber = -0.3, angle = -0.5, load = -0.5, mass = -0.1 },
	},
	rear_wing = {
		high_downforce = { chord = 1, camber = 0.9, angle = 2, mass = 0.6 },
		low_drag = { chord = -1.1, camber = -1.1, angle = -2.5, mass = -0.5 },
		street = { chord = 1.3, camber = 1.3, angle = 3.5, mass = 0.8 },
		high_speed = { chord = -0.5, camber = -0.6, angle = -1.25, mass = -0.2 },
	},
	sidepods = {
		high_downforce = { undercut = 0.7, downwash = 0.5, mass = 0.4 },
		low_drag = { width = -0.8, inlet = -0.7, mass = -0.5 },
		street = { inlet = 1, louvres = 0.7, width = 0.4, mass = 0.7 },
		high_speed = { undercut = 0.5, width = -0.4, inlet = -0.3, mass = -0.2 },
	},
	engine_cover = {
		high_downforce = { tight = 0.4 },
		low_drag = { tight = 0.9, fin = 0.5, mass = -0.4 },
		street = { tight = -0.4, mass = 0.3 },
		high_speed = { tight = 0.6, mass = -0.1 },
	},
	floor = {
		high_downforce = { edge = 0.8, mass = 0.8 },
		low_drag = { edge = -0.4, mass = -0.5 },
		street = { edge = 0.5, mass = 0.9 },
		high_speed = { edge = 0.6, mass = 0.3 },
	},
	diffuser = {
		high_downforce = { height = 0.7, mass = 0.2 },
		low_drag = { height = -0.6, mass = -0.2 },
		street = { height = 0.5, mass = 0.2 },
		high_speed = { height = 0.3 },
	},
	front_suspension = { high_downforce = { mass = 0.2 }, street = { mass = 0.6 }, low_drag = { mass = -0.2 }, high_speed = { mass = 0.1 } },
	rear_suspension = { high_downforce = { mass = 0.2 }, street = { mass = 0.6 }, low_drag = { mass = -0.2 }, high_speed = { mass = 0.1 } },
}
local function modOf(c, v)
	return ((if VARIANT_MODS[c] then VARIANT_MODS[c][v] else nil) or {})
end
-- categories that offer alternative specifications
local function HAS_VARIANTS(c)
	return not not VARIANT_MODS[c]
end

return {
	VARIANT_LABEL = VARIANT_LABEL,
	VARIANT_USE = VARIANT_USE,
	VARIANT_MODS = VARIANT_MODS,
	modOf = modOf,
	HAS_VARIANTS = HAS_VARIANTS,
}
