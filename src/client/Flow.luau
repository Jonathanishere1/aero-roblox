--!native
--!optimize 2
-- The air around the car: two stored fields (corner mode and straight mode) solved by AERO for the baseline car, adjusted to the
-- car on screen by how much load each wing carries. Counterpart of aero/src/flow. Axes: x rearwards from the front axle, y to the
-- driver's right, z up, metres. Speeds are shares of the wind speed.
local Assets = require(script.Parent.Assets)
local breathe = Assets.breathe
local readu8, writeu8 = buffer.readu8, buffer.writeu8
local floor, abs, exp, sqrt = math.floor, math.abs, math.exp, math.sqrt

local Flow: any = { version = 0, x0 = -2.6, dx = 0.04, length = 8.96, half = 2.24, height = 2.56 }
local NX, NY, NZ, DX, X0 = 224, 56, 64, 0.04, -2.6
local fields = {}
local now -- the field on show
local scaled, yawV = false, 0
-- how strongly the load ratio of each wing and of the floor acts, by position
local KF, KFz, KR, KRz, KRy, KL, KLz, KLy = {}, {}, {}, {}, {}, {}, {}, {}
local fwM, rwM, floorM, bodyM = 0, 0, 0, 0

--- Reads one stored field. Waits for it. mode: 0 corner, 1 straight.
function Flow.load(mode)
	local name = if mode > 0.5 then "flow_straight" else "flow_corner"
	if fields[name] then
		while fields[name] == "busy" do
			task.wait()
		end
		return fields[name]
	end
	fields[name] = "busy"
	local ok, made = pcall(function()
		local f = Assets.file(name)
		local head, b = f.head, f.data
		assert(head.nx == NX and head.ny == NY and head.nz == NZ, "The stored airflow has another size.")
		local n = NX * NY * NZ
		-- a: the four values of each cell side by side, with surface cells filled in. raw: the same with nothing inside the car
		local a, k, solid = buffer.create(n * 4), buffer.create(n), buffer.create(n)
		for c = 0, 5 do
			local at = c * n
			for r = 0, n - 1, NX do
				local p = 0
				if c < 4 then
					for i = r, r + NX - 1 do
						p = (p + readu8(b, at + i)) % 256
						writeu8(a, i * 4 + c, p)
					end
				else
					local out = if c == 4 then k else solid
					for i = r, r + NX - 1 do
						p = (p + readu8(b, at + i)) % 256
						writeu8(out, i, p)
					end
				end
				if r % (NX * 64) == 0 then
					breathe()
				end
			end
		end
		local raw = buffer.create(n * 4)
		buffer.copy(raw, 0, a)
		for i = 0, n - 1 do
			if readu8(solid, i) == 1 then
				writeu8(raw, i * 4, 108)
				writeu8(raw, i * 4 + 1, 128)
				writeu8(raw, i * 4 + 2, 128)
				writeu8(raw, i * 4 + 3, 136)
			end
		end
		return { a = a, raw = raw, k = k, solid = solid }
	end)
	fields[name] = if ok then made else nil
	if not ok then
		error(made, 0)
	end
	return made
end

local function gauss(x, a)
	return exp(-x * x / (2 * a * a))
end
do
	for i = 0, NX - 1 do
		local x = X0 + (i + 0.5) * DX
		KF[i + 1] = gauss(if x < -0.75 then x + 0.75 else (x + 0.75) * 0.45, 0.55)
		KR[i + 1] = gauss(if x < 3.75 then x - 3.75 else (x - 3.75) * 0.35, 0.6)
		-- under the car, and the rising air it leaves behind the diffuser
		KL[i + 1] = if x < 0.9 then gauss(x - 0.9, 0.25) elseif x < 3.7 then 1 else gauss(x - 3.7, 1.1)
	end
	for k = 0, NZ - 1 do
		local z = (k + 0.5) * DX
		KFz[k + 1], KRz[k + 1] = gauss(z - 0.2, 0.4), gauss(z - 0.8, 0.5)
		KLz[k + 1] = gauss(math.max(0, z - 0.12), 0.16)
	end
	for j = 0, NY - 1 do
		KRy[j + 1] = gauss((j + 0.5) * DX, 1)
		KLy[j + 1] = gauss(math.max(0, (j + 0.5) * DX - 0.55), 0.22)
	end
