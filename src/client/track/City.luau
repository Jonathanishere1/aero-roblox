--!native
--!optimize 2
-- Houses. In a city they stand in rows along the streets that carry the circuit, then in blocks behind; around some parks lies a town of low
-- houses. Fronts are pictures with real floors and bays; cornices, roofs, shopfronts and awnings are built. All of it is an impression.
local Client = script.Parent.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Stands = require(script.Parent.Stands)
local breathe = Assets.breathe
local M = Enum.Material

local City = {}
local FLOOR, BAY = 3.2, 3
local SKIN = { old = "oldfront", glass = "glassfront", flat = "flatfront", brick = "brickfront", white = "whitefront" }
local TINT = {
	old = { { 1, 0.96, 0.9 }, { 1, 0.86, 0.72 }, { 0.98, 0.9, 0.66 }, { 0.92, 0.94, 0.98 }, { 1, 0.8, 0.66 } },
	glass = { { 0.9, 0.97, 1 }, { 1, 1, 1 }, { 0.72, 0.8, 0.9 }, { 1, 0.95, 0.86 } },
	flat = { { 1, 1, 1 }, { 1, 0.93, 0.82 }, { 0.86, 0.9, 0.95 }, { 1, 0.88, 0.78 } },
	white = { { 1, 1, 1 }, { 1, 0.96, 0.9 }, { 0.94, 0.97, 1 } },
	brick = { { 1, 1, 1 }, { 0.8, 0.84, 0.9 }, { 1, 0.9, 0.78 } },
}
local AWNING = { "#7c1f22", "#1f3f5c", "#2f5a3a", "#b98a2d", "#d9d5ca" }

