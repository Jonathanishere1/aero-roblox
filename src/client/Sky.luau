--!native
-- The sky over a circuit: the sun where it stands at the start of the race, clouds and haze that suit the place, high thin cloud, the moon
-- and stars, falling rain, and what flies there. The sun's place is calculated (engine/Sun); everything else is an impression.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local EMath = require(Shared.engine.Math)
local SunM = require(Shared.engine.Sun)
local Circuits = require(Shared.data.Circuits)
local Assets = require(script.Parent.Assets)
local Mesher = require(script.Parent.Mesher)
local Skins = require(script.Parent.track.Skins)
local Stage = require(script.Parent.Stage)
local M = Enum.Material
local STUD = Assets.STUD
local clamp, lerp = math.clamp, math.lerp
local cos, sin, pi = math.cos, math.sin, math.pi
local rgb = Color3.fromRGB

local Sky: any = {}

-- cover: share of the sky under cloud, thick: how solid the clouds are, haze: 1 clear to 3 dusty, high: number of thin high clouds, birds:
-- a flock and its colour, fly: what else is in the air
local GULL, DARK = "#e4e6e6", "#17181a"
local PLACE = {
	["albert-park"] = { cover = 0.52, haze = 1, high = 6, birds = GULL, fly = { "jet" } },
	["shanghai"] = { cover = 0.7, haze = 2.4, high = 2, birds = DARK },
	["suzuka"] = { cover = 0.5, haze = 1.3, high = 7, birds = DARK },
	["miami"] = { cover = 0.6, thick = 0.75, haze = 1.2, high = 3, birds = GULL, fly = { "airship", "jet" } },
	["montreal"] = { cover = 0.56, haze = 0.9, high = 6, birds = GULL },
	["monaco"] = { cover = 0.4, haze = 1.2, high = 5, birds = GULL },
	["barcelona"] = { cover = 0.36, haze = 1.5, high = 6, birds = DARK, fly = { "jet" } },
	["red-bull-ring"] = { cover = 0.62, thick = 0.8, haze = 1, high = 3, birds = DARK },
	["silverstone"] = { cover = 0.66, thick = 0.7, haze = 1.1, high = 4, birds = DARK, fly = { "jet" } },
	["spa"] = { cover = 0.72, thick = 0.75, haze = 1.4, high = 2, birds = DARK },
	["hungaroring"] = { cover = 0.42, haze = 1.7, high = 5, birds = DARK },
	["zandvoort"] = { cover = 0.6, haze = 1.1, high = 5, birds = GULL, fly = { "jet" } },
	["monza"] = { cover = 0.36, haze = 1.9, high = 7, birds = DARK },
	["madring"] = { cover = 0.28, haze = 1.4, high = 6, birds = DARK, fly = { "jet" } },
	["baku"] = { cover = 0.48, haze = 1.6, high = 5, birds = GULL },
	["sepang"] = { cover = 0.7, thick = 0.85, haze = 2.1, high = 2, birds = DARK },
	["marina-bay"] = { cover = 0.55, haze = 1.6, high = 0 },
	["cota"] = { cover = 0.44, haze = 1, high = 7, birds = DARK, fly = { "airship" } },
	["mexico-city"] = { cover = 0.58, haze = 2.2, high = 4, birds = DARK },
	["interlagos"] = { cover = 0.68, thick = 0.8, haze = 1.4, high = 3, birds = DARK },
	["las-vegas"] = { cover = 0.22, haze = 0.8, high = 0, fly = { "beams" } },
	["lusail"] = { cover = 0.18, haze = 1.6, high = 0 },
	["yas-marina"] = { cover = 0.34, haze = 2, high = 8, birds = GULL },
	["sakhir"] = { cover = 0.2, haze = 1.6, high = 0 },
	["jeddah"] = { cover = 0.28, haze = 1.6, high = 0 },
}
-- the light that a city throws up at the sky
local GLOW = {
	["marina-bay"] = rgb(120, 92, 84),
	["las-vegas"] = rgb(134, 96, 78),
	["lusail"] = rgb(84, 76, 76),
	["sakhir"] = rgb(78, 72, 74),
	["jeddah"] = rgb(104, 90, 84),
}

