--!native
--!optimize 2
-- What stops a car: steel barriers or concrete blocks, belts of tyres or foam blocks where cars arrive fast, debris fences with posts, cables
-- and woven wire, and the printed boards. The front face stands where the driving model has its wall (the edge of the road plus road.ext).
local Client = script.Parent.Parent
local Mesher = require(Client.Mesher)
local Base = require(script.Parent.Base)
local Skins = require(script.Parent.Skins)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EMath = require(ReplicatedStorage:WaitForChild("Aero").engine.Math)
local lerp, noise = EMath.lerp, Base.noise
local M = Enum.Material

local Walls = {}

-- height, distance behind the front face, and how the light falls: outwards (towards the road) and up
local RAIL = {}
for b = 0, 2 do
	local y = 0.06 + b * 0.32
	for _, q in
		{
			{ 0.0, 0.05, 0.6, -0.8 },
			{ 0.07, 0.0, 1, -0.3 },
			{ 0.155, 0.045, 1, 0 },
			{ 0.24, 0.0, 1, 0.3 },
			{ 0.31, 0.05, 0.6, 0.8 },
		}
	do
		table.insert(RAIL, { y + q[1], q[2], q[3], q[4], 1 - (b + q[1] / 0.32) / 3 })
	end
end
local BLOCK = {
	{ 0, 0, 1, 0, 1 },
	{ 0.98, 0.03, 1, 0.05, 0.06 },
	{ 1.02, 0.07, 0.6, 0.8, 0.03 },
	{ 1.02, 0.36, 0, 1, 0.12 },
	{ 1.02, 0.36, -1, 0, 0.05 },
	{ 0, 0.42, -1, 0, 1 },
}
Walls.TOP = { rail = 1.02, block = 1.02 }

