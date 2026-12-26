--!native
--!optimize 2
-- The garage around the car: a polished floor with joints and tyre marks, panelled walls, roller doors at both ends, tool cabinets, tyre
-- racks and rows of lamps. It is an ordinary workshop, not any team's. Metres; x rearwards, y up, z to the driver's left.
-- Walls, ceiling and lamps are drawn from the inside only, so the camera can stand outside and still see in.
local Assets = require(script.Parent.Assets)
local Mesher = require(script.Parent.Mesher)
local STUD = Assets.STUD

local X, Z, H = 13, 9.5, 5.4 -- half the length, half the width, the height
local function grey(v, warm)
	local k = (v / 255) ^ 2.2
	return { k * (1 + (warm or 0)), k, k * (1 - (warm or 0)) }
end
local WALL, DADO, FRAME, DARK, STEEL, RUBBER = grey(156, 0.02), grey(74), grey(96), grey(46), grey(150), grey(40)

--- A flat rectangle: its middle, half its width and half its height as vectors. It faces across × up.
local function sheet(m, c, across, up, color, shade)
	local n = across:Cross(up).Unit
	local id = {}
	for q = 0, 3 do
		local p = c + across * (if q % 2 == 0 then -1 else 1) + up * (if q < 2 then -1 else 1)
		local k = if shade then (if q < 2 then shade[1] else shade[2]) else 1
		id[q + 1] = m:v(p.X, p.Y, p.Z, n.X, n.Y, n.Z, color[1] * k, color[2] * k, color[3] * k)
	end
	m:tri(id[1], id[2], id[3])
	m:tri(id[2], id[4], id[3])
end

