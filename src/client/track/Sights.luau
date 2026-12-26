--!native
--!optimize 2
-- What a place is known for: big wheels, towers, domes, stadiums, skylines and boats. They stand where they really stand (latitude and
-- longitude, to within some tens of metres), moved only as far as the road beside them needs. Their shapes are simple impressions.
local Client = script.Parent.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Stands = require(script.Parent.Stands)
local breathe = Assets.breathe
local M = Enum.Material
local cos, sin, pi, sqrt = math.cos, math.sin, math.pi, math.sqrt
local lerp = math.lerp

local Sights = {}

-- ---- shapes -------------------------------------------------------------------------------------------------------------------
-- A set of meshes for one landmark, one for each picture, in metres round its own foot.
local function kit(night)
	local K = { sets = {}, dim = if night then 0.2 else 1, night = night }
	function K.of(name)
		local m = K.sets[name]
		if not m then
			m = Mesher.new()
			K.sets[name] = m
		end
		return m
	end
	--- A colour as it looks at this time of day.
	function K.hue(hex, k)
		local c = Mesher.linear(hex)
		local q = K.dim * (k or 1)
		return { c[1] * q, c[2] * q, c[3] * q }
	end
	--- A body turned on a lathe: rings { radius, height } from the bottom up. o: rx, rz stretch; mod(turn, share of height) changes the
	--- radius; lean(share) moves a ring; tint(turn share, ring) gives a colour; tile lays a front of 24 by 25.6 metres on it; from, to:
	--- part of a turn; inside: seen from within.
	function K.lathe(name, x, y, z, n, rings, color, o)
		o = o or {}
		local m = K.of(name)
		local a0, a1 = o.from or 0, o.to or 2 * pi
		local rx, rz = o.rx or 1, o.rz or 1
		local h0, h1 = rings[1][2], rings[#rings][2]
		local last
		for q, p in rings do
			local share = if h1 > h0 then (p[2] - h0) / (h1 - h0) else 0
			local lx, lz = 0, 0
			if o.lean then
				lx, lz = o.lean(share)
			end
			-- the slope of the outline at this ring
			local e, f = rings[math.max(1, q - 1)], rings[math.min(#rings, q + 1)]
			local dr, dh = f[1] - e[1], f[2] - e[2]
			local l = 1 / math.max(1e-6, sqrt(dr * dr + dh * dh))
			local out, up = dh * l, -dr * l
			local ids, around = table.create(n + 1), 0
			local px, pz
			for k = 0, n do
				local t = a0 + (a1 - a0) * k / n
				local c, s = cos(t), sin(t)
				local r = p[1] * (if o.mod then o.mod(t, share) else 1)
				local vx, vz = c * r * rx + lx, s * r * rz + lz
				if px then
					around += sqrt((vx - px) ^ 2 + (vz - pz) ^ 2)
				end
				px, pz = vx, vz
				local nx, nz = c / rx, s / rz
				local w = 1 / sqrt(nx * nx + nz * nz)
				local g = if o.inside then -1 else 1
				local col = if o.tint then o.tint(k / n, q, share) else color
				ids[k + 1] = m:v(
					x + vx,
					y + p[2],
					z + vz,
					nx * w * out * g,
					up * g,
					nz * w * out * g,
					col[1],
					col[2],
					col[3],
					if o.tile then k * math.max(1, math.round((o.wide or 48) / 24)) / n else around / 4,
					if o.tile then -p[2] / 25.6 else p[2] / 4
				)
			end
			if last then
				for k = 1, n do
					m:quad(last[k], ids[k], last[k + 1], ids[k + 1], o.inside)
				end
			end
			last = ids
		end
	end
	--- Walls on an outline { x, z } …, with a flat roof. shift: how far the top stands to the side; kind: a picture of a front.
	function K.prism(name, pts, h0, h1, color, o)
		o = o or {}
		local area = 0
		for k, p in pts do
			local q = pts[k % #pts + 1]
			area += p[1] * q[2] - q[1] * p[2]
		end
		if area < 0 then
			local back = {}
			for k = #pts, 1, -1 do
				table.insert(back, pts[k])
			end
			pts = back
		end
		local m, roof = K.of(name), K.of(o.roof or "slab")
		local sx, sz, small = o.dx or 0, o.dz or 0, o.small or 1
		local tile = name ~= "slab" and name ~= "plain" and name ~= "lit"
		local mx, mz = 0, 0
		for _, p in pts do
			mx, mz = mx + p[1] / #pts, mz + p[2] / #pts
		end
		local u = 0
		local top = {}
		for k, p in pts do
			local q = pts[k % #pts + 1]
			local ax, az, bx, bz = p[1], p[2], q[1], q[2]
			local dx, dz = bx - ax, bz - az
			local l = sqrt(dx * dx + dz * dz)
			local nx, nz = dz / l, -dx / l
			local v = if tile then math.max(1, math.round(l / 3)) / 8 else l / 4
			local s0, s1 = if tile then -h0 / 25.6 else h0 / 4, if tile then -h1 / 25.6 else h1 / 4
			local shade = 0.86 + 0.14 * nx
			local r, g, b = color[1] * shade, color[2] * shade, color[3] * shade
			local cx, cz = mx + (ax - mx) * small + sx, mz + (az - mz) * small + sz
			local ex, ez = mx + (bx - mx) * small + sx, mz + (bz - mz) * small + sz
			local i = m:v(ax, h0, az, nx, 0, nz, r, g, b, u, s0)
			m:v(cx, h1, cz, nx, 0, nz, r, g, b, u, s1)
			m:v(bx, h0, bz, nx, 0, nz, r, g, b, u + v, s0)
			m:v(ex, h1, ez, nx, 0, nz, r, g, b, u + v, s1)
			m:quad(i, i + 1, i + 2, i + 3)
			u += v
			top[k] = { cx, cz }
		end
		if not o.open then
			local c = o.top or { 0.5 * K.dim, 0.5 * K.dim, 0.5 * K.dim }
			local first
			for k, p in top do
				local i = roof:v(p[1], h1, p[2], 0, 1, 0, c[1], c[2], c[3], p[1] / 4, p[2] / 4)
				first = first or i
				if k > 2 then
					roof:tri(first, i, i - 1)
				end
			end
		end
	end
	--- A box standing on its middle.
	function K.block(name, x, z, w, d, h0, h1, color, o)
		K.prism(name, { { x - w / 2, z - d / 2 }, { x + w / 2, z - d / 2 }, { x + w / 2, z + d / 2 }, { x - w / 2, z + d / 2 } }, h0, h1, color, o)
	end
	--- Rods from point to point.
	function K.line(name, pts, r, color, sides)
		local m = K.of(name)
		for k = 2, #pts do
			local a, b = pts[k - 1], pts[k]
			m:rod(a[1], a[2], a[3], b[1], b[2], b[3], a[4] or r, b[4] or r, sides or 4, color)
		end
	end
	return K
end

local function oval(a, b, n, x, z)
	local pts = {}
	for k = 1, n do
		local t = k / n * 2 * pi
		pts[k] = { (x or 0) + cos(t) * a, (z or 0) + sin(t) * b }
	end
	return pts
end
local function ball(r, n, low, high)
	local rings = {}
	for q = 0, n do
		local t = lerp(low or -pi / 2, high or pi / 2, q / n)
		rings[q + 1] = { math.max(0.01, r * cos(t)), r * sin(t) }
	end
	return rings
end

--- Half a ball that is h metres high while its radius is r.
local function domed(r, n, h)
	local rings = ball(1, n, 0)
	for _, p in rings do
		p[1], p[2] = p[1] * r, p[2] * h
	end
	return rings
end

--- A big wheel in the plane of the first axis.
local function wheel(K, r, lift, cabins, hex, pods)
	local steel, cable = K.hue(hex), K.hue("#9aa3a8", 0.8)
	local top = lift + r
	local n = math.max(36, cabins)
	local glow = K.night and Mesher.linear(pods) or nil
	for sg = -1, 1, 2 do
		local w = sg * r * 0.022
		for k = 1, n do
			local a, b = (k - 1) / n * 2 * pi, k / n * 2 * pi
			local x0, y0, x1, y1 = cos(a) * r, top + sin(a) * r, cos(b) * r, top + sin(b) * r
			K.of("plain"):rod(x0, y0, w, x1, y1, w, r * 0.006, r * 0.006, 5, steel)
			K.of("plain"):rod(x0 * 0.955, lerp(top, y0, 0.955), w, x1, y1, w, r * 0.0025, r * 0.0025, 3, steel)
			K.of("plain"):rod(x0, y0, w, x1, y1, -w, r * 0.002, r * 0.002, 3, steel)
			K.of("plain"):rod(0, top, w * 2.4, x0, y0, w, r * 0.0011, r * 0.0011, 3, cable)
			if glow then
				local g = { glow[1] * 0.7, glow[2] * 0.7, glow[3] * 0.7 }
				K.of("lit"):rod(x0 * 1.012, lerp(top, y0, 1.012), w, x1 * 1.012, lerp(top, y1, 1.012), w, 0.25, 0.25, 3, g)
			end
		end
		-- legs on both sides, and the axle
		for q = -1, 1, 2 do
			K.of("plain"):rod(0, top, sg * r * 0.075, q * r * 0.46, 0, sg * r * 0.26, r * 0.017, r * 0.02, 8, steel)
		end
	end
	K.of("plain"):rod(0, top, -r * 0.085, 0, top, r * 0.085, r * 0.03, r * 0.03, 12, steel, true)
	local body = K.hue(pods, if K.night then 1.6 else 1)
	local s = 2 * pi * r / cabins * 0.42
	for k = 1, cabins do
		local a = k / cabins * 2 * pi
		local x, y = cos(a) * (r + s * 0.55), top + sin(a) * (r + s * 0.55)
		K.lathe(
			"plain",
			x,
			y,
			0,
			8,
			{
				{ 0.05, -s * 0.42 },
				{ s * 0.34, -s * 0.36 },
				{ s * 0.46, -s * 0.1 },
				{ s * 0.46, s * 0.14 },
				{ s * 0.3, s * 0.38 },
				{ 0.05, s * 0.44 },
			},
			body,
			{
				rz = 1.3,
				tint = function(_, q)
					return if q == 3 or q == 4 then { 0.03 * K.dim * 3, 0.05 * K.dim * 3, 0.07 * K.dim * 3 } else body
				end,
			}
		)
	end
	-- the station
	K.block("glassfront", 0, 0, r * 0.7, r * 0.42, 0, 6.4, K.hue("#ffffff"))
end

--- Towers of offices and flats in a loose bundle. list: how many, spread: how far apart, lo to hi: how tall.
--- east: a second set for the towers of the right half, because one mesh may not be wider than 573 metres.
local function skyline(west, R, many, spread, lo, hi, east)
	for k = 1, many do
		local a, d = R.u() * 2 * pi, sqrt(R.u()) * spread
		local x, z = cos(a) * d, sin(a) * d * 0.7
		local K = if x > 0 and east then east else west
		local h = lerp(lo, hi, R.u() ^ 2) * (1.15 - 0.5 * d / spread)
		local w, e = 24 + 22 * R.u(), 22 + 18 * R.u()
		local kind = if R.u() < 0.72 then "glassfront" else "flatfront"
		local tone = K.hue(({ "#ffffff", "#dfe9f2", "#c3d3e2", "#f3e6d2", "#a9bccd" })[R.int(5) + 1], 0.8 + 0.3 * R.u())
		if R.u() < 0.3 then
			K.prism(kind, oval(w * 0.6, e * 0.6, 12, x, z), 0, h, tone)
		else
			local step = 0.62 + 0.3 * R.u()
			K.block(kind, x, z, w, e, 0, h * step, tone)
			K.block(kind, x, z, w * 0.74, e * 0.74, h * step, h, tone)
		end
		if h > hi * 0.55 and R.u() < 0.6 then
			K.of("plain"):rod(x, h, z, x, h * 1.16, z, 0.9, 0.25, 5, K.hue("#c9ced1"))
		end
		if K.night then
			-- windows with light in them
			for _ = 1, 14 do
				local s, y = if R.u() < 0.5 then -1 else 1, h * R.u() * 0.95
				local c = Mesher.linear(if R.u() < 0.7 then "#ffd9a0" else "#cfe4ff")
				local q = 0.35 + 0.4 * R.u()
				K.of("lit"):box(x + (R.u() - 0.5) * w * 0.7, y, z + s * (e / 2 + 0.2), 5 + 8 * R.u(), 1.4, 0.2, {
					c[1] * q,
					c[2] * q,
					c[3] * q,
				})
			end
		end
		if k % 4 == 0 then
			breathe()
		end
	end
end

local make = {}
function make.flyer(K)
	wheel(K, 75, 15, 28, "#dfe3e6", "#7fb4ff")
end
function make.roller(K)
	wheel(K, 79, 9, 28, "#e4e6e8", "#d05cff")
end
function make.fairwheel(K)
	wheel(K, 22, 4, 24, "#e8eaec", "#d8342c")
end
--- Three towers that carry one long garden.
function make.sands(K)
	for q = -1, 1 do
		local x = q * 108
		local tone = K.hue("#e9f0f5", if K.night then 1.6 else 1)
		K.prism("glassfront", { { x - 33, -9 }, { x + 33, -9 }, { x + 33, 6 }, { x - 33, 6 } }, 0, 194, tone)
		K.prism("flatfront", { { x - 33, 22 }, { x + 33, 22 }, { x + 33, 36 }, { x - 33, 36 } }, 0, 120, tone, {
			dz = -20,
		})
		K.prism("flatfront", { { x - 33, 2 }, { x + 33, 2 }, { x + 33, 16 }, { x - 33, 16 } }, 120, 194, tone, { dz = -5 })
	end
	K.lathe("plain", 14, 202, 2, 40, { { 0.5, -8 }, { 0.86, -5 }, { 1, 0 }, { 1, 1.5 }, { 0.01, 1.6 } }, K.hue("#e4e7e8"), {
		rx = 172,
		rz = 19,
	})
	for k = 0, 40 do
		local x = lerp(-140, 170, k / 40)
		K.lathe("plain", x, 203, 2 + 8 * sin(k * 2.4), 6, ball(3.4, 4), K.hue("#3e5a2c"))
	end
end
--- A lotus of ten fingers.
function make.lotus(K)
	for k = 1, 10 do
		local a = k / 10 * 2 * pi
		local h = 26 + 30 * (0.5 + 0.5 * sin(a + 0.7))
		local pts = {}
		for q = 0, 6 do
			local t = q / 6
			local r = 7 + 34 * t ^ 0.7
			pts[q + 1] = { cos(a) * r, 5 + h * t ^ 1.7, sin(a) * r, 5 + 4.5 * sin(t * 2.2) }
		end
		K.line("plain", pts, 6, K.hue("#eef0ee", if K.night then 2.2 else 1), 8)
	end
	K.lathe("slab", 0, 0, 0, 24, { { 44, 0 }, { 44, 2 }, { 0.01, 2.1 } }, K.hue("#b9bcbd"))
end
--- Two domes with a skin of small spikes.
function make.domes(K)
	for sg = -1, 1, 2 do
		K.lathe("plain", sg * 52, 0, sg * 8, 44, domed(1, 14, 26), nil, {
			rx = 46,
			rz = 34,
			tint = function(t, q)
				local v = if (math.round(t * 44) + q) % 2 == 0 then 1 else 0.55
				return K.hue("#a99b83", v * (if K.night then 1.5 else 1))
			end,
		})
	end
	K.block("glassfront", 0, 0, 90, 50, 0, 9, K.hue("#ffffff"))
end
--- A ball of light, 157 metres wide.
function make.sphere(K)
	local rings = ball(78, 40, -0.44)
	K.lathe("lit", 0, 33, 0, 80, rings, nil, {
		tint = function(t, _, h)
			local a = t * 2 * pi
			local w = sin(a * 3 + 5 * h + 1.6 * sin(a * 2 + h * 9)) * 0.5 + 0.5
			local v = sin(a * 2 - 7 * h + 2 * sin(a * 3 - h * 4)) * 0.5 + 0.5
			return {
				(0.02 + 0.55 * w * w) * (0.4 + 0.6 * v),
				0.03 + 0.16 * v * w,
				0.10 + 0.5 * (1 - w) * (0.3 + 0.7 * v),
			}
		end,
	})
	K.lathe("glassfront", 0, 0, 0, 36, { { 84, 0 }, { 84, 7 }, { 60, 8 } }, K.hue("#ffffff"), { tile = true, wide = 480 })
end
--- A lattice tower on four legs, 165 metres high.
function make.lattice(K)
	local name = if K.night then "lit" else "plain"
	local c = if K.night then { 0.62, 0.36, 0.10 } else K.hue("#6d5a45")
	local function half(h)
		return if h < 138 then 29 * math.exp(-h / 47) + 1.3 else 1.4 * (1 - (h - 138) / 40)
	end
	local hs = { 0, 9, 19, 29, 39, 49, 58, 68, 78, 88, 98, 108, 118, 128, 138, 150, 165 }
	local at = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }
	local m = K.of(name)
	for q = 1, #hs - 1 do
		local a, b = hs[q], hs[q + 1]
		local ra, rb = half(a), half(b)
		for k, p in at do
			local e = at[k % 4 + 1]
			local r = 0.9 - 0.7 * a / 165
			m:rod(p[1] * ra, a, p[2] * ra, p[1] * rb, b, p[2] * rb, r, r, 4, c)
			-- below the second floor every leg stands alone
			local w = if b <= 58 then 0.42 else 1
			local function q2(s, h, u)
				return lerp(p[1], e[1], u) * s, h, lerp(p[2], e[2], u) * s
			end
			for f = 0, if w < 1 then 1 else 0 do
				local u0 = if f == 0 then 0 else 1 - w
				local u1 = if f == 0 then w else 1
				local x0, y0, z0 = q2(ra, a, u0)
				local x1, y1, z1 = q2(rb, b, u1)
				m:rod(x0, y0, z0, x1, y1, z1, r * 0.45, r * 0.45, 3, c)
				x0, y0, z0 = q2(ra, a, u1)
				x1, y1, z1 = q2(rb, b, u0)
				m:rod(x0, y0, z0, x1, y1, z1, r * 0.45, r * 0.45, 3, c)
				local x2, y2, z2 = q2(rb, b, u1)
				m:rod(x1, y1, z1, x2, y2, z2, r * 0.5, r * 0.5, 3, c)
			end
		end
	end
	for _, h in { 29, 58, 138 } do
		local r = half(h) * 1.18 + 1
		m:box(0, h, 0, r * 2, 2.4, r * 2, c, 0, { 0.8, 0.5 })
	end
end
--- A slender tower with a crown of floors.
function make.mast(K)
	K.lathe("plain", 0, 0, 0, 16, { { 34, 0 }, { 12, 60 }, { 7, 150 }, { 8, 232 } }, K.hue("#d8d4cb"))
	K.lathe("glassfront", 0, 0, 0, 24, { { 9, 232 }, { 30, 246 }, { 34, 256 }, { 30, 270 }, { 12, 276 } }, K.hue("#ffffff"), {
		tile = true,
		wide = 216,
	})
	K.of("plain"):rod(0, 276, 0, 0, 350, 0, 3, 0.6, 6, K.hue("#c8423a"))
end
function make.tv(K)
	K.lathe("plain", 0, 0, 0, 14, { { 22, 0 }, { 8, 40 }, { 5.5, 160 }, { 5, 185 } }, K.hue("#d9d9d4"))
	K.lathe("glassfront", 0, 0, 0, 18, { { 6, 178 }, { 15, 186 }, { 15, 194 }, { 6, 202 } }, K.hue("#ffffff"), { tile = true, wide = 96 })
	K.of("plain"):rod(0, 200, 0, 0, 310, 0, 3.2, 0.5, 6, K.hue("#d2574a"))
end
--- Two bronze hotels, each a slice of a circle.
function make.crescents(K)
	for q = 0, 1 do
		local outer, x, z = {}, q * 150, q * 70
		for k = 0, 12 do
			local a = lerp(-0.72, 0.72, k / 12)
			outer[#outer + 1] = { x + sin(a) * 120, z + cos(a) * 120 - 100 }
		end
		for k = 12, 0, -1 do
			local a = lerp(-0.72, 0.72, k / 12)
			outer[#outer + 1] = { x + sin(a) * 96, z + cos(a) * 96 - 100 }
		end
		K.prism("glassfront", outer, 0, 187 - 4 * q, K.hue("#c98f52", if K.night then 2.4 else 1.5), { open = true })
		K.prism("plain", outer, 187 - 4 * q, 190 - 4 * q, K.hue("#e9d9b8", 2), { open = true })
	end
end
--- Three glass flames, 182 metres high.
function make.flames(K)
	for q, p in { { 0, -46, 182, 0.4 }, { -52, 34, 165, 2.6 }, { 50, 40, 161, 4.6 } } do
		local rings = {}
		for k = 0, 26 do
			local t = k / 26
			local r = if t < 0.3 then 1 + 0.1 * sin(t / 0.3 * pi / 2) else 1.1 * (1 - math.min(1, (t - 0.3) / 0.7) ^ 1.8)
			rings[k + 1] = { math.max(0.06, r) * 21, t * p[3] }
		end
		local a = p[4]
		K.lathe("glassfront", p[1], 0, p[2], 28, rings, K.hue(({ "#7fa6cf", "#8db1d6", "#7399c4" })[q], 1.25), {
			rz = 0.72,
			tile = true,
			wide = 132,
			lean = function(t)
				return cos(a) * 15 * t ^ 2.4, sin(a) * 15 * t ^ 2.4
			end,
		})
	end
	K.block("glassfront", 0, 6, 150, 110, -14, 9, K.hue("#dfe8ee"))
end
--- An old round tower of grey stone, 28 metres high.
function make.maiden(K)
	K.lathe(
		"slab",
		0,
		0,
		0,
		32,
		{
			{ 8.4, -4 },
			{ 8.3, 0 },
			{ 8.2, 14 },
			{ 8.25, 14.1 },
			{ 8, 27 },
			{ 8.3, 27.2 },
			{ 8.3, 28.6 },
			{ 7.2, 28.7 },
			{ 0.01, 28.8 },
		},
		nil,
		{
			mod = function(t, h)
				return 1 + (if h < 0.95 then 0.012 * sin(t * 16) else 0)
			end,
			tint = function(_, q)
				return K.hue(if q <= 3 then "#b7a582" else "#cdbb95", 1.5)
			end,
		}
	)
	K.block("slab", 10.5, 0, 9, 4.6, -4, 27, K.hue("#bfae8a", 1.5))
end
--- A viewing tower with a veil of red tubes.
function make.veil(K)
	local dark, red = K.hue("#3b3f44"), K.hue("#b3131b")
	for sg = -1, 1, 2 do
		local x = sg * 3.4
		for q = -1, 1, 2 do
			K.of("plain"):rod(x - 1.4, 0, q * 2.4, x - 1.4, 70, q * 2.4, 0.22, 0.22, 5, dark)
			K.of("plain"):rod(x + 1.4, 0, q * 2.4, x + 1.4, 70, q * 2.4, 0.22, 0.22, 5, dark)
		end
		for k = 0, 22 do
			local y, s = k * 3.18, if k % 2 == 0 then 1 else -1
			K.of("plain"):box(x, y, 0, 3, 0.18, 5, dark)
			K.of("plain"):rod(x, y, -2.4 * s, x, y + 3.18, 2.4 * s, 0.32, 0.32, 4, dark)
		end
	end
	K.lathe("plain", 0, 70, 0, 24, { { 5, 0 }, { 8.4, 0.6 }, { 8.4, 1 }, { 0.01, 1.05 } }, K.hue("#c9cdd0"))
	K.lathe("glassfront", 0, 71, 0, 24, { { 8.3, 0 }, { 8.3, 1.3 } }, K.hue("#ffffff"), { tile = true })
	for k = 0, 22 do
		local x = lerp(-8, 8, k / 22)
		local pts = {}
		for q = 0, 16 do
			local t = q / 16
			local y, z
			if t < 0.18 then
				y, z = 77 - 6 * (1 - t / 0.18) ^ 2, 6 - 20 * t / 0.18 * 0.6
			else
				local e = math.min(1, (t - 0.18) / 0.82)
				y, z = 77 * (1 - e) ^ 1.25 + 12 * sin(e * pi) * e + 9 * e, -6 - 6 * e + 46 * e ^ 2.6
			end
			pts[q + 1] = { x * (1 + 1.1 * t * t), y, z }
		end
		K.line("plain", pts, 0.13, red, 4)
	end
	-- the stage below the end of the veil
	K.prism("slab", oval(26, 12, 20, 0, 40), 0, 1.4, K.hue("#9b9c9c"))
end
--- A ball of steel rods, 76 metres wide, with a small museum in it.
function make.geodesic(K)
	local g = (1 + sqrt(5)) / 2
	local V, F = {}, {}
	for _, p in
		{
			{ -1, g, 0 },
			{ 1, g, 0 },
			{ -1, -g, 0 },
			{ 1, -g, 0 },
			{ 0, -1, g },
			{ 0, 1, g },
			{ 0, -1, -g },
			{ 0, 1, -g },
			{ g, 0, -1 },
			{ g, 0, 1 },
			{ -g, 0, -1 },
			{ -g, 0, 1 },
		}
	do
		local l = sqrt(p[1] ^ 2 + p[2] ^ 2 + p[3] ^ 2)
		table.insert(V, { p[1] / l, p[2] / l, p[3] / l })
	end
	F = {
		{ 1, 12, 6 },
		{ 1, 6, 2 },
		{ 1, 2, 8 },
		{ 1, 8, 11 },
		{ 1, 11, 12 },
		{ 2, 6, 10 },
		{ 6, 12, 5 },
		{ 12, 11, 3 },
		{ 11, 8, 7 },
		{ 8, 2, 9 },
		{ 4, 10, 5 },
		{ 4, 5, 3 },
		{ 4, 3, 7 },
		{ 4, 7, 9 },
		{ 4, 9, 10 },
		{ 5, 10, 6 },
		{ 3, 5, 12 },
		{ 7, 3, 11 },
		{ 9, 7, 8 },
		{ 10, 9, 2 },
	}
	local mids = {}
	local function mid(a, b)
		local key = math.min(a, b) * 10000 + math.max(a, b)
		if not mids[key] then
			local p, q = V[a], V[b]
			local x, y, z = p[1] + q[1], p[2] + q[2], p[3] + q[3]
			local l = sqrt(x * x + y * y + z * z)
			table.insert(V, { x / l, y / l, z / l })
			mids[key] = #V
		end
		return mids[key]
	end
	for _ = 1, 3 do
		local more = {}
		for _, f in F do
			local a, b, c = mid(f[1], f[2]), mid(f[2], f[3]), mid(f[3], f[1])
			table.insert(more, { f[1], a, c })
			table.insert(more, { a, f[2], b })
			table.insert(more, { c, b, f[3] })
			table.insert(more, { a, b, c })
		end
		F = more
	end
	local steel, done, m = K.hue("#d3d8da"), {}, K.of("plain")
	local r, lift = 38, 24
	for _, f in F do
		for k = 1, 3 do
			local a, b = f[k], f[k % 3 + 1]
			local key = math.min(a, b) * 10000 + math.max(a, b)
			local p, q = V[a], V[b]
			if not done[key] and p[2] * r + lift > -1 and q[2] * r + lift > -1 then
				done[key] = true
				m:rod(p[1] * r, p[2] * r + lift, p[3] * r, q[1] * r, q[2] * r + lift, q[3] * r, 0.12, 0.12, 3, steel)
			end
		end
	end
	K.block("glassfront", 0, 0, 24, 18, 0, 20, K.hue("#e8eef2"))
	K.block("flatfront", 5, 4, 32, 12, 9, 15, K.hue("#ffffff"))
	K.lathe("plain", 0, 0, 0, 24, { { 40, 0 }, { 40, 1 }, { 0.01, 1.05 } }, K.hue("#a8aaa6"))
end
--- A stadium with an open roof held by four masts.
function make.stadium(K)
	local function square(t)
		local c, s = math.abs(cos(t)), math.abs(sin(t))
		return (c ^ 3.4 + s ^ 3.4) ^ (-1 / 3.4)
	end
	local o = { rx = 126, rz = 104, mod = square }
	local white = K.hue("#e6e8e8")
	K.lathe("flatfront", 0, 0, 0, 64, { { 0.98, 0 }, { 0.98, 29 } }, K.hue("#ffffff"), {
		rx = 126,
		rz = 104,
		mod = square,
		tile = true,
		wide = 768,
	})
	K.lathe("plain", 0, 0, 0, 64, { { 0.98, 29 }, { 0.96, 30 }, { 0.8, 21 }, { 0.8, 17 }, { 0.6, 8 }, { 0.6, 5 }, { 0.46, 1 } }, nil, {
		rx = 126,
		rz = 104,
		mod = square,
		inside = true,
		tint = function(t, q)
			local v = if math.round(t * 64) % 4 == 0 then 0.6 else 1
			return K.hue(if q <= 2 then "#e6e8e8" else "#2f8f96", v)
		end,
	})
	K.lathe("plain", 0, 1, 0, 32, { { 0.46, 0 }, { 0.01, 0.1 } }, K.hue("#4d7a35"), o)
	for _, w in { { 0, false }, { -1.6, true } } do
		K.lathe("plain", 0, 44 + w[1], 0, 64, { { 0.62, 0 }, { 1.05, 1.4 } }, white, {
			rx = 126,
			rz = 104,
			mod = square,
			inside = not w[2],
		})
	end
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			local x, z = sx * 116, sz * 96
			K.of("plain"):rod(x, 0, z, x * 0.98, 105, z * 0.98, 3, 0.9, 8, white)
			for k = 0, 5 do
				local a = lerp(0, 1, k / 5)
				local px, pz = lerp(x * 0.95, x * 0.05, a), lerp(z * 0.1, z * 0.95, a)
				K.of("plain"):rod(x * 0.98, 98, z * 0.98, px, 45, pz, 0.22, 0.22, 3, white)
			end
		end
	end
end
--- A round tower of eight floors under a tent.
function make.drum(K)
	local rings = {}
	for f = 0, 8 do
		table.insert(rings, { 9.5, 6 + f * 3.6 })
	end
	K.lathe("glassfront", 0, 0, 0, 28, rings, K.hue("#bfe0e8", 1.3), { tile = true, wide = 60 })
	for f = 0, 8 do
		local y = 6 + f * 3.6
		K.lathe("plain", 0, y, 0, 28, { { 9.4, -0.5 }, { 11, -0.45 }, { 11, 0 }, { 9.4, 0.05 } }, K.hue("#e9e4d8"))
	end
	K.lathe("slab", 0, 0, 0, 28, { { 13, 0 }, { 13, 5.4 }, { 0.01, 5.5 } }, K.hue("#d8ccb2", 1.4))
	K.lathe("plain", 0, 36, 0, 24, { { 15, 0 }, { 8, 2.2 }, { 2.4, 6 }, { 0.2, 11 } }, K.hue("#f0ece2"), {
		mod = function(t, h)
			return 1 + 0.1 * cos(t * 8) * (1 - h)
		end,
	})
	K.lathe("plain", 0, 35.9, 0, 24, { { 15, 0 }, { 8, 2.2 } }, K.hue("#a9a59b"), { inside = true })
end
--- A red roof with three arms.
function make.star(K)
	local function arm(t, h)
		local c = math.max(0, cos(1.5 * (t % (2 * pi / 3)) * 2)) -- one arm in every third of a turn
		return 0.42 + 0.58 * c ^ 1.4 * (1 - 0.25 * h)
	end
	local rings = {}
	for q = 0, 10 do
		local a = q / 10 * pi / 2
		rings[q + 1] = { math.max(0.01, cos(a) ^ 0.8) * 270, 8 + 40 * sin(a) }
	end
	K.lathe("plain", 0, 0, 0, 96, rings, K.hue("#a5121a", if K.night then 2 else 1), { mod = arm })
	K.lathe("glassfront", 0, 0, 0, 96, { { 262, 0 }, { 262, 9 } }, K.hue("#ffffff"), { mod = arm, tile = true, wide = 1200 })
end
--- A steel bull that jumps through an arch, 17 metres high.
function make.bull(K)
	local rust, gold = K.hue("#7a3f22"), K.hue("#a8742e")
	local pts = {}
	for k = 0, 28 do
		local a = k / 28 * pi
		pts[k + 1] = { 0, 17 * sin(a), 13 * cos(a) }
	end
	for sg = -1, 1, 2 do
		local side = {}
		for k, p in pts do
			side[k] = { sg * 0.9, p[2], p[3] }
		end
		K.line("plain", side, 0.5, gold, 4)
	end
	for k = 1, #pts do
		K.of("plain"):rod(-0.9, pts[k][2], pts[k][3], 0.9, pts[k][2], pts[k][3], 0.16, 0.16, 4, gold)
	end
	-- the body, from the haunches to the muzzle
	K.line("plain", {
		{ -6.4, 7.4, 0, 0.5 },
		{ -5.8, 8, 0, 1.5 },
		{ -4, 8.6, 0, 1.75 },
		{ -1.6, 8.7, 0, 1.45 },
		{ 1, 9.3, 0, 1.75 },
		{ 3, 10, 0, 1.9 },
		{ 4.8, 10.2, 0, 1.3 },
		{ 6, 9.7, 0, 0.95 },
		{ 7.6, 8.5, 0, 0.55 },
		{ 7.9, 8.2, 0, 0.1 },
	}, 1, rust, 9)
	for sg = -1, 1, 2 do
		K.line("plain", {
			{ 2.6, 9, sg * 1, 0.8 },
			{ 5, 7, sg * 1.2, 0.5 },
			{ 4.2, 5.2, sg * 1.2, 0.3 },
			{ 4.7, 4.8, sg * 1.2, 0.34 },
		}, 1, rust, 6)
		K.line("plain", {
			{ -4.6, 8, sg * 1, 1 },
			{ -7, 5.4, sg * 1.2, 0.55 },
			{ -9, 4.8, sg * 1.2, 0.32 },
			{ -9.6, 4.2, sg * 1.2, 0.36 },
		}, 1, rust, 6)
		K.line("plain", { { 5.6, 10.6, sg * 0.6, 0.3 }, { 6.4, 11.3, sg * 1.7, 0.22 }, { 7.8, 11.9, sg * 1.7, 0.04 } }, 1, gold, 5)
	end
	K.line("plain", { { -6.4, 8.2, 0, 0.22 }, { -8, 10, 0, 0.14 }, { -9.6, 10.4, 0, 0.1 }, { -10.4, 9.6, 0, 0.3 } }, 1, rust, 5)
	K.lathe("slab", 0, 0, 0, 28, { { 16, -2 }, { 15, 0.8 }, { 0.01, 0.9 } }, K.hue("#b8b7b2"))
end
--- A copper dome of many small peaks.
function make.copper(K)
	K.lathe("plain", 0, 0, 0, 72, domed(1, 16, 30), nil, {
		rx = 80,
		rz = 80,
		tint = function(t, q)
			local v = if (math.round(t * 72) + q) % 2 == 0 then 1 else 0.5
			return K.hue("#a4673c", v)
		end,
	})
end
--- A hotel on both sides of the road, under one shell of steel and glass that spans it. The first axis runs across the road.
function make.shell(K)
	for sg = -1, 1, 2 do
		K.prism("glassfront", oval(12, 46, 28, sg * 45, 0), 0, 27, K.hue("#ffffff", if K.night then 2.2 else 1))
		for f = 1, 6 do
			K.prism("plain", oval(12.7, 46.7, 28, sg * 45, 0), f * 4.2, f * 4.2 + 0.7, K.hue("#eef0f0", if K.night then 2 else 1), {
				roof = "plain",
			})
		end
	end
	-- the bridge between the two halves
	K.block("glassfront", 0, 0, 70, 9, 17, 23, K.hue("#ffffff", if K.night then 2.2 else 1))
	K.block("plain", 0, 0, 70, 9.6, 16.4, 17, K.hue("#e9ebeb"))
	local A, B = 30, 24
	local function node(i, j)
		local a, t = i / A * pi, j / B * 2 - 1
		local f = sqrt(1 - (t * 0.86) ^ 2) * (1 + 0.07 * sin(t * 5 + a * 2))
		return cos(a) * 66 * (0.86 + 0.14 * f), sin(a) * 38 * f, t * 64
	end
	local m = K.of(if K.night then "lit" else "plain")
	local steel = K.hue("#dfe6ea")
	for i = 0, A do
		for j = 0, B do
			if (i + j) % 2 == 0 then
				local x, y, z = node(i, j)
				local g = 0.5 + 0.5 * sin(i * 0.35 + j * 0.22)
				local c = if K.night then { 0.16 + 0.2 * g, 0.10 + 0.08 * (1 - g), 0.5 } else steel
				for sg = -1, 1, 2 do
					if i < A and j + sg >= 0 and j + sg <= B then
						local x1, y1, z1 = node(i + 1, j + sg)
						m:rod(x, y, z, x1, y1, z1, 0.17, 0.17, 3, c)
					end
				end
			end
		end
	end
end
--- A casino in the style of 1880: two towers with green copper roofs.
function make.casino(K)
	local cream = K.hue("#fff1d6", 1.15)
	K.block("oldfront", 0, 0, 60, 26, -6, 15, cream, { top = K.hue("#7f8f84") })
	K.block("oldfront", 0, -2, 24, 26, 15, 21, cream, { top = K.hue("#7f8f84") })
	for sg = -1, 1, 2 do
		K.block("oldfront", sg * 17, -11, 7.5, 7.5, 15, 27, cream)
		K.lathe("plain", sg * 17, 27, -11, 12, { { 5, 0 }, { 4.6, 2 }, { 3, 4.6 }, { 1, 6 }, { 0.8, 8 }, { 0.05, 10 } }, K.hue("#6f9a86"))
	end
	K.lathe("plain", 0, 21, -2, 20, { { 9, 0 }, { 8.4, 2.6 }, { 5.6, 5.4 }, { 1, 7 }, { 0.05, 9 } }, K.hue("#6f9a86"))
	for sg = -1, 1, 2 do
		for k = 0, 3 do
			K.lathe("plain", sg * (34 + 3 * k), 0, -22 - 6 * k, 8, ball(2.2, 5, -0.3), K.hue("#39562a"))
		end
	end
end
--- A palace with old round towers.
function make.palace(K)
	local tone = K.hue("#f7e3bd", 1.1)
	K.block("oldfront", 0, 0, 96, 22, -8, 13, tone, { top = K.hue("#b06a48") })
	K.block("oldfront", -30, 26, 24, 34, -8, 11, tone, { top = K.hue("#b06a48") })
	for _, p in { { -48, -11, 21 }, { 48, -11, 18 }, { 20, 8, 25 }, { -18, 12, 20 } } do
		K.block("slab", p[1], p[2], 9, 9, -8, p[3], K.hue("#d9c39c", 1.4))
		for k = 0, 11 do
			local a, h = k % 3 * 3 - 3, p[3] + 0.6
			local s = k // 3
			local x = if s == 0 then a elseif s == 1 then -a elseif s == 2 then 4.2 else -4.2
			local z = if s == 0 then 4.2 elseif s == 1 then -4.2 else a
			K.of("slab"):box(p[1] + x, h, p[2] + z, 1.4, 1.3, 1.4, K.hue("#d9c39c", 1.4))
		end
	end
end

--- A motor yacht, bow towards the first axis. l: its length.
local function yacht(K, R, l)
	local w, h = l * 0.115, l * 0.09
	local white, glass = K.hue("#eef0ef", if K.night then 2.4 else 1), K.hue("#10161c")
	local hull = if R.u() < 0.24 then K.hue("#16233a") else white
	-- the hull in stations from the stern to the bow: half width at the deck, at the water, deck height
	local st = {
		{ -0.5, 0.86, 0.8, 0.86 },
		{ -0.3, 1, 0.92, 0.88 },
		{ 0, 1, 0.9, 0.95 },
		{ 0.24, 0.84, 0.62, 1.08 },
		{ 0.4, 0.46, 0.22, 1.24 },
		{ 0.5, 0.03, 0.02, 1.38 },
	}
	local m = K.of("plain")
	for q = 1, #st - 1 do
		local a, b = st[q], st[q + 1]
		for sg = -1, 1, 2 do
			local i = m:v(a[1] * l, -0.6, a[3] * w * sg, 0, -0.1, sg, hull[1] * 0.8, hull[2] * 0.8, hull[3] * 0.8)
			m:v(b[1] * l, -0.6, b[3] * w * sg, 0.2, -0.1, sg, hull[1] * 0.8, hull[2] * 0.8, hull[3] * 0.8)
			m:v(a[1] * l, a[4] * h, a[2] * w * sg, 0, 0.2, sg, hull[1], hull[2], hull[3])
			m:v(b[1] * l, b[4] * h, b[2] * w * sg, 0.2, 0.2, sg, hull[1], hull[2], hull[3])
			m:quad(i, i + 1, i + 2, i + 3, sg == -1)
		end
		local teak = K.hue(if q < 3 then "#b08d62" else "#dcd9d0")
		local i = m:v(a[1] * l, a[4] * h * 0.97, -a[2] * w, 0, 1, 0, teak[1], teak[2], teak[3])
		m:v(a[1] * l, a[4] * h * 0.97, a[2] * w, 0, 1, 0, teak[1], teak[2], teak[3])
		m:v(b[1] * l, b[4] * h * 0.97, -b[2] * w, 0, 1, 0, teak[1], teak[2], teak[3])
		m:v(b[1] * l, b[4] * h * 0.97, b[2] * w, 0, 1, 0, teak[1], teak[2], teak[3])
		m:quad(i, i + 1, i + 2, i + 3)
	end
	m:box(-0.5 * l, h * 0.13, 0, 0.1, h * 1.46, w * 1.7, hull)
	-- decks, each with a dark band of windows
	local decks = if l > 34 then 3 elseif l > 18 then 2 else 1
	local y = h * 0.92
	for d = 1, decks do
		local k = 1 - (d - 1) * 0.24
		local x0, x1, e, t = -0.36 * l * k, 0.27 * l * k - 0.03 * l * (d - 1), w * 0.78 * (1 - 0.12 * (d - 1)), l * 0.052 + 0.5
		local function shape(s, front)
			return {
				{ x0, -e * s },
				{ x1 - 0.06 * l, -e * s },
				{ x1 + front, -e * 0.4 * s },
				{ x1 + front, e * 0.4 * s },
				{ x1 - 0.06 * l, e * s },
				{ x0, e * s },
			}
		end
		K.prism("plain", shape(1, 0), y, y + t * 0.34, white, { roof = "plain", top = white })
		K.prism("plain", shape(0.97, -0.01 * l), y + t * 0.34, y + t * 0.8, glass, { open = true })
		K.prism("plain", shape(1.05, 0.004 * l), y + t * 0.8, y + t, white, { roof = "plain", top = white })
		if K.night then
			K.of("lit"):box((x0 + x1) / 2, y + t * 0.57, 0, (x1 - x0) * 0.8, t * 0.2, e * 1.98, { 0.6, 0.44, 0.22 })
		end
		y += t
	end
	m:rod(-0.08 * l, y, 0, -0.12 * l, y + l * 0.07, 0, l * 0.006, l * 0.003, 4, white)
	m:box(-0.1 * l, y + l * 0.035, 0, l * 0.02, l * 0.008, w * 0.9, white)
	return true
end
--- A small sailing boat with its sails down.
local function sail(K, R, l)
	local w = l * 0.15
	local hull = K.hue(({ "#eef0ef", "#eef0ef", "#1c3050", "#7a1f22" })[R.int(4) + 1])
	K.lathe("plain", 0, 0, 0, 14, { { 0.8, -0.4 }, { 1, l * 0.075 }, { 0.01, l * 0.08 } }, hull, {
		rx = l / 2,
		rz = w,
		mod = function(t)
			return 1 - 0.18 * math.max(0, -cos(t)) ^ 6
		end,
	})
	local m = K.of("plain")
	m:box(-0.04 * l, l * 0.1, 0, l * 0.32, l * 0.06, w * 1.1, K.hue("#dfe1e0"))
	m:rod(0.06 * l, 0, 0, 0.06 * l, l * 1.25, 0, 0.07, 0.05, 4, K.hue("#c9cdd0"))
	m:rod(0.06 * l, l * 0.22, 0, -0.34 * l, l * 0.2, 0, 0.16, 0.13, 5, K.hue("#2c4a78"))
	for _, x in { 0.5, -0.48 } do
		m:rod(0.06 * l, l * 1.24, 0, x * l, l * 0.09, 0, 0.018, 0.018, 3, K.hue("#c9cdd0"))
	end
end

-- ---- where ----------------------------------------------------------------------------------------------------------------------
-- name, latitude, longitude, turn, the room it takes in metres (0: in the distance), and for distant ones how far away they are drawn
local PLACES = {
	["marina-bay"] = {
		{ "flyer", 1.2893, 103.8631, 0.5, 46 },
		{ "sands", 1.2834, 103.8607, 1.25, 120 },
		{ "lotus", 1.2863, 103.8593, 0, 50 },
		{ "domes", 1.2898, 103.8557, 0.6, 60 },
	},
	["las-vegas"] = {
		{ "sphere", 36.1208, -115.1617, 0, 86 },
		{ "roller", 36.1176, -115.1683, 0.2, 44 },
		{ "lattice", 36.1125, -115.1707, 0, 34 },
		{ "crescents", 36.1264, -115.1657, 2.6, 110 },
		{ "mast", 36.1475, -115.1556, 0, 0, 1800 },
	},
	["baku"] = {
		{ "flames", 40.3597, 49.8263, 0.6, 80 },
		{ "maiden", 40.3662, 49.8373, 1.2, 14 },
		{ "tv", 40.3451, 49.8285, 0, 0, 1700 },
	},
	["cota"] = { { "veil", 30.1345, -97.6358, 2.2, 40 } },
	["suzuka"] = { { "fairwheel", 34.8451, 136.5385, 0.4, 24 } },
	["montreal"] = {
		{ "geodesic", 45.5141, -73.5314, 0, 44 },
		{ "skyline", 45.5030, -73.5690, 1.2, 0, 1750, { 34, 520, 60, 205 } },
	},
	["miami"] = { { "stadium", 25.9580, -80.2389, 0, 130 } },
	["sakhir"] = { { "drum", 26.0311, 50.5126, 0, 18 } },
	["yas-marina"] = { { "shell", 24.4685, 54.6045, 0, -1 }, { "star", 24.4838, 54.6070, 0.3, 0, 1500 } },
	["red-bull-ring"] = { { "bull", 47.2213, 14.7625, 0.7, 20 } },
	["albert-park"] = { { "skyline", -37.8160, 144.9640, 0.2, 0, 1750, { 46, 620, 70, 300 } } },
	["mexico-city"] = { { "copper", 19.4056, -99.1000, 0, 84 } },
	["monaco"] = { { "casino", 43.7392, 7.4282, 2.4, 36 }, { "palace", 43.7314, 7.4203, 0.5, 56 } },
}
-- how many boats lie on the water, and the share of big yachts among them
local BOATS = {
	["monaco"] = { 74, 0.72 },
	["yas-marina"] = { 46, 0.7 },
	["marina-bay"] = { 16, 0.5 },
	["jeddah"] = { 22, 0.6 },
	["albert-park"] = { 20, 0 },
	["montreal"] = { 14, 0.2 },
	["baku"] = { 14, 0.4 },
	["zandvoort"] = { 6, 0 },
}
local GLASS = { glassfront = 0.16 }

local function put(T, K, name)
	for kind, m in K.sets do
		if #m.t > 0 then
			T:put(m, name, {
				skin = if kind ~= "plain" and kind ~= "lit" then kind else nil,
				material = if kind == "lit" then M.Neon else nil,
				transparency = if kind == "crowd" then 0.02 else nil,
				reflectance = GLASS[kind],
				shadow = kind ~= "lit" and kind ~= "crowd",
				double = kind == "crowd",
			})
		end
	end
end
--- Moves a finished set to its place.
local function set(from, to, x, y, z, turn, scale)
	for kind, m in from.sets do
		local into = to.of(kind)
		into:add(m, x, y, z, turn, scale)
	end
end

--- One landmark alone at x, z on flat ground, for the tests.
function Sights.sample(T, R, name, x, z, ...)
	local K, L = kit(T.look.night), kit(T.look.night)
	if name == "skyline" then
		skyline(K, R, ...)
	elseif name == "yacht" then
		yacht(K, R, ...)
	elseif name == "sail" then
		sail(K, R, ...)
	else
		make[name](K, R)
	end
	set(K, L, x, 0, z, 0, 1)
	put(T, L, "Sight")
end

function Sights.build(T, R)
	local id, night = T.file.id, T.look.night
	local origin = T.file.origin
	local ky = pi / 180 * 6371008.8
	for _, p in if origin then PLACES[id] or {} else {} do
		local kx = ky * cos(math.rad(origin[1]))
		local x, z = (p[3] - origin[2]) * kx, -(p[2] - origin[1]) * ky
		local room, scale, turn = p[5], 1, p[4]
		local K = kit(night)
		if room == 0 then
			-- far away: nearer and smaller, so that it looks the same from the road
			local dx, dz = x - T.centre.X, z - T.centre.Z
			local d = sqrt(dx * dx + dz * dz)
			scale = math.min(1, p[6] / d)
			x, z = T.centre.X + dx * scale, T.centre.Z + dz * scale
		elseif room < 0 then
			-- across the road: the nearest stretch with room on both sides
			local P, best, bd = T.path, nil, 1e9
			for i = 1, P.n, 6 do
				local cx, cz = P.cx[i], P.cz[i]
				local d = (cx - x) ^ 2 + (cz - z) ^ 2
				if d < bd and math.abs(P.k[i]) < 0.012 and T.room[1][i] > 52 and T.room[2][i] > 52 then
					local a, b = P.lx[i] * 45, P.lz[i] * 45
					if Stands.free(T, cx + a, cz + b, 34) and Stands.free(T, cx - a, cz - b, 34) then
						best, bd = i, d
					end
				end
			end
			if not best then
				continue
			end
			x, z = P.cx[best], P.cz[best]
			turn = math.atan2(-P.lz[best], P.lx[best])
			for sg = -1, 1, 2 do
				for q = -1, 1 do
					local cx, cz = x + P.lx[best] * 45 * sg - P.lz[best] * 26 * q, z + P.lz[best] * 45 * sg + P.lx[best] * 26 * q
					Stands.take(T, cx, cz, 22)
					table.insert(T.solid, { cx, cz, 20, P.cy[best] + 30 })
				end
			end
		elseif room > 0 then
			-- the nearest free ground
			local found
			for q = 0, 40 do
				for k = 0, if q == 0 then 0 else 11 do
					local a = k / 12 * 2 * pi
					local px, pz = x + cos(a) * q * 8, z + sin(a) * q * 8
					local _, d = T.height(px, pz)
					if d > room + 12 and Stands.free(T, px, pz, room * 0.9) then
						found = { px, pz }
						break
					end
				end
				if found then
					break
				end
			end
			if not found then
				continue
			end
			x, z = found[1], found[2]
			Stands.take(T, x, z, room)
			table.insert(T.solid, { x, z, room * 0.8, (T.height(x, z)) + 30 })
		end
		local y = (T.height(x, z))
		if p[1] == "skyline" then
			local east = kit(night)
			skyline(K, R, p[7][1], p[7][2], p[7][3], p[7][4], east)
			local L = kit(night)
			set(east, L, x, y - 6 * scale, z, turn, scale)
			put(T, L, "Sight")
		else
			make[p[1]](K, R)
		end
		local L = kit(night)
		set(K, L, x, y - (if room == 0 then 6 * scale else 0.2), z, turn, scale)
		put(T, L, "Sight")
		breathe()
	end
	-- boats
	local fleet = BOATS[id]
	if fleet and T.level then
		local cells = {}
		local reach = T.radius + 260
		for a = -reach, reach, 26 do
			for b = -reach, reach, 26 do
				local x, z = T.centre.X + a, T.centre.Z + b
				local y = T.level(x, z)
				if y then
					local open = true
					for k = 0, 7 do
						if not T.level(x + cos(k * pi / 4) * 20, z + sin(k * pi / 4) * 20) then
							open = false
							break
						end
					end
					if open then
						local _, d = T.height(x, z)
						table.insert(cells, { x, y, z, d + 260 * R.u() })
					end
				end
			end
			breathe()
		end
		-- most lie near the road, where the people are
		table.sort(cells, function(a, b)
			return a[4] < b[4]
		end)
		local groups, made = {}, 0 -- by area: one mesh may not be wider than 573 metres
		for k = 1, math.min(fleet[1], #cells) do
			local c = cells[k]
			local K = kit(night)
			local turn = T.path.h[1] + pi / 2 + (if R.u() < 0.5 then pi else 0) + (R.u() - 0.5) * 0.3
			if R.u() < fleet[2] then
				yacht(K, R, if R.u() < 0.3 then 32 + 16 * R.u() else 13 + 13 * R.u())
			else
				sail(K, R, 8 + 6 * R.u())
			end
			local key = `{c[1] // 320},{c[3] // 320}`
			groups[key] = groups[key] or kit(night)
			set(K, groups[key], c[1], c[2], c[3], turn, 1)
			made += 1
			if made % 8 == 0 then
				breathe()
			end
		end
		for _, L in groups do
			put(T, L, "Boats")
		end
	end
end

return Sights
