--!native
--!optimize 2
-- The pit complex on the side where the circuit really has it: pit wall stands, the lane with its boxes, eleven garages with the names of
-- the teams in plain letters, race control, and the crews. Its size is an impression; the driving model does not enter it.
local Client = script.Parent.Parent
local Mesher = require(Client.Mesher)
local Base = require(script.Parent.Base)
local People = require(script.Parent.People)
local Road = require(script.Parent.Road)
local Skins = require(script.Parent.Skins)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local EMath = require(Shared.engine.Math)
local Teams = require(Shared.data.Teams)
local clamp, smooth, noise = math.clamp, EMath.smooth, Base.noise
local M = Enum.Material

local Pits = {}
local ORDER = {
	"ferrari",
	"mercedes",
	"mclaren",
	"redbull",
	"aston",
	"alpine",
	"williams",
	"haas",
	"racingbulls",
	"audi",
	"cadillac",
}

--- Chooses the stretch: beside the start line, straight, with room behind the barrier. Fills T.pit = { side, s0, s1, size } or nil.
function Pits.plan(T)
	local P, n = T.path, T.path.n
	local sd = if T.place.pit == "L" then 1 else 2
	local room = T.room[sd]
	local function good(s)
		return math.abs(P.k[s % n + 1]) < 0.0045 and room[s % n + 1] >= 31
	end
	local best, from = nil, nil
	for s = -330, 130 do
		if good(s) then
			from = from or s
		end
		if from and (not good(s) or s == 130) then
			local a, b = from, s
			local long = b - a
			if long > 70 and (not best or long > best[2] - best[1]) then
				best = { a, b }
			end
			from = nil
		end
	end
	if not best then
		return
	end
	local long = best[2] - best[1] - 8
	local size = clamp(math.floor(long / 12), 7, 13)
	local total = size * 12
	-- as near to the line as the room allows, most of it before the line
	local s1 = clamp(math.floor(total * 0.3), best[1] + 4 + total, best[2] - 4)
	T.pit = { side = sd, s0 = s1 - total, s1 = s1, size = size }
end

