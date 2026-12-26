--!native
--!optimize 2
-- What every builder of a circuit needs: rows of points along the road, where a point beside the road lies, smooth randomness, colours of
-- the painted surfaces, and mesh parts that are finished side by side. Positions are metres: x east, y up, z south.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local EMath = require(Shared.engine.Math)
local Client = script.Parent.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Skins = require(script.Parent.Skins)
local smooth, breathe = EMath.smooth, Assets.breathe

local Base = { CELL = 240, FALL = 0.012 } -- metres of road in one mesh; how much the ground falls per metre beside the road

--- Smooth random field, 0 to 1.
function Base.noise(x, y)
	local v = math.noise(x, y, 7.3) * 0.75 + 0.5
	return if v < 0 then 0 elseif v > 1 then 1 else v
end
function Base.blur(a, r)
	local n, o, s = #a, table.create(#a), 0
	for j = -r, r do
		s += a[(j % n) + 1]
	end
	for i = 0, n - 1 do
		o[i + 1] = s / (2 * r + 1)
		s += a[(i + r + 1) % n + 1] - a[(i - r) % n + 1]
	end
	return o
end

--- Splits the lap into rows, close together where the road bends, and works out everything about each row once.
function Base.prepare(T)
	local P, n = T.path, T.path.n
	local rows, S = {}, {}
	local i = 0
	while i < n do
		table.insert(rows, i + 1)
		table.insert(S, i)
		local w = 0
		for j = 0, 4 do
			w = math.max(w, math.abs(P.k[(i + j) % n + 1]))
		end
		i = math.min(n, i + (if w > 0.02 then 1 elseif w > 0.005 then 2 else 4))
	end
	table.insert(rows, 1)
	table.insert(S, n)
	local count = #rows
	local F = {}
	for _, k in { "x", "y", "z", "lx", "lz", "tb", "hw", "off", "nx", "ny", "nz" } do
		F[k] = table.create(count)
	end
	for r = 1, count do
		local j = rows[r]
		local tb, lx, lz = math.tan(P.bank[j]), P.lx[j], P.lz[j]
		local g = (P.cy[(j + 1) % n + 1] - P.cy[(j - 3) % n + 1]) / 4
		-- the direction straight up from the road, tilted with its slope and its bank
		local nx, nz = g * lz + tb * lx, tb * lz - g * lx
		local l = 1 / math.sqrt(nx * nx + nz * nz + 1)
		F.x[r], F.y[r], F.z[r], F.lx[r], F.lz[r], F.tb[r], F.hw[r], F.off[r] = P.cx[j], P.cy[j], P.cz[j], lx, lz, tb, P.hw[j], P.off[j]
		F.nx[r], F.ny[r], F.nz[r] = nx * l, l, nz * l
	end
	-- which row lies before each metre
	local rowOf = table.create(n)
	for r = 1, count - 1 do
		for m = S[r], S[r + 1] - 1 do
			rowOf[m + 1] = r
		end
	end
	local cuts, last = { 1 }, 0
	for r = 2, count - 1 do
		if S[r] - last >= Base.CELL and n - S[r] > Base.CELL * 0.4 then
			table.insert(cuts, r)
			last = S[r]
		end
	end
	table.insert(cuts, count)
	T.rows, T.S, T.F, T.rowOf, T.cuts = rows, S, F, rowOf, cuts

	--- The straight line between the two rows around s metres: x, y, z, lx, lz, tb, hw, nx, ny, nz, off. Whatever is placed with this lies
	--- exactly on the surface that is drawn.
	function T.frame(s)
		s %= n
		local r = rowOf[s // 1 + 1]
		local q = r + 1
		local t = (s - S[r]) / (S[q] - S[r])
		local function L(a)
			return a[r] + (a[q] - a[r]) * t
		end
		return L(F.x), L(F.y), L(F.z), L(F.lx), L(F.lz), L(F.tb), L(F.hw), L(F.nx), L(F.ny), L(F.nz), L(F.off)
	end
	--- A point s metres round the lap, l metres left of the middle, h metres above the ground: x, y, z, nx, ny, nz.
	function T.on(s, l, h)
		local x, y, z, lx, lz, tb, hw, nx, ny, nz = T.frame(s)
		local d = math.abs(l) - hw
		return x + lx * l, y - l * tb - (if d > 0 then Base.FALL * d else 0) + (h or 0), z + lz * l, nx, ny, nz
	end
	--- A row, by its number.
	function T.rowAt(r, l, h)
		local d = math.abs(l) - F.hw[r]
		return F.x[r] + F.lx[r] * l, F.y[r] - l * F.tb[r] - (if d > 0 then Base.FALL * d else 0) + h, F.z[r] + F.lz[r] * l
	end
	--- A value stored for every metre, read between two metres.
	function T.read(a, s)
		s %= n
		local j = s // 1
		local p = a[j + 1]
		return p + (a[(j + 1) % n + 1] - p) * (s - j)
	end
end

--- How much space lies behind the barriers before another stretch of road (with its own barrier) begins: T.room[side][metre], at most 60.
function Base.rooms(T)
	local P, n, road = T.path, T.path.n, T.road
	local CELL = 30
	local hash = {}
	local function key(x, z)
		return x // CELL * 7919 + z // CELL
	end
	for i = 1, n, 3 do
		local k = key(P.cx[i], P.cz[i])
		hash[k] = hash[k] or {}
		table.insert(hash[k], i)
	end
	T.room = {}
	for sd = 1, 2 do
		local sg = if sd == 1 then 1 else -1
		local raw = {}
		for q = 0, n // 4 do
			local i = math.min(n, q * 4 + 1)
			local ox, oz = P.lx[i] * sg, P.lz[i] * sg
			local l = P.hw[i] + road.ext[sd][i]
			local x, z = P.cx[i] + ox * l, P.cz[i] + oz * l
			local m = 60
			for gx = -3, 3 do
				for gz = -3, 3 do
					for _, j in hash[key(x + gx * CELL, z + gz * CELL)] or {} do
						local ds = math.abs(i - j)
						if math.min(ds, n - ds) < 30 or math.abs(P.cy[i] - P.cy[j]) > 4.5 then
							continue
						end
						local dx, dz = P.cx[j] - x, P.cz[j] - z
						if dx * ox + dz * oz > 0 then
							local other = if (x - P.cx[j]) * P.lx[j] + (z - P.cz[j]) * P.lz[j] > 0 then 1 else 2
							m = math.min(m, math.sqrt(dx * dx + dz * dz) - P.hw[j] - road.ext[other][j])
						end
					end
				end
			end
			raw[q + 1] = math.max(0, m)
		end
		local out, c = table.create(n), #raw
		for i = 1, n do
			local q = (i - 1) // 4
			local v = 60
			for d = -2, 3 do
				v = math.min(v, raw[(q + d) % c + 1])
			end
			out[i] = v
		end
		T.room[sd] = Base.blur(out, 5)
		breathe()
	end
end

--- What a point must be multiplied with so that the picture comes out in the wanted average colour (linear, 0 to 1).
function Base.tint(skin, r, g, b)
	local m = Skins[skin].mean
	return math.min(1, r / m[1]), math.min(1, (g or r) / m[2]), math.min(1, (b or r) / m[3])
end
function Base.hue(skin, hex, k)
	local c = Mesher.linear(hex)
	k = k or 1
	return { Base.tint(skin, c[1] * k, c[2] * k, c[3] * k) }
end

-- ---- building beside the road --------------------------------------------------------------------------------------------------
--[[ Tools for building along one side of the road. Points are { s metres round the lap, w metres behind the front of the barrier, h metres
	above the ground }, so that whatever is built follows the road. Faces know which way they look and always show their pictures upright. ]]
function Base.kit(T, sd)
	local sg = if sd == 1 then 1 else -1
	local E, F, S, rows, n = T.road.ext[sd], T.F, T.S, T.rows, T.path.n
	local K = { sg = sg }
	--- Metres from the middle of the road, without sign, to the front of the barrier.
	function K.front(s)
		s %= n
		local r = T.rowOf[s // 1 + 1]
		local t = (s - S[r]) / (S[r + 1] - S[r])
		local a, b = F.hw[r] + E[rows[r]], F.hw[r + 1] + E[rows[r + 1]]
		return a + (b - a) * t
	end
	function K.at(s, w, h)
		local x, y, z = T.on(s, sg * (K.front(s) + w), h)
		return x, y, z
	end
	--- The direction along the road and away from it: fx, fz, ox, oz.
	function K.axes(s)
		local _, _, _, lx, lz = T.frame(s)
		return -lz, lx, lx * sg, lz * sg
	end
	--- A turn about the vertical that makes a mesh's +z axis point away from the road (or towards it).
	function K.turn(s, towards)
		local _, _, ox, oz = K.axes(s)
		return if towards then math.atan2(-ox, -oz) else math.atan2(ox, oz)
	end
	--- Four points: a and b below (or in front), c and d above (or behind). out: { along, away, up }, the side it is seen from.
	function K.quad(m, a, b, c, d, color, uv, out)
		local ax, ay, az = K.at(a[1], a[2], a[3])
		local bx, by, bz = K.at(b[1], b[2], b[3])
		local cx, cy, cz = K.at(c[1], c[2], c[3])
		local dx, dy, dz = K.at(d[1], d[2], d[3])
		local ux, uy, uz, vx, vy, vz = bx - ax, by - ay, bz - az, cx - ax, cy - ay, cz - az
		local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		local l = math.sqrt(nx * nx + ny * ny + nz * nz)
		if l < 1e-9 then
			return
		end
		nx, ny, nz = nx / l, ny / l, nz / l
		local fx, fz, ox, oz = K.axes(a[1])
		local flip = nx * (fx * out[1] + ox * out[2]) + ny * out[3] + nz * (fz * out[1] + oz * out[2]) < 0
		if flip then
			nx, ny, nz = -nx, -ny, -nz
		end
		local r, g, bl = color[1], color[2], color[3]
		local u0, v0, u1, v1
		if uv then
			u0, v0, u1, v1 = uv[1], uv[2], uv[3], uv[4]
		end
		local p = m:v(ax, ay, az, nx, ny, nz, r, g, bl, u0, v1)
		m:v(bx, by, bz, nx, ny, nz, r, g, bl, u1, v1)
		m:v(cx, cy, cz, nx, ny, nz, r, g, bl, u0, v0)
		m:v(dx, dy, dz, nx, ny, nz, r, g, bl, u1, v0)
		m:quad(p, p + 1, p + 2, p + 3, flip)
	end
	--- An upright face that looks towards the road (or away from it, back = true).
	function K.face(m, s0, s1, w, h0, h1, color, uv, back)
		-- seen from the road, the lap runs to the right on the left side and to the left on the right side
		if (sg < 0) ~= (back == true) then
			s0, s1 = s1, s0
		end
		K.quad(m, { s0, w, h0 }, { s1, w, h0 }, { s0, w, h1 }, { s1, w, h1 }, color, uv, { 0, if back then 1 else -1, 0 })
	end
	--- A level piece, seen from above (or from below).
	function K.floor(m, s0, s1, w0, w1, h, color, uv, below, h1)
		K.quad(m, { s0, w0, h }, { s1, w0, h }, { s0, w1, h1 or h }, { s1, w1, h1 or h }, color, uv, { 0, 0, if below then -1 else 1 })
	end
	--- An upright face across the road's direction. ahead: seen by cars that arrive when false.
	function K.side(m, s, w0, w1, h0, h1, color, uv, ahead)
		K.quad(m, { s, w0, h0 }, { s, w1, h0 }, { s, w0, h1 }, { s, w1, h1 }, color, uv, { if ahead then 1 else -1, 0, 0 })
	end
	--- A box; tile: metres one picture covers. without: letters of faces to leave out (b bottom, k back, f front, t top, e ends).
	function K.box(m, s0, s1, w0, w1, h0, h1, color, tile, without)
		without = without or ""
		local function uv(a, b)
			return if tile then { 0, 0, a / tile, b / tile } else nil
		end
		local ds, dw, dh = s1 - s0, w1 - w0, h1 - h0
		if not string.find(without, "f") then
			K.face(m, s0, s1, w0, h0, h1, color, uv(ds, dh))
		end
		if not string.find(without, "k") then
			K.face(m, s0, s1, w1, h0, h1, color, uv(ds, dh), true)
		end
		if not string.find(without, "t") then
			K.floor(m, s0, s1, w0, w1, h1, color, uv(ds, dw))
		end
		if not string.find(without, "b") then
			K.floor(m, s0, s1, w0, w1, h0, { color[1] * 0.6, color[2] * 0.6, color[3] * 0.6 }, uv(ds, dw), true)
		end
		if not string.find(without, "e") then
			K.side(m, s0, w0, w1, h0, h1, color, uv(dw, dh))
			K.side(m, s1, w0, w1, h0, h1, color, uv(dw, dh), true)
		end
	end
	function K.rod(m, a, b, r, sides, color)
		local ax, ay, az = K.at(a[1], a[2], a[3])
		local bx, by, bz = K.at(b[1], b[2], b[3])
		m:rod(ax, ay, az, bx, by, bz, r, r, sides or 4, color)
	end
	return K
end

-- ---- finishing meshes -------------------------------------------------------------------------------------------------------
local LIMIT = 6 -- meshes being finished at the same time
--- Turns a mesh into a part in the background. o: see Mesher.part, plus parent. done(part) is called when it is there.
function Base.put(T, mesh, name, o, done)
	if #mesh.t == 0 then
		return
	end
	o = o or {}
	o.name = name
	while T.pending >= LIMIT do
		task.wait()
	end
	T.pending += 1
	task.spawn(function()
		local ok, part = pcall(mesh.part, mesh, o.parent or T.model, o)
		T.pending -= 1
		if not ok then
			T.trouble = T.trouble or part
		elseif done and part then
			done(part)
		end
	end)
	breathe()
end
--- Waits until all of them are there.
function Base.settle(T)
	while T.pending > 0 do
		task.wait()
	end
	if T.trouble then
		error(T.trouble, 0)
	end
end

Base.smooth = smooth
return Base