end
--- Chooses the field and how it is adjusted. o: mode, fw, rw, floor, body (load ratios to the stored car), yaw in radians.
function Flow.publish(o)
	now = Flow.load(o.mode)
	fwM, rwM, floorM, bodyM = o.fw - 1, o.rw - 1, o.floor - 1, o.body - 1
	scaled = abs(fwM) + abs(rwM) + abs(floorM) + abs(bodyM) >= 0.004
	yawV = math.sin(o.yaw)
	Flow.version += 1
	Flow.exact = not scaled and abs(yawV) < 1e-4
end
function Flow.ready()
	return now ~= nil
end

local function strength(i, j, k)
	local f, r, l = KF[i + 1] * KFz[k + 1], KR[i + 1] * KRz[k + 1] * KRy[j + 1], KL[i + 1] * KLz[k + 1] * KLy[j + 1]
	return 1 + fwM * f + rwM * r * (1 - l) + floorM * l * (1 - f) + bodyM * (1 - f) * (1 - r) * (1 - l) * 0.5
end

--- The air at a point: u, v, w, pressure coefficient. nil outside the tunnel. filled: use the values given to surface cells.
local function sample(x: number, y: number, z: number, filled: boolean?): (number?, number, number, number)
	local side = 1
	if y < 0 then
		y, side = -y, -1
	end
	local X, Y, Z = (x - X0) / DX - 0.5, y / DX - 0.5, z / DX - 0.5
	local vk = 1
	if Y < 0 then
		vk = 1 + 2 * Y
		Y = 0
	end
	if Z < 0 then
		Z = 0
	end
	local i, j, k = floor(X), floor(Y), floor(Z)
	if i < 0 or i >= NX - 1 or j >= NY - 1 or k >= NZ - 1 then
		return nil, 0, 0, 0
	end
	local fx, fy, fz = X - i, Y - j, Z - k
	local b: buffer = if filled then now.a else now.raw
	local c0 = (i + NX * (j + NY * k)) * 4
	local c1, c2 = c0 + NX * 4, c0 + NX * NY * 4
	local c3 = c1 + NX * NY * 4
	local gx, gy, gz = 1 - fx, 1 - fy, 1 - fz
	local a, d, e, f = gy * gz, fy * gz, gy * fz, fy * fz
	local w0, w1, w2, w3, w4, w5, w6, w7 = gx * a, fx * a, gx * d, fx * d, gx * e, fx * e, gx * f, fx * f
	local u = w0 * readu8(b, c0)
		+ w1 * readu8(b, c0 + 4)
		+ w2 * readu8(b, c1)
		+ w3 * readu8(b, c1 + 4)
		+ w4 * readu8(b, c2)
		+ w5 * readu8(b, c2 + 4)
		+ w6 * readu8(b, c3)
		+ w7 * readu8(b, c3 + 4)
	local v = w0 * readu8(b, c0 + 1)
		+ w1 * readu8(b, c0 + 5)
		+ w2 * readu8(b, c1 + 1)
		+ w3 * readu8(b, c1 + 5)
		+ w4 * readu8(b, c2 + 1)
		+ w5 * readu8(b, c2 + 5)
		+ w6 * readu8(b, c3 + 1)
		+ w7 * readu8(b, c3 + 5)
	local w = w0 * readu8(b, c0 + 2)
		+ w1 * readu8(b, c0 + 6)
		+ w2 * readu8(b, c1 + 2)
		+ w3 * readu8(b, c1 + 6)
		+ w4 * readu8(b, c2 + 2)
		+ w5 * readu8(b, c2 + 6)
		+ w6 * readu8(b, c3 + 2)
		+ w7 * readu8(b, c3 + 6)
	local p = w0 * readu8(b, c0 + 3)
		+ w1 * readu8(b, c0 + 7)
		+ w2 * readu8(b, c1 + 3)
		+ w3 * readu8(b, c1 + 7)
		+ w4 * readu8(b, c2 + 3)
		+ w5 * readu8(b, c2 + 7)
		+ w6 * readu8(b, c3 + 3)
		+ w7 * readu8(b, c3 + 7)
	u, v, w, p = (u - 108) / 106, (v - 128) / 124 * vk * side, (w - 128) / 124, (p - 136) / 95
	if scaled then
		local m = strength(i, j, k)
		u, v, w, p = 1 + (u - 1) * m, v * m, w * m, p * m
	end
	if yawV ~= 0 then
		v += yawV * (if u < 0 then 0 elseif u > 1.1 then 1.1 else u)
	end
	return u, v, w, p
