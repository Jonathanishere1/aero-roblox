--!native
--!optimize 2
-- What years and weather do to a road: relaid patches, trenches, old lines ground away, scrapes from the floors of the cars, fretting, dried
-- trails; drains and covers of iron; loops for the timing; cables along the barriers; and in the rain the water that stands on it. Where each
-- of them lies is made up, from the seed of the circuit.
local Client = script.Parent.Parent
local Mesher = require(Client.Mesher)
local Base = require(script.Parent.Base)
local Road = require(script.Parent.Road)
local Skins = require(script.Parent.Skins)
local Walls = require(script.Parent.Walls)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EMath = require(ReplicatedStorage:WaitForChild("Aero").engine.Math)
local lerp, clamp = EMath.lerp, EMath.clamp
local noise = Base.noise
local M = Enum.Material

local Wear = {}

function Wear.build(T, R)
	local P, S, cuts = T.path, T.S, T.cuts
	local n, look, place, wet = P.n, T.look, T.place, T.wet
	local street, desert = look.theme == "street", look.theme == "desert"
	local dim = (if look.night then 0.9 else 1) * (1 - 0.3 * wet)
	local grey = { dim, dim, dim }
	local cells = {}
	for c = 1, #cuts - 1 do
		cells[c] = {}
	end
	local function cellOf(s)
		s %= n
		local c = 1
		while c < #cuts - 1 and S[cuts[c + 1]] <= s do
			c += 1
		end
		return c
	end
	local function strip(level, name, s0, s1, side, w, o)
		if s1 - s0 > 0.6 then
			o = o or {}
			o.sheet, o.color = "wear", o.color or grey
			table.insert(cells[cellOf(s0)], { level, name, s0, s1, side, w, o })
		end
	end
	local across = {}
	for c = 1, #cuts - 1 do
		across[c] = {}
	end
	local function lineAt(s)
		return (select(11, T.frame(s)))
	end
	local function half(s)
		return (select(7, T.frame(s)))
	end
	-- how old the surface is: pale tar has lain there longer
	local old = clamp((place.tar - 0.06) / 0.06, 0, 1)

	-- patches: long ones along the road, some reaching the edge
	for _ = 1, math.floor((if street then 13 else 3 + 6 * old) * n / 1000) do
		local s, long = R.u() * n, 3 + 22 * R.u() * R.u()
		local w = 0.7 + 0.8 * R.u()
		local l = (R.u() * 2 - 1) * (half(s) - 1.2 * w)
		local k = dim * (0.8 + 0.7 * R.u())
		strip(1, "patch", s, s + long, function()
			return l
		end, w, { tip = 0, shift = R.u(), color = { k, k, k } })
	end
	-- trenches: along the road, and straight across it
	for _ = 1, math.floor((if street then 6 else 1) * n / 1000) do
		local s = R.u() * n
		local l, lean = (R.u() * 2 - 1) * 4, R.n() * 0.012
		strip(1, "trench", s, s + 14 + 50 * R.u(), function(q)
			return l + lean * (q - s)
		end, 0.7 + 0.5 * R.u(), { tip = 0, shift = R.u() })
	end
	for _ = 1, math.floor((if street then 9 else 1.6) * n / 1000) do
		local s = R.u() * n
		table.insert(across[cellOf(s)], { s, "trench", 0.7 + 0.5 * R.u(), R.n() * 0.5 })
	end
	-- lines of other years, ground away
	for _ = 1, math.floor((if street then 8 else 2.6) * n / 1000) do
		local s, long = R.u() * n, 12 + 45 * R.u()
		local a, b = (R.u() * 2 - 1) * 3.5, R.n() * 0.02
		strip(2, "ghost", s, s + long, function(q)
			return a + b * (q - s)
		end, 0.6 + 0.4 * R.u(), { tip = 0.4, shift = R.u() })
	end
	-- the floor touches down at full speed and where the road dips
	for _, z in T.zones do
		if z.brake > 40 then
			for _ = 1, 2 + math.floor(4 * z.heavy) do
				local s = z.turn - z.brake - 220 * R.u()
				local d = R.n() * 0.4
				strip(3, "scrape", s, s + 10 + 34 * R.u(), function(q)
					return lineAt(q) + d
				end, 0.8 + 0.3 * R.u(), { tip = 6, shift = R.u(), color = { 0.62 * dim, 0.62 * dim, 0.62 * dim } })
			end
		end
		-- the outside of slow corners frets first
		if z.r < 120 and R.u() < 0.35 + 0.5 * old then
			strip(2, "fret", z.apex - 6, z.exit + 10 + 20 * R.u(), function(q)
				return clamp(lineAt(q) + z.side * (1.5 + 0.3 * R.n()), -half(q) + 0.8, half(q) - 0.8)
			end, 0.8 + 0.6 * R.u(), { tip = 8, shift = R.u() })
		end
	end
	for _ = 1, math.floor((2 + 6 * old) * n / 1000) do
		local s, l = R.u() * n, (R.u() * 2 - 1) * 4.5
		strip(2, "fret", s, s + 6 + 18 * R.u(), function()
			return l
		end, 0.6 + 0.6 * R.u(), { tip = 5, shift = R.u() })
	end
	if wet < 0.1 then
		for _ = 1, math.floor(1.6 * n / 1000) do
			local s, d = R.u() * n, R.n() * 1.6
			strip(3, "trail", s, s + 25 + 90 * R.u(), function(q)
				return clamp(lineAt(q) + d + 0.3 * math.sin(q * 0.11), -half(q) + 0.4, half(q) - 0.4)
			end, 0.6 + 0.6 * R.u(), { tip = 9, shift = R.u() })
		end
	end

	-- iron: covers in the streets, a grate at the low side of the road every so often
	local irons = {}
	for c = 1, #cuts - 1 do
		irons[c] = {}
	end
	local function iron(s, l, kind, turn)
		table.insert(irons[cellOf(s)], { s % n, l, kind, turn or 0 })
	end
	if street then
		for _ = 1, math.floor(n / 24) do
			local s = R.u() * n
			local l = (R.u() * 2 - 1) * (half(s) - 0.9)
			local u = R.u()
			iron(s, l, if u < 0.5 then "cover" elseif u < 0.72 then "hatch" else "cap", (R.u() - 0.5) * 0.3)
		end
	end
	do
		local s = 12 * R.u()
		while s < n - 6 do
			local tb = select(6, T.frame(s))
			-- water runs to the lower side
			local sg = if math.abs(tb) < 0.004 then (if R.u() < 0.5 then 1 else -1) elseif tb > 0 then 1 else -1
			if street then
				iron(s, sg * (half(s) - 0.42), "grate")
			elseif not desert then
				local r = T.rowOf[(s // 1) % n + 1]
				local free = T.bounds[if sg > 0 then 1 else 2][r][1]
				if free > 0.8 then
					iron(s, sg * (half(s) + free - 0.32), "slot")
				end
			end
			s += if street then 19 + 14 * R.u() else 34 + 40 * R.u()
		end
	end

	-- loops of the timing, sawn into the road in pairs: at the line and all round the lap
	local loops = { 0.6, 1.4 }
	for q = 1, 24 do
		local s = q / 25 * n + 20 * R.n()
		table.insert(loops, s)
		table.insert(loops, s + 0.5)
	end

	for c, list in cells do
		table.sort(list, function(a, b)
			return a[1] < b[1]
		end)
		local m = Mesher.new()
		for _, q in list do
			if m:room() < 400 then
				T:put(m, "Wear", { skin = "wear", material = M.Asphalt, transparency = 0.02 })
				m = Mesher.new()
			end
			Road.ribbon(T, m, q[2], q[3], q[4], q[5], q[6], 0.0018 + 0.0006 * q[1], q[7])
		end
		for _, q in across[c] do
			local band = Skins.wear.strips[q[2]]
			local w = band[3] / 2 * q[3]
			local hw = half(q[1]) - 0.16
			local ids = {}
			for e = 0, 9 do
				local t = (e // 2) / 4
				local l = lerp(hw, -hw, t)
				local x, y, z, nx, ny, nz = T.on(q[1] + (t - 0.5) * q[4] + (if e % 2 == 0 then -w else w), l, 0.0026)
				ids[e + 1] = m:v(x, y, z, nx, ny, nz, dim, dim, dim, l / 8, if e % 2 == 0 then band[1] else band[2])
			end
			for e = 0, 3 do
				m:quad(ids[e * 2 + 1], ids[e * 2 + 3], ids[e * 2 + 2], ids[e * 2 + 4])
			end
		end
		local v0, v1 = Skins.wear.strips.iron[1], Skins.wear.strips.iron[2]
		for _, q in irons[c] do
			local cell = Skins.wear.cells[q[3]]
			local mid, high = (v0 + v1) / 2, (v1 - v0) / 2 * cell[4]
			-- a grate lies along the road: its picture runs from left to right, so it is turned
			local along = q[3] == "grate" or q[3] == "slot"
			local long, wide = cell[3], cell[4]
			local ids = {}
			local cs, sn = math.cos(q[4]), math.sin(q[4])
			for e = 0, 3 do
				local a, b = (if e < 2 then -0.5 else 0.5), (if e % 2 == 0 then 0.5 else -0.5)
				local ds, dl = a * (if along then long else wide), b * (if along then wide else long)
				local x, y, z, nx, ny, nz = T.on(q[1] + ds * cs - dl * sn, q[2] + ds * sn + dl * cs, 0.0052)
				local u = if along then a + 0.5 else b + 0.5
				local w = if along then b else a
				ids[e + 1] = m:v(x, y, z, nx, ny, nz, dim, dim, dim, lerp(cell[1], cell[2], u), mid + w * 2 * high)
			end
			m:quad(ids[1], ids[2], ids[3], ids[4])
		end
		T:put(m, "Wear", { skin = "wear", material = M.Asphalt, transparency = 0.02 })
	end
	local groups = {}
	for _, s in loops do
		local c = cellOf(s)
		groups[c] = groups[c] or {}
		table.insert(groups[c], s)
	end
	local seal = Skins.marks.strips.joint
	for c = 1, #cuts - 1 do
		local m = Mesher.new()
		for _, s in groups[c] or {} do
			local hw = half(s) + 0.3
			local ids = {}
			for e = 0, 9 do
				local l = lerp(hw, -hw, (e // 2) / 4)
				local x, y, z, nx, ny, nz = T.on(s + (if e % 2 == 0 then -0.05 else 0.05), l, 0.0048)
				ids[e + 1] = m:v(x, y, z, nx, ny, nz, dim, dim, dim, l / 8 + s, if e % 2 == 0 then seal[1] else seal[2])
			end
			for e = 0, 3 do
				m:quad(ids[e * 2 + 1], ids[e * 2 + 3], ids[e * 2 + 2], ids[e * 2 + 4])
			end
		end
		T:put(m, "Loops", { skin = "marks", material = M.Asphalt, transparency = 0.02 })
	end

	-- cables for timing, cameras and lights lie along the foot of the barriers, in stretches
	for c = 1, #cuts - 1 do
		local m = Mesher.new()
		for sd = 1, 2 do
			local a, b = S[cuts[c]], S[cuts[c + 1]]
			if R.u() < 0.55 then
				local many, last = 1 + math.floor(3 * R.u()), {}
				for s = a, b, 5 do
					for q = 1, many do
						local l = Walls.line(T, sd, s, -0.07 - 0.05 * q - 0.04 * noise(s * 0.2, q * 9))
						local x, y, z = T.on(s, l, 0.018)
						local w = last[q]
						if w then
							local k = if q == 2 then { 0.10, 0.055, 0.02 } else { 0.012, 0.012, 0.013 }
							m:rod(w[1], w[2], w[3], x, y, z, 0.016, 0.016, 4, k)
						end
						last[q] = { x, y, z }
					end
				end
			end
		end
		T:put(m, "Cables", {})
	end

	if wet > 0.1 then
		Wear.water(T)
	end
end

--- Water on the road: pools in the hollows and along the edges, and a thin film between them that mirrors the sky.
function Wear.water(T)
	local F, S, cuts = T.F, T.S, T.cuts
	local size, wide = Skins.water.along, Skins.water.up
	for c = 1, #cuts - 1 do
		local m = Mesher.new()
		local prev
		for r = cuts[c], cuts[c + 1] do
			local ids = {}
			local hw = F.hw[r]
			local a, b = math.min(3, T.bounds[1][r][1]), math.min(3, T.bounds[2][r][1])
			for q = 0, 6 do
				local l = lerp(hw + a, -hw - b, q / 6)
				local x, y, z = T.rowAt(r, l, 0.0075)
				-- the pattern drifts across the road, so that it never lines up with itself
				ids[q + 1] = m:v(x, y, z, F.nx[r], F.ny[r], F.nz[r], 1, 1, 1, S[r] / size, (l + S[r] * 0.053) / wide)
			end
			if prev then
				m:strip(prev, ids)
			end
			prev = ids
		end
		T:put(m, "Water", {
			skin = "water",
			material = M.Glass,
			reflectance = 0.25 + 0.3 * T.wet,
			transparency = if T.wet > 0.45 then 0.02 else 0.4,
		})
	end
end

return Wear
