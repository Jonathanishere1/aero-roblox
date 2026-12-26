--!native
--!optimize 2
-- The wind tunnel: the car in a test section with moving air, cutting planes, vortex and wake surfaces, coloured bodywork, wool
-- tufts, pressure needles, flow paint and the tunnel's own equipment. Counterpart of aero/src/three/TunnelScene.tsx.
-- Scene axes in metres: x rearwards (the car's front axle is at -CX), y up, z to the driver's left.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Config = require(Shared.data.Config)
local Parts = require(Shared.data.Parts)
local Aero = require(Shared.engine.Aero)
local Assets = require(script.Parent.Assets)
local Flow = require(script.Parent.Flow)
local Mesher = require(script.Parent.Mesher)
local Pick = require(script.Parent.Pick)
local Rig = require(script.Parent.Rig)
local Sim = require(script.Parent.Sim)
local Stage = require(script.Parent.Stage)
local Store = require(script.Parent.Store)
local STUD, CX, breathe = Assets.STUD, Rig.CX, Assets.breathe
local S = Store.S

local Tunnel: any = { note = "", busy = false }

-- ---- what is on show --------------------------------------------------------------------------------------------------------
S.tun = {
	speed = 250,
	yaw = 0,
	density = 1.2,
	mode = 0,
	flow = "velocity",
	hF = false,
	hR = false,
	particles = true,
	lines = true,
	surface = false,
	shape = false,
	slice = "none",
	sliceAt = 0,
	running = true,
	amount = 1,
	paint = false,
	tufts = false,
	needles = false,
	kit = true,
}
function Tunnel.put(patch)
	local n = table.clone(S.tun)
	for k, v in patch do
		n[k] = v
	end
	Store.set({ tun = n })
end
local function preset(o)
	local n = {
		particles = false,
		lines = false,
		surface = false,
		shape = false,
		slice = "none",
		sliceAt = 0,
		paint = false,
		tufts = false,
		needles = false,
	}
	for k, v in o do
		n[k] = v
	end
	return n
end
--- What each view shows when it is chosen. Every layer can still be switched on or off afterwards.
Tunnel.ORDER = {
	"velocity",
	"pressure",
	"turbulence",
	"separation",
	"vortex",
	"wake",
	"underfloor",
	"drag",
	"downforce",
	"cooling",
}
Tunnel.FLOW = {
	velocity = {
		label = "Velocity",
		text = "Local air speed as a share of the wind speed. Cyan air is slowed, red air is accelerated.",
		scale = { "0.3", "1.0", "1.7" },
		ramp = "div",
		unit = "local speed / wind speed",
		set = preset({ particles = true, lines = true }),
		air = 6,
		surf = 6,
		kind = "rake",
		look = { { -4.9, 2.1, 5.3 }, { 0.35, 0.42, 0 } },
	},
	pressure = {
		label = "Surface pressure",
		text = "Pressure coefficient on the bodywork. Cyan is suction, red is pressure above ambient.",
		scale = { "-1.6", "0", "+1.0" },
		ramp = "div",
		unit = "Cp",
		set = preset({ surface = true, needles = true }),
		air = 1,
		surf = 1,
		kind = "rake",
		look = { { -5.4, 2.7, 4.5 }, { 0.05, 0.3, 0 } },
	},
	turbulence = {
		label = "Turbulence",
		text = "Size of the velocity fluctuations as a share of the wind speed, averaged over the run.",
		scale = { "0", "14", "28 %" },
		ramp = "amb",
		unit = "turbulence intensity",
		set = preset({ slice = "side", sliceAt = 0.82, particles = true }),
		air = 7,
		surf = 7,
		kind = "wake",
		look = { { 1.4, 2.0, 7.6 }, { 1.0, 0.55, 0 } },
		near = 0.95,
	},
	separation = {
		label = "Separation",
		text = "Where the air near the surface has slowed, stopped or turned back. Red means attached flow has been lost.",
		scale = { "attached", "", "reversed" },
		ramp = "red",
		unit = "near-wall speed",
		set = preset({ surface = true, tufts = true, paint = true }),
		air = 4,
		surf = 4,
		kind = "wake",
		look = { { 4.6, 2.1, 4.2 }, { 0.4, 0.4, 0 } },
	},
	vortex = {
		label = "Vortices",
		text = "Surfaces around rotating cores, by Q criterion. The two colours turn in opposite directions seen from behind.",
		scale = { "clockwise", "", "anticlockwise" },
		ramp = "div",
		unit = "direction of rotation",
		set = preset({ shape = true, lines = true }),
		air = 8,
		surf = 1,
		kind = "vortex",
		look = { { 5.9, 2.5, 4.4 }, { 0.9, 0.4, 0 } },
	},
	wake = {
		label = "Wake",
		text = "Air that has lost total pressure. A following car drives into this.",
		scale = { "undisturbed", "", "all lost" },
		ramp = "cya",
		unit = "total pressure lost",
		set = preset({ shape = true, slice = "rear", sliceAt = 4.6 }),
		air = 5,
		surf = 10,
		kind = "wake",
		look = { { 6.9, 2.7, 5.6 }, { 1.3, 0.5, 0 } },
	},
	underfloor = {
		label = "Underfloor",
		text = "Suction under the car, seen through the road. The floor colours come from the duct model and follow the ride heights; the lines come from the solved field.",
		scale = { "-1.6", "0", "+1.0" },
		ramp = "div",
		unit = "Cp",
		set = preset({ surface = true, lines = true, particles = true }),
		air = 6,
		surf = 8,
		kind = "low",
		look = { { -3.9, -4.0, 3.7 }, { 0.25, 0.1, 0.1 } },
		near = 0.92,
	},
	drag = {
		label = "Drag",
		text = "Pressure times the rearward-facing slope of the surface. Red areas hold the car back, cyan areas pull it forward.",
		scale = { "thrust", "0", "drag" },
		ramp = "div",
		unit = "share of drag per area",
		set = preset({ surface = true }),
		air = 6,
		surf = 2,
		kind = "rake",
		look = { { -6.3, 2.1, 4.2 }, { -0.05, 0.22, 0 } },
	},
	downforce = {
		label = "Downforce",
		text = "Pressure times the vertical slope of the surface. Red areas push down, cyan areas lift.",
		scale = { "lift", "0", "downforce" },
		ramp = "div",
		unit = "share of downforce per area",
		set = preset({ surface = true }),
		air = 6,
		surf = 3,
		kind = "rake",
		look = { { -4.7, 5.2, 4.5 }, { -0.1, 0, 0.15 } },
	},
	cooling = {
		label = "Cooling air",
		text = "Total pressure arriving at the inlets, and the path through the radiators. The part inside the bodywork is drawn, not solved.",
		scale = { "0", "0.5", "1.0" },
		ramp = "cya",
		unit = "total pressure coefficient",
		set = preset({ surface = true, lines = true, particles = true }),
		air = 9,
		surf = 5,
		kind = "cool",
		look = { { -3.9, 2.0, 4.0 }, { 0.2, 0.4, 0 } },
	},
}
local FLOW = Tunnel.FLOW
function Tunnel.setFlow(flow)
	local n = table.clone(FLOW[flow].set)
	n.flow = flow
	Tunnel.put(n)
	Tunnel.look(flow)
end
function Tunnel.look(flow, now)
	local v = FLOW[flow].look
	Stage.look(Vector3.new(unpack(v[1])), Vector3.new(unpack(v[2])), { floor = flow ~= "underfloor", now = now, long = true, near = FLOW[flow].near or 0.76 })
end

--- Loads at the attitude used everywhere in this lab: the settled ride heights unless they have been fixed by hand.
local pointKey, pointNow = {}, {}
function Tunnel.point(cfg)
	local T = S.tun
	local key = table.concat({ Config.configHash(cfg), T.speed, T.density, T.mode, T.yaw, tostring(T.hF), tostring(T.hR) }, "|")
	for i = 1, 2 do
		if pointKey[i] == key then
			return pointNow[i]
		end
	end
	local p = Store.platform(cfg, T.speed / 3.6, T.density, T.mode)
	local hF, hR = T.hF or p.hF, T.hR or p.hR
	local r = Aero.evalAero(Sim.model(cfg), { hF = hF, hR = hR, mode = T.mode, yaw = math.rad(T.yaw), detail = true })
	local out = { r = r, hF = hF, hR = hR, q = 0.5 * T.density * (T.speed / 3.6) ^ 2, unc = Aero.aeroUncertainty(r) }
	pointKey[2], pointNow[2] = pointKey[1], pointNow[1]
	pointKey[1], pointNow[1] = key, out
	return out
end

-- ---- the room ---------------------------------------------------------------------------------------------------------------
local root = Instance.new("Folder")
root.Name = "Tunnel"
local room, below, belt, beltHome, floorParts = nil, nil, {}, {}, {}
local clock, act = 0, 0

--- A flat panel facing one way, coloured point by point. Seen from behind it is not drawn, so the view stays open from any side.
local function panel(M, at, u, v, normal, nu, nv, color)
	local id = {}
	for b = 0, nv do
		for a = 0, nu do
			local p = at + u * (a / nu) + v * (b / nv)
			local r, g, bl = color(p)
			id[b * (nu + 1) + a] = M:v(p.X, p.Y, p.Z, normal.X, normal.Y, normal.Z, r, g, bl)
		end
	end
	local flip = u:Cross(v):Dot(normal) < 0
	for b = 0, nv - 1 do
		for a = 0, nu - 1 do
			local q = b * (nu + 1) + a
			M:quad(id[q], id[q + 1], id[q + nu + 1], id[q + nu + 2], flip)
		end
	end
end
--- Plain dark surroundings. They stand before anything else is built, so that nothing of the sky shows around the open side.
local function surround()
	local far, size = 60, 121
	for _, q in
		{
			{ Vector3.new(size, size, 0.4), Vector3.new(0, 0, far) },
			{ Vector3.new(size, size, 0.4), Vector3.new(0, 0, -far) },
			{ Vector3.new(0.4, size, size), Vector3.new(far, 0, 0) },
			{ Vector3.new(0.4, size, size), Vector3.new(-far, 0, 0) },
			{ Vector3.new(size, 0.4, size), Vector3.new(0, far, 0) },
			{ Vector3.new(size, 0.4, size), Vector3.new(0, -far, 0) },
		}
	do
		Stage.block(room, q[1], CFrame.new(q[2]), Color3.fromRGB(9, 10, 12), { material = Enum.Material.Neon, shadow = false }).Name = "Dark"
	end
end
local function buildRoom()
	room = Instance.new("Folder")
	room.Name = "Section"
	surround()
	room.Parent = root
	root.Parent = Stage.world
	local X = { -6, 8 }
	local W, H = 2.8, 3.01
	local function glow(x, k)
		return k * math.clamp((7.4 - math.abs(x - 1)) / 5.4, 0, 1)
	end
	local M, L = Mesher.new(), Mesher.new()
	for _, s in { 1, -1 } do
		-- side walls: one looks towards the driver's right, the other towards the left
		local n = Vector3.new(0, 0, -s)
		panel(M, Vector3.new(X[1], 0, s * W), Vector3.new(14, 0, 0), Vector3.new(0, H, 0), n, 40, 24, function(p)
			local k = 1 - 0.35 * math.abs(p.X - 1) / 7
			local g = glow(p.X, math.exp(-math.abs(p.Y - 2.52) * 3.2))
			return 0.026 * k + 0.03 * g, 0.03 * k + 0.055 * g, 0.034 * k + 0.064 * g
		end)
		local function flat(x0, x1, y0, y1, out, r, g, b)
			panel(M, Vector3.new(x0, y0, s * (W - out)), Vector3.new(x1 - x0, 0, 0), Vector3.new(0, y1 - y0, 0), n, 1, 1, function()
				return r, g, b
			end)
		end
		for i = 0, 10 do
			local x = X[1] + i * 1.4
			flat(x - 0.004, x + 0.004, 0, H, 0.004, 0.046, 0.05, 0.054)
		end
		for _, y in { 0.5, 1.7, 2.9 } do
			flat(X[1], X[2], y - 0.004, y + 0.004, 0.004, 0.046, 0.05, 0.054)
		end
		-- slots that let the air bulge around the car
		for i = 0, 4 do
			local y = 0.3 + i * 0.14
			flat(-4.6, 6.6, y - 0.018, y + 0.018, 0.005, 0.006, 0.007, 0.008)
		end
		for _, x in { -1.8, 1, 3.8 } do
			flat(x - 0.644, x + 0.644, 1.496, 2.064, 0.006, 0.08, 0.092, 0.1)
			flat(x - 0.62, x + 0.62, 1.52, 2.04, 0.008, 0.006, 0.013, 0.017)
		end
		panel(L, Vector3.new(-5.6, 2.5, s * (W - 0.01)), Vector3.new(13.2, 0, 0), Vector3.new(0, 0.046, 0), n, 24, 1, function(p)
			local k = 0.25 + 0.75 * glow(p.X, 1)
			return 0.6 * k, 0.78 * k, 0.84 * k
		end)
		panel(L, Vector3.new(-5.6, H - 0.01, s * 1.5 - 0.04), Vector3.new(13.2, 0, 0), Vector3.new(0, 0, 0.08), -Vector3.yAxis, 24, 1, function(p)
			local k = 0.25 + 0.75 * glow(p.X, 1)
			return 0.6 * k, 0.78 * k, 0.84 * k
		end)
	end
	panel(M, Vector3.new(X[1], H, -W), Vector3.new(14, 0, 0), Vector3.new(0, 0, 2 * W), -Vector3.yAxis, 40, 24, function(p)
		local g = glow(p.X, math.exp(-math.abs(math.abs(p.Z) - 1.5) * 2.6))
		return 0.02 + 0.03 * g, 0.024 + 0.055 * g, 0.027 + 0.064 * g
	end)
	-- the honeycomb the air comes through, and the vanes it leaves by
	local function fade(p)
		return math.clamp(1.1 - Vector2.new((p.Y - 1.5) * 1, p.Z * 0.7).Magnitude / 3.3, 0, 1)
	end
	local inlet = Vector3.xAxis
	panel(M, Vector3.new(X[1], 0, -W), Vector3.new(0, 0, 2 * W), Vector3.new(0, H, 0), inlet, 8, 6, function(p)
		local k = fade(p)
		return 0.075 * k, 0.095 * k, 0.103 * k
	end)
	local a = 0.12
	for row = 0, math.floor((H - 0.2) / (a * 0.866)) do
		for col = 0, math.floor((2 * W - 0.3) / a) do
			local z, y = -W + 0.2 + col * a + (row % 2) * a / 2, 0.16 + row * a * 0.866
			if z < W - 0.12 and y < H - 0.12 then
				local k = fade(Vector3.new(0, y, z))
				local c = M:v(X[1] + 0.01, y, z, 1, 0, 0, 0.006 * k, 0.009 * k, 0.011 * k)
				local ring = {}
				for q = 0, 5 do
					local t = q * math.pi / 3
					ring[q + 1] = M:v(X[1] + 0.01, y + math.cos(t) * a * 0.52, z + math.sin(t) * a * 0.52, 1, 0, 0, 0.006 * k, 0.009 * k, 0.011 * k)
				end
				for q = 1, 6 do
					M:tri(c, ring[q], ring[q % 6 + 1])
				end
			end
		end
	end
	for i = 0, 19 do
		local z = -W + i * 0.28
		panel(M, Vector3.new(X[2], 0, z), Vector3.new(0, 0, 0.28), Vector3.new(0, H, 0), -Vector3.xAxis, 3, 6, function(p)
			local t = (p.Z - z) / 0.28
			local k = fade(p) * math.clamp(1.1 - t * 1.6, 0.06, 1)
			return 0.07 * k, 0.085 * k, 0.092 * k
		end)
	end
	M:part(room, { name = "Walls", material = Enum.Material.Neon })
	L:part(room, { name = "Lamps", material = Enum.Material.Neon })

	-- the road: a fixed floor, a moving belt with marks every half metre, and a turntable ring with degree marks
	local under = Instance.new("Folder")
	under.Name = "Road"
	under.Parent = room
	floorParts = { under }
	-- with the road taken away, light comes from below
	below = Instance.new("Folder")
	for _, x in { -1.3, 1.9 } do
		local at = { transparency = 1, shadow = false }
		local p = Stage.block(below, Vector3.one * 0.05, CFrame.new(x, -1.7, 0), Color3.new(1, 1, 1), at)
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color, l.Shadows = 34, 2.2, Color3.fromRGB(236, 243, 250), false
		l.Parent = p
	end
	local grey = Color3.fromRGB(27, 29, 31)
	local none = { shadow = false }
	for _, s in { 1, -1 } do
		Stage.block(under, Vector3.new(14, 0.1, 1.48), CFrame.new(1, -0.05, s * 2.06), grey, none)
		-- the ground goes on past the open side, so the test section does not look like a floating slab
		local dark = Color3.fromRGB(13, 14, 16)
		Stage.block(under, Vector3.new(60, 0.1, 27), CFrame.new(1, -0.052, s * 16.3), dark, none)
		Stage.block(under, Vector3.new(23, 0.1, 5.7), CFrame.new(1 + s * 18.5, -0.052, 0), dark, none)
		Stage.block(under, Vector3.new(14, 0.004, 0.012), CFrame.new(1, 0.001, s * 1.32), Color3.fromRGB(70, 118, 130), none)
		Stage.block(under, Vector3.new(14, 0.004, 0.026), CFrame.new(1, 0.0005, s * 1.36), Color3.fromRGB(64, 68, 71), none)
		for i = 0, 9 do
			Stage.block(under, Vector3.new(0.005, 0.003, 1.4), CFrame.new(-5.6 + i * 1.4, 0.001, s * 2.08), Color3.fromRGB(15, 16, 17), none)
		end
	end
	Stage.block(under, Vector3.new(14, 0.1, 2.64), CFrame.new(1, -0.0502, 0), Color3.fromRGB(17, 18, 20), none)
	Stage.block(under, Vector3.new(0.4, 0.003, 3), CFrame.new(-4.15, 0.0012, 0), Color3.fromRGB(44, 47, 49), none)
	for i = 0, 11 do
		Stage.block(under, Vector3.new(0.012, 0.003, 2.96), CFrame.new(-4.32 + i * 0.031, 0.0016, 0), Color3.fromRGB(12, 13, 14), none)
	end
	local R = Mesher.new()
	for i = 0, 143 do
		local t0, t1 = i / 144 * 2 * math.pi, (i + 1) / 144 * 2 * math.pi
		local big = i % 12 == 0
		local function put(r0, r1, a0, a1, r, g, b)
			local p = {}
			for q, e in { { r0, a0 }, { r1, a0 }, { r0, a1 }, { r1, a1 } } do
				local x, z = math.cos(e[2]) * e[1], math.sin(e[2]) * e[1]
				if math.abs(z) < 1.38 then
					return
				end
				p[q] = R:v(x, 0.002, z, 0, 1, 0, r, g, b)
			end
			R:quad(p[1], p[2], p[3], p[4], true)
		end
		put(2.614, 2.626, t0, t1, 0.1, 0.12, 0.13)
		if i % 2 == 0 then
			put(if big then 2.49 else 2.56, 2.614, t0 - 0.0016, t0 + 0.0016, 0.16, 0.19, 0.2)
		end
	end
	R:part(under, { name = "Ring" })
	table.clear(belt)
	table.clear(beltHome)
	for i = 0, 27 do
		for _, s in { 1, -1 } do
			table.insert(
				belt,
				Stage.block(under, Vector3.new(0.012, 0.003, 0.24), CFrame.new(-5.95 + i * 0.5, 0.0012, s * 1.19), Color3.fromRGB(104, 106, 108), none)
			)
			table.insert(beltHome, belt[#belt].CFrame)
		end
	end
end

-- ---- moving air -------------------------------------------------------------------------------------------------------------
-- Each path is a chain of beams. Every beam covers a whole number of dashes in time, so the dashes travel at the local air speed
-- and run on from one beam to the next. Roblox moves them; nothing is recalculated while the air runs.
local PERIOD = 12 -- steps between dashes
local airPart, beams, points = nil, {}, {}
local airRate = 0
local dashes = {}
local function dashImage(particles, lines)
	local key = `{particles}{lines}`
	if not dashes[key] then
		local W, H = 64, 16
		local b = buffer.create(W * H * 4)
		for y = 0, H - 1 do
			local a = math.abs((y + 0.5) / H * 2 - 1)
			local across = math.clamp(1 - a * a, 0, 1)
			local thin = math.clamp(1.4 - a * 5, 0, 1)
			for x = 0, W - 1 do
				local t = (x + 0.5) / W
				local along = math.clamp((0.24 - math.abs(t - 0.5)) / 0.12, 0, 1)
				local v = 0
				if particles then
					v = along * across
				end
				if lines then
					v = math.max(v, thin * (if particles then 0.2 else 0.34 + 0.4 * along))
				end
				buffer.writeu32(b, (y * W + x) * 4, 16777215 + (v * 255 // 1) * 16777216)
			end
		end
		dashes[key] = Assets.finished(function()
			return AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
		end, function(img)
			img:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), b)
		end)
	end
	return dashes[key]
end
local usedB, usedA = 0, 0
local function takePoint(pos, dir)
	usedA += 1
	local a = points[usedA]
	if not a then
		a = Instance.new("Attachment")
		a.Parent = airPart
		points[usedA] = a
	end
	local up = if math.abs(dir.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	a.CFrame = CFrame.fromMatrix(pos, dir, up:Cross(dir).Unit:Cross(dir) * -1)
	return a
end
local function takeBeam()
	usedB += 1
	local b = beams[usedB]
	if not b then
		b = Instance.new("Beam")
		b.FaceCamera = true
		b.LightEmission, b.LightInfluence = 0.75, 0
		b.TextureMode = Enum.TextureMode.Stretch
		b.Parent = airPart
		beams[usedB] = b
	end
	return b
end
local function toScene(x, y, z)
	return Vector3.new(x - CX, z, -y) * STUD
end
local function airSpeed()
	local T = S.tun
	local v = if T.running then airRate * (0.5 + 1.9 * T.speed / 250) else 0
	for i = 1, usedB do
		beams[i].TextureSpeed = v
	end
end
local function buildAir(T, stale)
	local D = FLOW[T.flow]
	local few = if UserInputService.TouchEnabled then 0.5 else 1
	local n = (if D.kind == "rake" then 210 elseif D.kind == "low" then 66 elseif D.kind == "cool" then 52 else 120) * T.amount * few
	local lines, dt = Flow.lines(D.kind, math.max(4, math.round(n)), if D.kind == "cool" then 400 else 290)
	if stale() then
		return false
	end
	airRate = 1 / dt / PERIOD
	local mode = D.air
	local dim = if T.surface and T.flow ~= "underfloor" and T.flow ~= "cooling" then 0.5 else 1
	local image = dashImage(T.particles, T.lines)
	if not airPart then
		airPart = Stage.block(root, Vector3.new(0.01, 0.01, 0.01), CFrame.identity, Color3.new(), { transparency = 1, shadow = false })
		airPart.Name = "Air"
	end
	usedA, usedB = 0, 0
	local speed = if T.running then airRate * (0.5 + 1.9 * T.speed / 250) else 0
	for l, q in lines do
		local X, Y, Z, last = q.x, q.y, q.z, (q.n - 1) // PERIOD * PERIOD
		local phase = (l * 0.61803) % 1
		local function tangent(i)
			local a, b = math.max(1, i - 1), math.min(q.n, i + 1)
			return toScene(X[b], Y[b], Z[b]) - toScene(X[a], Y[a], Z[a]), b - a
		end
		local function shade(i)
			local x, y, z = X[i], Y[i], Z[i]
			if q.from and i > q.from and i <= q.to then
				return Flow.color("cya", 0.5), 0.8
			end
			local u, v, w, p = Flow.sample(x, y, z, true)
			if not u then
				return Color3.new(0.3, 0.3, 0.3), 0
			end
			local extra = if mode == 7 then Flow.turbulence(x, y, z) elseif mode == 8 then Flow.spin(x, y, z) else 0
			local away = math.clamp(math.sqrt((u - 1) ^ 2 + v * v + w * w) * 2.4, 0, 1)
			local ends = math.clamp((i - 1) / 12, 0, 1) * math.clamp((q.n - i) / 18, 0, 1)
			local r, g, bl = Flow.air(mode, u, v, w, p, extra)
			return Color3.new(math.min(1, r * 1.3), math.min(1, g * 1.3), math.min(1, bl * 1.3)), ends * (0.42 + 0.58 * away) * dim
		end
		local i = 1
		local d, span = tangent(1)
		local a0 = if last >= PERIOD then takePoint(toScene(X[1], Y[1], Z[1]), d.Unit) else nil
		local h0 = d.Magnitude / span
		local c0, t0 = shade(1)
		while i + PERIOD <= last + 1 do
			-- the longest stretch that one curve still follows
			local m, e, h1 = PERIOD, nil, 0
			for _, try in { 96, 48, 24, 12 } do
				if i + try <= last + 1 then
					local j = i + try
					local d1, s1 = tangent(j)
					local P0, P3 = toScene(X[i], Y[i], Z[i]), toScene(X[j], Y[j], Z[j])
					local P1, P2 = P0 + d.Unit * (h0 * try / 3), P3 - d1 / s1 * (try / 3)
					local fits = true
					if try > PERIOD then
						for _, t in { 0.25, 0.5, 0.75 } do
							local o = 1 - t
							local at = P0 * (o * o * o) + P1 * (3 * o * o * t) + P2 * (3 * o * t * t) + P3 * (t * t * t)
							local k = i + math.round(t * try)
							if (at - toScene(X[k], Y[k], Z[k])).Magnitude > 0.035 then
								fits = false
								break
							end
						end
					end
					if fits or try == PERIOD then
						m, e, h1 = try, d1, d1.Magnitude / s1
						break
					end
				end
			end
			local j = i + m
			local a1 = takePoint(toScene(X[j], Y[j], Z[j]), if e.Magnitude > 1e-6 then e.Unit else Vector3.xAxis)
			local b = takeBeam()
			b.Attachment0, b.Attachment1 = a0, a1
			b.CurveSize0, b.CurveSize1 = h0 * m / 3, h1 * m / 3
			b.Segments = math.clamp(m // 4, 3, 14)
			local c1, t1 = shade(j)
			local cm, tm = shade(i + m // 2)
			b.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, c0),
				ColorSequenceKeypoint.new(0.5, cm),
				ColorSequenceKeypoint.new(1, c1),
			})
			b.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1 - t0),
				NumberSequenceKeypoint.new(0.5, 1 - tm),
				NumberSequenceKeypoint.new(1, 1 - t1),
			})
			local w = (if q.from then 0.013 else 0.018) * STUD
			b.Width0, b.Width1 = w, w
			b.TextureContent = image
			b.TextureLength = m / PERIOD
			b.TextureSpeed = speed
			b:SetTextureOffset(phase)
			b.Enabled = true
			i, a0, h0, c0, t0, d = j, a1, h1, c1, t1, e
		end
		if l % 6 == 0 then
			breathe()
		end
	end
	for i = usedB + 1, #beams do
		beams[i].Enabled = false
	end
	airPart.Parent = root
	airSpeed() -- the wind may have been changed or stopped in the meantime
	return true