end
Flow.sample = sample

local function index(x, y, z)
	local i, j, k = floor((x - X0) / DX), floor(abs(y) / DX), math.max(0, floor(z / DX))
	if i < 0 or i >= NX or j >= NY or k >= NZ then
		return nil
	end
	return i + NX * (j + NY * k)
end
--- True inside the car, nil outside the tunnel.
function Flow.solid(x, y, z)
	local c = index(x, y, z)
	return if c then readu8(now.solid, c) == 1 else nil
end
--- Size of the speed fluctuations, as a share of the wind speed.
local function swirl(x: number, y: number, z: number): number
	local X, Y, Z = (x - X0) / DX - 0.5, math.max(0, abs(y) / DX - 0.5), math.max(0, z / DX - 0.5)
	local i, j, k = floor(X), floor(Y), floor(Z)
	if i < 0 or i >= NX - 1 or j >= NY - 1 or k >= NZ - 1 then
		return 0
	end
	local fx, fy, fz, b = X - i, Y - j, Z - k, now.k
	local c = i + NX * (j + NY * k)
	local s = NX * NY
	local l = (readu8(b, c) * (1 - fx) + readu8(b, c + 1) * fx) * (1 - fy) + (readu8(b, c + NX) * (1 - fx) + readu8(b, c + NX + 1) * fx) * fy
	local h = (readu8(b, c + s) * (1 - fx) + readu8(b, c + s + 1) * fx) * (1 - fy) + (readu8(b, c + s + NX) * (1 - fx) + readu8(b, c + s + NX + 1) * fx) * fy
	return (l * (1 - fz) + h * fz) / 510
end
Flow.turbulence = swirl
--- Turning about the flow direction, from -1 to 1.
function Flow.spin(x, y, z)
	local h = DX
	local _, _, a = sample(x, y + h, z)
	local _, _, b = sample(x, y - h, z)
	local _, c = sample(x, y, z + h)
	local _, d = sample(x, y, math.max(0, z - h))
	return math.tanh(((a - b) - (c - d)) / (2 * h) * 0.22)
end

