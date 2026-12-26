--!native
--!optimize 2
--!nolint
-- Made from aero/src/data/config.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.Parent.engine.JS)
local TypesM = require(script.Parent.Types)
local ParamsM = require(script.Parent.Params)
local teamConfig, configHash, parseConfig, diffConfigs

local CONFIG_VERSION = 1
local function uid()
	return "c" .. JS.str(math.floor(math.random() * 1000000000)) .. "-" .. JS.str(JS.rem(os.time() * 1000, 1000000000))
end
teamConfig = function(team, name, id)
	if id == nil then
		id = uid()
	end
	local t = os.time() * 1000
	return {
		id = id,
		name = name,
		notes = "",
		created = t,
		updated = t,
		parts = JS.fromEntries(JS.map(TypesM.CATEGORIES, function(c)
			return { c, { team = team, variant = "standard" } }
		end)),
		setup = ParamsM.defaultSetup(),
	}
end
local BASELINE_ID = "baseline-sf26"
local BASELINE_NOTE = "Reference car for every comparison. Read-only."
local function baseline()
	return (JS.merge(teamConfig("ferrari", "Ferrari SF-26 baseline", BASELINE_ID), { created = 0, updated = 0, notes = BASELINE_NOTE }))
end
-- Order-independent fingerprint of everything that affects results.
configHash = function(c)
	return JS.fnv((JS.join(
		JS.map(TypesM.CATEGORIES, function(k)
			return c.parts[k].team .. "/" .. c.parts[k].variant
		end),
		"|"
	)) .. (JS.join(
		JS.map(ParamsM.PARAMS, function(p)
			return JS.fixed(c.setup[p.key], 4)
		end),
		","
	)))
end
-- The first n characters of a text. Never half a character, because that could not be saved.
local function cut(s, n)
	if not utf8.len(s) then
		return "Car"
	end
	local e = utf8.offset(s, n + 1)
	return if e then string.sub(s, 1, e - 1) else s
end
-- Validate an imported configuration. Throws with a readable reason; clamps numbers to their limits.
parseConfig = function(raw)
	local o = JS.either((if raw then raw.config else nil), raw)
	if ((not (JS.truthy(o))) or (JS.typeof(o) ~= "object")) or (JS.typeof(o.name) ~= "string") then
		error("This file is not an AERO configuration: it has no name.", 0)
	end
	local parts = {}
	for _, c in TypesM.CATEGORIES do
		local p = (if o.parts then o.parts[c] else nil)
		if not (JS.truthy(p)) then
			error("The configuration has no " .. (string.gsub(c, "_", " ")) .. ".", 0)
		end
		if not (table.find(TypesM.TEAM_IDS, p.team) ~= nil) then
			error('Unknown team "' .. JS.sub(JS.str(p.team), 0, 30) .. '" for ' .. (string.gsub(c, "_", " ")) .. ".", 0)
		end
		parts[c] = { team = p.team, variant = (if table.find(TypesM.VARIANTS, p.variant) ~= nil then p.variant else "standard") }
	end
	local setup = ParamsM.defaultSetup()
	for _, d in ParamsM.PARAMS do
		local v = JS.num((if o.setup then o.setup[d.key] else nil))
		if JS.finite(v) then
			setup[d.key] = math.min(d.max, math.max(d.min, v))
		end
	end
	local t = os.time() * 1000
	local notes = cut(JS.str((if o.notes ~= nil then o.notes else "")), 2000)
	return {
		id = uid(),
		name = cut(o.name, 80),
		notes = if notes == BASELINE_NOTE then "" else notes, -- copies of the reference car used to keep its description
		created = t,
		updated = t,
		parts = parts,
		setup = setup,
	}
end
-- Parts of a configuration that differ from another, for change lists and attribution.
diffConfigs = function(a, b)
	return {
		parts = JS.filter(TypesM.CATEGORIES, function(c)
			return (a.parts[c].team ~= b.parts[c].team or (a.parts[c].variant ~= b.parts[c].variant))
		end),
		setup = JS.filter(
			JS.map(ParamsM.PARAMS, function(p)
				return p.key
			end),
			function(k)
				return math.abs(a.setup[k] - b.setup[k]) > 1e-9
			end
		),
	}
end

return {
	CONFIG_VERSION = CONFIG_VERSION,
	uid = uid,
	teamConfig = teamConfig,
	BASELINE_ID = BASELINE_ID,
	BASELINE_NOTE = BASELINE_NOTE,
	baseline = baseline,
	configHash = configHash,
	parseConfig = parseConfig,
	diffConfigs = diffConfigs,
}
