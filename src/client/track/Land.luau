--!native
--!optimize 2
-- The ground around the circuit, from real heights (Terrain Tiles, smoothed; tools/land.py), led over to the road without a step. Water
-- is real Roblox water: lakes, rivers and seas where the height data shows them, and a few placed by hand.
local Client = script.Parent.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Base = require(script.Parent.Base)
local Far = require(script.Parent.Far)
local Skins = require(script.Parent.Skins)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EMath = require(ReplicatedStorage:WaitForChild("Aero").engine.Math)
local clamp, lerp, smooth, noise, breathe = math.clamp, EMath.lerp, EMath.smooth, Base.noise, Assets.breathe
local STUD = Assets.STUD
local M = Enum.Material

local Land = {}
local G, BLOCK = 10, 8 -- metres between points near the road, points along a block
-- countryside cut into fields
local FIELDS = {
	["silverstone"] = 1,
	["barcelona"] = 0.9,
	["hungaroring"] = 0.7,
	["shanghai"] = 0.5,
	["cota"] = 0.6,
	["red-bull-ring"] = 0.35,
	["monza"] = 0.5,
	["spa"] = 0.5,
	["suzuka"] = 0.5,
}
local CROP = { "#6f7a3a", "#8b8245", "#5d6c30", "#a08f54", "#55652f", "#76723c" }

local function real(T)
	local ok, f = pcall(Assets.file, `land_{T.file.id}`)
	if not ok then
		return nil
	end
	local h, b, readu8 = f.head, f.data, buffer.readu8
	local n = h.w * h.h
	local v, wet = table.create(n), table.create(n, false)
	for i = 0, n - 1 do
		local a = readu8(b, i) + readu8(b, n + i) * 256
		if a >= 32768 then
			a -= 32768
			wet[i + 1] = true
		end
		v[i + 1] = a / 20 - 500
	end
	return { w = h.w, h = h.h, x0 = h.x0, z0 = h.z0, step = h.step, v = v, wet = wet }
end

