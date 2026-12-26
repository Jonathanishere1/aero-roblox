--!native
--!optimize 2
-- Grandstands with spectators, grass banks with people on them, marshal posts, braking and corner boards, camera stands, the start gantry,
-- a footbridge and the floodlights. Where they stand is an impression; braking zones and corner numbers come from the circuit's data.
local Client = script.Parent.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Base = require(script.Parent.Base)
local People = require(script.Parent.People)
local Skins = require(script.Parent.Skins)
local clamp, breathe = math.clamp, Assets.breathe
local M = Enum.Material

local Stands = {}
local STEP, RISE = 0.84, 0.43
local ORANGE = { 0.62, 0.16, 0.02 }

--- Remembers that something stands here, so that trees and houses keep away.
function Stands.take(T, x, z, r)
	T.taken = T.taken or {}
	table.insert(T.taken, { x, z, r })
end
function Stands.free(T, x, z, r)
	for _, q in T.taken or {} do
		local d = q[3] + r
		if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < d * d then
			return false
		end
	end
	return true
end
--- The picture of a sign: numbers 0 to 63, see tools/skins.py.
local function cell(i, flip)
	local u, v, e = i % 8 / 8, i // 8 / 8, 0.004
	return if flip then { u + 0.125 - e, v + e, u + e, v + 0.125 - e } else { u + e, v + e, u + 0.125 - e, v + 0.125 - e }
end