--- A tyre lying flat or standing: ring sections round an axis.
local PROFILE = {
	{ 0.235, 0.15 },
	{ 0.25, 0.178 },
	{ 0.32, 0.185 },
	{ 0.352, 0.165 },
	{ 0.36, 0.12 },
	{ 0.36, -0.12 },
	{ 0.352, -0.165 },
	{ 0.32, -0.185 },
	{ 0.25, -0.178 },
	{ 0.235, -0.15 },
}
local function tyre(m, c, standing, band)
	local SEG = 26
	local rows = {}
	for i, p in PROFILE do
		local a, b = PROFILE[math.max(1, i - 1)], PROFILE[math.min(#PROFILE, i + 1)]
		local nr, nh = a[2] - b[2], b[1] - a[1]
		local l = math.sqrt(nr * nr + nh * nh)
		nr, nh = nr / l, nh / l
		local tone = if band and (i == 3 or i == 8) then band else RUBBER
		rows[i] = {}
		for s = 0, SEG do
			local t = s / SEG * 2 * math.pi
			local co, si = math.cos(t), math.sin(t)
			if standing then
				rows[i][s] = m:v(c.X + p[1] * co, c.Y + p[1] * si, c.Z + p[2], nr * co, nr * si, nh, tone[1], tone[2], tone[3])
			else
				rows[i][s] = m:v(c.X + p[1] * co, c.Y + p[2], c.Z + p[1] * si, nr * co, nh, nr * si, tone[1], tone[2], tone[3])
			end
		end
	end
	for i = 1, #PROFILE - 1 do
		for s = 0, SEG - 1 do
			m:quad(rows[i][s], rows[i][s + 1], rows[i + 1][s], rows[i + 1][s + 1], standing)
		end
	end
	-- the wheel inside, a dark disc
	for _, e in { 0.13, -0.13 } do
		local n = if e > 0 then 1 else -1
		local mid = if standing then m:v(c.X, c.Y, c.Z + e, 0, 0, n, 0.03, 0.03, 0.032) else m:v(c.X, c.Y + e, c.Z, 0, n, 0, 0.03, 0.03, 0.032)
		local last
		for s = 0, SEG do
			local t = s / SEG * 2 * math.pi
			local co, si = math.cos(t) * 0.236, math.sin(t) * 0.236
			local p = if standing
				then m:v(c.X + co, c.Y + si, c.Z + e, 0, 0, n, 0.05, 0.05, 0.053)
				else m:v(c.X + co, c.Y + e, c.Z + si, 0, n, 0, 0.05, 0.05, 0.053)
			if last then
				if (n > 0) == standing then
					m:tri(mid, last, p)
				else
					m:tri(mid, p, last)
				end
			end
			last = p
		end
	end
end

--- A row of tool cabinets against the wall at z = side * Z: drawers with shadow gaps and long handles, a steel top.
local function cabinets(m, x, n, side)
	for i = 0, n - 1 do
		local cx, cz = x + i * 1.02, side * (Z - 0.34)
		m:box(cx, 0.06, cz, 0.94, 0.12, 0.5, grey(26))
		m:box(cx, 0.5, cz, 1.0, 0.76, 0.6, DARK)
		local y = 0.15
		for _, h in { 0.24, 0.17, 0.12, 0.12 } do
			m:box(cx, y + h / 2, cz - side * 0.303, 0.96, h - 0.014, 0.016, grey(70))
			m:box(cx, y + h - 0.03, cz - side * 0.318, 0.9, 0.014, 0.016, STEEL)
			y += h
		end
	end
	m:box(x + (n - 1) * 0.51, 0.9, side * (Z - 0.34), n * 1.02, 0.04, 0.64, grey(120), 0, { 1.1, 0.5 })
end

local Room = {}
function Room.new(parent)
	local root = Instance.new("Folder")
	root.Name = "Floor"

	-- the floor
	do
		local m = Mesher.new()
		local c, N = grey(150, 0.012), 8
		local id = {}
		for i = 0, N do
			for j = 0, N do
				local x, z = (i / N * 2 - 1) * X, (j / N * 2 - 1) * Z
				-- darker towards the walls, where the lamps do not reach
				local k = 1 - 0.34 * math.max(math.abs(i / N * 2 - 1), math.abs(j / N * 2 - 1)) ^ 3
				id[i * (N + 1) + j] = m:v(x, 0, z, 0, 1, 0, c[1] * k, c[2] * k, c[3] * k)
			end
		end
		for i = 0, N - 1 do
			for j = 0, N - 1 do
				local a = i * (N + 1) + j
				m:quad(id[a], id[a + 1], id[a + N + 1], id[a + N + 2])
			end
		end
		m:part(root, {
			name = "Ground",
			reflectance = 0.03,
			picture = Assets.image("floor"),
			uv = function(x, _, z)
				return x / 4.75 + 0.5, z / 4.75 + 0.5
			end,
		})
	end

	-- walls, ceiling and doors, seen from the inside only
	local shell = Mesher.new()
	for _, s in { 1, -1 } do
		-- long walls: a dark lower band, a rail, and upright panels with a gap between them
		local across = Vector3.new(s, 0, 0)
		sheet(shell, Vector3.new(0, 0.6, s * Z), across * -X, Vector3.new(0, 0.6, 0), DADO, { 0.8, 1 })
		sheet(shell, Vector3.new(0, H / 2, s * (Z + 0.012)), across * -X, Vector3.new(0, H / 2, 0), grey(60))
		local n = 11
		local w = 2 * X / n
		for i = 0, n - 1 do
			sheet(
				shell,
				Vector3.new(-X + (i + 0.5) * w, (1.24 + H) / 2, s * Z),
				across * -(w / 2 - 0.009),
				Vector3.new(0, (H - 1.24) / 2, 0),
				WALL,
				{ 1, 0.78 }
			)
		end
		sheet(shell, Vector3.new(0, 1.22, s * (Z - 0.02)), across * -X, Vector3.new(0, 0.03, 0), FRAME)
		-- end walls, each with a wide roller door
		local wide = Vector3.new(0, 0, s)
		sheet(shell, Vector3.new(s * (X + 0.012), H / 2, 0), wide * Z, Vector3.new(0, H / 2, 0), WALL, { 1, 0.78 })
		sheet(shell, Vector3.new(s * X, 1.95, 0), wide * 3.25, Vector3.new(0, 1.95, 0), FRAME)
		local slats = 26
		for i = 0, slats - 1 do
			local y0 = i * 3.75 / slats
			sheet(shell, Vector3.new(s * (X - 0.01), y0 + 0.062, 0), wide * 3.1, Vector3.new(s * -0.012, 0.062, 0), grey(132), { 0.84, 1.06 })
			sheet(shell, Vector3.new(s * (X - 0.008), y0 + 0.134, 0), wide * 3.1, Vector3.new(0, 0.011, 0), grey(58))
		end
	end
	sheet(shell, Vector3.new(0, H, 0), Vector3.new(X, 0, 0), Vector3.new(0, 0, Z), grey(52))
	for i = -5, 5 do
		-- roof beams
		sheet(shell, Vector3.new(i * 2.4, H - 0.02, 0), Vector3.new(0.07, 0, 0), Vector3.new(0, 0, Z), grey(80))
	end
	shell:part(root, { name = "Shell" })

	-- lamps: rows of tubes along the room. The light itself comes from four long invisible panels.
	local tubes = Mesher.new()
	for _, z in { -6, -3.6, -1.2, 1.2, 3.6, 6 } do
		for i = -3, 3 do
			sheet(tubes, Vector3.new(i * 3.4, H - 0.18, z), Vector3.new(1.45, 0, 0), Vector3.new(0, 0, 0.055), { 0.82, 0.86, 0.9 })
		end
	end
	tubes:part(root, { name = "Tubes", material = Enum.Material.Neon })
	for _, z in { -3.6, -1.2, 1.2, 3.6 } do
		local lamp = Instance.new("Part")
		lamp.Anchored, lamp.CanCollide, lamp.CanQuery, lamp.CanTouch, lamp.CastShadow = true, false, false, false, false
		lamp.Transparency, lamp.Size = 1, Vector3.new(12, 0.05, 0.62) * STUD
		lamp.CFrame = CFrame.new(Vector3.new(0, H - 0.2, z) * STUD)
		local light = Instance.new("SurfaceLight")
		light.Face, light.Angle, light.Range = Enum.NormalId.Bottom, 140, 38
		light.Brightness, light.Shadows = 0.32, false
		light.Color = Color3.fromRGB(244, 246, 250)
		light.Parent = lamp
		lamp.Parent = root
	end

	-- what stands along the two long walls
	local rows = {}
	for _, s in { 1, -1 } do
		local m = Mesher.new()
		cabinets(m, if s > 0 then -5.6 else 1.6, 6, s)
		-- a monitor arm over the cabinets
		local mx = if s > 0 then -3.4 else 3.7
		for i = 0, 1 do
			m:box(mx + i * 0.78, 1.72, s * (Z - 0.12), 0.74, 0.44, 0.04, grey(18))
			m:box(mx + i * 0.78, 1.72, s * (Z - 0.05), 0.12, 0.12, 0.1, FRAME)
		end
		-- tyres: a rack of standing ones and two stacks
		local rx = if s > 0 then 4.2 else -6.4
		for _, y in { 0.08, 0.86, 1.64 } do
			m:box(rx, y, s * (Z - 0.2), 3.2, 0.03, 0.04, STEEL)
			m:box(rx, y, s * (Z - 0.52), 3.2, 0.03, 0.04, STEEL)
			for i = 0, 3 do
				tyre(m, Vector3.new(rx - 1.17 + i * 0.78, y + 0.352, s * (Z - 0.36)), true)
			end
		end
		for _, e in { -1.62, 1.62 } do
			m:box(rx + e, 1.2, s * (Z - 0.2), 0.04, 2.4, 0.04, STEEL)
			m:box(rx + e, 1.2, s * (Z - 0.52), 0.04, 2.4, 0.04, STEEL)
		end
		for i, count in { 4, 3 } do
			for k = 0, count - 1 do
				tyre(m, Vector3.new(rx + s * (2.4 + (i - 1) * 0.86), 0.186 + k * 0.372, s * (Z - 0.6)), false)
			end
		end
		rows[s] = m:part(root, { name = "Bench", shadow = false })
	end
	root.Parent = parent

	local room = { root = root }
	--- Hides what stands along a wall when the camera is at or behind that wall.
	function room.see(eye)
		for s, part in rows do
			part.Transparency = if eye.Z * s > Z - 1.5 then 1 else 0
		end
	end
	return room
end
return Room