-- the plain blue sky of Roblox's own starter place; the older one that a new Sky brings along is cyan with painted clouds
local BLUE = {
	SkyboxBk = "rbxassetid://6444884337",
	SkyboxDn = "rbxassetid://6444884785",
	SkyboxFt = "rbxassetid://6444884337",
	SkyboxLf = "rbxassetid://6444884337",
	SkyboxRt = "rbxassetid://6444884337",
	SkyboxUp = "rbxassetid://6412503613",
	SunTextureId = "rbxassetid://6196665106",
	MoonTextureId = "rbxassetid://6444320592",
}
local sky, rays
local folder, link
local movers = {}
local now -- the circuit whose sky is up

local function mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, clamp(t, 0, 1))
end

-- ---- the sun ------------------------------------------------------------------------------------------------------------------
--- Height and direction of the sun for a circuit at race time, in degrees; nil when its map has no place on earth.
function Sky.sun(file): (number?, number?)
	local e = Circuits.CIRCUIT[file.id]
	if not file.origin or not e then
		return nil, nil
	end
	return SunM.race(file.id, e.dates, file.origin[1], file.origin[2])
end

local solved = {}
--- Roblox sets the sun by a clock and a latitude. This finds the pair that puts it where it should stand (x east, z south).
local function aim(id, up, az)
	if not solved[id] then
		local e, a = math.rad(up), math.rad(az)
		local want = Vector3.new(sin(a) * cos(e), sin(e), -cos(a) * cos(e))
		local best, bt, bl = -2, 14, 30
		local function try(t, l)
			Lighting.ClockTime, Lighting.GeographicLatitude = t, l
			local d = Lighting:GetSunDirection():Dot(want)
			if d > best then
				best, bt, bl = d, t, l
			end
		end
		for t = 6, 18, 0.75 do
			for l = -88, 88, 11 do
				try(t, l)
			end
		end
		local dt, dl = 0.4, 6
		for _ = 1, 7 do
			local t, l = bt, bl
			for i = -1, 1 do
				for j = -1, 1 do
					try(clamp(t + i * dt, 0, 23.99), clamp(l + j * dl, -90, 90))
				end
			end
			dt, dl = dt / 1.8, dl / 1.8
		end
		solved[id] = { bt, bl, best }
	end
	Lighting.ClockTime, Lighting.GeographicLatitude = solved[id][1], solved[id][2]
	return solved[id][3]
end

-- ---- things that fly ------------------------------------------------------------------------------------------------------------
local function hue(hex, k)
	local c = Mesher.linear(hex)
	k = k or 1
	return { c[1] * k, c[2] * k, c[3] * k }
end
local function chain(m, pts, sides, c)
	for k = 2, #pts do
		local a, b = pts[k - 1], pts[k]
		m:rod(a[1], a[2], a[3], b[1], b[2], b[3], a[4], b[4], sides, c)
	end