-- ---- colours ----------------------------------------------------------------------------------------------------------------
-- two-sided quantities go from cyan through grey to scarlet; one-sided quantities use a single hue
local RAMP = {
	div = { "#5fe0ff", "#1f9cc4", "#24596b", "#4a4f55", "#8a3a2c", "#e0452f", "#ffb199" },
	amb = { "#17130b", "#4a3510", "#8f6210", "#d8941a", "#ffc45a", "#fff0cf" },
	cya = { "#0c171b", "#154252", "#1f7894", "#35b0d2", "#8be0f4", "#e9fbff" },
	red = { "#1a1b1d", "#4b211c", "#8f2d22", "#dd4430", "#ff8b6d", "#ffe0d5" },
}
local TABLE = {}
for name, list in RAMP do
	local t = { {}, {}, {} }
	for i = 0, 255 do
		local q = i / 255 * (#list - 1)
		local k = math.min(#list - 2, floor(q))
		local c = Color3.fromHex(list[k + 1]):Lerp(Color3.fromHex(list[k + 2]), q - k)
		t[1][i + 1], t[2][i + 1], t[3][i + 1] = c.R, c.G, c.B
	end
	TABLE[name] = t
end
Flow.RAMP = RAMP
local function ramp(t, v)
	local i = if v <= 0 then 1 elseif v >= 1 then 256 else floor(v * 255 + 0.5) + 1
	return t[1][i], t[2][i], t[3][i]
end
function Flow.color(name, v)
	return Color3.new(ramp(TABLE[name], v))
end
local DIV, AMB, CYA, RED = TABLE.div, TABLE.amb, TABLE.cya, TABLE.red
local function smooth(a, b, x)
	local t = (x - a) / (b - a)
	t = if t < 0 then 0 elseif t > 1 then 1 else t
	return t * t * (3 - 2 * t)
end
local function cpT(p)
	return if p < 0 then 0.5 + 0.5 * p / 1.6 else 0.5 + 0.5 * p
end
--- Colour of the air. m: 1 pressure, 4 separation, 5 total pressure lost, 6 speed, 7 turbulence, 8 turning direction, 9 total
--- pressure left. extra: turbulence for 7, turning for 8.
local function air(m, u, v, w, p, extra)
	if m == 1 then
		return ramp(DIV, cpT(p))
	elseif m == 4 then
		return ramp(RED, 1 - smooth(-0.12, 0.9, u) * 0.92)
	elseif m == 5 or m == 9 then
		local h = math.clamp(p + u * u + v * v + w * w, 0, 1)
		return ramp(CYA, if m == 5 then 0.86 - h * 0.8 else 0.1 + 0.75 * h)
	elseif m == 7 then
		return ramp(AMB, math.max(0.12, (extra or 0) / 0.28)) -- calm air is still drawn, a little lighter than the key
	elseif m == 8 then
		return ramp(DIV, 0.5 + (extra or 0) * 0.48)
	end
	return ramp(DIV, 0.5 + 0.72 * (sqrt(u * u + v * v + w * w) - 1))
end
Flow.air = air
--- Colour of the bodywork at a point with outward normal n. m: 1 pressure, 2 drag, 3 downforce, 4 separation, 5 total pressure,
--- 6 speed, 7 turbulence, 8 pressure with the floor from the duct model, 10 total pressure lost. duct: { x0, x1, 32 values }
function Flow.surface(m, x, y, z, nx, ny, nz, duct)
	local h = DX * 1.15
	local px, py, pz = x + nx * h, y + ny * h, z + nz * h
	local u, v, w, p = sample(px, py, pz, true)
	if not u then
		return nil
	end
	if m == 8 then
		if nz < -0.25 and z < 0.3 and x > duct[1] and x < duct[2] and abs(y) < 0.78 then
			local t = (x - duct[1]) / (duct[2] - duct[1]) * 31
			local i = floor(t)
			local list = duct[3]
			p = (list[i + 1] + (list[math.min(i + 1, 31) + 1] - list[i + 1]) * (t - i)) * (1 - 0.62 * smooth(0.25, 0.74, abs(y)))
		end
		m = 1
	end
	if m == 1 then
		return ramp(DIV, cpT(p))
	elseif m == 2 then
		return ramp(DIV, 0.5 - 0.5 * p * nx / 0.9)
	elseif m == 3 then
		return ramp(DIV, 0.5 + 0.5 * p * nz / 1.1)
	elseif m == 5 then
		return ramp(CYA, math.clamp(p + u * u + v * v + w * w, 0, 1.05) / 1.05)
	elseif m == 7 then
		return ramp(AMB, swirl(px, py, pz) / 0.28)
	elseif m == 10 then
		return air(5, u, v, w, p)
	end
	h = DX * 1.2
	local U, V, W = sample(px + nx * h, py + ny * h, pz + nz * h, true)
	if not U then
		U, V, W = u, v, w
	end
	if m == 4 then
		return ramp(RED, 1 - smooth(-0.12, 0.62, U))
	end
	return ramp(DIV, 0.5 + 0.7 * (sqrt(U * U + V * V + W * W) - 1))
end

-- ---- vortices ---------------------------------------------------------------------------------------------------------------
--- Q criterion of every cell (positive where the air turns more than it shears) and the direction of turning. Kept with the field.
local function vortex()
	local f = now
	while f.q == "busy" do
		task.wait()
	end
	if f.q then
		return f.q, f.wx
	end
	f.q = "busy"
	local n = NX * NY * NZ
	local q, wx = buffer.create(n * 4), buffer.create(n * 4)
	local b, s = f.raw, f.solid
	local writef32 = buffer.writef32
	local U, V, SX, SY = 1 / 106 / (2 * DX), 1 / 124 / (2 * DX), NX, NX * NY
	for k = 1, NZ - 2 do
		for j = 0, NY - 2 do
			for i = 1, NX - 2 do
				local c = i + SX * j + SY * k
				-- across the middle the neighbour is the mirror image of the same cell
				local back = if j == 0 then 0 else SX
				if
					readu8(s, c) == 0
					and readu8(s, c - 1) == 0
					and readu8(s, c + 1) == 0
					and readu8(s, c - back) == 0
					and readu8(s, c + SX) == 0
					and readu8(s, c - SY) == 0
					and readu8(s, c + SY) == 0
				then
					local a0, a1 = (c - 1) * 4, (c + 1) * 4
					local b0, b1 = (c - back) * 4, (c + SX) * 4
					local c0, c1 = (c - SY) * 4, (c + SY) * 4
					local ux = (readu8(b, a1) - readu8(b, a0)) * U
					local vx = (readu8(b, a1 + 1) - readu8(b, a0 + 1)) * V
					local wX = (readu8(b, a1 + 2) - readu8(b, a0 + 2)) * V
					local uy = (readu8(b, b1) - readu8(b, b0)) * U
					local v0 = readu8(b, b0 + 1)
					local vy = (readu8(b, b1 + 1) - (if j == 0 then 256 - v0 else v0)) * V
					local wy = (readu8(b, b1 + 2) - readu8(b, b0 + 2)) * V
					local uz = (readu8(b, c1) - readu8(b, c0)) * U
					local vz = (readu8(b, c1 + 1) - readu8(b, c0 + 1)) * V
					local wz = (readu8(b, c1 + 2) - readu8(b, c0 + 2)) * V
					writef32(q, c * 4, -0.5 * (ux * ux + vy * vy + wz * wz) - uy * vx - uz * wX - vz * wy)
					writef32(wx, c * 4, wy - vz)
				end
			end
		end
		breathe()
	end
	f.wx = wx
	f.q = q
	return q, wx
end

-- ---- streamlines ------------------------------------------------------------------------------------------------------------
local seed = 7
local function rnd()
	seed = (seed * 1664525 + 1013904223) % 4294967296
	return seed / 4294967296
end
local function seeds(kind, n)
	local o = {}
	if kind == "rake" then
		local zs = { 0.05, 0.11, 0.18, 0.26, 0.35, 0.45, 0.56, 0.68, 0.81, 0.95, 1.12 }
		local per = math.ceil(n / #zs)
		for r, z in zs do
			local w = if z > 0.9 then 0.75 else 1.12
			for i = 0, per - 1 do
				local t = (i + 0.5 + (if r % 2 == 0 then 0.25 else -0.25)) / per
				table.insert(o, { X0 + 0.15, -w + 2 * w * t, z + (rnd() - 0.5) * 0.02 })
			end
		end
		return o
	elseif kind == "low" then
		for i = 0, n - 1 do
			table.insert(o, { X0 + 0.15, -1.05 + 2.1 * (i + 0.5) / n, 0.03 + 0.08 * rnd() })
		end
		return o
	end
	-- from the vortex cores, or from slow air behind the car
	local sum, id, T = {}, {}, 0
	local q = if kind == "vortex" then vortex() else nil
	local raw, solid = now.raw, now.solid
	for c = 0, NX * NY * NZ - 1, 3 do
		if readu8(solid, c) == 0 then
			local x = X0 + (c % NX + 0.5) * DX
			if x > -1.2 and x < 5.4 then
				local v = 0
				if q then
					v = buffer.readf32(q, c * 4) - 4
				elseif x > 0 then
					local u = (readu8(raw, c * 4) - 108) / 106
					v = if u < 0.35 then 1 - u else 0
				end
				if v > 0 then
					T += v
					table.insert(sum, T)
					table.insert(id, c)
				end
			end
		end
	end
	breathe()
	for _ = 1, if T > 0 then n else 0 do
		local r, a, b = rnd() * T, 1, #sum
		while a < b do
			local m = (a + b) // 2
			if sum[m] < r then
				a = m + 1
			else
				b = m
			end
		end
		local c = id[a]
		local y = (c // NX % NY + rnd()) * DX * (if rnd() < 0.5 then -1 else 1)
		table.insert(o, { X0 + (c % NX + rnd()) * DX, y, (c // (NX * NY) + rnd()) * DX })
	end
	return o
end

--[[ Paths of the air at even time steps. Each is { x, y, z, n, drawn = first and last step inside the bodywork }.
	kind: "rake" (all over), "low" (under the car), "wake", "vortex", "cool" (through the radiators). P: most steps in a path ]]
function Flow.lines(kind, n, P)
	seed = 7
	if kind == "cool" then
		return Flow.coolLines(n, P)
	end
	local both = kind == "vortex" or kind == "wake"
	local dt = if both then 0.022 else 0.031
	local out = {}
	local function trace(s, h, most, xs, ys, zs)
		local x, y, z = s[1], s[2], s[3]
		for _ = 1, most do
			local u, v, w = sample(x, y, z)
			if not u then
				break
			end
			local a, b, c = sample(x + u * h / 2, y + v * h / 2, math.max(0.012, z + w * h / 2))
			if not a or a * a + b * b + c * c < 0.000144 then
				break
			end
			x, y, z = x + a * h, y + b * h, math.max(0.012, z + c * h)
			table.insert(xs, x)
			table.insert(ys, y)
			table.insert(zs, z)
		end
	end
	for l, s in seeds(kind, n) do
		local xs, ys, zs = {}, {}, {}
		if both then
			local a, b, c = {}, {}, {}
			trace(s, -dt, P // 3, a, b, c)
			for i = #a, 1, -1 do
				table.insert(xs, a[i])
				table.insert(ys, b[i])
				table.insert(zs, c[i])
			end
		end
		table.insert(xs, s[1])
		table.insert(ys, s[2])
		table.insert(zs, s[3])
		trace(s, dt, P - #xs, xs, ys, zs)
		if #xs > 8 then
			table.insert(out, { x = xs, y = ys, z = zs, n = #xs })
		end
		if l % 4 == 0 then
			breathe()
		end
	end
	return out, dt
end
--- Air caught by the radiator inlets: followed upstream in the field, drawn through the cores, then followed again from the exit.
function Flow.coolLines(n, P)
	local dt, out = 0.031, {}
	for l = 0, n - 1 do
		local sg, a, b = if l % 2 == 1 then 1 else -1, rnd(), rnd()
		local x, y, z = 0.93, sg * (0.36 + 0.28 * a), 0.46 + 0.12 * b
		local up = { { x, y, z } }
		for _ = 1, 110 do
			local u, v, w = sample(x, y, z)
			if not u then
				break
			end
			local k = math.min(1, if u < 0.2 then 0.2 / math.max(0.05, abs(u) + 0.05) else 1)
			x -= math.max(0.2, u) * dt
			y -= v * dt * k
			z = math.max(0.02, z - w * dt * k)
			table.insert(up, { x, y, z })
			if x < -2.3 then
				break
			end
		end
		local xs, ys, zs = {}, {}, {}
		local function put(q, r, s)
			table.insert(xs, q)
			table.insert(ys, r)
			table.insert(zs, s)
		end
		for i = #up, 1, -1 do
			put(up[i][1], up[i][2], up[i][3])
		end
		local from = #xs
		local K = {
			{ 0.98, sg * (0.36 + 0.28 * a), 0.46 + 0.12 * b },
			{ 1.35, sg * (0.36 + 0.24 * a), 0.42 + 0.12 * b },
			{ 1.75, sg * (0.34 + 0.2 * a), 0.26 + 0.26 * b },
			{ 2.35, sg * (0.24 + 0.12 * a), 0.36 + 0.14 * b },
			{ 2.95, sg * (0.13 + 0.08 * a), 0.42 + 0.1 * b },
			{ 3.45, sg * (0.06 + 0.07 * a), 0.44 + 0.08 * b },
		}
		for q = 1, #K - 1 do
			local p0, p1, p2, p3 = K[math.max(1, q - 1)], K[q], K[q + 1], K[math.min(#K, q + 2)]
			local d = sqrt((p2[1] - p1[1]) ^ 2 + (p2[2] - p1[2]) ^ 2 + (p2[3] - p1[3]) ^ 2)
			local m = math.max(1, math.round(d / (dt * (if q == 2 or q == 3 then 0.3 else 0.55))))
			for i = 1, m do
				local t = i / m
				local function h(u)
					return 0.5
						* (
							2 * p1[u]
							+ (p2[u] - p0[u]) * t
							+ (2 * p0[u] - 5 * p1[u] + 4 * p2[u] - p3[u]) * t * t
							+ (3 * p1[u] - p0[u] - 3 * p2[u] + p3[u]) * t ^ 3
						)
				end
				put(h(1), h(2), h(3))
			end
		end
		local to = #xs
		x, y, z = K[#K][1], K[#K][2], K[#K][3]
		while #xs < P do
			local u, v, w = sample(x, y, z)
			if not u then
				break
			end
			x += math.max(0.25, u) * dt
			y += v * dt
			z = math.max(0.02, z + w * dt)
			put(x, y, z)
		end
		table.insert(out, { x = xs, y = ys, z = zs, n = #xs, from = from, to = to })
		if l % 4 == 0 then
			breathe()
		end
	end
	return out, dt
end

-- ---- surfaces of one value --------------------------------------------------------------------------------------------------
local ED = {
	{ 0, 1, 0 },
	{ 2, 3, 0 },
	{ 4, 5, 0 },
	{ 6, 7, 0 },
	{ 0, 2, 1 },
	{ 1, 3, 1 },
	{ 4, 6, 1 },
	{ 5, 7, 1 },
	{ 0, 4, 2 },
	{ 1, 5, 2 },
	{ 2, 6, 2 },
	{ 3, 7, 2 },
}
--[[ The surface where a quantity passes a level, by surface nets. kind: "q" for vortex cores, "wake" for lost total pressure.
	Returns lists x, y, z, c (turning direction, or speed) and triangles, for the half with y from 0 up; the caller mirrors it. ]]
function Flow.iso(kind, level)
	local n, SX, SY = NX * NY * NZ, NX, NX * NY
	local f = now
	local readf32, writef32 = buffer.readf32, buffer.writef32
	local src, tmp = buffer.create(n * 4), buffer.create(n * 4)
	local wx
	if kind == "q" then
		local q
		q, wx = vortex()
		buffer.copy(src, 0, q)
	else
		for c = 0, n - 1 do
			if readu8(f.solid, c) == 0 then
				local at = c * 4
				local u = (readu8(f.raw, at) - 108) / 106
				local v, w = (readu8(f.raw, at + 1) - 128) / 124, (readu8(f.raw, at + 2) - 128) / 124
				writef32(src, at, 1 - ((readu8(f.raw, at + 3) - 136) / 95 + u * u + v * v + w * w))
			end
			if c % 32768 == 0 then
				breathe()
			end
		end
	end
	for _ = 1, if kind == "q" then 1 else 2 do
		for k = 1, NZ - 2 do
			for j = 0, NY - 2 do
				local r = (j * SX + k * SY) * 4
				local back = if j == 0 then 0 else SX * 4
				for at = r + 4, r + (NX - 2) * 4, 4 do
					writef32(
						tmp,
						at,
						0.4 * readf32(src, at)
							+ 0.1
								* (readf32(src, at - 4) + readf32(src, at + 4) + readf32(src, at - back) + readf32(src, at + SX * 4) + readf32(src, at - SY * 4) + readf32(
									src,
									at + SY * 4
								))
					)
				end
			end
			breathe()
		end
		src, tmp = tmp, src
	end
	local id = {}
	local X, Y, Z, C, T = {}, {}, {}, {}, {}
	local v = table.create(8, 0)
	for k = 0, NZ - 2 do
		-- one row before the middle is included, so that the two halves meet
		for j = -1, NY - 3 do
			for i = 4, NX - 15 do
				local c = i + SX * j + SY * k
				local a0 = if j < 0 then c + SX else c
				local m = 0
				v[1], v[2] = readf32(src, a0 * 4), readf32(src, a0 * 4 + 4)
				v[3], v[4] = readf32(src, (c + SX) * 4), readf32(src, (c + SX) * 4 + 4)
				v[5], v[6] = readf32(src, (a0 + SY) * 4), readf32(src, (a0 + SY) * 4 + 4)
				v[7], v[8] = readf32(src, (c + SX + SY) * 4), readf32(src, (c + SX + SY) * 4 + 4)
				for b = 1, 8 do
					if v[b] > level then
						m += 1
					end
				end
				if m > 0 and m < 8 then
					local cnt, sx, sy, sz = 0, 0, 0, 0
					for _, e in ED do
						local a, b = v[e[1] + 1], v[e[2] + 1]
						if (a > level) ~= (b > level) then
							local r = (level - a) / (b - a)
							sx += e[1] % 2 + (if e[3] == 0 then r else 0)
							sy += e[1] // 2 % 2 + (if e[3] == 1 then r else 0)
							sz += e[1] // 4 + (if e[3] == 2 then r else 0)
							cnt += 1
						end
					end
					local q = #X + 1
					id[c] = q
					X[q], Y[q], Z[q] = X0 + (i + 0.5 + sx / cnt) * DX, (j + 0.5 + sy / cnt) * DX, (k + 0.5 + sz / cnt) * DX
					C[q] = if wx then math.tanh(readf32(wx, a0 * 4) * 0.22) * (if j < 0 then -1 else 1) else (readu8(f.raw, a0 * 4) - 108) / 106
				end
			end
		end
		breathe()
	end
	local O = { { 1, SX, SY }, { SX, SY, 1 }, { SY, 1, SX } }
	for k = 1, NZ - 2 do
		for j = 0, NY - 3 do
			for i = 5, NX - 15 do
				local c = i + SX * j + SY * k
				local s = readf32(src, c * 4) > level
				for _, o in O do
					if (readf32(src, (c + o[1]) * 4) > level) ~= s then
						local a, b, d, e = id[c], id[c - o[2]], id[c - o[2] - o[3]], id[c - o[3]]
						if a and b and d and e then
							local t = #T
							if s then
								T[t + 1], T[t + 2], T[t + 3], T[t + 4], T[t + 5], T[t + 6] = a, b, d, a, d, e
							else
								T[t + 1], T[t + 2], T[t + 3], T[t + 4], T[t + 5], T[t + 6] = a, d, b, a, e, d
							end
						end
					end
				end
			end
		end
		breathe()
	end
	return { x = X, y = Y, z = Z, c = C, t = T }
end

return Flow
