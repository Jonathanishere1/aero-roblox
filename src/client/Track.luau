--!native
--!optimize 2
-- Builds the surroundings of a circuit. The road follows sourced geometry; everything beside it is made up and only for orientation.
-- Counterpart of aero/src/three/world.ts. Positions are metres: x east, y up, z south.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local EMath = require(Shared.engine.Math)
local PathM = require(Shared.engine.Path)
local Client = script.Parent
local Assets = require(Client.Assets)
local Mesher = require(Client.Mesher)
local Stage = require(Client.Stage)
local Base = require(Client.track.Base)
local Places = require(Client.track.Places)
local Road = require(Client.track.Road)
local Walls = require(Client.track.Walls)
local Wear = require(Client.track.Wear)
local Pits = require(Client.track.Pits)
local Land = require(Client.track.Land)
local Stands = require(Client.track.Stands)
local Sights = require(Client.track.Sights)
local Flora = require(Client.track.Flora)
local City = require(Client.track.City)
local Detail = require(Client.track.Detail)
local STUD = Assets.STUD
local clamp, lerp, breathe = math.clamp, EMath.lerp, Assets.breathe
local M = Enum.Material

local Track: any = {}
Track.__index = Track

local CHUNK = 420 -- metres of road in one mesh: a mesh part may not be longer than 2048 studs

local function blur(a, r)
	local n, o, s = #a, table.create(#a), 0
	for j = -r, r do
		s += a[(j % n) + 1]
	end
	for i = 0, n - 1 do
		o[i + 1] = s / (2 * r + 1)
		s += a[(i + r + 1) % n + 1] - a[(i - r) % n + 1]
	end
	return o
end
--- Turns a mesh into a part of the circuit, in the background.
Track.put = Base.put

--- Where a point is: s metres round the lap, o metres left of the centreline.
function Track:pose(s, o)
	local P = self.path
	local n = P.n
	local q = (s / P.length * n) % n
	local i = math.floor(q)
	local t = q - i
	local a, b = i % n + 1, (i + 1) % n + 1
	local lx, lz = lerp(P.lx[a], P.lx[b], t), lerp(P.lz[a], P.lz[b], t)
	local bank = lerp(P.bank[a], P.bank[b], t)
	return {
		x = lerp(P.cx[a], P.cx[b], t) + lx * o,
		y = lerp(P.cy[a], P.cy[b], t) - o * math.tan(bank),
		z = lerp(P.cz[a], P.cz[b], t) + lz * o,
		lx = lx,
		lz = lz,
		-- heading as in Path: the car's rear points along +x turned by h
		h = math.atan2(lx, lz),
		pitch = P.pitch[a],
		bank = bank,
		i = a,
	}
end

-- ---- signs ----------------------------------------------------------------------------------------------------------------
local HEAD = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.Bold)
function Track:signs()
	local P = self.path
	local labels = Instance.new("Folder")
	labels.Name = "Labels"
	self.labels = labels
	for _, c in self.file.corners do
		-- the number that floats over the corner in the circuit view
		local k = P:idx(c.s) + 1
		local e = (if c.dir == "L" then 1 else -1) * 34
		local anchor = Stage.block(
			labels,
			Vector3.new(0.2, 0.2, 0.2),
			CFrame.new(P.cx[k] + P.lx[k] * e, P.cy[k] + 10, P.cz[k] + P.lz[k] * e),
			Color3.new(),
			{ transparency = 1, shadow = false }
		)
		local b = Instance.new("BillboardGui")
		b.Size, b.AlwaysOnTop, b.MaxDistance, b.LightInfluence = UDim2.fromOffset(26, 20), true, math.huge, 0
		local n = Instance.new("TextLabel")
		n.BackgroundColor3, n.BorderSizePixel, n.Size, n.Text, n.TextSize, n.FontFace, n.TextColor3 =
			Color3.fromHex("#0f1113"), 0, UDim2.fromScale(1, 1), c.n, 18, HEAD, Color3.new(1, 1, 1)
		n.Parent = b
		b.Parent = anchor
	end