--- One house. turn: the direction of its front. wide, deep in metres, floors high. put(kind) gives the mesh for a picture.
function City.house(T, R, put, x, y, z, turn, wide, deep, floors, kind)
	local night = T.look.night
	local dim = (if night then 0.20 else 1) * (1 - 0.2 * T.wet)
	local cs, sn = math.cos(turn), math.sin(turn)
	local walls, plain, roof, lit = put(SKIN[kind]), put("plain"), put("slab"), put("lit")
	local tones = TINT[kind]
	local t = tones[R.int(#tones) + 1]
	local v = dim * (0.82 + 0.18 * R.u())
	local tr, tg, tb = t[1] * v, t[2] * v, t[3] * v
	local H = floors * FLOOR
	-- corners in the house's own axes: a to its right (seen from the street), b away from the street
	local function p(a, b)
		return x + a * cs + b * sn, z - a * sn + b * cs
	end
	local u0, v0 = R.int(8) / 8, R.int(8) / 8
	-- metres by which the top floors stand back
	local back = if kind ~= "old" and floors >= 6 and R.u() < 0.55 then 2.4 else 0
	local crown = if back > 0 then 1 + R.int(2) else 0
	H -= crown * FLOOR
	local function wall(m, a0, b0, a1, b1, h0, h1, r, g, b, tile, uv)
		local x1, z1 = p(a0, b0)
		local x2, z2 = p(a1, b1)
		local dx, dz = x2 - x1, z2 - z1
		local l = math.sqrt(dx * dx + dz * dz)
		local nx, nz = -dz / l, dx / l
		local e, f, g0, g1 = 0, 0, 0, 0
		if tile then
			e, f = u0, u0 + math.round(l / BAY) / 8
			g0, g1 = v0 - h0 / (8 * FLOOR), v0 - h1 / (8 * FLOOR)
		elseif uv then
			e, f, g0, g1 = 0, l / 4, 0, (h1 - h0) / 4
		end
		local i = m:v(x1, y + h0, z1, nx, 0, nz, r, g, b, e, g0)
		m:v(x2, y + h0, z2, nx, 0, nz, r, g, b, f, g0)
		m:v(x1, y + h1, z1, nx, 0, nz, r, g, b, e, g1)
		m:v(x2, y + h1, z2, nx, 0, nz, r, g, b, f, g1)
		m:quad(i, i + 1, i + 2, i + 3)
	end
	local function top(m, a0, b0, a1, b1, h, r, g, b, below)
		local i
		for q, c in { { a0, b0 }, { a1, b0 }, { a0, b1 }, { a1, b1 } } do
			local px, pz = p(c[1], c[2])
			local k = m:v(px, y + h, pz, 0, if below then -1 else 1, 0, r, g, b, px / 4, pz / 4)
			i = if q == 1 then k else i
		end
		m:quad(i, i + 1, i + 2, i + 3, below ~= true)
	end
	local function box(m, a0, b0, a1, b1, h0, h1, r, g, b)
		wall(m, a1, b0, a0, b0, h0, h1, r, g, b, false, true)
		wall(m, a0, b1, a1, b1, h0, h1, r, g, b, false, true)
		wall(m, a0, b0, a0, b1, h0, h1, r, g, b, false, true)
		wall(m, a1, b1, a1, b0, h0, h1, r, g, b, false, true)
		top(m, a0, b0, a1, b1, h1, r, g, b)
	end
	local w, d = wide / 2, deep
	-- four walls; the ground floor of the front is shops
	wall(walls, w, 0, -w, 0, FLOOR, H, tr, tg, tb, true)
	wall(walls, -w, 0, -w, d, 0, H, tr * 0.94, tg * 0.94, tb * 0.94, true)
	wall(walls, w, d, w, 0, 0, H, tr * 0.94, tg * 0.94, tb * 0.94, true)
	wall(walls, -w, d, w, d, 0, H, tr * 0.9, tg * 0.9, tb * 0.9, true)
	-- balconies that are built: a slab for every floor with a parapet of glass or bars, over the whole front or in one or two columns
	if (kind == "white" or (kind == "flat" and R.u() < 0.6) or (kind == "old" and R.u() < 0.35)) and floors >= 3 then
		local reach = if kind == "old" then 0.7 else 1.3 + 0.5 * R.u()
		local bays = math.round(wide / BAY)
		local runs = {}
		if kind == "white" and R.u() < 0.65 then
			runs = { { -w, w } }
		else
			for _ = 1, 1 + R.int(2) do
				local q = R.int(math.max(1, bays - 1))
				table.insert(runs, { -w + q * BAY + 0.15, -w + math.min(bays, q + 1 + R.int(2)) * BAY - 0.15 })
			end
		end
		local slab = if kind == "white" then { 0.86 * dim, 0.86 * dim, 0.84 * dim } else { 0.62 * tr, 0.61 * tg, 0.59 * tb }
		local rail = if kind == "white" then { 0.20 * dim, 0.27 * dim, 0.31 * dim } else { 0.07 * dim, 0.075 * dim, 0.08 * dim }
		for f = 1, math.round(H / FLOOR) - 1 do
			local h = f * FLOOR
			for _, q in runs do
				local a0, a1 = q[1], q[2]
				wall(roof, a1, -reach, a0, -reach, h - 0.12, h + 0.1, slab[1], slab[2], slab[3], false, true)
				wall(roof, a0, -reach, a0, 0, h - 0.12, h + 0.1, slab[1] * 0.85, slab[2] * 0.85, slab[3] * 0.85, false, true)
				wall(roof, a1, 0, a1, -reach, h - 0.12, h + 0.1, slab[1] * 0.85, slab[2] * 0.85, slab[3] * 0.85, false, true)
				top(roof, a0, -reach, a1, 0, h + 0.1, slab[1] * 0.8, slab[2] * 0.8, slab[3] * 0.8)
				top(roof, a0, -reach, a1, 0, h - 0.12, slab[1] * 0.42, slab[2] * 0.42, slab[3] * 0.42, true)
				if kind == "white" then
					wall(plain, a1, -reach + 0.05, a0, -reach + 0.05, h + 0.14, h + 1.05, rail[1], rail[2], rail[3])
				else
					for _, g in { 0.5, 1.02 } do
						wall(plain, a1, -reach + 0.05, a0, -reach + 0.05, h + g - 0.03, h + g + 0.03, rail[1], rail[2], rail[3])
					end
				end
				-- somebody lives here: a parasol, a plant or a towel
				if R.u() < 0.22 then
					local a = a0 + 0.5 + R.u() * (a1 - a0 - 1)
					local c = Mesher.linear(AWNING[R.int(#AWNING) + 1])
					wall(plain, a + 0.45, -reach + 0.03, a - 0.45, -reach + 0.03, h + 0.35, h + 1.0, c[1] * dim, c[2] * dim, c[3] * dim)
				end
			end
		end
	end
	-- skirting below the ground floor, for houses on a slope
	for _, q in { { w, 0, -w, 0 }, { -w, 0, -w, d }, { w, d, w, 0 }, { -w, d, w, d } } do
		wall(roof, q[1], q[2], q[3], q[4], -7, 0, 0.42 * dim, 0.42 * dim, 0.42 * dim, false, true)
	end
	local stone = { 0.55 * tr, 0.54 * tg, 0.52 * tb }
	box(roof, -w - 0.12, -0.1, w + 0.12, 0.25, FLOOR - 0.35, FLOOR + 0.06, stone[1], stone[2], stone[3])
	for q = 0, math.round(wide / BAY) - 1 do
		local a = -w + q * BAY
		wall(plain, a + 2.78, -0.02, a + 0.22, -0.02, 0.35, FLOOR - 0.45, 0.012, 0.018, 0.024)
		box(roof, a - 0.16, -0.12, a + 0.16, 0.1, 0, FLOOR - 0.3, stone[1], stone[2], stone[3])
		if night then
			local k = 0.2 + 0.26 * R.u()
			wall(lit, a + 2.7, -0.03, a + 0.3, -0.03, 0.5, FLOOR - 0.6, 0.9 * k, 0.66 * k, 0.36 * k)
		elseif R.u() < 0.35 and kind ~= "glass" then
			-- an awning
			local c = Mesher.linear(AWNING[R.int(#AWNING) + 1])
			local i
			for e, g in { { a + 0.2, 0, 2.75 }, { a + 2.8, 0, 2.75 }, { a + 0.2, -1.25, 2.25 }, { a + 2.8, -1.25, 2.25 } } do
				local px, pz = p(g[1], g[2])
				local k = plain:v(px, y + g[3], pz, 0, 1, 0, c[1] * dim, c[2] * dim, c[3] * dim)
				i = if e == 1 then k else i
			end
			plain:quad(i, i + 1, i + 2, i + 3)
			plain:quad(i, i + 1, i + 2, i + 3, true)
		end
	end
	-- the top floors that stand back, behind a terrace with plants
	if crown > 0 then
		local h0, h1 = H + 0.2, H + crown * FLOOR
		local a, b0, b1 = w - back, back, d - back * 0.5
		wall(walls, a, b0, -a, b0, h0, h1, tr, tg, tb, true)
		wall(walls, -a, b0, -a, b1, h0, h1, tr * 0.94, tg * 0.94, tb * 0.94, true)
		wall(walls, a, b1, a, b0, h0, h1, tr * 0.94, tg * 0.94, tb * 0.94, true)
		wall(walls, -a, b1, a, b1, h0, h1, tr * 0.9, tg * 0.9, tb * 0.9, true)
		box(roof, -a - 0.5, b0 - 0.6, a + 0.5, b1 + 0.2, h1, h1 + 0.25, stone[1] * 1.2, stone[2] * 1.2, stone[3] * 1.2)
		for _ = 1, 3 + R.int(5) do
			local px, pz = p((R.u() * 2 - 1) * (w - 0.6), 0.6 + 0.7 * R.u())
			local r = 0.35 + 0.45 * R.u()
			local g = dim * (0.05 + 0.05 * R.u())
			plain:rod(px, y + H + 0.2, pz, px, y + H + 0.5 + r, pz, r, r * 0.35, 5, { g * 0.7, g, g * 0.35 }, true)
		end
	end
	-- cornice, parapet, roof and what stands on it
	box(roof, -w - 0.25, -0.25, w + 0.25, d + 0.25, H - 0.1, H + 0.25, stone[1] * 1.15, stone[2] * 1.15, stone[3] * 1.15)
	if kind == "old" and floors <= 7 and R.u() < 0.7 then
		-- a tiled roof with four slopes
		local rise, inset = 2.4 + R.u(), math.min(w, d / 2) * 0.72
		local c = Mesher.linear("#9c5b3e")
		local k = dim * (0.7 + 0.3 * R.u())
		local ring = { { -w - 0.3, -0.3, 0.2 }, { w + 0.3, -0.3, 0.2 }, { w + 0.3, d + 0.3, 0.2 }, { -w - 0.3, d + 0.3, 0.2 } }
		local upper = {
			{ -w + inset, inset, rise },
			{ w - inset, inset, rise },
			{ w - inset, d - inset, rise },
			{ -w + inset, d - inset, rise },
		}
		for q = 1, 4 do
			local e = q % 4 + 1
			local pts, i = { ring[q], ring[e], upper[q], upper[e] }, nil
			local mx = (ring[q][1] + ring[e][1]) / 2
			local mz = (ring[q][2] + ring[e][2]) / 2 - d / 2
			local l = math.sqrt(mx * mx + mz * mz) * 1.4
			local nx, nz = (mx * cs + mz * sn) / l, (-mx * sn + mz * cs) / l
			for o, g in pts do
				local px, pz = p(g[1], g[2])
				local n = plain:v(px, y + H + g[3], pz, nx, 0.7, nz, c[1] * k, c[2] * k, c[3] * k)
				i = if o == 1 then n else i
			end
			plain:quad(i, i + 1, i + 2, i + 3, true)
		end
		top(plain, -w + inset, inset, w - inset, d - inset, H + rise, c[1] * k, c[2] * k, c[3] * k)
		-- chimneys and dormers
		for _ = 1, 1 + R.int(3) do
			local a, b = (R.u() * 2 - 1) * (w - 1.5), d * (0.3 + 0.4 * R.u())
			box(roof, a - 0.35, b - 0.25, a + 0.35, b + 0.25, H + 0.6, H + rise + 0.9, 0.5 * tr, 0.44 * tg, 0.38 * tb)
		end
		for q = 0, math.round(wide / BAY) - 1 do
			if R.u() < 0.4 then
				local a = -w + (q + 0.5) * BAY
				box(roof, a - 0.6, 0.35, a + 0.6, 2.2, H + 0.3, H + 1.75, tr * 0.6, tg * 0.6, tb * 0.6)
				wall(plain, a + 0.42, 0.33, a - 0.42, 0.33, H + 0.55, H + 1.55, 0.02 * dim, 0.03 * dim, 0.04 * dim)
			end
		end
	else
		for _ = 1, 1 + R.int(3) do
			local a, b = (R.u() - 0.5) * (wide - 5), 2 + R.u() * (d - 6)
			local s = 1 + 1.6 * R.u()
			box(roof, a - s, b, a + s, b + s * 1.4, H + 0.2, H + 1.2 + 1.8 * R.u(), 0.5 * dim, 0.5 * dim, 0.52 * dim)
		end
		-- fans, pipes and dishes
		for _ = 1, 2 + R.int(4) do
			local a, b = (R.u() - 0.5) * (wide - 3), 1.5 + R.u() * (d - 3)
			local g = dim * (0.3 + 0.35 * R.u())
			box(plain, a - 0.5, b - 0.4, a + 0.5, b + 0.4, H + 0.25, H + 0.9 + crown * FLOOR * 0, g, g, g)
		end
		if R.u() < 0.4 then
			local px, pz = p(0, d * 0.5)
			plain:rod(px, y + H, pz, px, y + H + 5 + 4 * R.u(), pz, 0.05, 0.02, 4, { 0.3 * dim, 0.3 * dim, 0.3 * dim })
		end
	end
	if night then
		-- lit windows, on the panes of the picture
		for side = 1, 4 do
			local long = if side % 2 == 1 then wide else deep
			for f = 1, floors - crown - 1 do
				for q = 0, math.round(long / BAY) - 1 do
					if R.u() < (if kind == "glass" then 0.34 else 0.26) then
						local a = q * BAY + 0.75
						local h = f * FLOOR + 0.95
						local k = 0.12 + 0.34 * R.u()
						local c = if R.u() < 0.6 then { 0.95 * k, 0.66 * k, 0.36 * k } else { 0.62 * k, 0.76 * k, 0.92 * k }
						local e = 0.04
						if side == 1 then
							wall(lit, -w + a + 1.5, -e, -w + a, -e, h, h + 1.55, c[1], c[2], c[3])
						elseif side == 2 then
							wall(lit, -w - e, a, -w - e, a + 1.5, h, h + 1.55, c[1], c[2], c[3])
						elseif side == 3 then
							wall(lit, -w + a, d + e, -w + a + 1.5, d + e, h, h + 1.55, c[1], c[2], c[3])
						else
							wall(lit, w + e, a + 1.5, w + e, a, h, h + 1.55, c[1], c[2], c[3])
						end
					end
				end
			end
		end
	end
	return y + H
end

function City.build(T, R)
	local place, P, n = T.place, T.path, T.path.n
	local city = T.look.theme == "street"
	if not city and not place.town then
		return
	end
	local cells = {}
	local function maker(x, z)
		local k = (x // 300) * 4096 + z // 300
		local c = cells[k]
		if not c then
			c = {}
			cells[k] = c
		end
		return function(name)
			local m = c[name]
			if not m then
				m = Mesher.new()
				c[name] = m
			end
			return m
		end
	end
	local front = place.front or { old = 0, glass = 0, flat = 0.5, brick = 0.5 }
	local kinds = { "old", "glass", "flat", "brick", "white" }
	local function pick()
		local q = R.u()
		for _, k in kinds do
			q -= front[k] or 0
			if q <= 0 then
				return k
			end
		end
		return "flat"
	end
	local count = 0
	local function try(x, z, turn, wide, deep, floors, kind, least)
		-- the middle of the house lies behind its front
		local cx, cz = x + math.sin(turn) * deep / 2, z + math.cos(turn) * deep / 2
		local r = math.sqrt(wide * wide + deep * deep) / 2
		local low = 1e9
		for a = -1, 1 do
			for b = 0, 2 do
				local px = x + a * wide / 2 * math.cos(turn) + b * deep / 2 * math.sin(turn)
				local pz = z - a * wide / 2 * math.sin(turn) + b * deep / 2 * math.cos(turn)
				local y, d = T.height(px, pz)
				if d < least or (T.wetAt and T.wetAt(px, pz)) then
					return false
				end
				low = math.min(low, y)
			end
		end
		if not Stands.free(T, cx, cz, r * 0.86) then
			return false
		end
		local top = City.house(T, R, maker(cx, cz), x, low + 0.4, z, turn, wide, deep, floors, kind)
		Stands.take(T, cx, cz, r * 0.86)
		table.insert(T.solid, { cx, cz, r * 0.8, top })
		count += 1
		if count % 6 == 0 then
			breathe()
		end
		return true
	end
	local high = place.high or 3
	local function floors()
		local q = R.u()
		return math.max(2, math.floor(high * (if q < 0.72 then 0.35 + 0.5 * R.u() else 0.8 + 0.9 * R.u())))
	end
	local share = place.share or 1
	if city then
		-- rows along the road
		for sd = 1, 2 do
			local sg = if sd == 1 then 1 else -1
			local s = 0
			while s < n do
				local wide = BAY * (4 + R.int(7))
				local i = math.floor(s + wide / 2) % n + 1
				local room = T.room[sd][i]
				local deep = 11 + BAY * R.int(3)
				if room > deep + 14 and R.u() < share then
					local o = P.hw[i] + T.road.ext[sd][i] + 9 + 3 * R.u()
					local x, z = P.cx[i] + P.lx[i] * sg * o, P.cz[i] + P.lz[i] * sg * o
					try(x, z, math.atan2(P.lx[i] * sg, P.lz[i] * sg), wide, deep, floors(), pick(), P.hw[i] + T.road.ext[sd][i] + 7)
				end
				s += wide + (if R.u() < 0.6 then 0.8 else 9 + 8 * R.u())
			end
		end
	end
	-- blocks behind: streets in a net that is turned like the start straight
	local net = P.h[1]
	local ux, uz = math.cos(net), -math.sin(net)
	local reach = T.radius + (if city then 460 else 420)
	local tight = place.gap or 1
	local gapA, gapB = (if city then 38 else 26) * tight, (if city then 46 else 40) * tight
	local least = if city then 34 elseif place.town == "far" then 330 else 150
	local max = math.floor((if city then 460 else 520) * share)
	local list = {}
	for a = -reach, reach, gapA do
		for b = -reach, reach, gapB do
			table.insert(list, { a, b, R.u() })
		end
	end
	table.sort(list, function(a, b)
		return a[3] < b[3]
	end)
	local made = 0
	for _, q in list do
		if made >= max then
			break
		end
		local x, z = T.centre.X + ux * q[1] - uz * q[2], T.centre.Z + uz * q[1] + ux * q[2]
		if city then
			if try(x, z, net + math.pi / 2 * R.int(4), BAY * (5 + R.int(6)), 12 + BAY * R.int(3), floors(), pick(), least) then
				made += 1
			end
		elseif math.noise(x * 0.0021, z * 0.0021, 4.2) > (if place.town == "far" then 0.12 else -0.08) then
			if
				try(
					x,
					z,
					net + math.pi / 2 * R.int(4),
					BAY * (3 + R.int(3)),
					9,
					2 + (if R.u() < 0.1 then 2 else 0),
					if R.u() < 0.5 then "brick" else "old",
					least
				)
			then
				made += 1
			end
		end
	end
	for _, c in cells do
		for name, m in c do
			if name == "plain" then
				T:put(m, "Shops", { double = true })
			elseif name == "lit" then
				T:put(m, "Windows", { material = M.Neon })
			elseif name == "slab" then
				T:put(m, "Cornices", { material = M.Concrete, skin = "slab", shadow = true })
			else
				T:put(m, "Houses", { skin = name, shadow = true, reflectance = if name == "glassfront" then 0.12 else 0 })
			end
		end
	end
	T.houses = count
end

return City