--- Plans the barriers: how far the hard barrier stands back behind a belt, and where fences stand. T.belt[side][row], T.fence[side][row].
function Walls.plan(T)
	local P, n, rows = T.path, T.path.n, T.rows
	local street = T.look.theme == "street"
	T.belt, T.fence = { {}, {} }, { {}, {} }
	for sd = 1, 2 do
		local want = table.create(n, 0)
		for _, z in T.zones do
			-- outside of the corner, where a car that does not turn arrives
			if z.brake > 38 and (if z.side == 1 then 2 else 1) == sd then
				for m = math.floor(z.turn - 6), math.floor(z.apex + math.min(70, z.r * 0.9 + 18)) do
					want[m % n + 1] = 1
				end
			end
		end
		local bend = table.create(n, 0)
		for i = 1, n do
			local m = 0
			for d = -40, 40, 8 do
				m = math.max(m, math.abs(P.k[(i + d - 1) % n + 1]))
			end
			bend[i] = if street or m > 0.006 or math.min(i, n - i) < 330 then 1 else 0
		end
		for r = 1, #rows do
			T.belt[sd][r] = want[rows[r]]
			T.fence[sd][r] = bend[rows[r]] == 1
		end
		T.belt[sd][#rows] = T.belt[sd][1]
	end
end

--- The line of the hard barrier at s metres: metres from the middle of the road, with sign.
function Walls.line(T, sd, s, back)
	local r = T.rowOf[(s % T.path.n) // 1 + 1]
	local t = (s % T.path.n - T.S[r]) / (T.S[r + 1] - T.S[r])
	local F, rows, E = T.F, T.rows, T.road.ext[sd]
	local a = F.hw[r] + E[rows[r]] + T.belt[sd][r] * 0.95
	local b = F.hw[r + 1] + E[rows[r + 1]] + T.belt[sd][r + 1] * 0.95
	return (if sd == 1 then 1 else -1) * (lerp(a, b, t) + (back or 0))
end

function Walls.build(T, R)
	local F, S, rows, cuts = T.F, T.S, T.rows, T.cuts
	local n, road, look = T.path.n, T.road, T.look
	local street, night = look.theme == "street", look.night
	local dim = (if night then 0.92 else 1) * (1 - 0.15 * T.wet)
	local prof = if street then BLOCK else RAIL
	local skin = if street then "wall" else "armco"
	local along = Skins[skin].along
	local plate = Base.hue("armco", "#8f9499", dim)
	local STEEL, CABLE = { 0.14 * dim, 0.145 * dim, 0.15 * dim }, { 0.24 * dim, 0.25 * dim, 0.26 * dim }
	local FH = if street then 3.5 else 3.1
	local white, blue = Base.hue("belt", "#d9d8d4", dim), Base.hue("belt", "#2a5f9e", dim)
	local own = {}
	for q, hex in T.place.kerb do
		own[q] = Base.hue("belt", hex, dim)
	end

	for c = 1, #cuts - 1 do
		local wall, posts, wire, belt, tyre, board, name = Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new()
		for sd = 1, 2 do
			local sg = if sd == 1 then 1 else -1
			local E = road.ext[sd]
			local BT, FE = T.belt[sd], T.fence[sd]
			--- Pulls a profile along the barrier. at(r): metres behind the front line, or nil for none.
			local function pull(m, shape, at, u, tone, v, blocks)
				local prev
				for r = cuts[c], cuts[c + 1] do
					local d = at(r)
					if not d then
						prev = nil
						continue
					end
					local function line(from)
						local ids = {}
						local lx, lz = F.lx[r] * sg, F.lz[r] * sg
						local t1, t2, t3 = tone(from)
						for q, p in shape do
							local x, y, z = T.rowAt(r, sg * (F.hw[r] + E[rows[r]] + d + p[2]), p[1] - 0.02)
							ids[q] = m:v(x, y, z, -lx * p[3], p[4], -lz * p[3], t1, t2, t3, S[r] / u, if v then v(p) else p[5])
						end
						return ids
					end
					-- blocks keep one colour from end to end
					local ids = line(if blocks and prev then r - 1 else r)
					if prev then
						-- pairs of points; a steel barrier has open gaps between its beams
						for q = 1, #shape - 1 do
							if shape[q + 1][1] ~= shape[q][1] or shape[q + 1][2] ~= shape[q][2] then
								m:quad(prev[q], prev[q + 1], ids[q], ids[q + 1], sg > 0)
							end
						end
					end
					prev = if blocks then line(r) else ids
				end
			end
			local function hard(r)
				return BT[r] * 0.95
			end
			pull(wall, prof, hard, along, function(r)
				local k = dim * (0.86 + 0.18 * noise(S[r] * 0.02, sd * 9)) * (if street then 0.98 else 1)
				-- blocks and beams are replaced one at a time: some are new and pale, some stained; where cars run wide they are black
				local v = math.sin((S[r] // 6) * 91.7 + sd * 13.3) * 43758.5
				v -= math.floor(v)
				k *= if v > 0.86 then 1.16 elseif v < 0.16 then 0.8 else 0.95 + 0.1 * v
				local hit = if T.over then T.over[sd][rows[r]] else 0
				k *= 1 - (if street then 0.34 else 0.14) * hit
				local rust = if v < 0.08 and not street then 0.12 else 0
				return k * (1 + rust), k * (1 - 0.3 * rust), k * (1 - rust)
			end, nil, street)
			if not street then
				-- the back of the steel barrier, and its posts every two metres
				pull(wall, { { 1.0, 0.055, -1, 0, 0.1 }, { 0.06, 0.055, -1, 0, 0.9 } }, hard, along, function()
					return plate[1] * 0.6, plate[2] * 0.6, plate[3] * 0.6
				end)
				for s = math.ceil(S[cuts[c]] / 2) * 2, S[cuts[c + 1]] - 0.5, 2 do
					local l = Walls.line(T, sd, s, 0.11)
					local x, y, z = T.on(s, l, 0)
					local _, _, _, lx, lz = T.frame(s)
					wall:box(x, y + 0.5, z, 0.12, 1.04, 0.07, { plate[1] * 0.8, plate[2] * 0.8, plate[3] * 0.8 }, math.atan2(-lz, lx), nil, 1.4)
				end
			end

			-- tyres behind a belt in the park, foam blocks in the city; both take the first hit
			local lean = if street then 1.06 else 1.08
			local FRONT = { { 0, 0, 1, 0, 1 }, { lean, 0, 1, 0.1, 0.02 } }
			do
				local function on(r)
					return if BT[r] > 0 then 0 else nil
				end
				pull(belt, FRONT, on, 4, function(r)
					local v
					if street then
						v = if (S[r] // 12) % 2 == 0 then white else blue
					else
						v = own[(S[r] // 8) % #own + 1]
					end
					local k = 0.88 + 0.16 * noise(S[r] * 0.07, 3)
					return v[1] * k, v[2] * k, v[3] * k
				end, nil, true)
				local flatTop = { { lean, 0, 0, 1, 0 }, { lean, 0.95, 0, 1, 0.95 / 1.3 } }
				if street then
					pull(belt, flatTop, on, 4, function()
						return white[1] * 0.9, white[2] * 0.9, white[3] * 0.9
					end, function(p)
						return 0.3 + p[2] * 0.2
					end)
				else
					pull(tyre, flatTop, on, 1.3, function()
						return 1, 1, 1
					end)
				end
			end

			-- debris fence: posts bent towards the road at the top, four cables, woven wire
			local top, bend, out = FH, 0.55, 0.42
			local fenceBack = if street then 0.2 else 0.36
			local function fenced(r)
				return if FE[r] then BT[r] * 0.95 + fenceBack else nil
			end
			local NET = {
				{ 0.98, 0, 1, 0, 0.98 },
				{ top - bend, 0, 1, 0, top - bend },
				{ top, -out, 0.8, -0.6, top + 0.15 },
			}
			pull(wire, NET, fenced, Skins.wire.along, function()
				return 0.8 * dim, 0.8 * dim, 0.8 * dim
			end, function(p)
				return -p[5] / Skins.wire.up
			end)
			for q = 1, 4 do
				local h = 0.98 + (top - bend - 0.98) * q / 4
				pull(posts, { { h, -0.03, 1, 0.4, 0 }, { h + 0.022, -0.03, 1, 0.4, 0 } }, fenced, 4, function()
					return CABLE[1], CABLE[2], CABLE[3]
				end)
			end
			pull(posts, { { top - 0.02, -out - 0.01, 1, 0.4, 0 }, { top + 0.02, -out - 0.01, 1, 0.4, 0 } }, fenced, 4, function()
				return STEEL[1], STEEL[2], STEEL[3]
			end)
			for s = math.ceil(S[cuts[c]] / 4) * 4, S[cuts[c + 1]] - 1, 4 do
				local r = T.rowOf[(s % n) // 1 + 1]
				if FE[r] then
					local l = Walls.line(T, sd, s, fenceBack + 0.04)
					local x, y, z = T.on(s, l, 0)
					local _, _, _, lx, lz = T.frame(s)
					local turn = math.atan2(-lz, lx)
					local h0 = if street then 0.95 else 0
					posts:box(x, y + (h0 + top - bend) / 2, z, 0.09, top - bend - h0, 0.06, STEEL, turn)
					posts:rod(x, y + top - bend, z, x - lx * sg * out, y + top, z - lz * sg * out, 0.04, 0.035, 4, STEEL)
				end
			end

			-- gates for the marshals, and small plates on the fence
			do
				local s = S[cuts[c]] + 14 + 30 * R.u()
				while s < S[cuts[c + 1]] - 6 do
					local r = T.rowOf[(s % n) // 1 + 1]
					if FE[r] and BT[r] == 0 then
						local _, _, _, lx, lz = T.frame(s)
						local turn = math.atan2(-lz, lx)
						local function bar(ds, h, long, high, thick, color, off)
							local x, y, z = T.on(s + ds, Walls.line(T, sd, s + ds, fenceBack - (off or 0.03)), h)
							posts:box(x, y, z, thick, high, long, color, turn)
						end
						local kind = R.u()
						if kind < 0.3 then
							-- a gate: a frame with a cross bar, hinges and a lock, painted
							local tint = if R.u() < 0.5 then { 0.5 * dim, 0.09 * dim, 0.03 * dim } else STEEL
							for q = -1, 1, 2 do
								bar(q * 0.62, 1.85, 0.05, 1.75, 0.05, tint)
							end
							for q = 0, 2 do
								bar(0, 1.0 + 0.86 * q, 1.24, 0.05, 0.05, tint)
							end
							bar(0.55, 1.75, 0.09, 0.16, 0.08, { 0.02, 0.02, 0.02 })
						elseif kind < 0.75 then
							-- a plate: white with a coloured head, or plain yellow
							local h, w = 1.45 + 0.7 * R.u(), 0.3 + 0.3 * R.u()
							local face = if R.u() < 0.6 then { 0.62 * dim, 0.62 * dim, 0.6 * dim } else { 0.6 * dim, 0.36 * dim, 0.02 * dim }
							bar(0, h, w, w * 0.8, 0.012, face, 0.05)
							bar(0, h + w * 0.29, w, w * 0.22, 0.014, { 0.4 * dim, 0.02 * dim, 0.02 * dim }, 0.052)
							for q = 0, 1 do
								bar(0, h - 0.02 - w * 0.17 * q, w * 0.72, w * 0.05, 0.014, { 0.03, 0.03, 0.03 }, 0.052)
							end
						else
							-- a torn stretch, closed with a second piece of mesh and two flat irons
							for q = -1, 1, 2 do
								bar(q * 0.9, 1.75, 0.06, 1.45, 0.012, CABLE)
							end
							local ids = {}
							for q = 0, 3 do
								local ds, h = if q < 2 then -0.95 else 0.95, if q % 2 == 0 then 1.02 else 2.45
								local x, y, z = T.on(s + ds, Walls.line(T, sd, s + ds, fenceBack - 0.04), h)
								ids[q + 1] = wire:v(x, y, z, -lx * sg, 0, -lz * sg, dim, dim, dim, ds / 0.6 + 0.4, -h / 0.6 + 0.3)
							end
							wire:quad(ids[1], ids[2], ids[3], ids[4], sg > 0)
						end
					end
					s += 26 + 60 * R.u()
				end
			end

			-- printed boards: a strip of cloth on the front of the barrier, in groups
			local s = math.ceil(S[cuts[c]] / 8) * 8
			while s + 8 <= S[cuts[c + 1]] do
				local v = math.sin((s // 48) * 12.99 + sd * 4.1) * 43758.5
				v -= math.floor(v)
				local kind = math.floor(math.sin((s // 48) * 7.77 + sd * 2.3) * 9999.7) % 9
				local r = T.rowOf[s + 1]
				if v > 0.42 and BT[r] == 0 and BT[T.rowOf[math.min(n - 1, s + 8) + 1]] == 0 then
					local m = if kind == 8 then name else board
					local prev
					for q = 0, 4 do
						local e = s + q * 2 + (if q == 0 then 0.04 elseif q == 4 then -0.04 else 0)
						local l = Walls.line(T, sd, e, -0.02)
						local _, _, _, lx, lz = T.frame(e)
						-- the picture reads from left to right as seen from the road
						local u = if sg > 0 then q / 4 else 1 - q / 4
						local v0, v1 = kind / 8 + 0.002, (kind + 1) / 8 - 0.002
						if kind == 8 then
							local w = Skins.names.rows[T.file.id]
							v0, v1 = w[1], w[2]
						end
						local ids = {}
						for w = 0, 1 do
							local x, y, z = T.on(e, l, if w == 0 then 0.1 else 0.93)
							ids[w + 1] = m:v(x, y, z, -lx * sg, 0, -lz * sg, dim, dim, dim, u, if w == 0 then v1 else v0)
						end
						if prev then
							m:quad(prev[1], prev[2], ids[1], ids[2], sg > 0)
						end
						prev = ids
					end
				end
				s += 8
			end
		end
		T:put(wall, "Barrier", { material = if street then M.Concrete else M.Metal, skin = skin, shadow = true, double = true })
		T:put(posts, "Posts", { double = true, shadow = true })
		T:put(wire, "Wire", { skin = "wire", transparency = 0.02, double = true })
		T:put(belt, "Belt", { skin = "belt", shadow = true, double = true })
		T:put(tyre, "Tyres", { skin = "tyres", double = true })
		T:put(board, "Boards", { skin = "boards", double = true })
		T:put(name, "Boards", { skin = "names", double = true })
	end
end

return Walls