end

function Track:gantry()
	local P = self.path
	local over = Stands.gantry(self) - P.cy[1] - 0.65
	local dark = Color3.fromHex("#23262a")
	local root = CFrame.new(P.cx[1], P.cy[1] - 0.1, P.cz[1]) * CFrame.Angles(0, P.h[1], 0)
	local function box(a, b, c, x, y, z, color, o)
		return Stage.block(self.model, Vector3.new(a, b, c), root * CFrame.new(x, y, z), color, o)
	end
	self.lights = {}
	for k = 0, 4 do
		-- the first lamp is on the driver's left
		box(0.22, 0.95, 0.46, 0.12, over - 0.35, (2 - k) * 0.75, dark)
		self.lights[k + 1] = Stage.block(
			self.model,
			Vector3.new(0.06, 0.28, 0.28),
			root * CFrame.new(0.25, over - 0.55, (2 - k) * 0.75),
			Color3.fromHex("#300406"),
			{ shape = Enum.PartType.Cylinder, shadow = false }
		)
	end
end
--- Lights the first k of the five red lamps over the start line.
function Track:setLights(k)
	if self.lit == k then
		return
	end
	self.lit = k
	for i, p in self.lights do
		local on = i <= k
		p.Material = if on then M.Neon else M.SmoothPlastic
		p.Color = Color3.fromHex(if on then "#ff2a1c" else "#300406")
	end
end

function Track:lamps()
	if not self.look.night then
		return
	end
	local P, n, road = self.path, self.path.n, self.road
	local steel, dark, base = Mesher.linear("#8d949a"), Mesher.linear("#2a2e33"), Mesher.linear("#77787a")
	local function dim(c, k)
		return { c[1] * k, c[2] * k, c[3] * k }
	end
	steel, dark, base = dim(steel, 0.42), dim(dark, 0.5), dim(base, 0.4)
	local glow = { 0.86, 0.93, 1 }
	local m, lit = Mesher.new(), Mesher.new()
	local count = n // 46
	for k = 0, count - 1 do
		local i, sd = k * 46 + 1, k % 2 + 1
		local sg = if sd == 1 then 1 else -1
		local o = sg * (P.hw[i] + road.ext[sd][i] + 1.5)
		local lx, lz = P.lx[i] * sg, P.lz[i] * sg
		local x, y, z = P.cx[i] + P.lx[i] * o, P.cy[i] - 0.4, P.cz[i] + P.lz[i] * o
		-- a foot of concrete, a tapering mast, a cross beam with six lamps that look down at the road
		m:rod(x, y - 0.4, z, x, y + 0.9, z, 0.42, 0.42, 10, base, true)
		m:rod(x, y + 0.9, z, x, y + 1, z, 0.3, 0.3, 10, steel, true)
		m:rod(x, y + 0.9, z, x, y + 14.4, z, 0.17, 0.09, 10, steel)
		m:box(x + lx * 0.24, y + 1.9, z + lz * 0.24, 0.42, 0.7, 0.24, dark, math.atan2(lx, lz))
		for q = 0, 11 do -- a ladder of short steps
			m:rod(x, y + 2.8 + q * 0.95, z, x + lx * 0.4, y + 2.8 + q * 0.95, z + lz * 0.4, 0.018, 0.018, 3, steel)
		end
		local ax, az = -lz, lx
		local bx, bz, by = x - lx * 0.35, z - lz * 0.35, y + 14.2
		m:rod(x, by, z, bx, by, bz, 0.07, 0.07, 6, steel)
		m:rod(bx - ax * 1.75, by, bz - az * 1.75, bx + ax * 1.75, by, bz + az * 1.75, 0.06, 0.06, 6, steel, true)
		m:rod(x, y + 13, z, bx + ax * 1.2, by, bz + az * 1.2, 0.03, 0.03, 4, steel)
		m:rod(x, y + 13, z, bx - ax * 1.2, by, bz - az * 1.2, 0.03, 0.03, 4, steel)
		for q = -2.5, 2.5 do
			local cx, cz = bx + ax * q * 0.62, bz + az * q * 0.62
			-- the housing, and its glass a hand below, turned towards the road
			local dx, dy, dz = -lx * 0.62, -0.78, -lz * 0.62
			m:rod(cx, by - 0.02, cz, cx + dx * 0.34, by - 0.02 + dy * 0.34, cz + dz * 0.34, 0.16, 0.27, 8, dark, true)
			lit:rod(cx + dx * 0.33, by - 0.02 + dy * 0.33, cz + dz * 0.33, cx + dx * 0.37, by - 0.02 + dy * 0.37, cz + dz * 0.37, 0.24, 0.24, 8, glow, true)
		end
		-- the light itself
		local at = Vector3.new(bx, by - 0.3, bz)
		local head = Stage.block(
			self.model,
			Vector3.new(0.05, 0.05, 0.05),
			CFrame.lookAt(at, at - Vector3.new(lx, 1.3, lz)),
			Color3.new(1, 1, 1),
			{ transparency = 1, shadow = false }
		)
		local lamp = Instance.new("SpotLight")
		lamp.Face, lamp.Angle, lamp.Range, lamp.Brightness, lamp.Shadows = Enum.NormalId.Front, 130, 60, 2.2, false
		lamp.Color = Color3.fromRGB(226, 236, 255)
		lamp.Parent = head
		if k % 6 == 5 or k == count - 1 then
			self:put(m, "Masts", {})
			self:put(lit, "MastLamps", { material = M.Neon })
			m, lit = Mesher.new(), Mesher.new()
			Assets.breathe()
		end
	end
