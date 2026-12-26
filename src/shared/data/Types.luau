--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/types.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Where a number comes from. Shown next to every value group in the interface.

local TEAM_IDS = { "ferrari", "mercedes", "mclaren", "redbull", "aston", "alpine", "williams", "haas", "racingbulls", "audi", "cadillac" }
local CATEGORIES =
	{ "nose", "front_wing", "front_suspension", "sidepods", "engine_cover", "floor", "diffuser", "rear_wing", "rear_suspension", "power_unit", "wheels" }
local VARIANTS = { "standard", "high_downforce", "low_drag", "street", "high_speed" }

return {
	TEAM_IDS = TEAM_IDS,
	CATEGORIES = CATEGORIES,
	VARIANTS = VARIANTS,
}