end

-- ---- cutting planes --------------------------------------------------------------------------------------------------------
local planes, planeImage = {}, nil
local STEP = 0.0125
local function drawPlane(axis, at, mode)
	local L, W, H = 8.46, 4.38, 2.1
	local w, h = if axis == "rear" then W else L, if axis == "top" then W else H
	local nx, ny = math.floor(w / STEP), math.floor(h / STEP)
	local b = buffer.create(nx * ny * 4)
	local above = table.create(nx, -99)
	for r = 0, ny - 1 do
		local vv = (r + 0.5) / ny
		local left = -99
		for c = 0, nx - 1 do
			local uu = (c + 0.5) / nx
			local x, y, z
			if axis == "side" then
				x, y, z = Flow.x0 + 0.25 + uu * w, at, (1 - vv) * h
			elseif axis == "top" then
				x, y, z = Flow.x0 + 0.25 + uu * w, (0.5 - vv) * h, at
			else
				x, y, z = at, (uu - 0.5) * w, (1 - vv) * h
			end
			local u, v, ww, p = Flow.sample(x, y, z)
			if u and not Flow.solid(x, y, z) then
				local extra = if mode == 7 then Flow.turbulence(x, y, z) elseif mode == 8 then Flow.spin(x, y, z) else 0
				local red, g, bl = Flow.air(mode, u, v, ww, p, extra)
				local total = p + u * u + v * v + ww * ww
				local sp = math.sqrt(u * u + v * v + ww * ww)
				local value = if mode == 1 then p * 5 elseif mode == 7 then extra * 44 elseif mode == 5 then total * 8 else sp * 10
				local dv = if mode == 7
					then math.clamp((extra * 2 - 0.02) / 0.2, 0, 1)
					elseif mode == 5 then math.clamp((1 - total - 0.04) / 0.36, 0, 1)
					else math.clamp(math.sqrt((u - 1) ^ 2 + v * v + ww * ww) * 3, 0, 1)
				-- a brighter line wherever the value passes a round number
				local q = (value + 0.5) // 1
				local k = if q ~= left and left > -90 or q ~= above[c + 1] and above[c + 1] > -90 then 1 + 0.28 * dv else 1
				left, above[c + 1] = q, q
				local edge = if axis == "side" then uu elseif axis == "top" then math.min(uu, 1 - uu) else math.min(uu, 1 - uu)
				local a = (0.16 + 0.72 * dv) * math.clamp(math.min(edge, 1 - uu) / 0.06, 0, 1)
				buffer.writeu32(
					b,
					(r * nx + c) * 4,
					(math.min(1, red * k) * 255) // 1
						+ ((math.min(1, g * k) * 255) // 1) * 256
						+ ((math.min(1, bl * k) * 255) // 1) * 65536
						+ ((a * 255) // 1) * 16777216
				)
			else
				left, above[c + 1] = -99, -99
			end
		end
		breathe()
	end
	return b, nx, ny, w, h
end
local function placePlane(i, axis, at, w, h, content, nx, ny)
	local q = planes[i]
	if not q then
		local part = Stage.block(root, Vector3.one * 0.01, CFrame.identity, Color3.new(), { transparency = 1, shadow = false })
		part.Name = "Plane"
		q = { part = part, images = {} }
		for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
			local g = Instance.new("SurfaceGui")
			g.Face, g.LightInfluence, g.Brightness = face, 0, 1.1
			g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			g.Active = false
			g.Parent = part
			local im = Instance.new("ImageLabel")
			im.BackgroundTransparency, im.BorderSizePixel, im.Size = 1, 0, UDim2.fromScale(1, 1)
			im.Parent = g
			table.insert(q.images, { g, im, face == Enum.NormalId.Front })
		end
		planes[i] = q
	end
	q.part.Size = Vector3.new(w, h, 0.004) * STUD
	local turn = if axis == "side" then CFrame.identity elseif axis == "top" then CFrame.Angles(-math.pi / 2, 0, 0) else CFrame.Angles(0, math.pi / 2, 0)
	local mid = if axis == "side"
		then toScene(Flow.x0 + 0.25 + w / 2, at, h / 2)
		elseif axis == "top" then toScene(Flow.x0 + 0.25 + w / 2, 0, at)
		else toScene(at, 0, h / 2)
	q.part.CFrame = CFrame.new(mid) * turn
	for _, e in q.images do
		e[1].CanvasSize = Vector2.new(nx, ny)
		e[2].ImageContent = content
		-- the far side shows the same picture the other way round
		e[2].ImageRectOffset = if e[3] then Vector2.new(nx, 0) else Vector2.zero
		e[2].ImageRectSize = if e[3] then Vector2.new(-nx, ny) else Vector2.zero
	end
	q.part.Parent = root
end
local SCAN = { -0.55, 0.55, 1.7, 2.85, 4.2, 5.5 }
local function buildPlanes(T, stale)
	local list = if T.slice == "none" then {} elseif T.slice == "scan" then SCAN else { T.sliceAt }
	local axis = if T.slice == "scan" then "rear" else T.slice
	for i, at in list do
		local b, nx, ny, w, h = drawPlane(axis, at, FLOW[T.flow].air)
		if stale() then
			return false
		end
		local content
		if T.slice == "scan" then
			content = Assets.finished(function()
				return AssetService:CreateEditableImage({ Size = Vector2.new(nx, ny) })
			end, function(img)
				img:WritePixelsBuffer(Vector2.zero, Vector2.new(nx, ny), b)
			end)
		else
			-- the movable plane keeps one picture that can be changed
			if planeImage and planeImage.Size ~= Vector2.new(nx, ny) then
				planeImage:Destroy()
				planeImage = nil
			end
			planeImage = planeImage or AssetService:CreateEditableImage({ Size = Vector2.new(nx, ny) })
			if not planeImage then
				error("Roblox has no memory left for the cutting plane.", 0)
			end
			planeImage:WritePixelsBuffer(Vector2.zero, Vector2.new(nx, ny), b)
			content = Content.fromObject(planeImage)
		end
		placePlane(i, axis, at, w, h, content, nx, ny)
	end
	for i = #list + 1, #planes do
		planes[i].part.Parent = nil
	end
	return true
end

-- ---- vortex and wake surfaces -----------------------------------------------------------------------------------------------
local shapes = {}
local function drop(list)
	for _, p in list do
		p:Destroy()
	end
	table.clear(list)
end
local function lin(r, g, b)
	return r ^ 2.2, g ^ 2.2, b ^ 2.2
end
local function buildShape(T, stale)
	if not T.shape then
		drop(shapes)
		return true
	end
	local kind = if T.flow == "vortex" then "q" else "wake"
	local I = Flow.iso(kind, if kind == "q" then 9 / T.amount else 0.42 / math.sqrt(T.amount))
	if stale() then
		return false
	end
	local n = #I.x
	local NXs, NYs, NZs = table.create(n, 0), table.create(n, 0), table.create(n, 0)
	for i = 1, #I.t, 3 do
		local a, b, c = I.t[i], I.t[i + 1], I.t[i + 2]
		local ux, uy, uz = I.x[b] - I.x[a], I.y[b] - I.y[a], I.z[b] - I.z[a]
		local vx, vy, vz = I.x[c] - I.x[a], I.y[c] - I.y[a], I.z[c] - I.z[a]
		local x, y, z = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		for _, q in { a, b, c } do
			NXs[q] += x
			NYs[q] += y
			NZs[q] += z
		end
	end
	local made = {}
	for _, s in { 1, -1 } do
		local M, id = Mesher.new(), {}
		local function finish()
			local p = M:part(nil, {
				name = "Surface",
				transparency = if kind == "q" then 0.22 else 0.8,
				double = true,
				material = Enum.Material.SmoothPlastic,
			})
			if p then
				table.insert(made, p)
			end
			M, id = Mesher.new(), {}
		end
		local function vertex(i)
			if not id[i] then
				local l = math.max(1e-12, math.sqrt(NXs[i] ^ 2 + NYs[i] ^ 2 + NZs[i] ^ 2))
				local r, g, b
				if kind == "q" then
					local c = I.c[i] * s
					local t = math.clamp(math.abs(c) / 0.35, 0, 1)
					r, g, b = Flow.color("div", 0.5 + 0.36 * math.sign(c) * t * t * (3 - 2 * t)):ToHSV()
					local q = Color3.fromHSV(r, g, b)
					r, g, b = q.R, q.G, q.B
				else
					local q = Flow.color("cya", 0.18 + 0.5 * math.clamp(I.c[i], 0, 1))
					r, g, b = q.R, q.G, q.B
				end
				r, g, b = lin(r, g, b)
				id[i] = M:v(I.x[i] - CX, I.z[i], -I.y[i] * s, NXs[i] / l, NZs[i] / l, -NYs[i] / l * s, r, g, b)
			end
			return id[i]
		end
		for i = 1, #I.t, 3 do
			local a, b, c = vertex(I.t[i]), vertex(I.t[i + 1]), vertex(I.t[i + 2])
			if s < 0 then
				b, c = c, b
			end
			M:tri(a, b, c)
			if #M.t > 18000 * 3 or M.count > 50000 then
				finish()
			end
			if i % 6000 == 1 then
				breathe()
			end
		end
		finish()
		if stale() then
			drop(made)
			return false
		end
	end
	drop(shapes)
	for _, p in made do
		p.Parent = root
		table.insert(shapes, p)
	end
	return true
end

-- ---- the bodywork -----------------------------------------------------------------------------------------------------------
local tinted = {}
local function untint()
	local c = Rig.car()
	for it in tinted do
		if it.plain then
			it.part:Destroy()
			it.part, it.plain = it.plain, nil
			if it.shown then
				it.part.Transparency = it.shown
				it.part.Parent = if it.shown >= 1 then nil else it.home
			end
		end
	end
	table.clear(tinted)
	if c then
		c:gather()
	end
end
--- Waits until every part of the car has been placed.
local function placed(c)
	local at = os.clock()
	while #c.frames < #c.items and os.clock() - at < 2 do
		task.wait()
	end
	return #c.frames == #c.items
end
local function buildTint(T, P, stale)
	if not T.surface then
		untint()
		return true
	end
	local c = Rig.car()
	if not placed(c) then
		return false
	end
	local m = FLOW[T.flow].surf
	local f = P.r.floor
	local cp = {}
	for i = 0, 31 do
		cp[i + 1] = f.cp[math.floor(i / 31 * (#f.cp - 1) + 0.5) + 1]
	end
	local duct = { f.x[1], f.x[#f.x], cp }
	local list = {}
	for i, it in c.items do
		if it.corner == 0 and it.shown and it.shown < 1 and it.finish ~= "glow" then
			table.insert(list, { it, c.frames[i] })
		end
	end
	table.sort(list, function(a, b)
		return a[2].X < b[2].X
	end)
	for k, q in list do
		local it, cf = q[1], q[2]
		local e = it.mesh
		local mx, my, mz = (e.lo.X + e.hi.X) / 2, (e.lo.Y + e.hi.Y) / 2, (e.lo.Z + e.hi.Z) / 2
		local ox, oy, oz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		ox, oy, oz = ox / STUD + CX, oy / STUD, oz / STUD
		local X, Y, Z = e.x, e.y, e.z
		local part = Assets.build(e, false, function(i, nx, ny, nz, ao)
			local x, y, z = X[i] - mx, Y[i] - my, Z[i] - mz
			local wx, wy, wz = ox + r00 * x + r01 * y + r02 * z, oy + r10 * x + r11 * y + r12 * z, oz + r20 * x + r21 * y + r22 * z
			local ax, ay, az = r00 * nx + r01 * ny + r02 * nz, r10 * nx + r11 * ny + r12 * nz, r20 * nx + r21 * ny + r22 * nz
			local r, g, b = Flow.surface(m, wx, -wz, wy, ax, -az, ay, duct)
			if not r then
				return 0.29, 0.31, 0.33
			end
			local sh = 0.5 + 0.5 * ao
			return r * sh, g * sh, b * sh
		end)
		if stale() or not it.part or not it.part.Parent and it.shown < 1 and not c.config then
			part:Destroy()
			return false
		end
		if it.plain then
			it.part:Destroy()
		else
			it.plain = it.part
			it.plain.Parent = nil
		end
		it.part = part
		tinted[it] = true
		part.CFrame = cf
		part.Transparency = it.shown
		part.Color = Color3.new(1, 1, 1) -- the colours are in the mesh, and Roblox mixes them with the grey a new part has
		part.CastShadow = it.shown == 0 and e.t >= 60
		part.Parent = it.home
		c:gather()
		Tunnel.say(`Colouring the bodywork, {math.floor(k / #list * 100)} %`)
	end
	return true
end

-- ---- marks on the bodywork --------------------------------------------------------------------------------------------------
local COCKPIT = {}
for _, p in Parts.PARTS do
	for _, n in p.nodes do
		if string.find(n, "^ck_") then
			COCKPIT[p.id] = true
		end
	end
end
--- Evenly spread points on the outside of the car, at least gap apart, with the normal that faces the air.
local function spots(gap, most, seed, stale)
	local c = Rig.car()
	if not placed(c) then
		return {}
	end
	local rng = Random.new(seed)
	local T, sum, total = {}, {}, 0
	for i, it in c.items do
		if it.corner == 0 and it.shown == 0 and not COCKPIT[it.id] and it.finish ~= "glow" and it.mesh.t >= 12 then
			local e, cf = it.mesh, c.frames[i]
			local mid = (e.lo + e.hi) / 2
			local at = CFrame.new(cf.X / STUD + CX, cf.Y / STUD, cf.Z / STUD) * cf.Rotation * CFrame.new(-mid)
			local X, Y, Z, ix = e.x, e.y, e.z, e.index
			for t = 1, e.t * 3, 3 do
				local a, b, d = ix[t], ix[t + 1], ix[t + 2]
				local ux, uy, uz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
				local vx, vy, vz = X[d] - X[a], Y[d] - Y[a], Z[d] - Z[a]
				local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
				local l = math.sqrt(nx * nx + ny * ny + nz * nz)
				if l > 2e-6 then
					total += l
					table.insert(T, { e, at, a, b, d })
					table.insert(sum, total)
				end
			end
			breathe()
		end
	end
	local out, hit = {}, {}
	local h = Flow.dx * 1.6
	local tries = 0
	while #out < most and tries < most * 12 and #T > 0 do
		tries += 1
		local r, a, b = rng:NextNumber() * total, 1, #sum
		while a < b do
			local m = (a + b) // 2
			if sum[m] < r then
				a = m + 1
			else
				b = m
			end
		end
		local q = T[a]
		local e = q[1]
		local s, w = rng:NextNumber(), rng:NextNumber()
		if s + w > 1 then
			s, w = 1 - s, 1 - w
		end
		local A = Vector3.new(e.x[q[3]], e.y[q[3]], e.z[q[3]])
		local B = Vector3.new(e.x[q[4]], e.y[q[4]], e.z[q[4]])
		local C = Vector3.new(e.x[q[5]], e.y[q[5]], e.z[q[5]])
		local p = q[2] * (A + (B - A) * s + (C - A) * w)
		if p.Y > 0.05 then
			local key = Vector3.new(p.X // gap, p.Y // gap, p.Z // gap)
			if not hit[key] then
				local n = q[2]:VectorToWorldSpace((B - A):Cross(C - A)).Unit
				local o, i = p + n * h, p - n * h
				-- one side must be air and the other must not: not buried, and not a thin sheet with air on both sides
				local f, k = Flow.solid(o.X, -o.Z, o.Y) == false, Flow.solid(i.X, -i.Z, i.Y) == false
				if f ~= k then
					hit[key] = true
					table.insert(out, { p, if f then n else -n })
				end
			end
		end
		if tries % 400 == 0 then
			breathe()
			if stale() then
				break
			end
		end
	end
	return out
end
--- Air near the surface at a spot, in scene directions: velocity, pressure coefficient, turbulence.
local function near(p, n)
	local o = p + n * Flow.dx * 1.6
	local u, v, w, cp = Flow.sample(o.X, -o.Z, o.Y, true)
	return Vector3.new(u or 0, w, -v), cp, Flow.turbulence(o.X, -o.Z, o.Y)
end
local ORG = Vector3.new(CX, 0, 0)
local function ribbon(M, pts, side, width, color, color2)
	local a, b
	for i, p in pts do
		local t = (i - 1) / (#pts - 1)
		local w = side * width * (if i == 1 then 0.6 elseif i == #pts then 0.25 else 1)
		local r, g, bl = color[1] + (color2[1] - color[1]) * t, color[2] + (color2[2] - color[2]) * t, color[3] + (color2[3] - color[3]) * t
		local n = p[2]
		local q = p[1] - ORG
		local c, d = M:v(q.X - w.X, q.Y - w.Y, q.Z - w.Z, n.X, n.Y, n.Z, r, g, bl), M:v(q.X + w.X, q.Y + w.Y, q.Z + w.Z, n.X, n.Y, n.Z, r, g, bl)
		if a then
			M:quad(a, b, c, d)
		end
		a, b = c, d
	end
end
local marks = { tufts = {}, needles = {}, paint = {} }
local function show(kind, list)
	drop(marks[kind])
	for _, p in list do
		p.Parent = root
		table.insert(marks[kind], p)
	end
end
local PHASES = 4
local function buildTufts(stale)
	local P = spots(0.085, 1100, 5, stale)
	local made = {}
	for f = 1, PHASES do
		local M = Mesher.new()
		for i, q in P do
			local p, n = q[1], q[2]
			local v, _, k = near(p, n)
			local sp = v.Magnitude
			local t = v - n * v:Dot(n)
			local dir = (if t.Magnitude > 1e-4 then t.Unit else Vector3.xAxis)
				+ n * (0.14 + 0.5 * math.min(1, k * 2.2))
				- Vector3.new(0, if sp < 0.15 then 0.7 else 0, 0)
			local side = dir:Cross(Vector3.new(0.21, 0.9, -0.37)).Unit
			local wave = (0.05 + 1.5 * k) * 0.08
			local ph = i * 2.4 + f / PHASES * 2 * math.pi
			local pts = {}
			for s = 0, 4 do
				local u = s / 4
				pts[s + 1] = {
					p + n * 0.003 + dir * (0.08 * u) + side * (wave * u * u * math.sin(ph - u * 3)) + dir.Unit:Cross(side) * (wave * 0.6 * u * u * math.sin(
						ph * 1.7 - u * 2.6
					)),
					n,
				}
			end
			local bad = math.clamp((0.55 - sp) / 0.43, 0, 1)
			local r, g, b = lin(0.8 + 0.2 * bad, 0.98 - 0.64 * bad, 0.42 - 0.2 * bad)
			ribbon(M, pts, side, 0.0028, { r * 0.4, g * 0.4, b * 0.4 }, { r, g, b })
			if i % 64 == 0 then
				breathe()
			end
		end
		if stale() then
			drop(made)
			return false
		end
		local part = M:part(nil, { name = "Tufts", double = true })
		if part then
			part:SetAttribute("Phase", f)
			table.insert(made, part)
		end
	end
	show("tufts", made)
	return true
end
local function buildNeedles(stale)
	local P = spots(0.06, 2200, 5, stale)
	if stale() then
		return false
	end
	local M = Mesher.new()
	for i, q in P do
		local p, n = q[1], q[2]
		local _, cp = near(p, n)
		local len = math.min(0.34, math.abs(cp) * 0.15)
		if len > 0.006 then
			local r, g, b = lin(Flow.air(1, 0, 0, 0, cp))
			local s = n:Cross(if math.abs(n.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
			local t = n:Cross(s)
			-- suction points away from the car, pressure points at it
			local wide, tip = if cp > 0 then p + n * len else p, if cp > 0 then p else p + n * len
			wide, tip = wide - ORG, tip - ORG
			local id = {}
			for k = 0, 2 do
				local a = k * 2 * math.pi / 3
				local d = s * math.cos(a) + t * math.sin(a)
				local w = wide + d * 0.0055
				id[k + 1] = { M:v(w.X, w.Y, w.Z, d.X, d.Y, d.Z, r, g, b), M:v(tip.X, tip.Y, tip.Z, d.X, d.Y, d.Z, r, g, b) }
			end
			for k = 1, 3 do
				local a, c = id[k], id[k % 3 + 1]
				M:tri(a[1], c[1], a[2])
			end
			M:tri(id[1][1], id[2][1], id[3][1])
		end
		if i % 128 == 0 then
			breathe()
		end
	end
	show("needles", { M:part(nil, { name = "Needles", double = true }) })
	return true
end
local function buildPaint(stale)
	local P = spots(0.034, 4200, 11, stale)
	local made, M = {}, Mesher.new()
	local rng = Random.new(3)
	for i, q in P do
		local p, n = q[1], q[2]
		local v = near(p, n)
		local t = v - n * v:Dot(n)
		local sp = t.Magnitude
		if sp > 0.01 then
			local s = rng:NextNumber()
			-- streaks are long where the air is fast; paint gathers in short thick marks where it is slow
			local fast = math.clamp((sp - 0.1) / 0.45, 0, 1)
			local len, wide = 0.03 + 0.085 * fast, 0.0042 - 0.0022 * fast
			local dir = t.Unit
			local r0, g0, b0 = lin(0.2, 0.55, 0.1)
			local r1, g1, b1 = lin(0.2 + 0.54 * s, 0.62 + 0.38 * s, 0.1 + 0.16 * s)
			local pts, at = {}, p + n * 0.0022
			for k = 0, 4 do
				pts[k + 1] = { at, n }
				local w = near(at, n)
				w = w - n * w:Dot(n)
				if w.Magnitude > 0.01 then
					dir = w.Unit
				end
				at += dir * (len / 4)
			end
			ribbon(M, pts, n:Cross(t.Unit), wide, { r0, g0, b0 }, { r1, g1, b1 })
		end
		if i % 64 == 0 then
			breathe()
		end
		if #M.t > 18500 * 3 then
			table.insert(made, M:part(nil, { name = "Paint", double = true }))
			M = Mesher.new()
		end
	end
	if stale() then
		drop(made)
		return false
	end
	table.insert(made, M:part(nil, { name = "Paint", double = true }))
	show("paint", made)
	return true
end

-- ---- what a real tunnel has around the car ----------------------------------------------------------------------------------
local kit, rake, rakeParts, rakeHome, dots, cameras, strut = nil, nil, {}, {}, {}, {}, nil
local RAKE = { x = 4.72, cols = 9, dy = 0.1, rows = 11, z0 = 0.1, dz = 0.105 }
--- An upright of aerofoil section: chord along x.
local function foil(chord, thick)
	local M = Mesher.new()
	local xs = {}
	for i = 0, 10 do
		xs[i + 1] = (1 - math.cos(i / 10 * math.pi)) / 2
	end
	local function y(t)
		return 5 * thick * chord * (0.2969 * math.sqrt(t) - 0.126 * t - 0.3516 * t * t + 0.2843 * t ^ 3 - 0.1036 * t ^ 4)
	end
	for _, s in { 1, -1 } do
		local a, b
		for i, t in xs do
			local t0, t1 = xs[math.max(1, i - 1)], xs[math.min(11, i + 1)]
			local n = Vector3.new(-(y(t1) - y(t0)), 0, (t1 - t0) * chord).Unit
			local c = M:v((t - 0.5) * chord, 0, s * y(t), n.X, 0, s * n.Z, 1, 1, 1)
			local d = M:v((t - 0.5) * chord, 1, s * y(t), n.X, 0, s * n.Z, 1, 1, 1)
			if a then
				M:quad(a, c, b, d, s < 0)
			end
			a, b = c, d
		end
	end
	return M
end
local DARK, STEEL, RED = Color3.fromHex("#1b1f22"), Color3.fromHex("#7d858c"), Color3.fromHex("#b3231c")
local function buildKit()
	kit = Instance.new("Folder")
	kit.Name = "Kit"
	local metal = { reflectance = 0.12 }
	strut = foil(0.32, 0.22):part(kit, { name = "Strut", color = DARK, reflectance = 0.05, shadow = true, double = true })
	Stage.block(kit, Vector3.new(0.62, 0.05, 0.26), CFrame.new(1.75 - CX, 2.985, 0), STEEL, metal)
	Stage.block(kit, Vector3.new(0.42, 0.05, 0.16), CFrame.new(1.75 - CX, 2.94, 0), DARK)
	local HUB = { f = { x = 0, y = 0.81 }, r = { x = 3.4, y = 0.762 } }
	local turnX = CFrame.Angles(0, math.pi / 2, 0)
	for a, h in HUB do
		for _, s in { 1, -1 } do
			local y0, y1 = h.y + (if a == "f" then 0.175 else 0.215), 1.52
			local at = CFrame.new(h.x - CX, 0.355, 0)
			Stage.block(kit, Vector3.new(0.12, 0.034, y1 - y0), at * CFrame.new(0.02, 0, s * (y0 + y1) / 2), STEEL, metal)
			Stage.block(kit, Vector3.new(0.03, 0.092, 0.092), at * CFrame.new(0, 0, s * (y0 + 0.004)) * turnX, DARK, { shape = Enum.PartType.Cylinder })
			Stage.block(kit, Vector3.new(0.2, 0.43, 0.1), at * CFrame.new(0.01, -0.14, s * (y1 + 0.05)), DARK)
			Stage.block(kit, Vector3.new(0.2, 0.012, 0.1), at * CFrame.new(0.01, 0.078, s * (y1 + 0.05)), RED)
			Stage.block(kit, Vector3.new(0.34, 0.02, 0.2), at * CFrame.new(0.01, -0.345, s * (y1 + 0.05)), DARK)
		end
	end
	Stage.block(kit, Vector3.new(0.06, 0.012, 3.6), CFrame.new(RAKE.x - CX + 0.06, 0.006, 0), STEEL, metal)
	rake = Instance.new("Folder")
	rake.Name = "Rake"
	rake.Parent = kit
	table.clear(rakeParts)
	table.clear(rakeHome)
	table.clear(dots)
	local w = (RAKE.cols - 1) * RAKE.dy
	local function add(size, cf, color, o)
		local p = Stage.block(rake, size, cf, color, o)
		table.insert(rakeParts, p)
		table.insert(rakeHome, p.CFrame)
		return p
	end
	for _, s in { 1, -1 } do
		add(Vector3.new(0.1, 1.42, 0.026), CFrame.new(0.05, 0.71, s * (w / 2 + 0.06)), DARK)
	end
	add(Vector3.new(0.16, 0.04, w + 0.24), CFrame.new(0.06, 0.02, 0), DARK)
	for r = 0, RAKE.rows - 1 do
		local y = RAKE.z0 + r * RAKE.dz
		add(Vector3.new(0.02, 0.005, w + 0.12), CFrame.new(0.03, y, 0), STEEL, { shadow = false })
		for c = 0, RAKE.cols - 1 do
			local z = (c - (RAKE.cols - 1) / 2) * RAKE.dy
			add(Vector3.new(0.11, 0.006, 0.006), CFrame.new(-0.05, y, z), STEEL, { shadow = false })
			local d = add(Vector3.one * 0.021, CFrame.new(-0.02, y, z), Color3.new(1, 1, 1), {
				shape = Enum.PartType.Ball,
				material = Enum.Material.Neon,
				shadow = false,
			})
			table.insert(dots, { d, y, z })
		end
	end
	table.clear(cameras)
	for _, s in { 1, -1 } do
		local g = Instance.new("Folder")
		g.Parent = kit
		for _, x in { -2.6, 0.4, 3.2 } do
			local at = CFrame.new(x, 2.12, s * 2.68)
			Stage.block(g, Vector3.new(0.16, 0.11, 0.2), at, Color3.fromHex("#4a5157"), { shadow = false })
			Stage.block(
				g,
				Vector3.new(0.05, 0.076, 0.076),
				at * CFrame.new(0, 0, -s * 0.115) * turnX,
				Color3.fromHex("#04070a"),
				{ shape = Enum.PartType.Cylinder, reflectance = 0.3, shadow = false }
			)
			Stage.block(g, Vector3.new(0.012, 0.008, 0.004), at * CFrame.new(0.055, 0.036, -s * 0.101), Color3.fromHex("#cfeef8"), {
				material = Enum.Material.Neon,
				shadow = false,
			})
		end
		cameras[s] = g
	end
end
--- The strut meets whatever is highest over the engine.
local function setStrut()
	local c = Rig.car()
	if not strut or not c then
		return
	end
	local top = 0.9
	for _, x in { 1.62, 1.75, 1.88 } do
		local it, d = Pick.cast(c, Vector3.new(x - CX, 2.6, 0) * STUD, -Vector3.yAxis)
		if it then
			top = math.max(top, 2.6 - d)
		end
	end
	local h = 3.03 - top
	strut.Size = Vector3.new(strut.Size.X, h * STUD, strut.Size.Z)
	strut.CFrame = CFrame.new((1.76 - CX) * STUD, (top - 0.03 + h / 2) * STUD, 0)
end

-- ---- keeping up with the settings -------------------------------------------------------------------------------------------
local keys: any = {}
local dirty, working = false, false
Tunnel.changed = Instance.new("BindableEvent")
function Tunnel.say(text)
	if Tunnel.note ~= text then
		Tunnel.note = text
		Tunnel.changed:Fire()
	end
end
local base = Config.baseline()
local function ratio(x, y)
	-- rounded, so that a change too small to see does not redraw the air
	return math.round(math.clamp(x / (if y == 0 then 1 else y), 0.4, 1.8) * 50) / 50
end
local function work()
	local T = S.tun
	local cfg = Store.active()
	local hash = Config.configHash(cfg)
	local P = Tunnel.point(cfg)
	local function stale()
		return dirty or not Tunnel.on
	end
	-- the stored air was solved for the baseline car as it sits at 250 km/h; this car's loads are taken at the ride heights on show
	local pb = Store.platform(base, 250 / 3.6, 1.2, T.mode)
	local B = Aero.evalAero(Sim.model(base), { hF = pb.hF, hR = pb.hR, mode = T.mode })
	local a = Aero.evalAero(Sim.model(cfg), { hF = P.hF, hR = P.hR, mode = T.mode, yaw = math.rad(T.yaw) })
	local o = {
		mode = T.mode,
		yaw = math.rad(T.yaw),
		fw = ratio(a.comp.front_wing.l, B.comp.front_wing.l),
		rw = ratio(a.comp.rear_wing.l, B.comp.rear_wing.l),
		floor = ratio(a.comp.floor.l + a.comp.diffuser.l, B.comp.floor.l + B.comp.diffuser.l),
		body = ratio(a.d, B.d),
	}
	local field = `{T.mode}|{T.yaw}|{o.fw}|{o.rw}|{o.floor}|{o.body}`
	if keys.field ~= field then
		if not Flow.ready() then
			Tunnel.say("Loading the stored airflow")
		end
		Flow.publish(o)
		keys.field = field
		Store.set({ flowVersion = Flow.version })
		if stale() then
			return
		end
	end
	-- runs a layer again only when something it depends on has changed
	local function layer(name, key, text, fn)
		if keys[name] == key or stale() then
			return
		end
		Tunnel.say(text)
		keys[name] = nil
		local ok, done = pcall(fn)
		if not ok then
			warn("AERO tunnel", name, done)
			Tunnel.problem = `The {name} layer could not be drawn. {done}`
			keys[name] = key
		elseif done then
			keys[name] = key
		end
	end
	Tunnel.problem = nil
	local moving = T.particles or T.lines
	layer(
		"air",
		if moving then table.concat({ field, T.flow, tostring(T.particles), tostring(T.lines), tostring(T.surface), T.amount }, "|") else "off",
		"Tracing the air",
		function()
			if not moving then
				for i = 1, usedB do
					beams[i].Enabled = false
				end
				usedB = 0
				return true
			end
			return buildAir(T, stale)
		end
	)
	layer("plane", if T.slice == "none" then "off" else table.concat({ field, T.flow, T.slice, T.sliceAt }, "|"), "Cutting through the air", function()
		return buildPlanes(T, stale)
	end)
	layer("surface", if T.shape then table.concat({ T.mode, tostring(T.flow == "vortex"), T.amount }, "|") else "off", "Finding the surface", function()
		return buildShape(T, stale)
	end)
	while Rig.isLoading() do
		Tunnel.say("Loading the car")
		task.wait()
		if stale() then
			return
		end
	end
	local pose = string.format("%s|%s|%d|%.3f|%.3f", field, hash, T.mode, P.hF, P.hR)
	-- the wings and the ride height take a moment to settle
	local waited = os.clock()
	while (math.abs(act - T.mode) > 0.004 or keys.pose ~= pose) and os.clock() - waited < 0.6 and not stale() do
		if math.abs(act - T.mode) <= 0.004 and os.clock() - waited > 0.05 then
			break
		end
		task.wait()
	end
	keys.pose = pose
	if stale() then
		return
	end
	if T.kit and not strut then
		buildKit()
	end
	layer("strut", pose, "Tracing the air", function()
		setStrut()
		return true
	end)
	layer("bodywork", if T.surface then `{pose}|{FLOW[T.flow].surf}|{T.flow == "cooling"}` else "off", "Colouring the bodywork", function()
		return buildTint(T, P, stale)
	end)
	for name, make in { needles = buildNeedles, tufts = buildTufts, paint = buildPaint } do
		layer(name, if T[name] then pose else "off", if name == "paint" then "Painting the car" else `Placing the {name}`, function()
			if not T[name] then
				drop(marks[name])
				return true
			end
			return make(stale)
		end)
	end
	if not stale() then
		Tunnel.say("")
	end
end
function Tunnel.refresh()
	dirty = true
	if working or not Tunnel.on then
		return
	end
	working = true
	task.spawn(function()
		while dirty and Tunnel.on do
			-- wait for a slider to rest
			repeat
				dirty = false
				task.wait(0.12)
			until not dirty or not Tunnel.on
			if Tunnel.on then
				Tunnel.busy = true
				local ok, err = xpcall(work, debug.traceback)
				Tunnel.busy = false
				if not ok then
					warn("AERO tunnel", err)
					Tunnel.problem = "The airflow could not be shown."
					Tunnel.say("")
				end
				Tunnel.changed:Fire()
			end
		end
		working = false
	end)
end
function Tunnel.settled()
	return not dirty and not Tunnel.busy and not working
end

local dotsAt, phase = 0, 0
local function frame(c, dt)
	local T = S.tun
	local P = Tunnel.point(Store.active())
	local d = T.mode - act
	act = if math.abs(d) > 0.002 then act + d * (1 - math.exp(-dt * 8)) else T.mode
	c.hF, c.hR, c.front, c.rear, c.roll, c.steer = P.hF, P.hR, act, act, 0, 0
	if kit and kit.Parent then
		-- the cameras hang on the walls, so they go with the wall that is not drawn
		local eye = Stage.camera.CFrame.Z / STUD
		for s, g in cameras do
			local want = if eye * s > 2.6 then nil else kit
			if g.Parent ~= want then
				g.Parent = want
			end
		end
	end
	if #marks.tufts > 1 then
		phase += if T.running then dt * 18 else 0
		local now = math.floor(phase) % PHASES + 1
		for i, p in marks.tufts do
			local want = if i == now then root else nil
			if p.Parent ~= want then
				p.Parent = want
			end
		end
	end
	if not T.running then
		return
	end
	clock += dt * (0.5 + 1.9 * T.speed / 250)
	c.spin = clock * 2.2 % (2 * math.pi)
	if T.flow ~= "underfloor" then
		local move = CFrame.new(clock % 0.5 * STUD, 0, 0)
		local to = table.create(#belt)
		for i, h in beltHome do
			to[i] = h + move.Position
		end
		workspace:BulkMoveTo(belt, to, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if kit and kit.Parent then
		local y = 0.78 * math.sin(clock * 0.32)
		local off = Vector3.new(RAKE.x - CX, 0, -y) * STUD
		local to = table.create(#rakeParts)
		for i, h in rakeHome do
			to[i] = h + off
		end
		workspace:BulkMoveTo(rakeParts, to, Enum.BulkMoveMode.FireCFrameChanged)
		dotsAt += dt
		if dotsAt > 0.08 and Flow.ready() then
			dotsAt = 0
			for _, q in dots do
				local u, v, w, p = Flow.sample(RAKE.x - 0.14, y - q[3], q[2], true)
				local h = if u then math.clamp(p + u * u + v * v + w * w, 0, 1) else 1
				q[1].Color = Flow.color("cya", 0.1 + 0.88 * h)
			end
		end
	end
end

--- What the air does where a ray meets the car, or nil.
function Tunnel.probe(ray)
	if not ray or not Flow.ready() then
		return nil
	end
	local id, _, d = Rig.pick(ray)
	if not id then
		return nil
	end
	local p = ray.Origin / STUD + ray.Direction.Unit * (d - Flow.dx * 1.3)
	local u, v, w, cp = Flow.sample(p.X + CX, -p.Z, p.Y, true)
	if not u then
		return nil
	end
	return {
		part = Parts.PART[id].label,
		cp = cp,
		speed = math.sqrt(u * u + v * v + w * w),
		ti = Flow.turbulence(p.X + CX, -p.Z, p.Y),
	}
end

local function dress()
	local T = S.tun
	local under = T.flow == "underfloor"
	for _, f in floorParts do
		f.Parent = if under then nil else room
	end
	below.Parent = if under then root else nil
	if T.kit and not under and not kit then
		buildKit()
	end
	if kit then
		kit.Parent = if T.kit and not under then root else nil
	end
end
local FORCE = { explode = 0, underfloor = false, bounce = false, compare = false, active = 0, autoActive = false }
local function force()
	local f = table.clone(FORCE)
	f.xray = S.tun.flow == "cooling"
	return f
end

local stops = {}
function Tunnel.enter()
	Tunnel.on = true
	act = S.tun.mode
	if not room then
		buildRoom()
	end
	room.Parent = root
	root.Parent = Stage.world
	Rig.enter({
		floor = false,
		force = force(),
		drive = frame,
		changed = function()
			keys.pose = nil
			Tunnel.refresh()
		end,
	})
	dress()
	Tunnel.look(S.tun.flow, true)
	local was = S.tun
	table.insert(
		stops,
		Store.on({ "tun" }, function()
			local T = S.tun
			if T.flow ~= was.flow then
				Rig.force(force())
			end
			if T.running ~= was.running or T.speed ~= was.speed then
				airSpeed()
			end
			dress()
			was = T
			Tunnel.refresh()
		end)
	)
	table.insert(stops, Store.on({ "configs", "activeId" }, Tunnel.refresh))
	Tunnel.refresh()
end
function Tunnel.leave()
	Tunnel.on = false
	for _, f in stops do
		f()
	end
	table.clear(stops)
	untint()
	keys.bodywork = nil
	root.Parent = nil
	Rig.leave()
end
Tunnel.root = root
return Tunnel