end

-- ---- cameras ----------------------------------------------------------------------------------------------------------------
function Track:cameras(R)
	local P, n, road, street = self.path, self.path.n, self.road, self.look.theme == "street"
	local ks = blur(P.k, 14)
	self.tv, self.low = {}, {}
	local nb = math.max(8, math.floor(n / (if street then 130 else 260) + 0.5))
	for c = 0, nb - 1 do
		local i = math.floor((c + 0.5) / nb * n + 0.5) % n + 1
		local sd = if ks[i] > 0 then 2 else 1
		local sg = if sd == 1 then 1 else -1
		local o = sg * (P.hw[i] + road.ext[sd][i] + (if street then 0.8 else -1.2))
		table.insert(self.tv, Vector3.new(P.cx[i] + P.lx[i] * o, P.cy[i] + (if street then 6.4 else 4.6 + 2.5 * R.u()), P.cz[i] + P.lz[i] * o))
	end
	local list = table.clone(self.file.corners)
	if #list <= 6 then
		table.insert(list, { s = 0, dir = "L" })
	end
	table.sort(list, function(a, b)
		return a.s < b.s
	end)
	-- a long straight gets cameras of its own, or the car would be a speck between two corners
	local corners = #list
	for k = 1, corners do
		local a, b = list[k].s, if k < corners then list[k + 1].s else list[1].s + self.file.length
		local more = math.ceil((b - a) / 240) - 1
		for q = 1, more do
			table.insert(list, { s = (a + (b - a) * q / (more + 1)) % self.file.length, dir = if (k + q) % 2 == 0 then "L" else "R" })
		end
	end
	for _, c in list do
		local i = P:idx(c.s + 26) + 1
		local sd = if c.dir == "L" then 2 else 1
		local sg = if sd == 1 then 1 else -1
		local o = sg * (P.hw[i] + math.min(road.ext[sd][i] - 0.5, 6.5))
		table.insert(self.low, Vector3.new(P.cx[i] + P.lx[i] * o, P.cy[i] + 0.75 + 0.5 * R.u(), P.cz[i] + P.lz[i] * o))
	end
	self.shots = { tv = self:direct(self.tv, if street then 190 else 330), trackside = self:direct(self.low, 150) }