end
--- One smooth skin along z. rings: { z, height of the middle, half width, half height }; color(k, up): the paint, up from −1 to 1.
local function hull(m, rings, sides, color)
	local grid = {}
	for k, q in rings do
		local p, n = rings[math.max(1, k - 1)], rings[math.min(#rings, k + 1)]
		local dz = n[1] - p[1]
		local slope = if dz ~= 0 then ((n[3] + n[4]) - (p[3] + p[4])) / 2 / dz else 0
		grid[k] = {}
		for j = 0, sides do
			local a = j / sides * 2 * pi
			local x, y = sin(a), cos(a)
			local c = color(k, y)
			local nx, ny, nz = x / math.max(0.05, q[3]), y / math.max(0.05, q[4]), 0
			local l = math.sqrt(nx * nx + ny * ny)
			nx, ny, nz = nx / l, ny / l, -slope
			l = math.sqrt(1 + nz * nz)
			grid[k][j + 1] = m:v(x * q[3], q[2] + y * q[4], q[1], nx / l, ny / l, nz / l, c[1], c[2], c[3])
		end
	end
	for k = 1, #rings - 1 do
		for j = 1, sides do
			local e, f, g, h = grid[k][j], grid[k][j + 1], grid[k + 1][j], grid[k + 1][j + 1]
			m:tri(e, f, g)
			m:tri(f, h, g)
		end
	end
end
local function model(name, m, o)
	o = o or {}
	o.name = name
	return m:part(folder, o)
end

--- The helicopter that films the race. The nose points along −z.
local function helicopter(dark)
	local k = if dark then 0.25 else 1
	local blue, white, glass = hue("#17375e", k), hue("#e6e8e9", k), hue("#0a0e12", k)
	local m = Mesher.new()
	local red = hue("#b0151b", k)
	hull(
		m,
		{
			{ -3.2, 1.42, 0.02, 0.02 },
			{ -3.12, 1.44, 0.24, 0.2 },
			{ -2.9, 1.5, 0.5, 0.44 },
			{ -2.5, 1.62, 0.76, 0.7 },
			{ -2, 1.74, 0.94, 0.9 },
			{ -1.4, 1.84, 1.04, 1.03 },
			{ -0.6, 1.9, 1.08, 1.08 },
			{ 0.5, 1.92, 1.06, 1.06 },
			{ 1.3, 2, 0.92, 0.94 },
			{ 2, 2.12, 0.66, 0.72 },
			{ 2.6, 2.24, 0.4, 0.46 },
			{ 3.2, 2.32, 0.27, 0.31 },
			{ 5, 2.46, 0.2, 0.23 },
			{ 6.9, 2.62, 0.13, 0.15 },
			{ 7, 2.62, 0.02, 0.02 },
		},
		28,
		function(q, up)
			-- a glass nose and roof, a white belly, a red line and a dark blue top
			if q < 6 and up > -0.35 then
				return glass
			end
			return if up < -0.3 then white elseif up < -0.12 then red else blue
		end
	)
	-- the engine sits on the roof, with its exhaust
	hull(
		m,
		{
			{ -0.9, 2.86, 0.02, 0.02 },
			{ -0.75, 2.92, 0.3, 0.2 },
			{ -0.2, 2.98, 0.46, 0.34 },
			{ 0.8, 2.96, 0.46, 0.34 },
			{ 1.7, 2.78, 0.28, 0.24 },
			{ 1.75, 2.78, 0.02, 0.02 },
		},
		18,
		function()
			return blue
		end
	)
	for sg = -1, 1, 2 do
		m:rod(sg * 0.2, 3, 1.3, sg * 0.34, 3.16, 1.95, 0.13, 0.13, 10, glass, true)
		-- doors: windows and the lines round them
		m:box(sg * 1.05, 2.12, -0.75, 0.06, 0.62, 1.05, glass)
		m:box(sg * 1.045, 2.12, 0.42, 0.06, 0.58, 0.95, glass)
		m:box(sg * 0.42, 2.62, 5.8, 0.7, 0.06, 0.5, white)
		m:box(sg * 0.79, 2.62, 5.84, 0.05, 0.55, 0.62, blue)
	end
	-- the fin leans back, with the small rotor beside it
	for q = 0, 5 do
		m:box(0, 2.75 + q * 0.24, 6.55 + q * 0.13, 0.09, 0.25, 0.85 - q * 0.05, if q > 3 then red else blue)
	end
	m:rod(0.06, 3.3, 6.85, 0.2, 3.3, 6.85, 0.07, 0.07, 8, glass)
	m:box(0.2, 3.3, 6.85, 0.03, 1.25, 0.1, hue("#3a3f44", k))
	m:box(0.2, 3.3, 6.85, 0.03, 0.1, 1.25, hue("#3a3f44", k))
	m:rod(0, 2.8, 0, 0, 3.6, 0, 0.09, 0.09, 6, glass)
	for sg = -1, 1, 2 do
		chain(m, { { sg * 1.05, 0.35, -2.7, 0.05 }, { sg * 1.05, 0.12, -2.3, 0.05 }, { sg * 1.05, 0.12, 1.5, 0.05 } }, 5, glass)
		for _, z in { -1.3, 0.7 } do
			m:rod(sg * 1.05, 0.12, z, sg * 0.5, 1, z, 0.04, 0.04, 5, glass)
		end
		m:box(sg * 1.02, 2, -0.7, 0.05, 0.6, 1.3, glass)
	end
	-- the camera in its ball under the nose
	hull(
		m,
		{
			{ -2.62, 0.82, 0.02, 0.02 },
			{ -2.56, 0.82, 0.16, 0.16 },
			{ -2.4, 0.82, 0.26, 0.26 },
			{ -2.2, 0.82, 0.22, 0.22 },
			{ -2.1, 0.82, 0.02, 0.02 },
		},
		14,
		function()
			return glass
		end
	)
	m:rod(0, 0.9, -2.35, 0, 1.2, -2.35, 0.08, 0.08, 8, glass)
	local body = model("Helicopter", m, { shadow = true })
	local r = Mesher.new()
	for q = 0, 3 do
		local a = q / 4 * 2 * pi
		r:box(cos(a) * 2.7, 0, sin(a) * 2.7, 5.2, 0.04, 0.26, glass, -a)
	end
	local rotor = model("Rotor", r, { transparency = 0.45 })
	local off = body.Position / STUD
	return { body, rotor }, off
end

--- One wing of a bird, from its root outwards along x.
local function wing(sg, c, tip)
	local m = Mesher.new()
	local function v(x, y, z, q)
		return m:v(x * sg, y, z, 0, 1, 0, q[1], q[2], q[3])
	end
	local a, b = v(0, 0, -0.12, c), v(0, 0, 0.16, c)
	local d, e = v(0.34, 0.06, -0.16, c), v(0.32, 0.06, 0.08, c)
	local f = v(0.72, 0.01, 0.1, tip)
	for _, t in { { a, b, d }, { b, e, d }, { d, e, f } } do
		m:tri(t[1], t[2], t[3])
		m:tri(t[1], t[3], t[2])
	end
	local g, h = v(0, 0, -0.34, c), v(0, 0.02, 0.4, tip)
	m:tri(a, g, b)
	m:tri(a, b, g)
	m:tri(b, h, a)
	m:tri(b, a, h)
	return m
end

local function flock(R, T, hex)
	local c = hue(hex)
	local tip = if hex == GULL then hue("#5a5e62") else c
	local l0, r0 = model("Bird", wing(1, c, tip)), model("Bird", wing(-1, c, tip))
	local shift = { l0.Position, r0.Position }
	l0.Parent, r0.Parent = nil, nil
	for q = 1, 2 do
		local birds, parts = {}, {}
		for k = 1, 9 do
			local pair = { l0:Clone(), r0:Clone() }
			for _, p in pair do
				p.Parent = folder
				table.insert(parts, p)
			end
			birds[k] = {
				x = (R.u() - 0.5) * 16,
				y = (R.u() - 0.5) * 5,
				z = (R.u() - 0.5) * 16,
				f = 2.6 + R.u(),
				o = R.u() * 9,
			}
		end
		local at = R.u() * T.path.n
		local wide, high, turn = 60 + 50 * R.u(), 16 + 16 * R.u(), (if q == 1 then 1 else -1) * (0.11 + 0.04 * R.u())
		local i = math.floor(at) % T.path.n + 1
		local cx, cy, cz = T.path.cx[i], T.path.cy[i] + high, T.path.cz[i]
		local frames = table.create(#parts)
		table.insert(movers, function(t, _, eye)
			if (eye - Vector3.new(cx, cy, cz)).Magnitude > 420 then
				return
			end
			for k, b in birds do
				local a = t * turn + b.o * 0.03
				local x = cx + cos(a) * wide + b.x + 2 * sin(t * 0.5 + b.o)
				local z = cz + sin(a) * wide * 0.7 + b.z + 2 * cos(t * 0.4 + b.o)
				local y = cy + b.y + 1.5 * sin(t * 0.3 + b.o)
				local dx, dz = -sin(a) * turn, cos(a) * turn * 0.7
				-- a few beats, then a glide
				local beat = math.max(0, sin(t * 0.7 + b.o)) ^ 0.5
				local flap = 0.12 + beat * 0.75 * sin(t * b.f * 2 * pi)
				local cf = CFrame.new(x * STUD, y * STUD, z * STUD) * CFrame.Angles(0, math.atan2(-dx, -dz), -turn * 2.4)
				frames[k * 2 - 1] = cf * CFrame.Angles(0, 0, flap) * CFrame.new(shift[1])
				frames[k * 2] = cf * CFrame.Angles(0, 0, -flap) * CFrame.new(shift[2])
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end)
	end
end

--- An airship that drifts round the circuit.
local function airship(R, T)
	local m = Mesher.new()
	local body, band, dark = hue("#dfe2e3"), hue("#b5131a"), hue("#22262a")
	local rings = {}
	for k = 0, 30 do
		local t = (1 - cos(k / 30 * pi)) / 2
		local r = math.max(0.02, 7.4 * (4 * t * (1 - t)) ^ 0.5 * (1.08 - 0.26 * t))
		rings[k + 1] = { lerp(-29, 29, t), 0, r, r }
	end
	hull(m, rings, 40, function(k, up)
		return if k > 25 then band elseif up < -0.55 then hue("#aeb4b7") elseif up > -0.12 and up < 0 then band else body
	end)
	for q = 0, 3 do
		local a = q / 4 * 2 * pi + pi / 4
		local f = Mesher.new()
		for e = 0, 4 do
			f:box(0, 4.4 + e * 1.1, 22.6 + e * 0.75, 0.35, 1.12, 6.6 - e * 0.55, if e == 4 then band else body)
		end
		-- turned about the long axis
		for i = 1, f.count do
			local x, y = f.x[i], f.y[i]
			f.x[i], f.y[i] = x * cos(a) - y * sin(a), x * sin(a) + y * cos(a)
		end
		m:add(f, 0, 0, 0)
	end
	m:box(0, -7.6, -5, 2.4, 2, 8, dark)
	m:box(0, -7.4, -5, 2.5, 0.7, 7.4, hue("#7f98a8"))
	for sg = -1, 1, 2 do
		m:rod(sg * 2.2, -7.2, -2, sg * 2.2, -7.2, 0.4, 0.55, 0.4, 10, dark, true)
	end
	local p = model("Airship", m, { shadow = false })
	local off, c, r = p.Position, T.centre, T.radius * 0.55
	local o = R.u() * 6
	table.insert(movers, function(t)
		local a = o + t * 0.006
		p.CFrame = CFrame.new((c.X + cos(a) * r) * STUD, (c.Y + 165) * STUD, (c.Z + sin(a) * r) * STUD) * CFrame.Angles(0, -a - pi, 0) * CFrame.new(off)
	end)
end

--- Bands of thin cloud, and the trail of an aeroplane, high above everything.
local function cirrus(R, T, many, jet, tint)
	local rows = Skins.cirrus.rows
	local function strip(row, x, y, z, turn, long, wide, bend, color, see)
		local v0, v1 = rows[row][1], rows[row][2]
		local pieces = math.ceil(long / 540)
		local home = CFrame.new(x * STUD, y * STUD, z * STUD) * CFrame.Angles(0, turn, 0)
		for q = 0, pieces - 1 do
			local m = Mesher.new()
			local first
			for k = 0, 6 do
				local u = (q + k / 6) / pieces
				for e = 0, 1 do
					local b = (e - 0.5) * wide + bend * (u * u - u)
					local i = m:v((u - 0.5) * long, 0, b, 0, 1, 0, color[1], color[2], color[3], u, lerp(v0, v1, e))
					first = first or i
				end
			end
			for k = 0, 5 do
				local i = first + k * 2
				m:quad(i, i + 1, i + 2, i + 3)
			end
			local part = model("HighCloud", m, { skin = "cirrus", transparency = see, double = true })
			part.CFrame = home * part.CFrame
		end
	end
	local wind = R.u() * pi
	for k = 1, many do
		local a = (k + R.u() * 0.7) / many * 2 * pi
		local d = 1500 + 1700 * R.u()
		strip(
			({ "w1", "w2", "w3" })[k % 3 + 1],
			T.centre.X + cos(a) * d,
			900 + 500 * R.u(),
			T.centre.Z + sin(a) * d,
			wind + (R.u() - 0.5) * 0.5,
			1500 + 900 * R.u(),
			480,
			300 * (R.u() - 0.5),
			tint,
			0.12 + 0.3 * R.u()
		)
		Assets.breathe()
	end
	if jet then
		strip("trail", T.centre.X + 600, 1350, T.centre.Z - 1300, wind + 1.1, 3200, 150, 60, tint, 0.1)
	end
end

--- Beams that stand in the night over the city.
local function beams(R, T)
	for k = 1, 4 do
		local m = Mesher.new()
		m:rod(0, 0, 0, 0, 520, 0, 1.6, 9, 14, { 0.62, 0.72, 1 })
		local p = model("Beam", m, { material = M.Neon, transparency = 0.93 })
		local off = p.Position
		local a = R.u() * 6 + k * 1.6
		local x, z = T.centre.X + cos(a) * T.radius * 0.7, T.centre.Z + sin(a) * T.radius * 0.7
		local y, o = (T.height(x, z)) - 2, R.u() * 9
		table.insert(movers, function(t)
			p.CFrame = CFrame.new(x * STUD, y * STUD, z * STUD)
				* CFrame.Angles(0.34 * sin(t * 0.13 + o), t * 0.05, 0.3 * sin(t * 0.17 + o * 2))
				* CFrame.new(off)
		end)
	end
end

-- ---- rain -----------------------------------------------------------------------------------------------------------------------
local function rain(T, wet)
	local function sheet(name, size, props)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = name, true, false, false, false, false
		p.Transparency, p.Size = 1, size * STUD
		local e = Instance.new("ParticleEmitter")
		for k, v in props do
			(e :: any)[k] = v
		end
		e.Shape, e.ShapeStyle = Enum.ParticleEmitterShape.Box, Enum.ParticleEmitterShapeStyle.Volume
		e.Parent = p
		p.Parent = folder
		return p, e
	end
	local grey = ColorSequence.new(rgb(196, 204, 212))
	local function num(...)
		local list = {}
		local v = { ... }
		for k = 1, #v, 2 do
			table.insert(list, NumberSequenceKeypoint.new(v[k], v[k + 1]))
		end
		return NumberSequence.new(list)
	end
	local drops = sheet("Rain", Vector3.new(26, 4, 26), {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = grey,
		LightInfluence = 1,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		EmissionDirection = Enum.NormalId.Bottom,
		Size = num(0, 0.5, 1, 0.5),
		Squash = num(0, -3, 1, -3),
		Transparency = num(0, 0.62, 1, 0.62),
		Lifetime = NumberRange.new(1, 1.25),
		Speed = NumberRange.new(34, 42),
		SpreadAngle = Vector2.new(3, 3),
		Rate = 260 + 620 * wet,
	})
	local far = sheet("RainFar", Vector3.new(90, 6, 90), {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = grey,
		LightInfluence = 1,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		EmissionDirection = Enum.NormalId.Bottom,
		Size = num(0, 7, 1, 7),
		Squash = num(0, -1.6, 1, -1.6),
		Transparency = num(0, 1, 0.2, 0.95, 0.8, 0.95, 1, 1),
		Lifetime = NumberRange.new(1.6, 2.2),
		Speed = NumberRange.new(34, 42),
		Rate = 60 * wet,
	})
	local splash = sheet("Splashes", Vector3.new(24, 0.05, 24), {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = grey,
		LightInfluence = 1,
		EmissionDirection = Enum.NormalId.Top,
		Size = num(0, 0.05, 0.4, 0.3, 1, 0.12),
		Transparency = num(0, 0.3, 1, 1),
		Lifetime = NumberRange.new(0.1, 0.2),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(60, 60),
		Rate = 200 + 520 * wet,
	})
	local before
	table.insert(movers, function(_, dt, eye, look)
		-- the rain has to fall where the camera will be, or a fast camera leaves it behind
		local speed = if before and dt > 0 then (eye - before) / dt else Vector3.zero
		before = eye
		if speed.Magnitude > 140 then
			speed = Vector3.zero
		end
		local flat = Vector3.new(look.X, 0, look.Z)
		flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.zAxis
		local at = eye + flat * 9 + Vector3.new(speed.X, 0, speed.Z) * 0.55
		drops.CFrame = CFrame.new((at + Vector3.new(0, 8.5, 0)) * STUD)
		far.CFrame = CFrame.new((eye + flat * 60 + Vector3.new(speed.X, 0, speed.Z) + Vector3.new(0, 16, 0)) * STUD)
		local y = (T.height(at.X, at.Z))
		splash.CFrame = CFrame.new(at.X * STUD, (y + 0.06) * STUD, at.Z * STUD)
	end)
end

-- ---- putting it up ----------------------------------------------------------------------------------------------------------------
local function clear()
	if link then
		link:Disconnect()
		link = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(movers)
end

--- Sets the light and the sky of a circuit. T: the track; its weather and time of day come with it.
function Sky.show(T)
	local mood = T:mood()
	Stage.light(mood)
	local id, wet = T.file.id, T.wet
	local place = PLACE[id] or { cover = 0.5, haze = 1.2, high = 4 }
	local up, az = Sky.sun(T.file)
	local night = T.look.night and (not up or up < -3)
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not sky then
		sky = Instance.new("Sky")
		for k, v in BLUE do
			(sky :: any)[k] = v
		end
		rays = Instance.new("SunRaysEffect")
		rays.Parent = Lighting
	end
	sky.CelestialBodiesShown = true
	sky.SunAngularSize, sky.MoonAngularSize, sky.StarCount = 5, 5, if night then 4200 else 0
	sky.Parent = Lighting
	Lighting.ColorShift_Top = Color3.new()
	Stage.grade.TintColor = Color3.new(1, 1, 1)
	rays.Enabled = false
	workspace.GlobalWind = Vector3.new(9, 0, 5) * (1 + wet)
	local haze = place.haze
	Stage.air.Offset, Stage.air.Glare = 0, 0
	if night then
		-- the lamps of the city light the haze from below; few stars get through it
		local glow = GLOW[id] or rgb(80, 72, 74)
		local dry = id ~= "marina-bay"
		Stage.air.Density, Stage.air.Haze = if dry then 0.3 else 0.36, if dry then 1.9 else 2.5
		Stage.air.Color, Stage.air.Decay = glow, mix(glow, rgb(50, 30, 40), 0.4)
		sky.StarCount = if dry then 1500 else 500
		clouds.Cover, clouds.Density = math.max(place.cover + 0.08, wet * 0.85), 0.5
		clouds.Color = mix(glow, rgb(30, 34, 46), 0.2)
	elseif up and az then
		-- low is 1 with the sun on the horizon and 0 from 28 degrees up
		local low = clamp((28 - up) / 28, 0, 1) * (1 - wet)
		aim(id, math.max(up, 2.5), az)
		if wet < 0.1 then
			local dusk = T.look.night
			Lighting.Brightness = lerp(3, 2.5, low)
			Lighting.ColorShift_Top = mix(Color3.new(), rgb(120, 58, 8), low)
			Lighting.Ambient = if dusk then rgb(176, 168, 174) else mix(rgb(70, 71, 74), rgb(78, 70, 72), low)
			Lighting.OutdoorAmbient = if dusk then rgb(186, 174, 176) else mix(rgb(112, 113, 116), rgb(124, 112, 112), low)
			Lighting.EnvironmentDiffuseScale = 0.5
			Lighting.ExposureCompensation = if dusk then 0.7 else 0
			-- the offset lets far ground fade into the sky behind it; without it a dark band stands on the horizon
			Stage.air.Offset = 0.25
			Stage.air.Density = 0.1 + 0.05 * (haze - 0.8)
			Stage.air.Haze = 1.7 * low
			Stage.air.Color = mix(mix(rgb(206, 211, 217), rgb(214, 206, 194), (haze - 1) / 1.6), rgb(250, 184, 148), low)
			Stage.air.Decay = mix(rgb(118, 126, 140), rgb(226, 112, 84), low)
			Stage.air.Glare = 1.4 * low
			Stage.grade.TintColor = mix(Color3.new(1, 1, 1), rgb(255, 241, 222), low)
			Stage.grade.Saturation = -0.1 + 0.08 * low
			rays.Enabled, rays.Intensity, rays.Spread = true, 0.02 + 0.07 * low, 0.6
			clouds.Cover, clouds.Density = place.cover + 0.08, place.thick or 0.65
			clouds.Color = mix(rgb(255, 255, 255), rgb(255, 206, 166), low)
		else
			-- under a closed sky the light has no colour of its own
			Stage.air.Density, Stage.air.Haze = 0.3 + 0.1 * wet, 2.6
			Stage.air.Color, Stage.air.Decay = rgb(255, 246, 216), rgb(240, 230, 200)
			clouds.Color = rgb(200, 206, 214)
			-- a night race that starts before sunset was given the light and the open sky of the night
			clouds.Cover, clouds.Density = 0.92, 0.9
			Lighting.Brightness = 1.5
			Lighting.EnvironmentDiffuseScale = 0.25
			Lighting.Ambient, Lighting.OutdoorAmbient = rgb(118, 118, 116), rgb(150, 150, 146)
			Lighting.ExposureCompensation = 0.45
			Stage.grade.TintColor = rgb(255, 253, 250)
			Stage.grade.Saturation = -0.16
		end
	end
	if now == T and folder then
		folder.Parent = Stage.world
		return
	end
	clear()
	now = T
	folder = Instance.new("Folder")
	folder.Name = "Sky"
	folder.Parent = Stage.world
	-- what flies is made while the circuit is already in view; a failure here must not cost the circuit
	task.spawn(function()
		local seed = 11
		for k = 1, #id do
			seed = (seed * 33 + string.byte(id, k)) % 4294967296
		end
		local R = EMath.rng(seed)
		local mine = folder
		local ok, err = pcall(function()
			if wet > 0.1 then
				rain(T, wet)
			end
			local has = {}
			for _, k in place.fly or {} do
				has[k] = true
			end
			if wet < 0.3 then
				if place.birds then
					flock(R, T, place.birds)
				end
				if place.high > 0 then
					local low = if up then clamp((20 - up) / 20, 0, 1) else 0
					cirrus(R, T, place.high, has.jet, { 1, lerp(1, 0.62, low), lerp(1, 0.4, low) })
				end
				if has.airship then
					airship(R, T)
				end
				if has.beams then
					beams(R, T)
				end
			end
			-- the helicopter flies along the road, a little to the side of it
			local parts, off = helicopter(T.look.night)
			local P, n = T.path, T.path.n
			local s, spin = R.u() * n, 0
			local at, head
			local body, rotor = parts[1], parts[2]
			local hub = rotor.Position / STUD
			table.insert(movers, function(_, dt)
				s = (s + dt * 42) % n
				local i = s // 1 % n + 1
				local w = Vector3.new(P.cx[i] + P.lx[i] * 46, P.cy[i] + 62, P.cz[i] + P.lz[i] * 46)
				at = if at then at:Lerp(w, 1 - math.exp(-dt * 0.6)) else w
				local a = P.cx[(i + 40) % n + 1] - at.X
				local b = P.cz[(i + 40) % n + 1] - at.Z
				local h = math.atan2(-a, -b)
				local d = if head then (h - head + pi) % (2 * pi) - pi else 0
				head = (head or h) + d * (1 - math.exp(-dt * 0.8))
				spin += dt * 41
				local cf = CFrame.new(at * STUD) * CFrame.fromEulerAnglesYXZ(-0.12, head, 0) * CFrame.Angles(0, 0, clamp(d, -0.4, 0.4) * 0.6)
				body.CFrame = cf * CFrame.new(off * STUD)
				rotor.CFrame = cf * CFrame.new(0, 3.6 * STUD, 0) * CFrame.Angles(0, spin, 0) * CFrame.new(hub * STUD)
			end)
		end)
		if not ok and folder == mine then
			warn("AERO sky:", err)
		end
	end)
	local camera = workspace.CurrentCamera
	local t = 0
	link = RunService.Heartbeat:Connect(function(dt)
		if folder and folder.Parent then
			t += dt
			local cf = camera.CFrame
			for _, f in movers do
				f(t, dt, cf.Position / STUD, cf.LookVector)
			end
		end
	end)
end

--- Takes the sky down when the view goes indoors. The parts wait for the next time.
function Sky.hide()
	if sky then
		sky.Parent = nil
		rays.Enabled = false
	end
	Lighting.ColorShift_Top = Color3.new()
	Stage.grade.TintColor = Color3.new(1, 1, 1)
	Stage.air.Glare, Stage.air.Offset = 0, 0
	if folder then
		folder.Parent = nil
	end
end
--- Forgets the sky of a circuit that is taken away.
function Sky.drop(T)
	if now == T then
		clear()
		now = nil
	end
end

return Sky