--- Where stands and banks go: opposite the pits, and outside the slowest corners. T.stands = { { side, s0, s1, rows, roof } … }
function Stands.plan(T)
	local P, n, street = T.path, T.path.n, T.look.theme == "street"
	local pit = T.pit
	local used = { {}, {} }
	local out = {}
	T.stands, T.banks = out, {}
	local w0 = if street then 4 else 7.4
	local function fits(sd, s, deep)
		s = math.floor(s) % n
		if used[sd][s // 12] or T.room[sd][s + 1] < deep then
			return false
		end
		if pit and pit.side == sd then
			local a = (s - (pit.s0 - 78)) % n
			if a < pit.s1 - pit.s0 + 156 then
				return false
			end
		end
		-- the inside of a tight bend has no room for a straight row
		local k = P.k[s + 1]
		return not ((if sd == 1 then k else -k) > 0.012)
	end
	local function row(sd, a, b, rows, roof, list)
		local deep = w0 + rows * STEP + 3
		local from
		for s = a, b, 12 do
			local ok = fits(sd, s, deep) and fits(sd, s + 12, deep)
			if ok then
				from = from or s
			end
			if from and (not ok or s + 12 > b) then
				local e = if ok then s + 12 else s
				if e - from >= 24 then
					table.insert(list, { side = sd, s0 = from, s1 = e, rows = rows, roof = roof })
					for q = from - 12, e, 6 do
						used[sd][math.floor(q) % n // 12] = true
					end
				end
				from = nil
			end
		end
	end
	local main = if T.place.pit == "L" then 2 else 1
	row(main, -216, 132, if street then 11 else 15, true, out)
	local corners = table.clone(T.file.corners)
	table.sort(corners, function(a, b)
		return a.r < b.r
	end)
	for q = 1, math.min(9, #corners) do
		local c = corners[q]
		local sd = if c.dir == "L" then 2 else 1
		row(sd, c.s - 66, c.s + 54, if q % 3 == 0 then 12 else 8, q % 3 == 0 and not street, out)
	end
	if not street then
		for q = 3, math.min(16, #corners) do
			local c = corners[q]
			row(if (q % 2 == 0) == (c.dir == "L") then 2 else 1, c.s - 48, c.s + 72, 5, false, T.banks)
		end
	end
end

local function colors(T, k)
	local dim = (if T.look.night then 0.85 else 1) * (1 - 0.2 * T.wet) * (k or 1)
	return dim, function(hex, q)
		local c = Mesher.linear(hex)
		q = (q or 1) * dim
		return { c[1] * q, c[2] * q, c[3] * q }
	end
end

function Stands.build(T, R)
	local street = T.look.theme == "street"
	local dim, C = colors(T)
	local ground = if street then 4 else 7.4
	local concrete = Base.hue("slab", if street then "#8f9296" else "#b4b2ac", dim)
	local pale = Base.hue("slab", "#d6d6d3", dim)
	local steel, dark, light = C("#7b8187"), C("#1d2023"), C("#c4c8cb")
	local seats = { C(T.place.kerb[1]), C(if T.place.kerb[1] == "#dfdedb" then "#1b5fae" else "#34383d"), C("#5c6268") }
	local rows = Skins.crowd.rows
	local tall = Skins.crowd.high
	local banner = 0
	for _, st in T.stands do
		local K = Base.kit(T, st.side)
		local count = st.s1 - st.s0
		local many = math.round(count / 12)
		local front = if street then 1.9 else 1.35
		for q0 = 0, many - 1, 5 do
			local slab, plain, crowd, board, lamp = Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new()
			for q = q0, math.min(many, q0 + 5) - 1 do
				local s0, s1 = st.s0 + q * 12, st.s0 + q * 12 + 12
				local N = st.rows
				local back, top = ground + N * STEP, front + N * RISE
				do
					local x, _, z = K.at(s0 + 6, back * 0.6, 0)
					Stands.take(T, x, z, back * 0.5 + 5)
				end
				K.face(slab, s0, s1, ground, -0.6, front, pale, { 0, 0, 3, 0.45 })
				for i = 0, N - 1 do
					local w, h = ground + i * STEP, front + i * RISE
					K.floor(slab, s0, s1, w, w + STEP, h, concrete, { 0, 0, 3, 0.21 })
					K.face(slab, s0, s1, w + STEP, h, h + RISE, concrete, { 0, 0, 3, 0.1 })
					-- seats: one block of colour after the other; the aisle stays free
					local tone = seats[(q + (if i > N * 0.6 then 1 else 0)) % #seats + 1]
					local a, b = s0 + 0.65, s1 - 0.65
					K.floor(plain, a, b, w + 0.32, w + 0.7, h + 0.42, tone)
					K.face(plain, a, b, w + 0.32, h + 0.3, h + 0.42, { tone[1] * 0.6, tone[2] * 0.6, tone[3] * 0.6 })
					K.quad(plain, { a, w + 0.7, h + 0.42 }, { b, w + 0.7, h + 0.42 }, { a, w + 0.8, h + 0.8 }, { b, w + 0.8, h + 0.8 }, tone, nil, { 0, -1, 0 })
					-- the steps of the aisle, edged in yellow
					K.box(slab, s1 - 0.5, s1 + 0.5, w + 0.42, w + STEP, h, h + RISE * 0.5, pale, 4, "bk")
					K.floor(plain, s1 - 0.5, s1 + 0.5, w + 0.42, w + 0.48, h + RISE * 0.5 + 0.006, { 0.6 * dim, 0.38 * dim, 0.02 })
				end
				-- people, from the last row to the first, so that the nearer ones are drawn over the others
				for i = N - 1, 0, -1 do
					if R.u() < 0.04 then
						continue
					end
					local w, h = ground + i * STEP, front + i * RISE
					local v = rows[`r{(i * 5 + q * 7) % 6 + 1}`]
					local a, b = s0 + 0.75, s1 - 0.75
					local u = R.u()
					local full = if R.u() < 0.2 then 0.35 + 0.5 * R.u() else 1
					local k = dim * (0.86 + 0.2 * R.u()) * (if st.roof and i > N * 0.45 then 0.8 else 1)
					if R.u() < 0.5 then
						b = a + (b - a) * full
					else
						a = b - (b - a) * full
					end
					K.face(crowd, a, b, w + 0.5, h + 0.005, h + tall, { k, k, k }, { u, v[1] + 0.001, u + (b - a) / 12, v[2] })
				end
				-- rails
				for e = 0, 4 do
					K.rod(plain, { s0 + e * 3, ground + 0.05, front }, { s0 + e * 3, ground + 0.05, front + 1.05 }, 0.022, 4, light)
				end
				for _, h in { 0.55, 1.05 } do
					K.rod(plain, { s0, ground + 0.05, front + h }, { s1, ground + 0.05, front + h }, 0.022, 4, light)
				end
				-- a printed cloth along the front wall
				if q % 2 == 0 then
					local v = (banner % 8) / 8
					banner += 3
					K.face(board, s0 + 1, s0 + 9, ground - 0.03, 0.15, 1.15, { dim, dim, dim }, { 0, v + 0.004, 1, v + 0.121 })
				end
				if street or not st.roof then
					-- scaffolding below and behind
					for _, e in { s0, s0 + 6 } do
						K.rod(plain, { e, back, -0.5 }, { e, back, top + 1.1 }, 0.045, 5, steel)
						K.rod(plain, { e, ground + N * STEP * 0.5, -0.5 }, { e, ground + N * STEP * 0.5, front + N * RISE * 0.5 }, 0.045, 5, steel)
						K.rod(plain, { e, back, 0 }, { e, ground + N * STEP * 0.5, front + N * RISE * 0.45 }, 0.03, 4, steel)
						K.rod(plain, { e, back, top - 0.6 }, { e + 6, back, 0.2 }, 0.03, 4, steel)
					end
					for h = 1.6, top, 1.6 do
						K.rod(plain, { s0, back, h }, { s1, back, h }, 0.03, 4, steel)
					end
					K.face(plain, s0, s1, back + 0.02, top, top + 1.1, dark)
					K.face(plain, s0, s1, back + 0.05, top, top + 1.1, C("#33506e"), nil, true)
				else
					K.face(slab, s0, s1, back, top, top + 3.4, concrete, { 0, 0, 3, 0.85 })
					K.face(slab, s0, s1, back + 0.4, -0.5, top + 3.4, concrete, { 0, 0, 3, 2 }, true)
				end
				if st.roof then
					local h = top + (if street then 3.6 else 3.4)
					local lift = 1.9
					local far = ground - 1.6
					K.quad(slab, { s0, back + 1.6, h }, { s1, back + 1.6, h }, { s0, far, h + lift }, { s1, far, h + lift }, pale, { 0, 0, 3, 3 }, { 0, 0, 1 })
					K.quad(
						slab,
						{ s0, back + 1.6, h - 0.14 },
						{ s1, back + 1.6, h - 0.14 },
						{ s0, far, h + lift - 0.14 },
						{ s1, far, h + lift - 0.14 },
						{ pale[1] * 0.75, pale[2] * 0.75, pale[3] * 0.75 },
						{ 0, 0, 3, 3 },
						{ 0, 0, -1 }
					)
					K.face(plain, s0, s1, far, h + lift - 0.55, h + lift + 0.06, if q % 4 < 2 then seats[1] else light)
					-- trusses
					K.rod(plain, { s0, back + 0.5, 0 }, { s0, back + 0.5, h }, 0.16, 6, steel)
					K.rod(plain, { s0, back + 0.5, h - 1.3 }, { s0, far + 0.4, h + lift - 0.25 }, 0.07, 5, steel)
					K.rod(plain, { s0, back + 0.5, h - 0.2 }, { s0, far + 0.4, h + lift - 0.2 }, 0.07, 5, steel)
					for e = 0, 4 do
						local a, b = e / 5, (e + 0.5) / 5
						local wa, wb = back + 0.5 + (far - back) * a, back + 0.5 + (far - back) * b
						K.rod(plain, { s0, wa, h - 1.3 + (lift + 1.05) * a }, { s0, wb, h - 0.2 + lift * b }, 0.035, 4, steel)
						K.rod(
							plain,
							{ s0, wb, h - 0.2 + lift * b },
							{ s0, back + 0.5 + (far - back) * (e + 1) / 5, h - 1.3 + (lift + 1.05) * (e + 1) / 5 },
							0.035,
							4,
							steel
						)
					end
					K.box(lamp, s0 + 2, s0 + 3.4, far + 0.3, far + 0.7, h + lift - 0.32, h + lift - 0.2, { 0.9, 0.92, 0.95 })
					if q % 3 == 0 then
						K.rod(plain, { s0, far, h + lift }, { s0, far, h + lift + 3 }, 0.03, 4, light)
						local tone = seats[q % 2 + 1]
						for _, o in { -1, 1 } do
							K.quad(
								plain,
								{ s0, far, h + lift + 2 },
								{ s0 + 1.8, far + 0.2, h + lift + 1.9 },
								{ s0, far, h + lift + 3 },
								{ s0 + 1.8, far + 0.2, h + lift + 2.95 },
								tone,
								nil,
								{ 0, o, 0 }
							)
						end
					end
				end
				for side, s in { s0, s1 } do
					if (side == 1 and q == 0) or (side == 2 and q == many - 1) then
						-- the end wall steps up with the rows
						for i = 0, N - 1 do
							local w = ground + i * STEP
							K.side(slab, s, w, w + STEP, -0.5, front + i * RISE, concrete, { 0, 0, 0.2, 1 }, side == 2)
						end
						K.rod(plain, { s, ground, front + 1.05 }, { s, back, top + 1.05 }, 0.022, 4, light)
						for i = 0, N, 2 do
							K.rod(plain, { s, ground + i * STEP, front + i * RISE }, { s, ground + i * STEP, front + i * RISE + 1.05 }, 0.02, 4, light)
						end
					end
				end
			end
			T:put(slab, "Stand", { skin = "slab", shadow = true })
			T:put(plain, "StandKit", { shadow = true })
			T:put(crowd, "Crowd", { material = M.Fabric, skin = "crowd", transparency = 0.02 })
			T:put(board, "StandBoards", { skin = "boards" })
			T:put(lamp, "StandLamps", { material = M.Neon })
			breathe()
		end
	end

	-- ---- banks: earth thrown up behind the service road, with people standing on it
	local dry = T.place.grass
	local soft = dim * 0.9
	local tint = { (0.62 + 0.32 * dry) * soft, (0.61 - 0.02 * dry) * soft, (0.66 - 0.18 * dry) * soft }
	for _, st in T.banks do
		local K = Base.kit(T, st.side)
		local m, crowd = Mesher.new(), Mesher.new()
		local long = st.s1 - st.s0
		local shape = { { 5.4, 0 }, { 7.5, 0.7 }, { 9.8, 1.9 }, { 12, 2.8 }, { 14, 3 }, { 17, 1.6 }, { 20, -0.8 } }
		local function high(s, q)
			local e = math.sin(clamp((s - st.s0) / long, 0, 1) * math.pi) ^ 0.45
			return shape[q][2] * e - 0.25 * (1 - e)
		end
		local pa
		for s = st.s0, st.s1, 6 do
			local ids = {}
			for q, v in shape do
				local x, y, z = K.at(s, v[1], high(s, q))
				local k = 0.76 + 0.3 * Base.noise(x * 0.1, z * 0.1)
				ids[q] = m:v(x, y, z, 0, 1, 0, tint[1] * k, tint[2] * k, tint[3] * k, x / 2, z / 2)
			end
			if pa then
				for q = 1, #shape - 1 do
					m:quad(pa[q], pa[q + 1], ids[q], ids[q + 1], K.sg > 0)
				end
			end
			pa = ids
		end
		for q = 4, 2, -1 do
			for s = st.s0 + 12, st.s1 - 24, 12 do
				if R.u() < 0.75 then
					local v, k, u = rows[if q % 2 == 0 then "r7" else `r{q}`], dim * (0.8 + 0.25 * R.u()), R.u()
					local a = s + 4 * R.u()
					local w = shape[q][1] + 0.4 * R.n()
					local h0 = high(a, q)
					local d = high(a + 12, q)
					K.quad(
						crowd,
						{ a, w, h0 },
						{ a + 12, w, d },
						{ a, w, h0 + tall },
						{ a + 12, w, d + tall },
						{ k, k, k },
						if K.sg > 0 then { u, v[1] + 0.001, u + 1, v[2] } else { u + 1, v[1] + 0.001, u, v[2] },
						{ 0, -1, 0 }
					)
				end
			end
		end
		do
			for s = st.s0, st.s1, 14 do
				local x, _, z = K.at(s, 13, 0)
				Stands.take(T, x, z, 10)
			end
		end
		T:put(m, "Bank", { material = M.Grass, skin = "grass" })
		T:put(crowd, "Crowd", { material = M.Fabric, skin = "crowd", transparency = 0.02 })
	end
end

-- ---- marshal posts, boards, cameras -----------------------------------------------------------------------------------------
function Stands.posts(T, R)
	local n, street = T.path.n, T.look.theme == "street"
	local dim, C = colors(T)
	local steel, dark, light, orange = C("#7b8187"), C("#141618"), C("#c4c8cb"), C("#e0601a")
	local white = { dim, dim, dim }
	local plain, sign, lamp, crew = Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new()
	local since, made = 0, 0
	local function flush(s)
		if #plain.t > 24000 or made == 0 or math.abs(s - since) > 260 then
			T:put(plain, "PostKit", { shadow = true })
			T:put(sign, "Signs", { skin = "signs" })
			T:put(lamp, "PostLamps", { material = M.Neon })
			T:put(crew, "Marshals", { shadow = true })
			plain, sign, lamp, crew = Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new()
			since = s
		end
		made += 1
	end
	local kits = { Base.kit(T, 1), Base.kit(T, 2) }
	local function inPit(sd, s, more)
		local pit = T.pit
		return pit and pit.side == sd and (s - pit.s0 + 80) % n < pit.s1 - pit.s0 + 160 + (more or 0)
	end
	--- A board on two legs that arriving cars read; w is its near side, negative in front of the barrier.
	local function stake(K, s, w, wide, high, low, index)
		K.quad(sign, { s, w, low }, { s, w + wide, low }, { s, w, low + high }, { s, w + wide, low + high }, white, cell(index, K.sg > 0), { -1, 0, 0 })
		K.side(plain, s + 0.03, w, w + wide, low, low + high, dark, nil, true)
		for _, e in { w + 0.12, w + wide - 0.12 } do
			K.rod(plain, { s + 0.02, e, -0.1 }, { s + 0.02, e, low + 0.1 }, 0.025, 4, steel)
		end
	end
	-- corner numbers and what stands at a marshal post
	local list = {}
	for q, c in T.file.corners do
		table.insert(list, { s = c.s - 24, corner = c, q = q })
	end
	-- long straights get posts too
	table.sort(list, function(a, b)
		return a.s < b.s
	end)
	local more = {}
	for q = 1, #list do
		local a, b = list[q].s, if q < #list then list[q + 1].s else list[1].s + n
		local k = b - a
		for w = 1, k // 330 do
			table.insert(more, { s = a + k * w / (k // 330 + 1), q = q + w })
		end
	end
	table.move(more, 1, #more, #list + 1, list)
	table.sort(list, function(a, b)
		return a.s < b.s
	end)
	for q, p in list do
		local s, c = p.s, p.corner
		flush(s)
		local sd = if c then (if c.dir == "L" then 2 else 1) else q % 2 + 1
		if inPit(sd, s) then
			sd = 3 - sd
		end
		local K = kits[sd]
		if c then
			local number = tonumber(string.match(c.n, "%d+")) or 1
			stake(K, s, if street then 0.9 else 0.55, 1.1, 1.1, if street then 2.4 else 1.75, clamp(number, 1, 32) - 1)
		end
		-- the light panel: a dark board with a coloured field, on a mast
		local e = s + 7
		local mast = if street then 1.0 else 0.75
		K.rod(plain, { e, mast, -0.2 }, { e, mast, 3.1 }, 0.05, 6, steel)
		K.box(plain, e, e + 0.14, mast - 0.5, mast + 0.5, 2.1, 3.1, dark)
		K.side(lamp, e - 0.012, mast - 0.4, mast + 0.4, 2.2, 3.0, if q % 7 == 3 then { 0.75, 0.45, 0.01 } else { 0.01, 0.34, 0.06 })
		for w = 1, 7 do
			-- the dark lines between the lamps
			K.side(plain, e - 0.018, mast - 0.4 + w * 0.1 - 0.012, mast - 0.4 + w * 0.1 + 0.012, 2.2, 3.0, dark)
			K.side(plain, e - 0.018, mast - 0.4, mast + 0.4, 2.2 + w * 0.1 - 0.012, 2.2 + w * 0.1 + 0.012, dark)
		end
		if T.room[sd][math.floor(s) % n + 1] < 6 then
			continue
		end
		-- a hut with a window, steps and what they need
		local w0 = if street then 1.7 else 1.9
		K.box(plain, e + 2, e + 4.4, w0, w0 + 1.7, 0.35, 2.7, if q % 3 == 0 then orange else C("#d8d9d6"), nil, "b")
		K.box(plain, e + 1.85, e + 4.55, w0 - 0.35, w0 + 1.85, 2.7, 2.82, C("#4a4f55"))
		K.face(plain, e + 2.25, e + 3.5, w0 - 0.012, 1.35, 2.25, { 0.02, 0.03, 0.04 })
		K.side(plain, e + 1.988, w0 + 0.3, w0 + 1.4, 1.35, 2.25, { 0.02, 0.03, 0.04 })
		K.box(plain, e + 0.9, e + 2, w0 + 0.3, w0 + 1.4, 0, 0.2, light, nil, "b")
		K.quad(
			sign,
			{ e + 3.65, w0 - 0.014, 1.5 },
			{ e + 4.25, w0 - 0.014, 1.5 },
			{ e + 3.65, w0 - 0.014, 2.1 },
			{ e + 4.25, w0 - 0.014, 2.1 },
			white,
			cell(32 + p.q % 22, K.sg < 0),
			{ 0, -1, 0 }
		)
		for w = 0, 2 do
			K.rod(plain, { e + 4.8 + w * 0.32, w0 + 0.1, 0 }, { e + 4.8 + w * 0.32, w0 + 0.1, 0.62 }, 0.1, 7, C("#b5131a"))
			K.rod(plain, { e + 4.8 + w * 0.32, w0 + 0.1, 0.62 }, { e + 4.8 + w * 0.32, w0 + 0.1, 0.74 }, 0.035, 5, dark)
		end
		K.rod(plain, { e + 5.9, w0 + 0.3, 0 }, { e + 6.1, w0, 1.5 }, 0.018, 4, C("#b08a4a"))
		K.box(plain, e + 5.95, e + 6.25, w0 - 0.05, w0 + 0.03, 1.42, 1.6, C("#b08a4a"))
		-- marshals
		local look = K.turn(s, true)
		local count = 2 + R.int(3)
		for w = 1, count do
			local at = e - 0.8 + 6 * R.u()
			local x, y, z = K.at(at, if at > e + 1.5 and at < e + 4.8 then w0 - 0.75 else w0 + 0.2, if street then 0.02 else 0)
			People.add(crew, x, y, z, look + 0.7 * R.n(), {
				suit = { ORANGE[1] * dim, ORANGE[2] * dim, ORANGE[3] * dim },
				hat = if R.u() < 0.6 then { 0.7 * dim, 0.7 * dim, 0.68 * dim } else { ORANGE[1] * 0.8, ORANGE[2] * 0.8, 0.02 },
				gloves = { 0.03, 0.03, 0.03 },
				pose = if w == 1 and q % 4 == 0 then "flag" elseif R.u() < 0.4 then "fold" else "stand",
				flag = { 0.02, 0.2, 0.6 },
				seed = q * 11 + w,
			})
		end
		-- a photographer or a television camera on some of them
		if q % 3 == 1 then
			local x, y, z = K.at(e + 8.5, 0.85, 0)
			People.add(crew, x, y, z, look + 0.5, {
				suit = { 0.02, 0.02, 0.022 },
				vest = { 0.02 * dim, 0.16 * dim, 0.42 * dim },
				trousers = { 0.05, 0.055, 0.06 },
				hat = { 0.02, 0.02, 0.02 },
				pose = "camera",
				seed = q,
			})
		elseif q % 3 == 2 and T.room[sd][math.floor(s) % n + 1] > 12 and not street then
			local a, w = e + 12, 5.6
			for _, d in { { 0, 0 }, { 2, 0 }, { 0, 2 }, { 2, 2 } } do
				K.rod(plain, { a + d[1], w + d[2], -0.3 }, { a + d[1], w + d[2], 5.2 }, 0.045, 5, steel)
			end
			for h = 0.4, 4, 1.8 do
				for _, d in { { 0, 0, 2, 0 }, { 0, 2, 2, 2 }, { 0, 0, 0, 2 }, { 2, 0, 2, 2 } } do
					K.rod(plain, { a + d[1], w + d[2], h }, { a + d[3], w + d[4], h + 1.8 }, 0.025, 4, steel)
					K.rod(plain, { a + d[1], w + d[2], h + 1.8 }, { a + d[3], w + d[4], h + 1.8 }, 0.03, 4, steel)
				end
			end
			K.box(plain, a - 0.1, a + 2.1, w - 0.1, w + 2.1, 4.1, 4.2, C("#6e5a3c"))
			local x, y, z = K.at(a + 1, w + 1.2, 4.2)
			People.add(crew, x, y, z, look, { suit = { 0.03, 0.03, 0.035 }, pose = "camera", seed = q * 3 })
			K.box(plain, a - 0.05, a + 2.05, w - 0.06, w - 0.02, 4.4, 5.2, C("#24272b"))
		end
	end
	flush(1e9)
	-- braking boards
	for _, z in T.zones do
		if z.heavy > 0.45 then
			-- on the outside, where the driver looks for them
			local sd = if z.side == 1 then 2 else 1
			if inPit(sd, z.turn - 150) then
				sd = 3 - sd
			end
			flush(z.turn)
			local K = kits[sd]
			for i, d in { 50, 100, 150, 200 } do
				if d < z.brake + 75 then
					stake(K, z.turn - d, if street then 0.75 else -0.75, 0.9, 0.72, if street then 1.75 else 0.75, 53 + i)
				end
			end
		end
	end
	flush(-1e9)
end

--- The floating corner numbers of the circuit view stay outside the circuit's own folder; Track.signs makes them.

-- ---- over the road ----------------------------------------------------------------------------------------------------------
--- A lattice beam between two points, square, with braces: for the gantry and the footbridge.
local function truss(m, ax, ay, az, bx, by, bz, size, color, bays)
	local dx, dz = bx - ax, bz - az
	local l = math.sqrt(dx * dx + dz * dz)
	local ox, oz = -dz / l * size / 2, dx / l * size / 2
	local h = size / 2
	local function p(t, a, b)
		return ax + dx * t + ox * a, ay + (by - ay) * t + h * b, az + dz * t + oz * a
	end
	local function rod(t0, a0, b0, t1, a1, b1, r)
		local x, y, z = p(t0, a0, b0)
		local x2, y2, z2 = p(t1, a1, b1)
		m:rod(x, y, z, x2, y2, z2, r, r, 5, color)
	end
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		rod(0, c[1], c[2], 1, c[1], c[2], 0.045)
	end
	for i = 0, bays - 1 do
		local a, b, d = i / bays, (i + 0.5) / bays, (i + 1) / bays
		for _, s in { -1, 1 } do
			rod(a, s, -1, b, s, 1, 0.022)
			rod(b, s, 1, d, s, -1, 0.022)
			rod(a, -1, s, d, 1, s, 0.022)
		end
		rod(a, -1, 1, a, 1, 1, 0.022)
	end
end

function Stands.gantry(T, STUD)
	local P = T.path
	local dim, C = colors(T)
	local plain, name = Mesher.new(), Mesher.new()
	local steel = C("#8d9399")
	local s = 0.6
	local w = {}
	for sd = 1, 2 do
		w[sd] = P.hw[1] + T.road.ext[sd][1] + 0.9
	end
	local ax, ay, az = T.on(s, w[1], 0)
	local bx, by, bz = T.on(s, -w[2], 0)
	local top = math.max(ay, by) + 7.1
	truss(plain, ax, top, az, bx, top, bz, 1.1, steel, 16)
	for q, p in { { ax, ay, az }, { bx, by, bz } } do
		for _, d in { -0.45, 0.45 } do
			for _, e in { -0.45, 0.45 } do
				plain:rod(p[1] + d, p[2] - 0.3, p[3] + e, p[1] + d, top + 0.55, p[3] + e, 0.05, 0.05, 5, steel)
			end
		end
		for h = 0, 5 do
			local y = p[2] + h * 1.15
			plain:rod(p[1] - 0.45, y, p[3] - 0.45, p[1] + 0.45, y + 1.15, p[3] - 0.45, 0.022, 0.022, 4, steel)
			plain:rod(p[1] + 0.45, y, p[3] + 0.45, p[1] - 0.45, y + 1.15, p[3] + 0.45, 0.022, 0.022, 4, steel)
			plain:rod(p[1] - 0.45, y, p[3] + 0.45, p[1] - 0.45, y + 1.15, p[3] - 0.45, 0.022, 0.022, 4, steel)
			plain:rod(p[1] + 0.45, y, p[3] - 0.45, p[1] + 0.45, y + 1.15, p[3] + 0.45, 0.022, 0.022, 4, steel)
		end
	end
	-- the name of the circuit on both faces, above the road
	local v = Skins.names.rows[T.file.id]
	local fx, fz = -select(5, T.frame(0)), select(4, T.frame(0))
	for _, o in { -1, 1 } do
		local wide = 5.6
		local e = s + o * 0.62
		local a = { T.on(e, o * -wide, 0) }
		local b = { T.on(e, o * wide, 0) }
		-- a is on the left of whoever reads it
		a, b = b, a
		local ids = {}
		for q, c in { { a, 0, 0 }, { b, 1, 0 }, { a, 0, 1 }, { b, 1, 1 } } do
			ids[q] = name:v(
				c[1][1],
				top - 0.5 + 0.98 * c[3],
				c[1][3],
				fx * o,
				0,
				fz * o,
				dim,
				dim,
				dim,
				if o < 0 then 1 - c[2] else 1 - c[2],
				if v then v[2] + (v[1] - v[2]) * c[3] else 0
			)
		end
		name:quad(ids[1], ids[2], ids[3], ids[4], true)
	end
	T:put(plain, "Gantry", { shadow = true })
	T:put(name, "GantryName", { skin = "names", double = true })
	return top
end

--- A footbridge with a covered walk, over the longest straight away from the start.
function Stands.bridge(T, R)
	local P, n = T.path, T.path.n
	if T.look.theme == "street" and T.file.id ~= "miami" and T.file.id ~= "yas-marina" then
		return
	end
	local best, at = 0, nil
	local run = 0
	for s = 260, n - 330 do
		if math.abs(P.k[s + 1]) < 0.0022 and T.room[1][s + 1] > 12 and T.room[2][s + 1] > 12 then
			run += 1
			if run > best then
				best, at = run, s - run // 2
			end
		else
			run = 0
		end
	end
	if not at or best < 90 then
		return
	end
	local dim, C = colors(T)
	local plain, board = Mesher.new(), Mesher.new()
	local steel, pale = C("#5d646b"), C("#c9ccce")
	local wl, wr = P.hw[at + 1] + T.road.ext[1][at + 1] + 4, P.hw[at + 1] + T.road.ext[2][at + 1] + 4
	local _, ay = T.on(at, wl, 0)
	local _, by = T.on(at, -wr, 0)
	local top = math.max(ay, by, P.cy[at + 1]) + 7.4
	for _, o in { -1.35, 1.35 } do
		local a, b = { T.on(at + o, wl, 0) }, { T.on(at + o, -wr, 0) }
		truss(plain, a[1], top + 0.6, a[3], b[1], top + 0.6, b[3], 1.5, steel, 20)
	end
	local K1, K2 = Base.kit(T, 1), Base.kit(T, 2)
	local ids = {}
	for _, h in { -0.2, 2.6 } do
		for _, o in { -1.6, 1.6 } do
			for _, l in { wl + 1, -wr - 1 } do
				local x, _, z = T.on(at + o, l, 0)
				table.insert(ids, { x, top + h, z })
			end
		end
	end
	local function slabs(a, b, c, d, color)
		for _, up in { 1, -1 } do
			local q = {}
			for i, p in { a, b, c, d } do
				q[i] = plain:v(p[1], p[2], p[3], 0, up, 0, color[1], color[2], color[3])
			end
			plain:quad(q[1], q[2], q[3], q[4], up > 0)
		end
	end
	slabs(ids[1], ids[2], ids[3], ids[4], steel)
	slabs(ids[5], ids[6], ids[7], ids[8], pale)
	-- boards that both directions read
	for _, o in { -1, 1 } do
		local e = at + o * 2.12
		for q = -1, 1 do
			local m0, m1 = q * 8.4 - 4, q * 8.4 + 4
			if m1 > wl or m0 < -wr then
				continue
			end
			local a, b = { T.on(e, m0, 0) }, { T.on(e, m1, 0) }
			local v = ((q + 3) * 3 + o) % 8 / 8
			local i = {}
			for w, c in { { a, 0, 0 }, { b, 1, 0 }, { a, 0, 1 }, { b, 1, 1 } } do
				local u = if o < 0 then 1 - c[2] else c[2]
				i[w] = board:v(c[1][1], top + 0.1 + c[3], c[1][3], 0, 0, 1, dim, dim, dim, u, v + 0.121 - 0.117 * c[3])
			end
			board:quad(i[1], i[2], i[3], i[4])
		end
	end
	for sd, K in { K1, K2 } do
		-- towers with stairs
		for _, e in { at - 1.5, at + 1.5 } do
			for _, w in { 2.6, 5.4 } do
				local x, y, z = K.at(e, w, -0.4)
				plain:rod(x, y, z, x, top + 2.6, z, 0.11, 0.11, 6, steel)
			end
		end
		for i = 0, 17 do
			local h = (top - P.cy[at + 1]) * (i + 1) / 18
			K.box(plain, at + 1.9 + i * 0.32, at + 2.25 + i * 0.32, 3.2, 5, (top - P.cy[at + 1]) - h, (top - P.cy[at + 1]) - h + 0.07, pale)
		end
		for _, w in { 3.2, 5 } do
			K.rod(plain, { at + 1.9, w, top - P.cy[at + 1] + 0.9 }, { at + 7.8, w, 1 }, 0.03, 4, pale)
			K.rod(plain, { at + 1.9, w, top - P.cy[at + 1] - 0.3 }, { at + 7.8, w, -0.1 }, 0.06, 4, steel)
		end
		local x, _, z = K.at(at, 6, 0)
		Stands.take(T, x, z, 9)
	end
	T:put(plain, "Bridge", { shadow = true })
	T:put(board, "BridgeBoards", { skin = "boards", double = true })
end

return Stands