function Pits.build(T, R)
	local pit = T.pit
	if not pit then
		return
	end
	local K = Base.kit(T, pit.side)
	local sg, W, a0, b0 = K.sg, pit.size, pit.s0, pit.s1
	local night, wet = T.look.night, T.wet
	local dim = (if night then 0.9 else 1) * (1 - 0.2 * wet)
	local function C(hex, k)
		local c = Mesher.linear(hex)
		k = (k or 1) * dim
		return { c[1] * k, c[2] * k, c[3] * k }
	end
	local tar, slab, paint, plain, glass, inside, name, lamp, crew =
		Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new(), Mesher.new()
	local base = T.place.tar / Skins.asphalt.mean[1] * dim * (1 - 0.35 * wet)
	local pale = Base.hue("slab", "#a5a39e", dim)
	local wallTone = Base.hue("slab", "#d3d2ce", dim)
	local WHITE, YELLOW, RED = Base.hue("kerb", "#dcdbd7", dim), Base.hue("kerb", "#d9ac1e", dim), Base.hue("kerb", "#b5131a", dim)
	local DARK, STEEL, LIGHT = C("#1b1d20"), C("#6a7076"), C("#c9cbcd")
	local FRONT, DEEP, UP = 14, 26, 0.03 -- the garage doors, the back of the building, how high the lane lies

	-- ---- the lane: fast lane beside the wall, working lane before the garages; it narrows to nothing beyond the building
	local tail = 70
	local function share(s)
		local room = T.room[pit.side][math.floor(s) % T.path.n + 1]
		local e = if s < a0 then smooth(a0 - tail, a0 - 6, s) elseif s > b0 then smooth(b0 + tail, b0 + 6, s) else 1
		return math.min(e, clamp((room - 2) / 14, 0, 1))
	end
	local pa
	for s = a0 - tail, b0 + tail, 4 do
		local k = share(s)
		local ids = {}
		for q = 0, 4 do
			local w = 0.5 + (FRONT - 0.5) * k * q / 4
			local x, y, z = K.at(s, w, UP)
			local v = base * (0.9 + 0.2 * noise(x * 0.12, z * 0.12)) * (if q == 1 or q == 3 then 0.86 else 1)
			ids[q + 1] = tar:v(x, y, z, 0, 1, 0, v, v, v, x / 1.5, z / 1.5)
		end
		if pa then
			for q = 1, 4 do
				tar:quad(pa[q], pa[q + 1], ids[q], ids[q + 1], sg > 0)
			end
		end
		pa = ids
	end
	for s = a0, b0 - 4, 4 do
		-- the concrete strip where the cars stop, and lines on both sides of the fast lane
		K.floor(slab, s, s + 4, 8.6, 12.4, UP + 0.012, pale, { 0, 0, 1, 0.95 })
		for _, w in { 1.3, 7.4 } do
			K.floor(paint, s, s + 4, w, w + 0.14, UP + 0.012, WHITE, { 0, 0.4, 2, 0.5 })
		end
		K.floor(paint, s, s + 4, FRONT - 0.35, FRONT - 0.1, UP + 0.014, RED, { 0, 0.4, 2, 0.6 })
	end

	-- ---- the building
	local count = 12
	for q = 0, count - 1 do
		local s0, s1 = a0 + q * W, a0 + (q + 1) * W
		local mid = (s0 + s1) / 2
		local control = q == count - 1
		local team = if control then nil else Teams.TEAMS[ORDER[q + 1]]
		local own = if team then C(team.body) else C("#0f3d78")
		local second = if team then C(team.accent) else C("#d8dadc")
		local bays = 2
		local bw = W / bays
		for b = 0, bays - 1 do
			local e0, e1 = s0 + b * bw, s0 + (b + 1) * bw
			local d0, d1 = e0 + 0.35, e1 - 0.35
			-- door posts and the beam above, then the room behind
			K.box(slab, e0, d0, FRONT, FRONT + 0.4, 0, 3.6, wallTone, 4, "bk")
			K.box(slab, d1, e1, FRONT, FRONT + 0.4, 0, 3.6, wallTone, 4, "bk")
			K.floor(slab, d0, d1, FRONT, FRONT + 6, UP + 0.02, { 0.62, 0.62, 0.62 }, { 0, 0, bw / 4, 1.5 })
			K.face(inside, d0, d1, FRONT + 6, 0.02, 3.55, { dim, dim, dim }, { 0, 0, 1, 1 })
			local side = { 0.55 * dim, 0.56 * dim, 0.58 * dim }
			K.side(plain, d0, FRONT, FRONT + 6, 0, 3.6, side, nil, true)
			K.side(plain, d1, FRONT, FRONT + 6, 0, 3.6, side)
			K.floor(plain, d0, d1, FRONT, FRONT + 6, 3.55, DARK, nil, true)
			for w = 1, 3 do
				K.floor(lamp, d0 + 0.5, d1 - 0.5, FRONT + w * 1.6, FRONT + w * 1.6 + 0.16, 3.5, { 0.95, 0.97, 1 }, nil, true)
			end
			-- the rolled-up door and the banner
			K.box(plain, d0, d1, FRONT + 0.05, FRONT + 0.35, 3.3, 3.62, STEEL, nil, "k")
			local row = q
			K.face(name, e0 + 0.03, e1 - 0.03, FRONT - 0.06, 3.66, 4.42, { dim, dim, dim }, { 0, (row * 64 + 1) / 768, 1, (row * 64 + 63) / 768 })
		end
		K.box(slab, s0, s1, FRONT, FRONT + 0.4, 3.6, 4.5, wallTone, 4, "k")
		-- gallery: a balcony with a rail, a glass front, the roof
		K.box(slab, s0, s1, FRONT - 1.7, FRONT + 0.4, 4.5, 4.72, wallTone, 4)
		for w = 0, 3 do
			local e = s0 + w * W / 4
			K.rod(plain, { e, FRONT - 1.62, 4.72 }, { e, FRONT - 1.62, 5.75 }, 0.025, 4, LIGHT)
		end
		for _, h in { 5.05, 5.4, 5.75 } do
			K.rod(plain, { s0, FRONT - 1.62, h }, { s1, FRONT - 1.62, h }, if h > 5.7 then 0.03 else 0.012, 4, LIGHT)
		end
		K.face(glass, s0, s1, FRONT + 0.35, 4.72, 7.92, { dim, dim, dim }, { q * W / 24, 0, (q + 1) * W / 24, 0.125 })
		if control then
			K.face(glass, s0, s1, FRONT - 0.4, 8, 11.2, { dim, dim, dim }, { 0, 0.125, W / 24, 0.25 })
			K.side(glass, s0, FRONT - 0.4, FRONT + 8, 8, 11.2, { dim, dim, dim }, { 0, 0.25, 0.7, 0.5 })
			K.side(glass, s1, FRONT - 0.4, FRONT + 8, 8, 11.2, { dim, dim, dim }, { 0, 0.25, 0.7, 0.5 }, true)
			K.face(slab, s0, s1, FRONT + 8, 8, 11.2, wallTone, { 0, 0, W / 4, 0.8 }, true)
			K.box(slab, s0 - 0.6, s1 + 0.6, FRONT - 1.6, FRONT + 8.6, 11.2, 11.5, wallTone, 4)
		end
		K.box(slab, s0, s1, FRONT - 2.3, DEEP, 7.92, 8.25, wallTone, 4)
		K.face(slab, s0, s1, DEEP, 0, 7.92, wallTone, { 0, 0, W / 4, 2 }, true)
		-- what stands on a roof
		for w = 1, 2 do
			local e = s0 + W * (0.2 + 0.6 * R.u())
			K.box(plain, e, e + 1.6, FRONT + 5 + 5 * R.u(), FRONT + 11, 8.25, 9.2 + 0.5 * R.u(), STEEL, nil, "b")
		end
		K.rod(plain, { s0, FRONT - 1.9, 8.2 }, { s0, FRONT - 1.9, 11.4 }, 0.035, 5, LIGHT)
		do -- a flag in the team's colours
			local z = s0
			K.quad(
				plain,
				{ z, FRONT - 1.9, 10.2 },
				{ z + 1.7, FRONT - 1.75, 10.1 },
				{ z, FRONT - 1.9, 11.3 },
				{ z + 1.7, FRONT - 1.75, 11.25 },
				own,
				nil,
				{ 0, -1, 0 }
			)
			K.quad(
				plain,
				{ z, FRONT - 1.9, 10.2 },
				{ z + 1.7, FRONT - 1.75, 10.1 },
				{ z, FRONT - 1.9, 11.3 },
				{ z + 1.7, FRONT - 1.75, 11.25 },
				own,
				nil,
				{ 0, 1, 0 }
			)
		end
		if control then
			-- lattice mast with dishes
			for w = 0, 1 do
				for e = 0, 1 do
					K.rod(plain, { mid + w * 0.6, FRONT + 3 + e * 0.6, 11.5 }, { mid + 0.3, FRONT + 3.3, 21 }, 0.04, 4, STEEL)
				end
			end
			for h = 12, 19, 1.4 do
				K.rod(plain, { mid + 0.05, FRONT + 3.05, h }, { mid + 0.5, FRONT + 3.5, h + 0.7 }, 0.02, 3, STEEL)
				K.rod(plain, { mid + 0.5, FRONT + 3.05, h + 0.7 }, { mid + 0.05, FRONT + 3.5, h + 1.4 }, 0.02, 3, STEEL)
			end
			continue
		end

		-- ---- the box of this team: lines, booms with air hoses, tyres, jacks and people
		for _, e in { mid - 2.9, mid + 2.9 } do
			K.floor(paint, e - 0.07, e + 0.07, 8.7, 12.3, UP + 0.02, YELLOW, { 0, 0.4, 0.1, 0.9 })
		end
		K.floor(paint, mid - 2.9, mid + 2.9, 10.42, 10.56, UP + 0.02, WHITE, { 0, 0.4, 2, 0.5 })
		for _, e in { mid - 1.8, mid + 1.8 } do
			K.rod(plain, { e, FRONT + 0.2, 3.42 }, { e, 9.2, 3.05 }, 0.05, 5, own)
			K.rod(plain, { e, 9.35, 3.05 }, { e, 9.35, 1.1 }, 0.014, 4, DARK)
			K.box(plain, e - 0.12, e + 0.12, 9.2, 9.55, 2.95, 3.15, own)
			-- a stop light at the end of one boom
			if e > mid then
				K.box(lamp, e - 0.1, e + 0.1, 9.05, 9.2, 2.98, 3.12, { 0.9, 0.06, 0.03 })
			end
		end
		for w = 0, 3 do
			local e = s0 + 0.95 + w * 0.02
			for h = 0, 2 do
				local wa = FRONT - 0.75 - (w % 2) * 0.75
				local ea = e + (w // 2) * 0.75
				K.rod(plain, { ea, wa, 0.06 + h * 0.4 }, { ea, wa, 0.42 + h * 0.4 }, 0.345, 10, { 0.02, 0.02, 0.021 })
				K.rod(plain, { ea, wa, 0.425 + h * 0.4 }, { ea, wa, 0.43 + h * 0.4 }, 0.22, 8, { 0.09, 0.09, 0.1 })
			end
		end
		K.rod(plain, { s1 - 1.4, 11.8, 0.12 }, { s1 - 1.4, 13, 0.3 }, 0.05, 5, second)
		K.rod(plain, { s1 - 1.4, 13, 0.3 }, { s1 - 1.4, 13.5, 1.05 }, 0.025, 4, second)
		K.box(plain, s1 - 2.6, s1 - 1.9, FRONT - 0.7, FRONT - 0.1, 0.05, 1.05, own, nil, "b")

		-- ---- the stand of the engineers at the pit wall
		local p0, p1 = mid - 2.4, mid + 2.4
		K.box(plain, p0, p1, 0.55, 2.25, UP, 0.32, DARK, nil, "b")
		for _, e in { p0 + 0.08, p1 - 0.08 } do
			K.rod(plain, { e, 2.1, 0.3 }, { e, 1.9, 2.55 }, 0.04, 5, STEEL)
			K.rod(plain, { e, 0.75, 0.3 }, { e, 0.7, 2.7 }, 0.04, 5, STEEL)
		end
		K.quad(plain, { p0 - 0.1, 0.35, 2.78 }, { p1 + 0.1, 0.35, 2.78 }, { p0 - 0.1, 2.5, 2.55 }, { p1 + 0.1, 2.5, 2.55 }, own, nil, { 0, 0, 1 })
		K.quad(plain, { p0 - 0.1, 0.35, 2.7 }, { p1 + 0.1, 0.35, 2.7 }, { p0 - 0.1, 2.5, 2.47 }, { p1 + 0.1, 2.5, 2.47 }, DARK, nil, { 0, 0, -1 })
		K.face(plain, p0 - 0.1, p1 + 0.1, 0.35, 2.55, 2.86, own)
		K.face(plain, p0 - 0.1, p1 + 0.1, 2.5, 2.3, 2.62, own, nil, true)
		K.box(plain, p0 + 0.15, p1 - 0.15, 0.72, 1.12, 1.12, 1.2, LIGHT)
		for w = 0, 5 do
			local e = p0 + 0.35 + w * 0.72
			K.quad(plain, { e, 0.82, 1.3 }, { e + 0.62, 0.82, 1.3 }, { e, 0.74, 1.72 }, { e + 0.62, 0.74, 1.72 }, DARK, nil, { 0, 1, 0 })
			K.quad(
				lamp,
				{ e + 0.03, 0.835, 1.33 },
				{ e + 0.59, 0.835, 1.33 },
				{ e + 0.03, 0.755, 1.69 },
				{ e + 0.59, 0.755, 1.69 },
				if w % 2 == 0 then { 0.03, 0.12, 0.17 } else { 0.1, 0.12, 0.05 },
				nil,
				{ 0, 1, 0 }
			)
		end
		-- people: engineers on stools, mechanics by the garage
		local look = K.turn(mid, true)
		-- cloth is duller than paint
		local grey = (own[1] + own[2] + own[3]) / 3
		local suit = {}
		for w = 1, 3 do
			suit[w] = (own[w] * 0.6 + grey * 0.4) * 0.62 + 0.012
		end
		for w = 0, 3 do
			if R.u() < 0.85 then
				local e = p0 + 0.75 + w * 1.1
				local x, y, z = K.at(e, 1.65, 0.42)
				K.rod(plain, { e, 1.65, 0.32 }, { e, 1.65, 0.9 }, 0.03, 4, STEEL)
				People.add(crew, x, y, z, look + 0.2 * R.n(), {
					suit = suit,
					trousers = { 0.02, 0.02, 0.025 },
					hat = { 0.015, 0.015, 0.017 },
					pose = "sit",
					seed = q * 13 + w,
				})
			end
		end
		for w = 1, 4 do
			local e = s0 + 1.6 + (W - 3) * R.u()
			local x, y, z = K.at(e, FRONT - 0.5 - 1.6 * R.u(), UP)
			People.add(crew, x, y, z, look + 1.1 * R.n(), {
				suit = suit,
				hat = if R.u() < 0.6 then second else nil,
				gloves = { 0.02, 0.02, 0.02 },
				pose = if R.u() < 0.45 then "fold" else "stand",
				seed = q * 17 + w,
			})
		end
		if q % 3 == 2 then
			T:put(crew, "Crew", { shadow = true })
			crew = Mesher.new()
		end
	end
	K.side(slab, a0, FRONT, DEEP, 0, 7.92, wallTone, { 0, 0, 3, 2 })
	K.side(slab, b0, FRONT, DEEP, 0, 7.92, wallTone, { 0, 0, 3, 2 }, true)
	-- the paddock behind: trucks in a row
	if T.room[pit.side][math.floor(a0 + 40) % T.path.n + 1] > 52 then
		for q = 0, math.floor((b0 - a0) / 5.2) - 1 do
			local s = a0 + 1 + q * 5.2
			local team = Teams.TEAMS[ORDER[q * #ORDER // math.floor((b0 - a0) / 5.2) % #ORDER + 1]]
			local own = C(team.body)
			K.box(plain, s, s + 2.55, DEEP + 8, DEEP + 21.5, 1.1, 4.0, own, nil, "b")
			K.box(plain, s + 0.05, s + 2.5, DEEP + 5.2, DEEP + 7.6, 0.6, 3.5, own, nil, "b")
			K.face(plain, s + 0.2, s + 2.35, DEEP + 5.18, 2.0, 3.2, { 0.02, 0.03, 0.04 })
			for _, w in { 6.2, 16.5, 17.7, 18.9 } do
				K.rod(plain, { s + 0.05, DEEP + w, 0.5 }, { s + 2.5, DEEP + w, 0.5 }, 0.5, 10, { 0.02, 0.02, 0.021 })
			end
		end
		K.floor(slab, a0 - 4, b0 + 4, DEEP, DEEP + 24, UP - 0.02, pale, { 0, 0, (b0 - a0 + 8) / 4, 6 })
	end
	T:put(tar, "PitLane", { material = M.Asphalt, skin = "asphalt", reflectance = if wet > 0.1 then 0.05 + 0.16 * wet else 0 })
	T:put(slab, "Pits", { skin = "slab", shadow = true })
	T:put(paint, "PitPaint", { material = M.Concrete, skin = "kerb" })
	T:put(plain, "PitKit", { shadow = true })
	T:put(glass, "PitGlass", { skin = "glassfront", reflectance = 0.12 })
	T:put(inside, "Garages", { skin = "garage" })
	T:put(name, "Banners", { skin = "teams" })
	T:put(lamp, "PitLamps", { material = M.Neon })
	T:put(crew, "Crew", { shadow = true })
end

--- Marks on the lane, drawn with the others.
function Pits.boxAt(T, q)
	return T.pit and T.pit.s0 + (q + 0.5) * T.pit.size
end
Pits.Road = Road

return Pits
