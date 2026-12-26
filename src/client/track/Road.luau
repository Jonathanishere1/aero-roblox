--!native
--!optimize 2
-- The road and everything flat beside it, up to the barriers and just behind them: asphalt with rubber, seams and patches, white lines,
-- the grid, ribbed kerbs, artificial grass, mown grass, raked gravel or painted run-off. The heights and the borders between surfaces are
-- the ones the driving model feels (DriveCar:ground).
local Client = script.Parent.Parent
local Mesher = require(Client.Mesher)
local Base = require(script.Parent.Base)
local Skins = require(script.Parent.Skins)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EMath = require(ReplicatedStorage:WaitForChild("Aero").engine.Math)
local clamp, lerp, smooth, noise = math.clamp, EMath.lerp, EMath.smooth, Base.noise
local M = Enum.Material

local Road = {}

--- Where cars brake, turn in and accelerate, and how much rubber lies there. Fills T.zones and T.rub.
function Road.zones(T)
	local P, n = T.path, T.path.n
	local list = table.clone(T.file.corners)
	table.sort(list, function(a, b)
		return a.s < b.s
	end)
	local zones, rub = {}, table.create(n, 0.22)
	for q, c in list do
		local before = if q > 1 then list[q - 1].s else list[#list].s - P.length
		local gap = c.s - before
		local brake = if c.r < 230 then clamp((gap - 45) * 0.17 + (120 - c.r) * 0.22, 0, 130) else 0
		local z = {
			apex = c.s,
			turn = c.s - clamp(c.r * 0.7, 12, 70),
			exit = c.s + clamp(c.r * 0.9, 16, 90),
			brake = brake,
			heavy = brake / 130,
			side = if c.dir == "L" then 1 else -1,
			r = c.r,
		}
		table.insert(zones, z)
		local a, b = math.floor(z.turn - brake), math.floor(z.exit + 25)
		for m = a, b do
			local j = m % n + 1
			local v = if m < z.turn then 0.5 + 0.5 * z.heavy elseif m < z.apex then 0.62 + 0.38 * smooth(260, 40, c.r) else 0.5 + 0.3 * smooth(200, 30, c.r)
			rub[j] = math.max(rub[j], v)
		end
	end
	for m = -200, 60 do
		local j = m % n + 1
		rub[j] = math.max(rub[j], 0.42)
	end
	T.zones, T.rub = zones, Base.blur(rub, 14)
end

--- A rectangle lying on the ground: long metres along the road, wide metres across.
local function flat(T, m, s, l, long, wide, c, uv, lift)
	local ids = {}
	for q = 0, 3 do
		local u, w = if q % 2 == 0 then 0 else 1, if q < 2 then 0 else 1
		-- left before right, back before front
		local x, y, z, nx, ny, nz = T.on(s + (w - 0.5) * long, l + (0.5 - u) * wide, lift or 0.007)
		ids[q + 1] = m:v(x, y, z, nx, ny, nz, c[1], c[2], c[3], lerp(uv[1], uv[3], w), lerp(uv[2], uv[4], u))
	end
	m:quad(ids[1], ids[2], ids[3], ids[4])
end
Road.flat = flat

--- A see-through strip along the road: tyre marks, seams, dust. side(s) gives its middle in metres left of the centreline, w how many times
--- its natural width it has. It narrows to a point over `tip` metres at both ends.
function Road.ribbon(T, m, name, s0, s1, side, w, lift, o)
	o = o or {}
	local strip = Skins[o.sheet or "marks"].strips[name]
	local v0, v1, metres = strip[1], strip[2], strip[3] * (w or 1)
	if o.flip then
		v0, v1 = v1, v0
	end
	local c = o.color or { 1, 1, 1 }
	local shift = o.shift or 0
	local tip = math.min(o.tip or 1.5, (s1 - s0) * 0.4)
	local n = T.path.n
	local at = { s0 }
	if tip > 0 then
		table.insert(at, s0 + tip * 0.5)
		table.insert(at, s0 + tip)
	end
	-- the rows of the road in between
	local r = T.rowOf[(s0 % n) // 1 + 1] + 1
	local turn = s0 // n
	while true do
		if r > #T.S - 1 then
			r, turn = 1, turn + 1
		end
		local s = T.S[r] + turn * n
		if s >= s1 - math.max(tip, 0.2) then
			break
		end
		if s > at[#at] + 0.2 then
			table.insert(at, s)
		end
		r += 1
	end
	if tip > 0 then
		table.insert(at, s1 - tip)
		table.insert(at, s1 - tip * 0.5)
	end
	table.insert(at, s1)
	local pa, pb
	local last = #at
	for k, s in at do
		local e = math.min(s - s0, s1 - s)
		local h = metres / 2 * (if tip > 0 then 0.06 + 0.94 * smooth(0, tip, e) else 1)
		local l = side(s)
		local x, y, z, nx, ny, nz = T.on(s, l + h, lift)
		local u = s / 8 + shift
		local a = m:v(x, y, z, nx, ny, nz, c[1], c[2], c[3], u, v0)
		x, y, z = T.on(s, l - h, lift)
		local b = m:v(x, y, z, nx, ny, nz, c[1], c[2], c[3], u, v1)
		if pa then
			m:quad(pa, pb, a, b)
		end
		pa, pb = a, b
	end
	return last
end

-- ---- the surfaces -----------------------------------------------------------------------------------------------------------
function Road.surface(T, R)
	local P, F, S, rows, cuts = T.path, T.F, T.S, T.rows, T.cuts
	local n, road, look, place, wet = P.n, T.road, T.look, T.place, T.wet
	local theme, night = look.theme, look.night
	local street, desert, park = theme == "street", theme == "desert", theme == "park"
	local kA = Skins.asphalt.along
	local damp = 1 - 0.46 * wet
	local dim = if night then 0.9 else 1

	-- stretches that were laid at different times
	local joints = {}
	do
		local s, tone = 60 + R.u() * 120, 1
		while s < n - 60 do
			local r = T.rowOf[s // 1 + 1]
			tone = if R.u() < 0.45 then 0.86 + 0.24 * R.u() else 1
			table.insert(joints, { r = r, s = S[r], tone = tone })
			s += 110 + 330 * R.u()
		end
	end
	T.joints = joints
	local tones, before = table.create(#rows, 1), {}
	do
		local q, tone = 1, 1
		for r = 1, #rows do
			if joints[q] and joints[q].r == r then
				before[r] = tone
				tone = joints[q].tone
				q += 1
			end
			tones[r] = tone
		end
		before[#rows] = tone
	end

	local mean = Skins.asphalt.mean[1]
	local base = place.tar / mean * damp * dim
	--- Brightness and warmth of the road at a point.
	local function tarmac(r, l, s, x, z, tone)
		local o = l - F.off[r]
		local a = math.abs(o)
		local rub = T.rub[rows[r]]
		local d = (o / 1.75) ^ 2
		local band = if d < 9 then math.exp(-d) else 0
		local e = ((a - 0.8) / 0.34) ^ 2
		local wheel = if e < 9 then math.exp(-e) else 0
		local edge = F.hw[r] - math.abs(l)
		local k = 0.90 + 0.13 * noise(s * 0.013, l * 0.42 + 40) + 0.10 * noise(x * 0.055, z * 0.055) + 0.07 * noise(s * 0.21, l * 1.6)
		k *= (1 - (0.44 * band + 0.20 * wheel) * rub) * tone
		-- dust and sand lie where nobody drives
		local dust = smooth(2.6, 5.5, a) * 0.10 + (if edge < 0.6 then 0.10 * smooth(0.6, 0, edge) else 0) + (if desert then 0.05 else 0)
		k *= 1 + dust
		return k * base, dust
	end
	-- colours of the ground beside the road: how far each picture is tinted
	local dry = place.grass
	local gr, gg, gb = 0.62 + 0.32 * dry, 0.61 - 0.02 * dry, 0.66 - 0.18 * dry
	local soft = (1 - 0.34 * wet) * (if night then 0.8 else 1)
	gr, gg, gb = gr * soft, gg * soft, gb * soft
	local sand = Base.hue("earth", if desert then "#b39a72" else "#7d6f58", soft)
	local pave = Base.hue("slab", "#8d8b86", soft)
	local paints = {}
	for q, hex in place.paint or {} do
		paints[q] = Base.hue("kerb", hex, 0.8 * soft)
	end

	-- the borders of the surfaces on each side, in metres from the edge of the road: tar ends, artificial grass ends, gravel starts
	local bounds = { {}, {} }
	for sd = 1, 2 do
		local E, K, G = road.ext[sd], road.kerb[sd], road.gravel[sd]
		for r = 1, #rows do
			local j = rows[r]
			local e = E[j]
			local g = G[j] > 0.42
			local kerb = K[j] > 0.04
			local a, b, c
			if street then
				a, b, c = e, e, e
			elseif desert then
				a, b, c = e * 0.5, e * 0.5, e
			elseif g then
				a, b, c = math.min(2.2, e), math.min(2.2, e), math.min(2.2, e)
				-- the ends of a gravel bed run to a point
				local near = 9
				for m = 1, 8 do
					if G[(j - 1 + m) % n + 1] <= 0.42 or G[(j - 1 - m) % n + 1] <= 0.42 then
						near = m
						break
					end
				end
				c = lerp(e, c, smooth(0, 1, near / 8))
			else
				a = math.min(if kerb then 1.35 else 0.9, e)
				b = math.min(a + (if kerb then 1.5 * smooth(0.04, 0.6, K[j]) else 0), e)
				c = e
			end
			bounds[sd][r] = { a, b, c, e }
		end
		-- neighbouring rows must not jump: the borders run slanted from one to the next
		for q = 1, 2 do
			local copy = {}
			for r, v in bounds[sd] do
				copy[r] = v[q]
			end
			for r = 1, #rows do
				local w, t = 0, 0
				for m = -2, 2 do
					local v = copy[clamp(r + m, 1, #rows)]
					w += v
					t += 1
				end
				if q == 1 and park then
					-- the driving model already counts this as tarmac, so it may only grow
					bounds[sd][r][q] = math.min(math.max(w / t, copy[r]), bounds[sd][r][4])
				elseif q == 2 then
					bounds[sd][r][q] = clamp(w / t, bounds[sd][r][1], bounds[sd][r][4])
				end
			end
		end
	end
	for sd = 1, 2 do
		for _, v in bounds[sd] do
			v[2] = math.max(v[1], v[2])
			v[3] = clamp(v[3], v[2], v[4])
		end
	end
	T.bounds = bounds

	local COLS = { 3.4, 2.35, 1.6, 1.12, 0.8, 0.46, 0, -0.46, -0.8, -1.12, -1.6, -2.35, -3.4 }
	for c = 1, #cuts - 1 do
		local tar, grass, gravel, turf, earth, slab, paint = Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new()
		local prev
		for r = cuts[c], cuts[c + 1] do
			local s, hw, off = S[r], F.hw[r], F.off[r]
			local nx, ny, nz = F.nx[r], F.ny[r], F.nz[r]
			local function line(tone)
				local ids = table.create(17)
				local function at(l)
					local x, y, z = T.rowAt(r, l, 0)
					local k, d = tarmac(r, l, s, x, z, tone)
					table.insert(ids, tar:v(x, y, z, nx, ny, nz, k * (1 + 0.35 * d), k * (1 + 0.1 * d), k * (1 - 0.45 * d), x / kA, z / kA))
				end
				local w = hw - 0.4
				at(hw)
				at(w)
				for _, q in COLS do
					at(clamp(off + q, -w, w))
				end
				at(-w)
				at(-hw)
				return ids
			end
			-- where the road was relaid, the row belongs to both stretches
			local first = if before[r] and r > cuts[c] then line(before[r]) else nil
			if first and prev then
				tar:strip(prev, first)
			end
			local ids = if r == cuts[c + 1] and first then first else line(tones[r])
			if prev and not first then
				tar:strip(prev, ids)
			end
			prev = ids
		end

		-- beside the road
		for sd = 1, 2 do
			local sg = if sd == 1 then 1 else -1
			local room = T.room[sd]
			--- One strip between two borders. from(r), to(r): metres from the edge of the road; put(r, d): adds a point there.
			local function strip(m, from, to, put, drop)
				local pa, pb, w0
				for r = cuts[c], cuts[c + 1] do
					local d0, d1 = from(r), to(r)
					local w = d1 - d0
					local a, b
					if w > 0.02 or (w0 and w0 > 0.02) or (r < cuts[c + 1] and to(r + 1) - from(r + 1) > 0.02) then
						a = put(m, r, d0, 0)
						b = put(m, r, d1, drop or 0)
						if pa and (w > 0.02 or w0 > 0.02) then
							m:quad(pa, pb, a, b, sg > 0)
						end
					end
					pa, pb, w0 = a, b, w
				end
			end
			local B = bounds[sd]
			local function point(skin, k, along)
				local u = Skins[skin].along
				return function(m, r, d, drop)
					local l = sg * (F.hw[r] + d)
					local x, y, z = T.rowAt(r, l, -drop)
					local q, w1, w2, w3 = k(r, d, x, z)
					w1, w2, w3 = w1 or 1, w2 or 1, w3 or 1
					return m:v(x, y, z, F.nx[r], F.ny[r], F.nz[r], q * w1, q * w2, q * w3, if along then S[r] / u else x / u, if along then l / u else z / u)
				end
			end
			-- tarmac beside the road: a little lighter and dirtier than the road
			local beside = point("asphalt", function(r, d, x, z)
				local far = smooth(0, 3, d)
				local k = base * (0.98 + 0.2 * noise(x * 0.11, z * 0.11) + 0.1 * noise(x * 0.6, z * 0.6)) * (1 + 0.1 * far)
				return k, 1.04, 1.01, 0.95
			end)
			local function b1(r)
				return B[r][1]
			end
			local function b2(r)
				return B[r][2]
			end
			local function b3(r)
				return B[r][3]
			end
			local function b4(r)
				return B[r][4]
			end
			local function mid(f, g, t)
				return function(r)
					return lerp(f(r), g(r), t)
				end
			end
			local function zero()
				return 0
			end
			if desert and #paints > 0 then
				-- painted bands along the outside of the run-off
				local function p1(r)
					return B[r][1] * 0.36
				end
				strip(tar, zero, p1, beside)
				local bands = 5
				for q = 0, bands - 1 do
					local tone = paints[q % #paints + 1]
					strip(paint, mid(p1, b1, q / bands), mid(p1, b1, (q + 1) / bands), function(m, r, d, drop)
						local l = sg * (F.hw[r] + d)
						local x, y, z = T.rowAt(r, l, -drop)
						local k = (0.82 + 0.24 * noise(x * 0.13, z * 0.13)) * dim
						return m:v(x, y, z, F.nx[r], F.ny[r], F.nz[r], tone[1] * k, tone[2] * k, tone[3] * k, S[r] / 2, 0.55 + 0.3 * (d % 1))
					end)
				end
			else
				strip(tar, zero, mid(zero, b1, 0.4), beside)
				strip(tar, mid(zero, b1, 0.4), b1, beside)
			end
			if park then
				local t = 0.86 * soft
				strip(
					turf,
					b1,
					b2,
					point("turf", function(r, d, x, z)
						return t * (0.72 + 0.34 * noise(x * 0.3, z * 0.3)), 1, 1, 1
					end, true)
				)
				-- mown in lanes of 2.7 m, lighter and darker in turn, with bare and dry patches
				local LANE = 2.7
				for lane = 0, 8 do
					local tone = if lane % 2 == 0 then 1.07 else 0.93
					strip(
						grass,
						function(r)
							return clamp(lane * LANE, B[r][2], B[r][3])
						end,
						function(r)
							return clamp((lane + 1) * LANE, B[r][2], B[r][3])
						end,
						point("grass", function(r, d, x, z)
							local a, b = noise(x * 0.03, z * 0.03), noise(x * 0.17 + 5, z * 0.17)
							local worn = smooth(0.62, 0.9, b) * (0.25 + 0.6 * dry)
							local q = tone * (0.8 + 0.3 * a + 0.14 * b)
							return q, gr * (1 + 0.4 * worn), gg * (1 + 0.05 * worn), gb * (1 - 0.15 * worn)
						end)
					)
				end
				for lane = 0, 3 do
					strip(
						gravel,
						mid(b3, b4, lane / 4),
						mid(b3, b4, (lane + 1) / 4),
						point("gravel", function(r, d, x, z)
							local q = soft * (0.80 + 0.22 * noise(x * 0.09, z * 0.09) + 0.1 * noise(x * 0.5, z * 0.5))
							return q, 1, 0.97, 0.93
						end, true)
					)
				end
			elseif desert then
				for lane = 0, 2 do
					strip(
						earth,
						mid(b2, b4, lane / 3),
						mid(b2, b4, (lane + 1) / 3),
						point("earth", function(r, d, x, z)
							return 0.78 + 0.26 * noise(x * 0.06, z * 0.06) + 0.12 * noise(x * 0.4, z * 0.4), sand[1], sand[2], sand[3]
						end)
					)
				end
			end
			-- behind the barrier: a strip that leads over to the land, as wide as the neighbouring stretch of road leaves room for
			local function back(r, w)
				return B[r][4] + math.min(w, room[rows[r]])
			end
			local function behind(a, b, m, put, drop)
				strip(m, function(r)
					return back(r, a)
				end, function(r)
					return back(r, b)
				end, put, drop)
			end
			if park then
				local green = point("grass", function(r, d, x, z)
					local a = noise(x * 0.05, z * 0.05)
					return 0.72 + 0.3 * a, gr * 1.04, gg, gb
				end)
				behind(0, 1.6, grass, green)
				-- the service road
				behind(
					1.6,
					4.8,
					tar,
					point("asphalt", function(r, d, x, z)
						return base * (1.02 + 0.3 * noise(x * 0.08, z * 0.08)), 1.06, 1.02, 0.94
					end)
				)
				behind(4.8, 9, grass, green)
			elseif desert then
				behind(
					0,
					9,
					earth,
					point("earth", function(r, d, x, z)
						return 0.76 + 0.3 * noise(x * 0.05, z * 0.05), sand[1], sand[2], sand[3]
					end)
				)
			else
				behind(
					0,
					7,
					slab,
					point("slab", function(r, d, x, z)
						return 0.74 + 0.3 * noise(x * 0.07, z * 0.07), pave[1], pave[2], pave[3]
					end)
				)
			end
		end
		T:put(tar, "Tar", { material = M.Asphalt, skin = "asphalt", reflectance = if wet > 0.1 then 0.05 + 0.16 * wet else 0 })
		T:put(grass, "Grass", { material = M.Grass, skin = "grass" })
		T:put(gravel, "Gravel", { material = M.Pebble, skin = "gravel" })
		T:put(turf, "Turf", { material = M.Fabric, skin = "turf" })
		T:put(earth, "Earth", { material = M.Sand, skin = "earth" })
		T:put(slab, "Slab", { material = M.Concrete, skin = "slab" })
		T:put(paint, "Paint", { material = M.Concrete, skin = "kerb" })
	end
end

-- ---- paint and kerbs --------------------------------------------------------------------------------------------------------
function Road.paint(T, R)
	local P, F, S, cuts = T.path, T.F, T.S, T.cuts
	local road, wet, place = T.road, T.wet, T.place
	local dim = (1 - 0.4 * wet) * (if T.look.night then 0.92 else 1)
	local WHITE = Base.hue("kerb", "#dcdbd7", dim)
	local tones = {}
	for q, hex in place.kerb do
		tones[q] = Base.hue("kerb", hex, dim)
	end
	local CONCRETE = Base.hue("kerb", "#9a958a", dim)
	-- how much the cars run over each side: the inside at the apex, the outside on the way in and out
	T.over = { table.create(P.n, 0), table.create(P.n, 0) }
	for _, z in T.zones do
		local inner, outer = if z.side == 1 then 1 else 2, if z.side == 1 then 2 else 1
		for q, at in { z.apex, z.exit + 12, z.turn } do
			local long = if q == 1 then 16 else 24
			local list = T.over[if q == 1 then inner else outer]
			for d = -long, long do
				local i = math.floor(at + d) % P.n + 1
				list[i] = math.max(list[i], (1 - (d / long) ^ 2) * (if q == 3 then 0.5 else 1))
			end
		end
	end
	-- heights across a kerb, as in the driving model: metres from the edge of the road, share of the full height, share of the ridges
	local ACROSS = { { -0.03, 0, 0 }, { 0.1, 0, 0.3 }, { 0.34, 0.47, 1 }, { 0.62, 1, 1 }, { 1.35, 1, 1 }, { 1.41, -0.3, 0 } }
	local RIDGE, UP, H = 0.5, 0.36, 0.011 -- metres from ridge to ridge, metres of its slope, half its height
	for c = 1, #cuts - 1 do
		local m = Mesher.new()
		local function flush()
			T:put(m, "Kerb", { material = M.Concrete, skin = "kerb", shadow = false, reflectance = if wet > 0.1 then 0.08 else 0 })
			m = Mesher.new()
		end
		for sd = 1, 2 do
			local sg = if sd == 1 then 1 else -1
			-- the white line at the edge of the road, 12 cm wide
			local pa, pb
			for r = cuts[c], cuts[c + 1] do
				local ids = {}
				for q = 0, 1 do
					local l = sg * (F.hw[r] - 0.02 - 0.12 * q)
					local x, y, z = T.rowAt(r, l, 0.006)
					local k = 0.86 + 0.16 * noise(S[r] * 0.05, sd * 7)
					ids[q + 1] = m:v(x, y, z, F.nx[r], F.ny[r], F.nz[r], WHITE[1] * k, WHITE[2] * k, WHITE[3] * k, S[r] / 2, 0.42 + 0.09 * q)
				end
				if pa then
					m:quad(pa, pb, ids[1], ids[2], sg < 0)
				end
				pa, pb = ids[1], ids[2]
			end
			-- kerbs: ridges half a metre apart, one colour a metre
			local K = road.kerb[sd]
			local s0, s1 = S[cuts[c]], S[cuts[c + 1]]
			local count = math.floor((s1 - s0) / RIDGE + 0.5)
			local step = (s1 - s0) / count
			for q = 0, count - 1 do
				local a = s0 + q * step
				local ka, kb = T.read(K, a), T.read(K, a + step)
				if ka <= 0.04 or kb <= 0.04 then
					continue
				end
				if m:room() < 40 then
					flush()
				end
				local tone = tones[(a + 0.01) // 1 % #tones + 1]
				local wear = 0.88 + 0.16 * noise(a * 0.11, sd * 5)
				-- some blocks were painted long ago, some have lost most of their paint; tyres blacken the side where cars cross
				local age = noise((a // 1) * 3.7, sd * 11 + 2)
				local bare = if age > 0.78 then 0.55 * smooth(0.78, 0.92, age) else 0
				local black = 0.62 * T.read(T.over[sd], a) * (0.55 + 0.6 * noise(a * 0.7, sd * 3 + 8))
				tone = {
					lerp(tone[1], CONCRETE[1], bare),
					lerp(tone[2], CONCRETE[2], bare),
					lerp(tone[3], CONCRETE[3], bare),
				}
				-- the long slope, then the short drop behind it; each with its own light
				for face = 1, 2 do
					local p0, p1 = if face == 1 then a else a + UP * step / RIDGE, if face == 1 then a + UP * step / RIDGE else a + step
					local h0, h1 = if face == 1 then -H else H, if face == 1 then H else -H
					local tilt = (h1 - h0) / (p1 - p0)
					local dark = if face == 1 then 1 else 0.62
					local line = {}
					for e = 0, 1 do
						local s, h = if e == 0 then p0 else p1, if e == 0 then h0 else h1
						local x, y, z, lx, lz, tb, hw, nx, ny, nz = T.frame(s)
						local k = if e == 0 then ka else kb
						-- lean the light with the slope: forwards is (-lz, lx)
						local mx, mz = nx + lz * tilt, nz - lx * tilt
						for w, p in ACROSS do
							local l = sg * (hw + p[1])
							local d = math.max(0, p[1])
							local side = if w == 6 then sg * 0.9 elseif w == 3 then -sg * 0.12 else 0
							local v = tone
							local g = wear
								* dark
								* (if (face == 1) == (e == 0) then 0.74 else 1)
								* (if w == 1 then 0.8 elseif w == 6 then 0.5 else 1)
								* (1 - black * (if w < 4 then 1 elseif w == 4 then 0.75 else 0.2))
							line[e * 6 + w] = m:v(
								x + lx * l,
								y - l * tb - Base.FALL * d + 0.045 * k * p[2] + h * p[3] * math.min(1, k * 2) + 0.005,
								z + lz * l,
								mx + lx * side,
								ny,
								mz + lz * side,
								v[1] * g,
								v[2] * g,
								v[3] * g,
								s / 2,
								clamp(p[1] / 1.4, 0.01, 0.99)
							)
						end
					end
					for w = 1, 5 do
						m:quad(line[w], line[w + 1], line[w + 6], line[w + 7], sg > 0)
					end
				end
			end
		end
		flush()
	end

	-- the start: a chequered line, and a box for every car
	local m = Mesher.new()
	local BLACK = Base.hue("kerb", "#1a1a1b", dim)
	local YELLOW = Base.hue("kerb", place.yellow, dim)
	local w0 = P.hw[1] - 0.2
	local count = math.floor(w0 * 2 / 0.46)
	local size = 2 * w0 / count
	for a = 0, 1 do
		for q = 0, count - 1 do
			local u = (q * 0.23) % 1
			flat(T, m, (a - 0.5) * 0.46, w0 - (q + 0.5) * size, 0.46, size, if (a + q) % 2 == 0 then WHITE else BLACK, { u, 0.4, u + 0.22, 0.72 }, 0.009)
		end
	end
	for k = 0, 21 do
		local s = -6 - k * 8 - 0.8
		local o = P.hw[P:idx(s) + 1] * 0.42 * (if k % 2 == 0 then 1 else -1)
		local u = k * 0.17
		flat(T, m, s, o, 0.18, 2.9, WHITE, { u, 0.4, u + 0.09, 0.95 }, 0.009)
		for _, q in { 1, -1 } do
			flat(T, m, s - 0.85, o + 1.38 * q, 1.7, 0.14, WHITE, { u, 0.5, u + 0.8, 0.6 }, 0.009)
		end
		-- the yellow line that shows the driver where the front wheels go
		local out = if k % 2 == 0 then 1 else -1
		flat(T, m, s - 0.55, o + 2.35 * out, 0.12, 1.7, YELLOW, { u, 0.45, u + 0.06, 0.8 }, 0.009)
	end
	T:put(m, "Grid", { material = M.Concrete, skin = "kerb" })
end

-- ---- marks ------------------------------------------------------------------------------------------------------------------
--- Seams, rubber, tyre marks, dust, loose stones and ragged grass edges: see-through strips a few millimetres above the ground.
function Road.marks(T, R)
	local P, F, S, rows, cuts = T.path, T.F, T.S, T.rows, T.cuts
	local n, road, look, place = P.n, T.road, T.look, T.place
	local street, desert, park = look.theme == "street", look.theme == "desert", look.theme == "park"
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
	-- they are drawn in this order, one over the other
	local function add(level, name, s0, s1, side, w, o)
		if s1 - s0 < 0.6 then
			return
		end
		table.insert(cells[cellOf(s0)], { level, name, s0, s1, side, w, o })
	end
	local function lineAt(s)
		local _, _, _, _, _, _, _, _, _, _, off = T.frame(s)
		return off
	end
	local function half(s)
		local _, _, _, _, _, _, hw = T.frame(s)
		return hw
	end
	-- the lanes in which the road was laid, and the joints across it
	for c = 1, #cuts - 1 do
		local a, b = S[cuts[c]], S[cuts[c + 1]]
		for q = 1, 2 do
			local share = if q == 1 then 0.34 else -0.32
			add(1, "joint", a, b, function(s)
				return half(s) * share
			end, 1, { tip = 0, shift = q * 0.37 })
		end
		if desert or street then
			for sg = -1, 1, 2 do
				add(2, "dust", a, b, function(s)
					return sg * (half(s) - 0.5)
				end, if desert then 1.1 else 0.7, { tip = 0, shift = sg * 0.21, color = if desert then { 1, 1, 1 } else { 0.8, 0.8, 0.8 } })
			end
		end
	end
	-- wide rubber where cars brake, turn and pull away, and single marks of locked and spinning wheels
	for _, z in T.zones do
		local from = z.turn - z.brake
		if z.r < 260 then
			for q = 1, 2 do
				local d = R.n() * 0.35
				add(3, "band", from - 20 + 30 * R.u(), z.exit + 50 * R.u(), function(s)
					return lineAt(s) + d
				end, 0.8 + 0.3 * R.u(), { tip = 18, shift = R.u() })
			end
		end
		if z.brake > 25 then
			for q = 1, 3 + math.floor(4 * z.heavy) do
				local a = from + z.brake * 0.75 * R.u()
				local d = R.n() * 0.5
				add(4, "pair", a, math.min(z.turn + 14 * R.u(), a + 30 + 70 * R.u()), function(s)
					return lineAt(s) + d
				end, 1, { tip = 5, shift = R.u() })
			end
			for q = 1, 3 + math.floor(7 * z.heavy) do
				local a = from + z.brake * (0.1 + 0.85 * R.u())
				local long = 9 + 46 * R.u() * R.u()
				local l0 = lineAt(a) + (if R.u() < 0.5 then -0.8 else 0.8) + R.n() * 1.1
				local lean = R.n() * 0.02
				-- a locked wheel runs straight on where the road starts to bend
				local k0 = P.k[(a // 1) % n + 1]
				add(5, if R.u() < 0.75 then "skid" else "scuff", a, a + long, function(s)
					local w = s - a
					local k = P.k[(s // 1) % n + 1]
					return clamp(l0 + lean * w - (k + k0) * 0.25 * w * w * 0.8, -half(s) - 6, half(s) + 6)
				end, 0.9 + 0.3 * R.u(), { tip = 3, shift = R.u() })
			end
		end
		-- pulling away: two marks that follow the line out to the kerb
		for q = 1, 1 + math.floor(3 * smooth(160, 25, z.r)) do
			local a = z.apex + 6 + 16 * R.u()
			local d = R.n() * 0.5
			local out = -z.side * (0.2 + 0.7 * R.u())
			local long = 26 + 40 * R.u()
			add(5, "pair", a, a + long, function(s)
				return clamp(lineAt(s) + d + out * smooth(0, long, s - a), -half(s) - 0.4, half(s) + 0.4)
			end, 1, { tip = 6, shift = R.u() })
		end
		-- crumbs of rubber collect outside the line
		for q = 1, 2 do
			local d = 2.9 + 1.1 * q + 0.4 * R.n()
			add(6, "crumbs", z.apex - 30 * R.u(), z.exit + 40 + 50 * R.u(), function(s)
				return clamp(lineAt(s) - z.side * d, -half(s) + 0.5, half(s) - 0.5)
			end, 0.9 + 0.3 * R.u(), { tip = 14, shift = R.u() })
		end
	end
	for k = 1, math.floor(n / 260) do
		-- crumbs along the straights, thin
		local s = R.u() * n
		local sg = if R.u() < 0.5 then -1 else 1
		add(6, "crumbs", s, s + 50 + 90 * R.u(), function(q)
			return sg * (half(q) - 1.1)
		end, 0.75, { tip = 20, shift = R.u() })
	end
	-- cracks and their seals
	local old = smooth(0.075, 0.11, place.tar)
	for k = 1, math.floor((4 + 16 * old) * n / 5300) do
		local s, l = R.u() * n, (R.u() * 2 - 1) * 4.6
		local long = 8 + 30 * R.u()
		if R.u() < 0.55 then
			add(2, "cracks", s, s + long, function()
				return l
			end, 0.9 + 0.4 * R.u(), { tip = 4, shift = R.u() })
		else
			local lean = R.n() * 0.04
			add(2, "seal", s, s + long, function(q)
				return l + lean * (q - s)
			end, 0.8 + 0.4 * R.u(), { tip = 1, shift = R.u() })
		end
	end
	-- where the grid stands: tyre marks and drips in every box
	for k = 0, 21 do
		local s = -6 - k * 8 - 0.8
		local o = P.hw[P:idx(s) + 1] * 0.42 * (if k % 2 == 0 then 1 else -1)
		add(4, "pair", s - 4.2, s + 9 + 6 * R.u(), function()
			return o
		end, 0.98, { tip = 3, shift = R.u() })
		add(3, "oil", s - 5, s - 1, function()
			return o
		end, 0.9, { tip = 1.2, shift = R.u() })
	end
	-- stones thrown out of the gravel, and grass growing over the edge of the tarmac
	for sd = 1, 2 do
		local sg = if sd == 1 then 1 else -1
		local B = T.bounds[sd]
		if park then
			for c = 1, #cuts - 1 do
				local a0 = cuts[c]
				-- stretches with the same neighbour of the tarmac
				local r = a0
				while r < cuts[c + 1] do
					local function kind(q)
						return if road.gravel[sd][rows[q]] > 0.42 then 1 elseif B[q][2] - B[q][1] > 0.05 then 2 else 3
					end
					local k, e = kind(r), r + 1
					while e < cuts[c + 1] and kind(e) == k do
						e += 1
					end
					local s0, s1 = S[r], S[e]
					local function border(which)
						return function(s)
							local q = T.rowOf[(s % n) // 1 + 1]
							local t = (s % n - S[q]) / (S[q + 1] - S[q])
							return lerp(F.hw[q] + B[q][which], F.hw[q + 1] + B[q + 1][which], t)
						end
					end
					if k == 1 then
						local edge = border(1)
						add(7, "stones", s0, s1, function(s)
							return sg * (edge(s) - 0.68)
						end, 1, { tip = 0, shift = sd * 0.31, flip = sg < 0 })
					else
						local edge = border(if k == 2 then 2 else 1)
						local g = 0.62 + 0.3 * place.grass
						add(7, "fringe", s0, s1, function(s)
							return sg * (edge(s) - 0.02)
						end, 0.7, { tip = 0, shift = sd * 0.17, flip = sg < 0, color = { g, 0.66, 0.6 } })
					end
					r = e
				end
			end
		end
	end
	for c, list in cells do
		table.sort(list, function(a, b)
			return a[1] < b[1]
		end)
		local m = Mesher.new()
		for _, q in list do
			Road.ribbon(T, m, q[2], q[3], q[4], q[5], q[6], 0.0035 + 0.0008 * q[1], q[7])
		end
		-- joints across the road
		for _, j in T.joints do
			if cellOf(j.s) == c then
				local strip = Skins.marks.strips[if R.u() < 0.5 then "joint" else "seal"]
				local w = strip[3] / 2
				local hw = half(j.s)
				local ids = {}
				for q = 0, 3 do
					local l, e = if q % 2 == 0 then hw - 0.16 else -hw + 0.16, if q < 2 then -w else w
					local x, y, z, nx, ny, nz = T.on(j.s + e, l, 0.0045)
					ids[q + 1] = m:v(x, y, z, nx, ny, nz, 1, 1, 1, l / 8, if q < 2 then strip[1] else strip[2])
				end
				m:quad(ids[1], ids[2], ids[3], ids[4])
			end
		end
		T:put(m, "Marks", { skin = "marks", material = M.Asphalt, transparency = 0.02 })
	end
end

return Road