end
--- Chooses the camera for every ten metres of the lap: close, in clear sight of the car, and preferably ahead of it.
function Track:direct(cams, reach)
	local P = self.path
	local out, last, held = {}, -1, 0
	for i = 0, math.floor(P.n / 10 + 0.5) - 1 do
		local j = math.min(P.n, i * 10 + 1)
		local x, y, z = P.x[j], P.y[j] + 0.7, P.z[j]
		local ch, sh = math.cos(P.h[j]), math.sin(P.h[j])
		local best, bs = 1, 1e9
		for k, c in cams do
			local dx, dz = x - c.X, z - c.Z
			local d = math.sqrt(dx * dx + dz * dz)
			local ahead = ch * dx - sh * dz
			local sc = d * (if ahead > 0 then 1 else 1.7) + (if d > reach then (d - reach) * 4 else 0) + (if d < 7 then 60 else 0)
			if sc > bs + 60 then
				continue
			end
			for _, b in self.solid do
				local t = clamp(((b[1] - c.X) * dx + (b[2] - c.Z) * dz) / (d * d + 1), 0, 1)
				if (c.X + dx * t - b[1]) ^ 2 + (c.Z + dz * t - b[2]) ^ 2 < b[3] * b[3] and lerp(c.Y, y, t) < b[4] then
					sc += 900
					break
				end
			end
			for t = 0.15, 0.89, 0.15 do
				if self.height(c.X + dx * t, c.Z + dz * t) > lerp(c.Y, y, t) - 0.2 then
					sc += 500
					break
				end
			end
			if k == last then
				sc -= if held < 7 then 160 else 22
			end
			if sc < bs then
				bs, best = sc, k
			end
		end
		held = if best == last then held + 1 else 0
		last = best
		out[i + 1] = best
		if i % 20 == 0 then
			breathe()
		end
	end
	return out