function Land.build(T, R)
	local P, L, F = T.path, T.look, T.F
	local n = P.n
	local x0, x1, z0, z1, y0, y1 = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
	for i = 1, n, 4 do
		x0, x1 = math.min(x0, P.cx[i]), math.max(x1, P.cx[i])
		z0, z1 = math.min(z0, P.cz[i]), math.max(z1, P.cz[i])
		y0, y1 = math.min(y0, P.cy[i]), math.max(y1, P.cy[i])
	end
	T.centre = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	T.radius = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2) / 2

	-- ---- points of the finished road and its borders, in squares of 60 m
	local CELL = 60
	local hash = {}
	local function key(x, z)
		return x // CELL * 7919 + z // CELL
	end
	for r = 1, #T.rows do
		local s = T.rows[r]
		if r % 2 == 1 or s % 10 == 1 then
			local a = T.road.ext[1][s] + F.hw[r] + math.min(9, T.room[1][s])
			local b = T.road.ext[2][s] + F.hw[r] + math.min(9, T.room[2][s])
			for q, l in { 0, a * 0.5, a, -b * 0.5, -b } do
				local x, y, z = T.rowAt(r, l, 0)
				local k = key(x, z)
				local c = hash[k]
				if not c then
					c = { x = {}, y = {}, z = {}, o = {} }
					hash[k] = c
				end
				table.insert(c.x, x)
				table.insert(c.y, y)
				table.insert(c.z, z)
				table.insert(c.o, q == 1)
			end
		end
	end
	--- distance to the border samples, distance to the middle of the road, the road's height nearby, and how much the land must move
	local base = real(T)
	local mid = (y0 + y1) / 2
	if base then
		-- water: its level, kept below the road; the land beside it a little higher
		local w, wet, v = base.w, base.wet, base.v
		for k = 1, #v do
			if wet[k] then
				local x, z = base.x0 + (k - 1) % w * base.step, base.z0 + (k - 1) // w * base.step
				local near, y = 1e9, 0
				for gx = -1, 1 do
					for gz = -1, 1 do
						local c = hash[key(x + gx * CELL, z + gz * CELL)]
						if c then
							for q = 1, #c.x do
								local d = (c.x[q] - x) ^ 2 + (c.z[q] - z) ^ 2
								if d < near then
									near, y = d, c.y[q]
								end
							end
						end
					end
				end
				if near < 14 * 14 then
					wet[k] = false
				elseif near < 1e9 then
					v[k] = math.min(v[k], y - 0.9)
				end
			end
		end
		breathe()
		local out = table.clone(v)
		for j = 0, base.h - 1 do
			for i = 0, w - 1 do
				local k = j * w + i + 1
				if wet[k] then
					out[k] = v[k] - 3.2
				else
					for _, q in { if i > 0 then k - 1 else k, if i < w - 1 then k + 1 else k, k - w, k + w } do
						if wet[q] then
							out[k] = math.max(out[k], v[q] + 0.7)
						end
					end
				end
			end
		end
		base.level, base.v = v, out
		--- Whether water lies at a point or beside it.
		T.wetAt = function(x, z)
			local i, j = (x - base.x0) // base.step, (z - base.z0) // base.step
			if i < 0 or j < 0 or i > w - 2 or j > base.h - 2 then
				return false
			end
			local k = j * w + i + 1
			return wet[k] or wet[k + 1] or wet[k + w] or wet[k + w + 1] or false
		end
		--- How high the water stands at a point, or nil on land.
		T.level = function(x, z)
			local i, j = math.round((x - base.x0) / base.step), math.round((z - base.z0) / base.step)
			local k = j * w + i + 1
			return if i >= 0 and j >= 0 and i < w and j < base.h and wet[k] then v[k] else nil
		end
	end
	local function ground(x, z)
		if not base then
			return mid
		end
		local u, w = clamp((x - base.x0) / base.step, 0, base.w - 1.001), clamp((z - base.z0) / base.step, 0, base.h - 1.001)
		local i, j = u // 1, w // 1
		local s, t, k, v = u - i, w - j, j * base.w + i + 1, base.v
		return lerp(lerp(v[k], v[k + 1], s), lerp(v[k + base.w], v[k + base.w + 1], s), t)
	end
	for _, c in hash do
		c.g = table.create(#c.x)
		for q = 1, #c.x do
			c.g[q] = c.y[q] - ground(c.x[q], c.z[q])
		end
	end
	breathe()
	local ph = { R.u() * 9, R.u() * 9, R.u() * 9 }
	local function at(x, z)
		local w, s, g, near, centre = 0, 0, 0, 1e9, 1e9
		for gx = -3, 3 do
			for gz = -3, 3 do
				local c = hash[key(x + gx * CELL, z + gz * CELL)]
				if c then
					local cx, cy, cz, cg, co = c.x, c.y, c.z, c.g, c.o
					for q = 1, #cx do
						local ax, az = cx[q] - x, cz[q] - z
						local d = ax * ax + az * az
						local k = 1 / (d * d + 40)
						w += k
						s += k * cy[q]
						g += k * cg[q]
						if d < near then
							near = d
						end
						if d < centre and co[q] then
							centre = d
						end
					end
				end
			end
		end
		local r = ground(x, z)
		near, centre = math.sqrt(near), math.sqrt(centre)
		if w == 0 then
			near, centre = 400, 400
		else
			local a, b = s / w, r + g / w * smooth(175, 40, near)
			r = lerp(a, b, smooth(4, 34, near)) - 0.5 * smooth(30, 8, near)
		end
		if not base then
			local e = smooth(60, 420, centre)
			r += (math.sin(x * 0.006 + ph[1]) * math.cos(z * 0.0053 + ph[2]) * 9 + math.sin(x * 0.017 + z * 0.011 + ph[3]) * 3 + 9) * L.hills * e
		end
		return r, math.min(centre, 400)
	end

	-- ---- the net: 10 m near the road, 40 m far away
	local size = G * BLOCK
	local edge = 640
	local bx0, bz0 = math.floor((x0 - edge) / size), math.floor((z0 - edge) / size)
	local bx1, bz1 = math.ceil((x1 + edge) / size), math.ceil((z1 + edge) / size)
	local W = (bx1 - bx0) * BLOCK + 1
	local nodeY, nodeD = {}, {}
	local count = 0
	local function node(i, j)
		local k = j * W + i
		local y = nodeY[k]
		if not y then
			local d
			y, d = at((bx0 * BLOCK + i) * G, (bz0 * BLOCK + j) * G)
			nodeY[k], nodeD[k] = y, d
			count += 1
			if count % 60 == 0 then
				breathe()
			end
		end
		return y, nodeD[k]
	end
	local fine = {}
	local nbx, nbz = bx1 - bx0, bz1 - bz0
	for bj = 0, nbz - 1 do
		for bi = 0, nbx - 1 do
			local best = 1e9
			for a = 0, 1 do
				for b = 0, 1 do
					local _, d = node((bi + a) * BLOCK, (bj + b) * BLOCK)
					best = math.min(best, d)
				end
			end
			local _, d = node(bi * BLOCK + BLOCK / 2, bj * BLOCK + BLOCK / 2)
			fine[bj * nbx + bi] = math.min(best, d) < 125
		end
	end
	local function isFine(bi, bj)
		return bi >= 0 and bj >= 0 and bi < nbx and bj < nbz and fine[bj * nbx + bi]
	end
	--- Height of a point of the fine net; on the seam with a coarse block it lies on the straight line between that block's points.
	local function seam(i, j)
		local bi, bj = i // BLOCK, j // BLOCK
		if i % BLOCK == 0 and j % 4 ~= 0 and not (isFine(bi, bj) and isFine(bi - 1, bj)) then
			local a = j // 4 * 4
			return lerp(node(i, a), (node(i, a + 4)), (j - a) / 4)
		elseif j % BLOCK == 0 and i % 4 ~= 0 and not (isFine(bi, bj) and isFine(bi, bj - 1)) then
			local a = i // 4 * 4
			return lerp(node(a, j), (node(a + 4, j)), (i - a) / 4)
		end
		return (node(i, j))
	end
	T.height = function(x, z)
		local u, v = clamp(x / G - bx0 * BLOCK, 0, W - 1.001), clamp(z / G - bz0 * BLOCK, 0, nbz * BLOCK - 0.001)
		local q = if isFine(u // BLOCK, v // BLOCK) then 1 else 4
		local i, j = u // q * q, v // q * q
		local s, t = (u - i) / q, (v - j) / q
		local a, da = node(i, j)
		local b, db = node(i + q, j)
		local c, dc = node(i, j + q)
		local d, dd = node(i + q, j + q)
		return lerp(lerp(a, b, s), lerp(c, d, s), t), lerp(lerp(da, db, s), lerp(dc, dd, s), t)
	end

	-- ---- colours
	local theme, night, wet = L.theme, L.night, 1 - 0.34 * T.wet
	local skin = if theme == "park" then "grass" else "earth"
	local tile = size / math.round(size / Skins[skin].along)
	local dry = T.place.grass
	local soil = if theme == "park"
		then { 0.62 + 0.32 * dry, 0.61 - 0.02 * dry, 0.66 - 0.18 * dry }
		else Base.hue("earth", if theme == "desert" then "#b39a72" else "#6f6e69", 1)
	local green = Base.hue("earth", "#5c6b37", 1)
	local rock = Base.hue(skin, "#7d7464", 1)
	local crops = {}
	for q, hex in CROP do
		crops[q] = Base.hue(skin, hex, 1)
	end
	local fields = FIELDS[T.file.id] or 0
	local function shade(x, z, d, up)
		local a, b = noise(x * 0.012, z * 0.012), noise(x * 0.09 + 9, z * 0.09)
		local r, g, bl = soil[1], soil[2], soil[3]
		if theme == "street" then
			-- slopes are green, level ground is paved
			local t = math.max(smooth(0.55, 0.72, noise(x * 0.007 + 3, z * 0.007)), 0.9 * smooth(0.992, 0.965, up))
			r, g, bl = lerp(r, green[1], t), lerp(g, green[2], t), lerp(bl, green[3], t)
		elseif theme == "park" and fields > 0 and d > 130 then
			-- one tone for each field: fields lie in a net that is turned and shifted a little
			local u = (x * 0.94 + z * 0.34 + 30 * math.sin(z * 0.004)) / 190
			local v = (z * 0.94 - x * 0.34) / 130 + (u // 1) * 0.37
			local c = crops[(math.floor(u) * 7 + math.floor(v) * 13) % #crops + 1]
			local t = fields * smooth(130, 210, d) * (if (math.floor(u) * 3 + math.floor(v) * 5) % 4 == 0 then 0.15 else 0.8)
			r, g, bl = lerp(r, c[1], t), lerp(g, c[2], t), lerp(bl, c[3], t)
		end
		local t = smooth(0.90, 0.74, up) * (if theme == "street" then 0.6 else 1)
		r, g, bl = lerp(r, rock[1], t), lerp(g, rock[2], t), lerp(bl, rock[3], t)
		local k = (0.66 + 0.34 * a + 0.16 * b) * wet * (if night then 0.05 + 0.75 * smooth(200, 24, d) else 1)
		return math.min(1, r * k), math.min(1, g * k), math.min(1, bl * k)
	end
	local material = if theme == "park" then M.Grass elseif theme == "desert" then M.Sand else M.Concrete

	local GROUP = 5
	for gj = 0, nbz - 1, GROUP do
		for gi = 0, nbx - 1, GROUP do
			local m = Mesher.new()
			for bj = gj, math.min(nbz, gj + GROUP) - 1 do
				for bi = gi, math.min(nbx, gi + GROUP) - 1 do
					local q = if fine[bj * nbx + bi] then 1 else 4
					local ids = {}
					for j = 0, BLOCK, q do
						for i = 0, BLOCK, q do
							local a, b = bi * BLOCK + i, bj * BLOCK + j
							local y = if q == 1 then seam(a, b) else (node(a, b))
							local x, z = (bx0 * BLOCK + a) * G, (bz0 * BLOCK + b) * G
							local _, d = node(a, b)
							local l, r = node(math.max(0, a - q), b), node(math.min(W - 1, a + q), b)
							local u, o = node(a, math.max(0, b - q)), node(a, math.min(nbz * BLOCK, b + q))
							local up = Vector3.new((l - r) / (2 * G * q), 1, (u - o) / (2 * G * q)).Unit
							local cr, cg, cb = shade(x, z, d, up.Y)
							ids[j * 16 + i] = m:v(x, y, z, up.X, up.Y, up.Z, cr, cg, cb, i * G / tile, j * G / tile)
						end
					end
					for j = 0, BLOCK - q, q do
						for i = 0, BLOCK - q, q do
							local a, b, c, d = ids[j * 16 + i], ids[(j + q) * 16 + i], ids[j * 16 + i + q], ids[(j + q) * 16 + i + q]
							m:tri(a, b, c)
							m:tri(c, b, d)
						end
					end
				end
				breathe()
			end
			T:put(m, "Land", { material = material, skin = skin })
		end
	end

	-- ---- out to the horizon
	local ring = {}
	local I, J = W - 1, nbz * BLOCK
	for i = 0, I - 1, 12 do
		table.insert(ring, { i, 0 })
	end
	for j = 0, J - 1, 12 do
		table.insert(ring, { I, j })
	end
	for i = I, 1, -12 do
		table.insert(ring, { i, J })
	end
	for j = J, 1, -12 do
		table.insert(ring, { 0, j })
	end
	local levels, total = { 0, 220, 520, 900, 1300 }, #ring
	local cx, cz = (bx0 + bx1) / 2 * size, (bz0 + bz1) / 2 * size
	local function out(k, q)
		local p = ring[(k - 1) % total + 1]
		local x, z = (bx0 * BLOCK + p[1]) * G, (bz0 * BLOCK + p[2]) * G
		local y = (node(p[1], p[2]))
		if q == 1 then
			return x, y, z
		end
		local ax, az = x - cx, z - cz
		local w, t = 1 + levels[q] / math.sqrt(ax * ax + az * az), math.atan2(az, ax)
		x, z = cx + ax * w, cz + az * w
		local far = ground(x, z)
		-- the sea stays the sea
		if base and far < y0 - 1.5 and T.sea and far < T.sea then
			return x, far, z
		end
		local rise = ({ 0, 4, 22, 60, 120 })[q] * (if theme == "street" then 0.8 else 1)
		return x, far + math.max(0.4, L.hills) * rise * (0.5 + 0.5 * math.sin(t * 5 + ph[1]) * math.cos(t * 3 + ph[2] + q)), z
	end
	if base then
		local all, low = 0, 0
		for k = 1, #base.v do
			if base.wet[k] then
				all += 1
				low += base.level[k]
			end
		end
		T.sea = if all > #base.v * 0.1 then low / all - 1 else nil
	end
	for q = 1, #levels - 1 do
		local many = if q == 1 then 2 else 1
		for a0 = 1, total, many do
			local m = Mesher.new()
			local last
			for a = a0, math.min(total, a0 + many - 1) + 1 do
				local ax, ay, az = out(a, q)
				local bx, by, bz = out(a, q + 1)
				local r, g, b = shade(ax, az, 399, 1)
				local r2, g2, b2 = shade(bx, bz, 399, 1)
				local i1 = m:v(ax, ay, az, 0, 1, 0, r, g, b, ax / 40, az / 40)
				local i2 = m:v(bx, by, bz, 0, 1, 0, r2, g2, b2, bx / 40, bz / 40)
				if last then
					m:quad(last[1], last[2], i1, i2, true)
				end
				last = { i1, i2 }
			end
			T:put(m, "Horizon", { material = material, skin = skin, double = true })
		end
	end
	-- under everything: the lowest ground of the net and of its rim
	local low = T.sea or math.huge
	for _, y in nodeY do
		low = math.min(low, y)
	end
	for k = 1, total do
		local _, y = out(k, #levels)
		low = math.min(low, y)
	end
	Far.build(T, low - 1.5)
	if base then
		Land.water(T, base)
	end
end

--- Finds the lakes and the sea. They are filled while the circuit is on show (see Track.flood).
function Land.water(T, base)
	local w, step = base.w, base.step
	local pools = {}
	for j = 0, base.h - 1 do
		local i = 0
		while i < w do
			local k = j * w + i + 1
			if base.wet[k] then
				local e, low = i, base.level[k]
				while e < w and base.wet[j * w + e + 1] and e - i < 22 and math.abs(base.level[j * w + e + 1] - low) < 0.4 do
					e += 1
				end
				local x, z = base.x0 + ((i + e - 1) / 2) * step, base.z0 + j * step
				local deep = 6
				table.insert(pools, { CFrame.new(x * STUD, (low - deep / 2) * STUD, z * STUD), Vector3.new((e - i + 0.9) * step, deep, step * 1.9) * STUD })
				i = e
			else
				i += 1
			end
		end
		if j % 6 == 0 then
			breathe()
		end
	end
	T.pools = if #pools > 0 then pools else nil
end
--- Fills them with Roblox's own water.
function Land.fill(T)
	local terrain = workspace.Terrain
	do
		local night = T.look.night
		terrain.WaterColor = if night then Color3.fromRGB(6, 14, 20) else Color3.fromRGB(38, 74, 84)
		terrain.WaterTransparency, terrain.WaterReflectance = 0.12, if night then 0.35 else 0.55
		terrain.WaterWaveSize, terrain.WaterWaveSpeed = 0.06, 8
	end
	for i, q in T.pools do
		if not T.water then
			return
		end
		terrain:FillBlock(q[1], q[2], M.Water)
		if i % 24 == 0 then
			breathe()
		end
	end
end

return Land
