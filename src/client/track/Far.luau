--!native
-- What lies beyond the measured land: the plain or the sea as far as the eye reaches, and the hills on the horizon. An impression of each
-- place, not a survey.
local Mesher = require(script.Parent.Parent.Mesher)
local Assets = require(script.Parent.Parent.Assets)
local STUD = Assets.STUD
local clamp, lerp = math.clamp, math.lerp
local cos, sin, rad = math.cos, math.sin, math.rad
local noise = math.noise

local Far = {}

local SEA = "#27505e"
-- low, high: the colours at the foot and near the top; snow: the height in metres from which snow lies
local COVER = {
	wood = { "#3f5230", "#4b5f3b" },
	jungle = { "#2e4a24", "#3c5a2e" },
	field = { "#6d7a48", "#5a6b3e" },
	dry = { "#7d7a50", "#6c6b48" },
	rock = { "#5f6448", "#8d8575" },
	alpine = { "#3b5232", "#7c7f7c", snow = 720 },
	bare = { "#8a7256", "#7a5f4c" },
	sand = { "#b59a70", "#a88d66" },
}
-- plain: the colour of the open ground; hills: { height, distance, cover, from, to } in metres and degrees from north over east
local WORLD = {
	["albert-park"] = { plain = "#5f6a58", { 60, 5200, "wood", 30, 150 } },
	["shanghai"] = { plain = "#66705a" },
	["suzuka"] = { plain = "#5c6a4a", { 130, 2700, "wood", 0, 360 }, { 520, 6200, "wood", 200, 350 } },
	["miami"] = { plain = "#5f6c56" },
	["montreal"] = { plain = "#5c6858", { 170, 4200, "wood", 265, 325 } },
	["monaco"] = { sea = true, plain = SEA, { 520, 2300, "rock", 235, 65 }, { 980, 4700, "rock", 250, 60 } },
	["barcelona"] = { plain = "#77794f", { 190, 3000, "dry", 0, 360 }, { 620, 6400, "wood", 270, 60 } },
	["red-bull-ring"] = { plain = "#4e6a35", { 420, 2700, "wood", 0, 360 }, { 1150, 6200, "alpine", 0, 360 } },
	["silverstone"] = { plain = "#66793f", { 34, 3200, "field", 0, 360 } },
	["spa"] = { plain = "#4c6335", { 150, 2300, "wood", 0, 360 }, { 230, 4300, "wood", 0, 360 } },
	["hungaroring"] = { plain = "#737a4a", { 140, 2900, "dry", 0, 360 }, { 260, 5200, "wood", 290, 90 } },
	["zandvoort"] = { sea = true, plain = SEA, { 22, 2600, "field", 15, 200 } },
	["monza"] = { plain = "#5e7040", { 160, 4600, "wood", 300, 70 }, { 1250, 7600, "alpine", 285, 65 } },
	["madring"] = { plain = "#86805c", { 90, 3300, "dry", 0, 360 }, { 760, 7400, "rock", 290, 30 } },
	["baku"] = { sea = true, plain = "#28505a", { 190, 3300, "bare", 185, 345 } },
	["sepang"] = { plain = "#476032", { 110, 2700, "jungle", 0, 360 }, { 420, 6300, "jungle", 20, 130 } },
	["marina-bay"] = { sea = true, plain = "#27454c", { 60, 5000, "jungle", 290, 60 } },
	["cota"] = { plain = "#74764a", { 60, 3000, "dry", 0, 360 } },
	["mexico-city"] = { plain = "#7b7c70", { 420, 5200, "rock", 0, 360 }, { 1250, 7600, "alpine", 95, 175 } },
	["interlagos"] = { plain = "#5f6b50", { 130, 3400, "wood", 0, 360 } },
	["las-vegas"] = { plain = "#6e6350", { 620, 5200, "bare", 0, 360 }, { 1000, 7600, "bare", 215, 330 } },
	["lusail"] = { plain = "#a8916c" },
	["yas-marina"] = { sea = true, plain = "#2f6468", { 14, 2600, "sand", 60, 210 } },
	["sakhir"] = { plain = "#a8916c", { 70, 4300, "sand", 110, 260 } },
	["jeddah"] = { sea = true, plain = "#27525c", { 260, 5600, "bare", 25, 165 } },
}