end
function Track:shotAt(kind, s)
	local a = self.shots[kind]
	return a[math.clamp(math.floor(s / self.file.length % 1 * #a) + 1, 1, #a)]
end

-- ---- colour on the road -----------------------------------------------------------------------------------------------------
--- Colours the racing line for the whole lap. fn(k from 0 to 1 round the lap) gives a Color3; nil takes the colour away.
--- wide: cover the whole road, for the view from far above.
function Track:paint(fn, wide)
	self.painted = (self.painted or 0) + 1
	local mine = self.painted
	local old = self.overlay
	if not fn then
		self.overlay = nil
		if old then
			old:Destroy()
		end
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Overlay"
	local P, n = self.path, self.path.n
	local step = 6
	local rows, per = n // step, CHUNK // step
	task.spawn(function()
		for q0 = 0, rows - 1, per do
			local m = Mesher.new()
			local prev
			for q = q0, math.min(q0 + per, rows) do
				local i = if q == rows then 1 else (q * step) % n + 1
				local c = fn(q / rows)
				local r, g, b = c.R ^ 2.2, c.G ^ 2.2, c.B ^ 2.2
				local lift = if wide then 0.6 else 0.02
				local a0, a1 = if wide then P.hw[i] + 2 else P.off[i] + 0.62, if wide then -P.hw[i] - 2 else P.off[i] - 0.62
				local t = math.tan(P.bank[i])
				local row = {
					m:v(P.cx[i] + P.lx[i] * a0, P.cy[i] - a0 * t + lift, P.cz[i] + P.lz[i] * a0, 0, 1, 0, r, g, b),
					m:v(P.cx[i] + P.lx[i] * a1, P.cy[i] - a1 * t + lift, P.cz[i] + P.lz[i] * a1, 0, 1, 0, r, g, b),
				}
				if prev then
					m:quad(prev[1], prev[2], row[1], row[2])
				end
				prev = row
			end
			m:part(folder, {
				name = "Overlay",
				material = if wide then M.Neon else M.SmoothPlastic,
				transparency = if wide then 0 else 0.12,
			})
		end
		if self.painted ~= mine or self.gone then
			folder:Destroy()
			return
		end
		folder.Parent = self.model
		self.overlay = folder
		if old then
			old:Destroy()
		end
	end)
end

local DASH, DASHES = 5, 92
--- Braking help: short strips on the racing line ahead of the car. fn(s) gives colour and transparency, or nil for none.
function Track:guide(s, fn)
	local g = self.dashes
	if not fn then
		if g then
			for _, p in g.parts do
				p.Transparency = 1
			end
			table.clear(g.at)
		end
		return
	end
	if not g then
		g = { parts = {}, at = {} }
		for i = 1, DASHES do
			g.parts[i] = Stage.block(self.model, Vector3.new(3.4, 0.012, 0.5), CFrame.new(), Color3.new(1, 1, 1), { transparency = 1, shadow = false })
			g.parts[i].Name = "Guide"
		end
		self.dashes = g
	end
	local P = self.path
	local total = math.floor(P.length / DASH)
	local first = math.floor(s / DASH) - 1
	local pose = self.gp or { x = 0, y = 0, z = 0, h = 0, pitch = 0, bank = 0 }
	self.gp = pose
	for q = first, first + DASHES - 1 do
		local slot = q % DASHES + 1
		local p = g.parts[slot]
		local at = (q % total) * DASH
		if g.at[slot] ~= q then
			g.at[slot] = q
			P:at(at, pose)
			p.CFrame = CFrame.new(pose.x * STUD, (pose.y + 0.02) * STUD, pose.z * STUD) * CFrame.Angles(0, pose.h, 0) * CFrame.Angles(pose.bank, 0, -pose.pitch)
		end
		local c, t = fn(at)
		if c then
			p.Color, p.Transparency = c, t
		else
			p.Transparency = 1
		end
	end
end

-- ---- putting it together ----------------------------------------------------------------------------------------------------
--- Builds a circuit. wet: 0 to 1. progress: function(share done, the circuit so far); an error in it stops the work.
function Track.new(file, wet, progress)
	local self = setmetatable({ file = file, wet = wet or 0, solid = {}, pending = 0 }, Track)
	local model = Instance.new("Folder")
	model.Name = "Circuit"
	self.model = model
	if progress then
		progress(0, self)
	end
	self.path = PathM.Path.new(file)
	breathe()
	self.look = PathM.lookOf(file.id)
	self.road = PathM.roadOf(self.path, self.look)
	self.place = Places(file.id)
	Base.prepare(self)
	Base.rooms(self)
	Road.zones(self)
	Walls.plan(self)
	Pits.plan(self)
	Stands.plan(self)
	local seed = 7
	for i = 1, #file.id do
		seed = (seed * 31 + string.byte(file.id, i)) % 4294967296
	end
	-- every step has its own seed, so that a change to one leaves the others as they are
	local steps = {
		Road.surface,
		Road.paint,
		Road.marks,
		Land.build,
		Walls.build,
		Pits.build,
		Stands.build,
		Stands.posts,
		Stands.bridge,
		Sights.build,
		City.build,
		Flora.build,
		self.signs,
		self.gantry,
		self.lamps,
		self.cameras,
		Wear.build,
	}
	for i, f in steps do
		f(self, EMath.rng(seed + i))
		Base.settle(self)
		if progress then
			progress(i / #steps, self)
		end
		breathe()
	end
	Detail.watch(self)
	return self
end
--- What kind of light the circuit wants.
function Track:mood()
	return if self.look.night then "night" elseif self.wet > 0.1 then "wet" else "day"
end
--- Fills the lakes and the sea, or drains them. They are Roblox's own water, which does not leave with the model of the circuit
--- and would stand in the garage and on the next circuit.
function Track:flood(on)
	if not self.pools or self.water == on then
		return
	end
	self.water = on
	if on then
		Land.fill(self)
	else
		workspace.Terrain:Clear()
	end
end
function Track:destroy()
	self.gone = true
	if self.detail then
		self.detail:Disconnect()
	end
	self.model:Destroy()
	self:flood(false)
	if self.labels then
		self.labels:Destroy()
	end
	for _, t in self.trash or {} do
		t:Destroy()
	end
end

return Track
