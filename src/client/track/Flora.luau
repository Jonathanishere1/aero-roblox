--!native
--!optimize 2
-- Trees, bushes and tufts of grass. A tree is solid leaves on a branching trunk, not a picture on a board. Near the road stand copies of a few
-- detailed trees; far away whole groups are one light mesh.
local Client = script.Parent.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Stands = require(script.Parent.Stands)
local EMath = require(game:GetService("ReplicatedStorage"):WaitForChild("Aero").engine.Math)
local clamp, breathe = math.clamp, Assets.breathe
local STUD = Assets.STUD
local M = Enum.Material

local Flora = {}
local BARK = { 1, 1, 1 } -- changed while a tree with other bark is made

--- A limb with bark on it, in rings.
local function limb(m, x1, y1, z1, x2, y2, z2, r1, r2, sides)
	local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
	local a = Vector3.new(dx, dy, dz)
	local l = a.Magnitude
	a /= l
	local u = (if math.abs(a.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis):Cross(a).Unit
	local w = a:Cross(u)
	local p, q = {}, {}
	for i = 0, sides do
		local t = i / sides * 2 * math.pi
		local o = u * math.cos(t) + w * math.sin(t)
		local k = 0.5 + 0.35 * o.Y + 0.15 * o.X
		local c = clamp(0.55 + 0.45 * k, 0, 1)
		p[i] = m:v(x1 + o.X * r1, y1 + o.Y * r1, z1 + o.Z * r1, o.X, o.Y, o.Z, BARK[1] * c * 0.7, BARK[2] * c * 0.7, BARK[3] * c * 0.7, i / sides, 0.985)
		q[i] = m:v(x2 + o.X * r2, y2 + o.Y * r2, z2 + o.Z * r2, o.X, o.Y, o.Z, BARK[1] * c, BARK[2] * c, BARK[3] * c, i / sides, 0.765)
	end
	for i = 0, sides - 1 do
		m:quad(p[i], q[i], p[i + 1], q[i + 1])
	end
end
--- A clump of leaves: a rough ball and sprays of leaves that stand out of it. c: the middle of the crown, for the light.
local function clump(m, R, x, y, z, r, tone, seg, ring, sprays, mid, top)
	local ids = {}
	local ph = R.u() * 9
	local function colour(ny, py)
		local k = 0.42 + 0.34 * clamp((ny + 1) / 2, 0, 1) + 0.34 * clamp((py - mid) / top, -0.4, 1)
		return tone[1] * k, tone[2] * k, tone[3] * k
	end
	for a = 0, ring do
		ids[a] = {}
		local t = a / ring * math.pi
		for b = 0, seg do
			local u = b % seg / seg * 2 * math.pi + a * 0.5
			local nx, ny, nz = math.sin(t) * math.cos(u), math.cos(t), math.sin(t) * math.sin(u)
			-- lumps of many sizes, light where they stand out and dark between them
			local lump = math.noise(nx * 1.7 + ph, ny * 1.7, nz * 1.7 + ph) + 0.6 * math.noise(nx * 4.1, ny * 4.1 + ph, nz * 4.1)
			local k = r * (0.88 + 0.42 * lump)
			local py = y + ny * k * 0.82
			local cr, cg, cb = colour(ny, py)
			local f = clamp(1 + 1.3 * lump, 0.5, 1.6)
			cr, cg, cb = cr * f, cg * f, cb * f
			ids[a][b] = m:v(x + nx * k, py, z + nz * k, nx, ny * 0.8 + 0.25, nz, cr, cg, cb, b / seg * math.ceil(r * 1.5), 0.02 + 0.7 * a / ring)
		end
	end
	for a = 0, ring - 1 do
		for b = 0, seg - 1 do
			m:tri(ids[a][b], ids[a][b + 1], ids[a + 1][b])
			m:tri(ids[a][b + 1], ids[a + 1][b + 1], ids[a + 1][b])
		end
	end
	for _ = 1, sprays do
		local ny = R.u() * 1.75 - 0.75
		local u = R.u() * 6.283
		local s = math.sqrt(math.max(0, 1 - ny * ny))
		local n = Vector3.new(s * math.cos(u), ny, s * math.sin(u))
		local p = Vector3.new(x, y, z) + Vector3.new(n.X, n.Y * 0.82, n.Z) * r * (0.82 + 0.14 * R.u())
		local side = n:Cross(Vector3.new(R.u() - 0.5, R.u() - 0.5, R.u() - 0.5)).Unit
		local out = (n + Vector3.new(R.u() - 0.5, R.u() * 0.5 - 0.35, R.u() - 0.5) * 1.1).Unit
		local l, w = r * (0.28 + 0.24 * R.u()), r * (0.13 + 0.1 * R.u())
		local cr, cg, cb = colour(n.Y, p.Y)
		local f = 0.88 + 0.35 * R.u()
		cr, cg, cb = cr * f, cg * f, cb * f
		local u0, v0 = R.u(), 0.05 + 0.5 * R.u()
		local a, b, c, d = p - out * l * 0.25, p + side * w + out * l * 0.3, p - side * w + out * l * 0.3, p + out * l
		local i = m:v(a.X, a.Y, a.Z, n.X, n.Y, n.Z, cr * 0.7, cg * 0.7, cb * 0.7, u0, v0)
		m:v(b.X, b.Y, b.Z, n.X, n.Y, n.Z, cr, cg, cb, u0 + 0.1, v0 + 0.1)
		m:v(c.X, c.Y, c.Z, n.X, n.Y, n.Z, cr, cg, cb, u0 - 0.1, v0 + 0.1)
		m:v(d.X, d.Y, d.Z, n.X, n.Y, n.Z, cr * 1.15, cg * 1.15, cb * 1.15, u0, v0 + 0.2)
		m:quad(i, i + 1, i + 2, i + 3)
	end
end

local kinds = {}
function kinds.broad(m, R, fine, tone)
	local h = 3.2 + 1.2 * R.u()
	local bx, bz = 0.5 * R.n(), 0.5 * R.n()
	if fine then
		limb(m, 0, -0.3, 0, bx * 0.4, h * 0.55, bz * 0.4, 0.34, 0.25, 7)
		limb(m, bx * 0.4, h * 0.55, bz * 0.4, bx, h, bz, 0.25, 0.19, 7)
	else
		limb(m, 0, -0.3, 0, bx, h, bz, 0.3, 0.18, 4)
	end
	local many = if fine then 7 + R.int(3) else 2
	local mid = h + 2.2
	clump(m, R, bx, h + 3.1, bz, if fine then 2.3 else 2.9, tone, if fine then 8 else 6, if fine then 5 else 3, if fine then 30 else 6, mid, 4)
	for i = 1, many do
		local u = i / many * 6.283 + R.u() * 0.7
		local o = 1.7 + 0.8 * R.u()
		local y = h + 0.7 + 3 * R.u()
		local x, z = bx + math.cos(u) * o, bz + math.sin(u) * o
		if fine then
			limb(m, bx, h - 0.5, bz, x * 0.75 + bx * 0.25, y - 0.4, z * 0.75 + bz * 0.25, 0.11, 0.05, 4)
		end
		clump(
			m,
			R,
			x,
			y,
			z,
			1.15 + 0.75 * R.u() + (if fine then 0 else 0.7),
			tone,
			if fine then 7 else 5,
			if fine then 4 else 3,
			if fine then 24 else 4,
			mid,
			4
		)
	end
end
function kinds.pine(m, R, fine, tone)
	-- a spruce: tiers of hanging branches
	local h = 11.5
	limb(m, 0, -0.3, 0, 0, h * 0.97, 0, 0.24, 0.03, if fine then 6 else 3)
	-- the dark inside of the tree: ragged skirts, one above the other
	local skirts = if fine then 7 else 6
	for t = 0, skirts - 1 do
		local f = t / skirts
		local y0, y1 = 0.9 + (h - 1.2) * f, 0.9 + (h - 1.2) * math.min(1, f + 1.75 / skirts)
		local out = (2.35 * (1 - f) ^ 0.82 + 0.14) * (if fine then 0.72 else 0.98)
		local seg = if fine then 10 else 8
		local k = (if fine then 0.2 else 0.3) + 0.3 * f
		local ph = R.u() * 6.283
		local tipv = m:v(0, y1, 0, 0, 1, 0, tone[1] * k * 0.8, tone[2] * k * 0.8, tone[3] * k * 0.8, 0.5, 0.05)
		local first
		for b = 0, seg do
			local e = b % seg
			local u = ph + e / seg * 6.283
			local long = if e % 2 == 0 then 1.1 else 0.62
			local r = out * long * (0.9 + 0.2 * math.sin(e * 5.3 + t * 2.1))
			local q = k * (if e % 2 == 0 then 1.45 else 0.6)
			local v = m:v(
				math.cos(u) * r,
				y0 - (if e % 2 == 0 then 0.34 * r else 0),
				math.sin(u) * r,
				math.cos(u) * 0.75,
				0.6,
				math.sin(u) * 0.75,
				tone[1] * q,
				tone[2] * q,
				tone[3] * q,
				b / seg * 2,
				0.68
			)
			if first then
				m:tri(tipv, v, first)
			end
			first = v
		end
	end
	local tiers = if fine then 13 else 0
	for t = 0, tiers - 1 do
		local f = t / tiers
		local y = 1.1 + (h - 1.4) * f ^ 0.92
		local reach = 2.35 * (1 - f) ^ 0.82 + 0.16
		local many = if fine then math.max(5, math.floor(9 - 4 * f)) else 5
		for b = 0, many - 1 do
			local u = (b + 0.5 * (t % 2)) / many * 6.283 + 0.35 * R.u()
			local cs, sn = math.cos(u), math.sin(u)
			local l = reach * (0.85 + 0.3 * R.u())
			local w = (if fine then 0.30 else 0.52) * l + 0.12
			local k = 0.34 + 0.42 * f + 0.12 * R.u()
			local v0 = 0.05 + 0.4 * R.u()
			local function point(a, side, drop, q)
				local x, z = cs * a * l - sn * side * w, sn * a * l + cs * side * w
				return m:v(
					x,
					y - drop * l,
					z,
					cs * 0.5,
					0.8,
					sn * 0.5,
					tone[1] * k * q,
					tone[2] * k * q,
					tone[3] * k * q,
					side * 0.25 + b * 0.13,
					v0 + a * 0.25
				)
			end
			if fine then
				-- a toothed branch that hangs down at the tip
				local root, tip = point(0.02, 0, -0.08, 0.55), point(1, 0, 0.36, 1.3)
				local c1, c2 = point(0.36, 0, -0.02, 0.85), point(0.72, 0, 0.12, 1.1)
				local a1, b1 = point(0.42, 0.75, 0.17, 0.95), point(0.42, -0.75, 0.17, 0.95)
				local a2, b2 = point(0.80, 0.55, 0.30, 1.2), point(0.80, -0.55, 0.30, 1.2)
				m:tri(root, a1, c1)
				m:tri(root, c1, b1)
				m:tri(c1, a1, c2)
				m:tri(c1, c2, b1)
				m:tri(c2, a2, tip)
				m:tri(c2, tip, b2)
				m:tri(c1, a2, c2)
				m:tri(c1, c2, b2)
			else
				local root, tip = point(0, 0, -0.1, 0.6), point(1, 0, 0.3, 1.25)
				local a, c = point(0.5, 0.8, 0.14, 1), point(0.5, -0.8, 0.14, 1)
				m:tri(root, a, tip)
				m:tri(root, tip, c)
			end
		end
	end
end
function kinds.palm(m, R, fine, tone)
	local h = 7.5 + 2 * R.u()
	local bx, bz = 0.7 * R.n(), 0.7 * R.n()
	local cut = if fine then 6 else 2
	for i = 0, cut - 1 do
		local a, b = i / cut, (i + 1) / cut
		limb(m, bx * a * a, h * a - 0.2, bz * a * a, bx * b * b, h * b, bz * b * b, 0.24 - 0.08 * a, 0.23 - 0.08 * b, if fine then 7 else 4)
	end
	local many = if fine then 19 else 9
	for f = 0, many - 1 do
		local u = f / many * 6.283 * 2.02 + 0.2 * R.u()
		local cs, sn = math.cos(u), math.sin(u)
		local lift = 0.75 - 0.85 * (f / many) + 0.15 * R.n()
		local l = 2.9 + 0.5 * R.u()
		local segs = if fine then 7 else 4
		local function rib(t)
			local o = l * t * (1 - 0.18 * t)
			return bx + cs * o, h + lift * o - 0.33 * o * o * (0.8 + 0.3 * (1 - lift)), bz + sn * o
		end
		for i = 0, segs - 1 do
			local a, b = i / segs, (i + 1) / segs
			local x1, y1, z1 = rib(a)
			local x2, y2, z2 = rib(b)
			local k = 0.5 + 0.35 * a
			local w = 0.62 * math.sin(math.pi * clamp(a * 0.85 + 0.14, 0, 1)) + 0.08
			for side = -1, 1, 2 do
				-- narrow leaflets with gaps between them, hanging from the rib
				local leaves = if fine then 2 else 1
				for q = 0, leaves - 1 do
					local s0, s1 = q / leaves, (q + (if fine then 0.72 else 0.95)) / leaves
					local px, py, pz = x1 + (x2 - x1) * s0, y1 + (y2 - y1) * s0, z1 + (z2 - z1) * s0
					local qx, qy, qz = x1 + (x2 - x1) * s1, y1 + (y2 - y1) * s1, z1 + (z2 - z1) * s1
					local tx, ty, tz = qx - sn * side * w + cs * w * 0.5, qy - w * 0.55, qz + cs * side * w + sn * w * 0.5
					local v0 = 0.1 + 0.5 * R.u()
					local i1 = m:v(px, py, pz, 0, 1, 0, tone[1] * k, tone[2] * k, tone[3] * k, 0, v0)
					local i2 = m:v(qx, qy, qz, 0, 1, 0, tone[1] * k, tone[2] * k, tone[3] * k, 0.08, v0)
					local i3 = m:v(tx, ty, tz, 0, 1, 0, tone[1] * k * 1.3, tone[2] * k * 1.3, tone[3] * k * 1.3, 0.04, v0 + 0.1)
					m:tri(i1, i2, i3)
				end
			end
		end
	end
	if fine then
		clump(m, R, bx, h - 0.15, bz, 0.34, { 0.6, 0.5, 0.3 }, 6, 3, 6, h, 1)
	end
end
--- A closed body around the trunk, r(f) wide at the share f of its height, with bumps and sprays.
local function spindle(m, R, fine, tone, y0, h, r)
	local rings, seg = if fine then 22 else 6, if fine then 13 else 5
	local ph, prev = R.u() * 9, nil
	for a = 0, rings do
		local f = a / rings
		local ids = {}
		for b = 0, seg do
			local e = b % seg
			local u = e / seg * 6.283 + a * 0.4
			local bump = 0.84 + 0.3 * math.noise(math.cos(e / seg * 6.283) * 2.2, a * 0.8 + ph, math.sin(e / seg * 6.283) * 2.2) * 2
			local w = r(f) * bump
			local k = 0.3 + 0.36 * f + 1.1 * (bump - 0.84)
			ids[b + 1] = m:v(
				math.cos(u) * w,
				y0 + h * f,
				math.sin(u) * w,
				math.cos(u),
				0.25,
				math.sin(u),
				tone[1] * k,
				tone[2] * k,
				tone[3] * k,
				b / seg * 3,
				0.03 + 0.66 * (if a % 2 == 0 then 0 else 1)
			)
		end
		if prev then
			for b = 1, seg do
				m:tri(prev[b], ids[b], prev[b + 1])
				m:tri(prev[b + 1], ids[b], ids[b + 1])
			end
		end
		prev = ids
	end
	for _ = 1, if fine then 260 else 14 do
		local f, u = R.u() ^ 0.9, R.u() * 6.283
		local w = r(f) * 0.92
		local cs, sn = math.cos(u), math.sin(u)
		local x, y, z = cs * w, y0 + h * f, sn * w
		local l, k = (0.4 + 0.45 * R.u()) * (if fine then 1 else 1.8), 0.44 + 0.36 * f + 0.25 * R.u()
		local out, up = l * (0.45 + 0.3 * R.u()), l * (0.8 - 0.5 * R.u())
		local sx, sz = -sn * l * 0.3, cs * l * 0.3
		local q, v = R.u(), 0.05 + 0.4 * R.u()
		local function v3(px, py, pz, g, du, dv)
			return m:v(px, py, pz, cs, 0.4, sn, tone[1] * g, tone[2] * g, tone[3] * g, q + du, v + dv)
		end
		local i = v3(x, y - l * 0.2, z, k * 0.6, 0.1, 0)
		v3(x + sx + cs * out * 0.5, y + up * 0.4, z + sz + sn * out * 0.5, k, 0, 0.14)
		v3(x - sx + cs * out * 0.5, y + up * 0.4, z - sz + sn * out * 0.5, k, 0.2, 0.14)
		v3(x + cs * out, y + up, z + sn * out, k * 1.2, 0.1, 0.28)
		m:quad(i, i + 1, i + 2, i + 3)
	end
end
function kinds.cypress(m, R, fine, tone)
	limb(m, 0, -0.3, 0, 0, 1.4, 0, 0.16, 0.12, 4)
	spindle(m, R, fine, tone, 0.7, 9.4 + 1.6 * R.u(), function(f)
		return (if f < 0.28 then 0.45 + 0.5 * (f / 0.28) ^ 0.6 else 0.95 * ((1 - f) / 0.72) ^ 0.62) + 0.01
	end)
end
function kinds.poplar(m, R, fine, tone)
	limb(m, 0, -0.3, 0, 0, 4, 0, 0.26, 0.16, if fine then 7 else 4)
	spindle(m, R, fine, tone, 2.1, 12.5 + 2.5 * R.u(), function(f)
		return (if f < 0.38 then 0.7 + 0.95 * (f / 0.38) ^ 0.7 else 1.65 * ((1 - f) / 0.62) ^ 0.55) + 0.02
	end)
end
function kinds.birch(m, R, fine, tone)
	BARK = { 1.05, 1.15, 1.22 }
	local h = 9.5 + 2.5 * R.u()
	local bx, bz = 0.5 * R.n(), 0.5 * R.n()
	limb(m, 0, -0.3, 0, bx * 0.5, h * 0.5, bz * 0.5, 0.15, 0.11, if fine then 6 else 3)
	limb(m, bx * 0.5, h * 0.5, bz * 0.5, bx, h, bz, 0.11, 0.03, if fine then 5 else 3)
	for i = 1, if fine then 11 else 3 do
		local f = i / (if fine then 11 else 3)
		local y = h * (0.3 + 0.68 * f)
		local u, o = i * 2.4 + R.u(), (1.5 - 1.15 * f) * (0.6 + 0.6 * R.u())
		local x, z = bx * f + math.cos(u) * o, bz * f + math.sin(u) * o
		if fine then
			limb(m, bx * f, y - 0.6, bz * f, x, y, z, 0.045, 0.02, 3)
		end
		clump(m, R, x, y - 0.2, z, (0.62 + 0.4 * R.u()) * (if fine then 1 else 1.7), tone, 5, 3, if fine then 22 else 5, h * 0.6, 5)
	end
	BARK = { 1, 1, 1 }
end
--- A Scots or a stone pine: a tall bare reddish trunk with flat clouds of needles on top.
function kinds.scots(m, R, fine, tone)
	BARK = { 1.35, 0.95, 0.72 }
	local h = 8.5 + 3 * R.u()
	local bx, bz = 0.8 * R.n(), 0.8 * R.n()
	limb(m, 0, -0.3, 0, bx * 0.4, h * 0.55, bz * 0.4, 0.26, 0.19, if fine then 7 else 4)
	limb(m, bx * 0.4, h * 0.55, bz * 0.4, bx, h, bz, 0.19, 0.1, if fine then 6 else 3)
	local many = if fine then 9 else 3
	for i = 1, many do
		local u, o = i * 2.4 + R.u() * 0.6, (if i == 1 then 0 else 1 + 1.7 * R.u())
		local y = h + 0.7 - 0.5 * o + 0.8 * R.u()
		local x, z = bx + math.cos(u) * o, bz + math.sin(u) * o
		if fine and i > 1 then
			limb(m, bx, h - 1.3 + 0.5 * R.u(), bz, x, y - 0.25, z, 0.08, 0.035, 4)
		end
		clump(m, R, x, y, z, (1 + 0.6 * R.u()) * (if fine then 1 else 1.35), tone, 6, 3, if fine then 26 else 6, h, 2.4)
	end
	BARK = { 1, 1, 1 }
end
function kinds.bush(m, R, fine, tone)
	for i = 1, if fine then 4 else 2 do
		local u = R.u() * 6.283
		clump(m, R, math.cos(u) * 0.7, 0.45 + 0.35 * R.u(), math.sin(u) * 0.7, 0.7 + 0.4 * R.u(), tone, 6, 3, if fine then 14 else 4, 0.5, 1.4)
	end
end
local TONE = {
	broad = { 0.86, 0.95, 0.80 },
	pine = { 0.42, 0.56, 0.48 },
	palm = { 0.80, 0.86, 0.66 },
	cypress = { 0.40, 0.52, 0.38 },
	bush = { 0.80, 0.84, 0.62 },
	poplar = { 0.74, 0.86, 0.60 },
	birch = { 1.0, 1.05, 0.72 },
	scots = { 0.50, 0.66, 0.56 },
}
-- how many detailed trees there are of each kind
local MANY = { broad = 6, pine = 5, bush = 4, palm = 4 }

local made = {}
--- A few detailed trees of every kind, kept for the next circuit.
local function models(kind)
	if made[kind] then
		return made[kind]
	end
	local folder = Instance.new("Folder")
	local out = {}
	for i = 1, MANY[kind] or 3 do
		local m = Mesher.new()
		kinds[kind](m, EMath.rng(90 + i * 7), true, TONE[kind])
		out[i] = m:part(folder, { name = "Tree", material = M.LeafyGrass, skin = "leaf", double = true })
		breathe()
	end
	made[kind] = out
	return out
end

--- What grows at a circuit: { kind, share } …, how dense, how dense right behind the fences.
local function mix(T)
	local p = T.place
	return p.trees or { { T.look.tree, 1 } }, p.wood or 0.3
end
function Flora.build(T, R)
	local P, n = T.path, T.path.n
	local L = T.look
	local list, wood = mix(T)
	local street = L.theme == "street"
	local night = if L.night then 0.5 else 1
	local mid, radius = T.centre, T.radius + 520
	local seed = R.u() * 50
	local near, far = 0, 0
	local maxNear, maxFar = math.floor(760 * clamp(wood * 1.4, 0.12, 1)), math.floor((if street then 3000 else 1500) * clamp(wood * 1.3, 0.1, 1))
	local cells, light = {}, {}
	local function pick()
		local q = R.u()
		for _, k in list do
			q -= k[2]
			if q <= 0 then
				return k[1]
			end
		end
		return list[1][1]
	end
	local function dense(x, z)
		return clamp(wood * 1.15 + 0.6 * (math.noise(x * 0.008 + seed, z * 0.008, seed) + math.noise(x * 0.03, z * 0.03, seed) * 0.5), 0, 1)
	end
	local lowest = if street then 17 else 34
	local function add(x, z, fine, given)
		local y, d = T.height(x, z)
		if d < lowest + (if fine then 0 else 24) or (T.sea and y < T.sea + 1.6) or (T.wetAt and T.wetAt(x, z)) then
			return false
		end
		if not given and not Stands.free(T, x, z, 3.2) then
			return false
		end
		local kind = given or pick()
		if kind == "none" then
			return false
		end
		local s = 0.72 + 0.62 * R.u()
		if fine then
			local all = models(kind)
			local model = all[R.int(#all) + 1]
			if not model then
				return false
			end
			local c = model:Clone()
			local sy = s * (0.88 + 0.3 * R.u())
			c.Size = model.Size * Vector3.new(s, sy, s)
			c.CFrame = CFrame.new(x * STUD, (y - 0.12) * STUD, z * STUD)
				* CFrame.Angles(0, R.u() * 6.283, 0)
				* CFrame.new(model.Position * Vector3.new(s, sy, s))
			local v = (0.72 + 0.28 * R.u()) * night
			-- some stand a little yellow, some dark and blue
			local hue = R.n() * 0.09
			c.Color = Color3.new(clamp(v * (0.93 + hue), 0, 1), clamp(v * (1 - math.abs(hue) * 0.4), 0, 1), clamp(v * (0.86 - hue), 0, 1))
			c.CastShadow = d < 75
			c.Parent = T.model
			near += 1
		else
			local k = (x // 280) * 4096 + z // 280
			local c = cells[k]
			if not c then
				c = Mesher.new()
				cells[k] = c
			end
			light[kind] = light[kind] or {}
			local q = R.int(9) + 1
			local one = light[kind][q]
			if not one then
				-- nine light trees of every kind, each in its own tone
				one = Mesher.new()
				local r = EMath.rng(q * 31)
				local v = (0.72 + 0.28 * r.u()) * night * (if L.night then 0.45 else 1)
				local t = TONE[kind]
				kinds[kind](one, r, false, { t[1] * v, t[2] * v, t[3] * v * (0.8 + 0.2 * r.u()) })
				light[kind][q] = one
			end
			c:add(one, x, y - 0.12, z, R.u() * 6.283, s * 1.15)
			if #c.t > 40000 then
				T:put(c, "Trees", { material = M.LeafyGrass, skin = "leaf", double = true })
				cells[k] = nil
			end
			far += 1
		end
		return true
	end
	local thick = Flora.forest(T, R, { seed = seed, lowest = lowest, list = list, night = night, add = add })
	-- woods come right up to the service road; elsewhere trees stand in groups
	for t = 1, maxNear * 14 do
		if near >= maxNear then
			break
		end
		local i = R.int(n) + 1
		local side = if R.u() < 0.5 then -1 else 1
		local o = side * (lowest + 1 + (if wood > 0.6 then 26 else 48) * R.u() ^ 1.6)
		local x, z = P.cx[i] + P.lx[i] * o, P.cz[i] + P.lz[i] * o
		if R.u() < dense(x, z) then
			add(x, z, true)
		end
		if t % 30 == 0 then
			breathe()
		end
	end
	for t = 1, maxFar * 12 do
		if far >= maxFar then
			break
		end
		local x, z
		if R.u() < 0.6 then
			local i = R.int(n) + 1
			local o = (if R.u() < 0.5 then -1 else 1) * (lowest + 25 + 190 * R.u() ^ 1.4)
			x, z = P.cx[i] + P.lx[i] * o, P.cz[i] + P.lz[i] * o
		else
			x, z = mid.X + (R.u() * 2 - 1) * radius, mid.Z + (R.u() * 2 - 1) * radius
		end
		if not thick(x, z) and R.u() < dense(x, z) then
			add(x, z, false)
		end
		if t % 30 == 0 then
			breathe()
		end
	end
	for _, c in cells do
		T:put(c, "Trees", { material = M.LeafyGrass, skin = "leaf", double = true })
	end
	Flora.tufts(T, R)
	Flora.meadow(T, R)
end

--- Closed woods: where trees stand densely, their crowns make one roof, with a border of single trees and clearings between the woods. Near the
--- road there is a crown for every 7.5 m, far away for every 13 m. Returns a function that says whether a point lies in a wood.
function Flora.forest(T, R, o)
	if T.look.theme ~= "park" or (T.place.wood or 0.3) < 0.3 then
		return function()
			return false
		end
	end
	local needles = 0
	for _, k in o.list do
		if k[1] == "pine" or k[1] == "scots" then
			needles += k[2]
		end
	end
	local FAR = 185
	local near, far = Flora.wood(T, R, o, needles, 7.5, 0, FAR), Flora.wood(T, R, o, needles, 13, FAR, 1e9)
	return function(x, z)
		return near(x, z) or far(x, z)
	end
end

--- The woods between two distances from the road.
function Flora.wood(T, R, o, needles, C, from, to)
	local w = T.radius + 520
	local x0, z0 = T.centre.X - w, T.centre.Z - w
	local many = math.ceil(2 * w / C)
	-- 1: a wood that is built here, 2: a wood that the other round builds
	local inside = {}
	local least = 0.3 - 0.52 * (T.place.wood or 0.3)
	-- where stands, houses and landmarks are
	local taken = {}
	for _, q in T.taken or {} do
		local r = q[3] + 7
		for j = math.floor((q[2] - r - z0) / C), math.floor((q[2] + r - z0) / C) do
			for i = math.floor((q[1] - r - x0) / C), math.floor((q[1] + r - x0) / C) do
				if (x0 + (i + 0.5) * C - q[1]) ^ 2 + (z0 + (j + 0.5) * C - q[2]) ^ 2 < r * r then
					taken[j * many + i] = true
				end
			end
		end
	end
	local steps = 0
	for j = 0, many - 1 do
		for i = 0, many - 1 do
			local x, z = x0 + (i + 0.5) * C, z0 + (j + 0.5) * C
			if math.noise(x * 0.008 + o.seed, z * 0.008, o.seed) + math.noise(x * 0.03, z * 0.03, o.seed) * 0.22 > least and not taken[j * many + i] then
				local y, d = T.height(x, z)
				if d > o.lowest + 26 and not (T.sea and y < T.sea + 2) and not (T.wetAt and T.wetAt(x, z)) then
					inside[j * many + i] = if d >= from and d < to then 1 else 2
				end
			end
			steps += 1
			if steps % 3000 == 0 then
				breathe()
			end
		end
	end
	local function is(i, j)
		return i >= 0 and j >= 0 and i < many and j < many and inside[j * many + i] ~= nil
	end
	local function whole(i, j)
		if from > 0 then
			return is(i, j)
		end

		return is(i, j) and is(i - 1, j) and is(i + 1, j) and is(i, j - 1) and is(i, j + 1)
	end
	local leafy, all = {}, 0
	for _, k in o.list do
		if k[1] ~= "pine" and k[1] ~= "bush" and k[1] ~= "palm" then
			table.insert(leafy, k)
			all += k[2]
		end
	end
	local function leaf()
		local q = R.u() * all
		for _, k in leafy do
			q -= k[2]
			if q <= 0 then
				return k[1]
			end
		end
		return "broad"
	end
	-- the corners of the cells are pushed about, so that no rows show
	local function corner(i, j)
		local a, b = math.noise(i * 0.73, j * 0.73, 3.1), math.noise(i * 0.73, j * 0.73, 8.7)
		local x, z = x0 + (i + a * 0.7) * C, z0 + (j + b * 0.7) * C
		return x, z, (T.height(x, z))
	end
	local cells, done = {}, 0
	for key, mine in inside do
		if mine ~= 1 then
			continue
		end
		local i, j = key % many, key // many
		local x, z = x0 + (i + 0.5 + 0.35 * R.n() * 0.5) * C, z0 + (j + 0.5 + 0.35 * R.n() * 0.5) * C
		local y = (T.height(x, z))
		-- conifers and broad trees stand in groups
		local spiky = needles > 0 and math.noise(x * 0.011, z * 0.011, 21) + 0.5 < needles
		if from == 0 and not whole(i, j) then
			-- the border of the wood: real trees, close together
			local _, near = T.height(x, z)
			for _ = 1, if near < 150 then 2 else 1 do
				local kind = if spiky then "pine" else leaf()
				o.add(x + C * 0.45 * (R.u() * 2 - 1), z + C * 0.45 * (R.u() * 2 - 1), false, kind)
			end
			continue
		end
		local _, away = T.height(x, z)
		local round = not spiky and away < 190
		local H = (if spiky then 12.5 else 9.2) * (0.78 + 0.36 * R.u())
		local tone = if spiky then TONE.pine else TONE.broad
		local v = (0.62 + 0.4 * R.u()) * o.night * (if T.look.night then 0.45 else 1)
		local hue = R.n() * 0.08
		local tr, tg, tb = tone[1] * v * (1 + hue), tone[2] * v, tone[3] * v * (1 - hue)
		local k = (x // 420) * 4096 + z // 420
		local m = cells[k]
		if not m then
			m = Mesher.new()
			cells[k] = m
		end
		local low, dark = if spiky then 0.5 else 0.72, if spiky then 0.34 else 0.46
		local c = { { i, j }, { i + 1, j }, { i + 1, j + 1 }, { i, j + 1 } }
		local peak = m:v(x, y + H, z, 0, 1, 0, tr * 0.98, tg * 0.98, tb * 0.98, 0.5, 0.04)
		local rim, mid = {}, {}
		for q, e in c do
			local cx, cz, cy = corner(e[1], e[2])
			local nx, nz = cx - x, cz - z
			local l = math.sqrt(nx * nx + nz * nz)
			nx, nz = nx / l, nz / l
			local u = q * 0.9
			rim[q] = {
				m:v(cx, cy + H * low, cz, nx * 0.7, 0.7, nz * 0.7, tr * dark, tg * dark, tb * dark, u, 0.68),
				cx,
				cy,
				cz,
				nx,
				nz,
				u,
			}
			if round then
				-- a round crown needs a second ring
				mid[q] = m:v(x + (cx - x) * 0.6, y + H * 0.94, z + (cz - z) * 0.6, nx * 0.45, 0.9, nz * 0.45, tr * 0.8, tg * 0.8, tb * 0.8, u, 0.36)
			end
		end
		for q = 1, 4 do
			local e = q % 4 + 1
			if not round then
				m:tri(peak, rim[e][1], rim[q][1])
			else
				m:tri(peak, mid[e], mid[q])
				m:quad(mid[q], mid[e], rim[q][1], rim[e][1], true)
			end
			-- the edge of the wood
			local di, dj = ({ 0, 1, 0, -1 })[q], ({ -1, 0, 1, 0 })[q]
			if not whole(i + di, j + dj) then
				local a, b = rim[q], rim[e]
				local g = 0.2
				local p = m:v(a[2] + a[5] * 0.8, a[3] - 0.3, a[4] + a[6] * 0.8, di, 0.2, dj, tr * g, tg * g, tb * g, a[7], 0.1)
				local s = m:v(b[2] + b[5] * 0.8, b[3] - 0.3, b[4] + b[6] * 0.8, di, 0.2, dj, tr * g, tg * g, tb * g, b[7], 0.1)
				m:quad(a[1], b[1], p, s, true)
			end
		end
		done += 1
		if #m.t > 45000 then
			T:put(m, "Woods", { material = M.LeafyGrass, skin = "leaf", double = true })
			cells[k] = nil
		end
		if done % 60 == 0 then
			breathe()
		end
	end
	for _, m in cells do
		T:put(m, "Woods", { material = M.LeafyGrass, skin = "leaf", double = true })
	end
	T.woods = (T.woods or 0) + done
	return function(x, z)
		return is((x - x0) // C, (z - z0) // C)
	end
end

--- Meadows beside the service road: tall grass and flowers in drifts, each drift in its own colour.
local BLOOM = {
	{ 0.95, 0.95, 0.90 },
	{ 0.95, 0.72, 0.08 },
	{ 0.42, 0.22, 0.62 },
	{ 0.72, 0.06, 0.03 },
	{ 0.90, 0.86, 0.30 },
}
function Flora.meadow(T, R)
	if T.look.theme ~= "park" then
		return
	end
	local P, n = T.path, T.path.n
	local dry = T.place.grass
	local soft = (if T.look.night then 0.6 else 1) * (1 - 0.3 * T.wet)
	local seed = R.u() * 40
	local m, from = Mesher.new(), 0
	for s = 0, n - 1, 0.5 do
		for sd = 1, 2 do
			local i = s // 1 + 1
			local e = P.hw[i] + T.road.ext[sd][i]
			local room = T.room[sd][i]
			if room < 9 then
				continue
			end
			local d = 9.6 + 15 * R.u() ^ 1.7
			local l = (if sd == 1 then 1 else -1) * (e + d)
			local x, z = P.cx[i] + P.lx[i] * l, P.cz[i] + P.lz[i] * l
			local drift = math.noise(x * 0.05, z * 0.05, seed)
			if drift < -0.02 then
				continue
			end
			local y, far = T.height(x, z)
			if far < e + 8.5 or (T.wetAt and T.wetAt(x, z)) or not Stands.free(T, x, z, 1) then
				continue
			end
			local tall = 0.28 + 0.5 * clamp(drift * 1.8, 0, 1) + 0.15 * R.u()
			local yellow = clamp(dry + 0.2 * R.n(), 0, 1)
			local k = (0.75 + 0.4 * R.u()) * soft
			local cr, cg, cb = (0.6 + 0.42 * yellow) * k, (0.80 - 0.05 * yellow) * k, (0.40 - 0.08 * yellow) * k
			local bloom = BLOOM[math.floor((math.noise(x * 0.018, z * 0.018, seed + 9) + 0.5) * #BLOOM) % #BLOOM + 1]
			local flowers = drift > 0.16
			for q = 1, 6 do
				local u = R.u() * 6.283
				local cs, sn = math.cos(u), math.sin(u)
				local h, w = tall * (0.6 + 0.6 * R.u()), 0.035 + 0.05 * R.u()
				local ox, oz, lean = 0.3 * R.n(), 0.3 * R.n(), 0.16 * R.n()
				local v = 0.1 + 0.4 * R.u()
				local b = m:v(x + ox - sn * w, y - 0.03, z + oz + cs * w, 0, 1, 0, cr * 0.6, cg * 0.6, cb * 0.6, 0.1, v)
				m:v(x + ox + sn * w, y - 0.03, z + oz - cs * w, 0, 1, 0, cr * 0.6, cg * 0.6, cb * 0.6, 0.14, v)
				m:v(x + ox + cs * lean, y + h, z + oz + sn * lean, 0, 1, 0, cr * 1.1, cg * 1.1, cb * 1.1, 0.12, v + 0.1)
				m:tri(b, b + 1, b + 2)
				if flowers and q <= 3 then
					local f, a = 0.045 + 0.03 * R.u(), 3 * soft
					local px, py, pz = x + ox + cs * lean, y + h, z + oz + sn * lean
					local c = m:v(px - f, py, pz - f, 0, 1, 0, bloom[1] * a, bloom[2] * a, bloom[3] * a, 0.3, v)
					m:v(px + f, py + f, pz - f, 0, 1, 0, bloom[1] * a, bloom[2] * a, bloom[3] * a, 0.32, v)
					m:v(px, py + f * 0.5, pz + f, 0, 1, 0, bloom[1] * a, bloom[2] * a, bloom[3] * a, 0.31, v + 0.02)
					m:tri(c, c + 1, c + 2)
				end
			end
		end
		if s - from > 300 then
			T:put(m, "Meadow", { material = M.LeafyGrass, skin = "leaf", double = true })
			m, from = Mesher.new(), s
			breathe()
		end
	end
	T:put(m, "Meadow", { material = M.LeafyGrass, skin = "leaf", double = true })
end

--- Long grass along the foot of the barriers and beside the service road, where no mower reaches.
function Flora.tufts(T, R)
	if T.look.theme ~= "park" then
		return
	end
	local n, F = T.path.n, T.F
	local dry = T.place.grass
	local soft = (if T.look.night then 0.7 else 1) * (1 - 0.3 * T.wet)
	local m = Mesher.new()
	local from = 0
	for s = 0, n - 1, 0.8 do
		for sd = 1, 2 do
			if R.u() < 0.55 then
				continue
			end
			local r = T.rowOf[s // 1 + 1]
			local room = T.room[sd][s // 1 + 1]
			local pit = T.pit
			if room < 2 or (pit and pit.side == sd and (s - pit.s0 + 74) % n < pit.s1 - pit.s0 + 148) then
				continue
			end
			local sg = if sd == 1 then 1 else -1
			local e = F.hw[r] + T.road.ext[sd][s // 1 + 1]
			local q = R.u()
			local d = if q < 0.5 then 0.35 + 0.9 * R.u() elseif q < 0.75 then -0.12 - 0.2 * R.u() elseif room > 9 then 5 + 3.5 * R.u() else 0.8
			local x, y, z = T.on(s, sg * (e + d), -0.02)
			local tint = 0.8 + 0.5 * R.u()
			local yellow = clamp(dry + 0.35 * R.n() * 0.5, 0, 1)
			local cr, cg, cb = (0.62 + 0.38 * yellow) * tint * soft, (0.80 - 0.06 * yellow) * tint * soft, (0.42 - 0.1 * yellow) * tint * soft
			for _ = 1, 4 do
				local u = R.u() * 6.283
				local cs, sn = math.cos(u), math.sin(u)
				local h, w = 0.16 + 0.24 * R.u(), 0.05 + 0.05 * R.u()
				local ox, oz = 0.16 * R.n(), 0.16 * R.n()
				local lean = 0.12 * R.n()
				local v = 0.1 + 0.4 * R.u()
				local i = m:v(x + ox - sn * w, y, z + oz + cs * w, 0, 1, 0, cr * 0.8, cg * 0.8, cb * 0.8, 0.1, v)
				m:v(x + ox + sn * w, y, z + oz - cs * w, 0, 1, 0, cr * 0.8, cg * 0.8, cb * 0.8, 0.14, v)
				m:v(x + ox + cs * lean, y + h, z + oz + sn * lean, 0, 1, 0, cr, cg, cb, 0.12, v + 0.1)
				m:tri(i, i + 1, i + 2)
			end
		end
		if s - from > 320 then
			T:put(m, "Tufts", { material = M.LeafyGrass, skin = "leaf", double = true })
			m, from = Mesher.new(), s
			breathe()
		end
	end
	T:put(m, "Tufts", { material = M.LeafyGrass, skin = "leaf", double = true })
end
return Flora