function Far.build(T, low)
	local W = WORLD[T.file.id] or { plain = "#64704a" }
	-- by the sea the measured ground goes on under water; what one sees out there is the water
	if W.sea and T.sea then
		low = math.max(low, T.sea - 0.6)
	end
	local night = T.look.night
	local k = (if night then 0.1 else 1) * (1 - 0.25 * T.wet)
	local function hue(hex)
		local c = Mesher.linear(hex)
		return { c[1] * k, c[2] * k, c[3] * k }
	end
	local c = T.centre
	-- one flat sheet, 17 km wide: a single block, drawn larger than a block may be
	local p = Instance.new("Part")
	p.Name = "Plain"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	local q = Color3.fromHex(W.plain)
	p.Color = Color3.new(q.R * k ^ 0.45, q.G * k ^ 0.45, q.B * k ^ 0.45)
	p.Size = Vector3.new(2000, 1, 2000)
	p.CFrame = CFrame.new(c.X * STUD, low * STUD - 0.5, c.Z * STUD)
	local b = Instance.new("BlockMesh")
	b.Scale = Vector3.new(30, 1, 30)
	b.Parent = p
	p.Parent = T.model

	for n, h in ipairs(W) do
		local real, cover, from, to = h[2], COVER[h[3]], h[4], h[5]
		-- far ranges stand nearer and smaller, which looks the same and needs fewer pieces; the haze that this loses goes into the colour
		local dist = if real > 3600 then 3600 + (real - 3600) * 0.2 else real
		local high, veil = math.min(440, h[1] * dist / real), clamp((real - 2500) / 9000, 0, 0.6)
		local span = (to - from) % 360
		local round = span == 0
		span = if round then 360 else span
		local foot, top, snow = hue(cover[1]), hue(cover[2]), hue("#e9eef2")
		local mist = hue("#8fa3b8")
		local pieces = math.ceil(rad(span) * dist / 330)
		local COLS, ROWS = 12, 6
		local seed = n * 17.3 + h[1] * 0.013
		local freq = clamp(900 / h[1], 1.2, 9) * real / 5000
		-- the ridge: broad shapes, with smaller spurs on them
		local function ridge(a)
			local x, y = cos(a) * freq * 3, sin(a) * freq * 3
			local v = 0.8 + 0.5 * noise(x, y, seed) + 0.32 * noise(x * 2.7, y * 2.7, seed + 5) + 0.16 * noise(x * 7, y * 7, seed + 9)
			return clamp(v, 0.15, 1.2)
		end
		for u = 0, pieces - 1 do
			local m = Mesher.new()
			local grid = {}
			for i = 0, COLS do
				local t = (u + i / COLS) / pieces
				local a = rad(from + t * span)
				local ease = if round then 1 else math.min(1, t * 7, (1 - t) * 7)
				local peak = high * ridge(a) * ease
				grid[i] = {}
				for r = 0, ROWS do
					local s = r / ROWS
					-- spurs run down from the ridge
					local spur = noise(cos(a) * dist / 130, sin(a) * dist / 130, seed + s * 1.7)
					local y = peak * s ^ 1.25 * (1 + 0.3 * spur * (1 - s) * 2)
					local d = dist + 270 * s + 80 * spur * (1 - s)
					local g = clamp(s * 1.1 - 0.15 + 0.5 * noise(a * 90, s * 4, seed), 0, 1)
					local co = { lerp(foot[1], top[1], g), lerp(foot[2], top[2], g), lerp(foot[3], top[3], g) }
					if cover.snow then
						local w = clamp((y * real / dist - cover.snow + 140 * noise(a * 160, s * 7, 3)) / 90, 0, 1)
						co = { lerp(co[1], snow[1], w), lerp(co[2], snow[2], w), lerp(co[3], snow[3], w) }
					end
					local tone = 0.86 + 0.5 * spur
					co = {
						lerp(co[1] * tone, mist[1], veil),
						lerp(co[2] * tone, mist[2], veil),
						lerp(co[3] * tone, mist[3], veil),
					}
					grid[i][r] = {
						c.X + sin(a) * d,
						low - 2 + y,
						c.Z - cos(a) * d,
						clamp(co[1], 0, 1),
						clamp(co[2], 0, 1),
						clamp(co[3], 0, 1),
					}
				end
			end
			local ids = {}
			for i = 0, COLS do
				ids[i] = {}
				for r = 0, ROWS do
					local g = grid[i][r]
					local e, f = grid[math.max(0, i - 1)][r], grid[math.min(COLS, i + 1)][r]
					local o, w = grid[i][math.max(0, r - 1)], grid[i][math.min(ROWS, r + 1)]
					local v = Vector3.new(f[1] - e[1], f[2] - e[2], f[3] - e[3]):Cross(Vector3.new(w[1] - o[1], w[2] - o[2], w[3] - o[3]))
					v = if v.Magnitude > 0 then v.Unit else Vector3.yAxis
					if v.Y < 0 then
						v = -v
					end
					ids[i][r] = m:v(g[1], g[2], g[3], v.X, v.Y, v.Z, g[4], g[5], g[6])
				end
			end
			for i = 0, COLS - 1 do
				for r = 0, ROWS - 1 do
					m:quad(ids[i][r], ids[i][r + 1], ids[i + 1][r], ids[i + 1][r + 1])
				end
			end
			T:put(m, "Hills", { double = true })
			if u % 4 == 0 then
				Assets.breathe()
			end
		end
	end
end

return Far
