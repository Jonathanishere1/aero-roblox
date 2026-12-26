--!native
-- A complete car: loads the parts of a configuration, dresses them, and places them for ride height, steering, wheel spin,
-- wing angles and taking apart. Axes on the car: x rearwards, y up, z to the driver's left, metres, origin at the front axle.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Parts = require(Shared.data.Parts)
local Teams = require(Shared.data.Teams).TEAMS
local Variants = require(Shared.data.Variants)
local Assets = require(script.Parent.Assets)

local STUD = Assets.STUD
local CATS = {
	"nose",
	"front_wing",
	"sidepods",
	"engine_cover",
	"floor",
	"diffuser",
	"rear_wing",
	"front_suspension",
	"rear_suspension",
}
-- wheel design of each team, read from photographs of the 2026 cars; the painted ring of each comes from tools/rings.py
local WHEEL = {
	ferrari = "twin",
	mercedes = "broad",
	mclaren = "six",
	redbull = "five",
	aston = "cover",
	alpine = "disc",
	williams = "disc",
	haas = "twin",
	racingbulls = "cover",
	audi = "ten",
	cadillac = "disc",
}
-- anodised colour of the wheel nut
local NUT = {
	ferrari = "#b39a6b",
	mercedes = "#b98e2c",
	mclaren = "#b3202c",
	redbull = "#b3242c",
	aston = "#a81c2c",
	alpine = "#b01c3e",
	williams = "#c24038",
	haas = "#a6a8ad",
	racingbulls = "#a8383a",
	audi = "#cf3d28",
	cadillac = "#cf4a2c",
}
local HUB = { f = { x = 0, y = 0.81, z = 0.3225 }, r = { x = 3.4, y = 0.762, z = 0.31 } }
local RH0 = { f = 0.030, r = 0.045 }
-- how far each flap turns between corner mode and straight mode, in degrees (assumed: the rules limit the end positions only)
local ACTIVE = { fw1 = 15, fw2 = 26, rw1 = 17, rw2 = 30 }
-- parts nobody can see while the bodywork is on
local INSIDE = {
	pu_ice = true,
	pu_turbo = true,
	pu_mguk = true,
	battery = true,
	radiators = true,
}
for _, p in Parts.PARTS do
	for _, n in p.nodes do
		if string.find(n, "^pu_") or n == "radiators" or n == "fs_inboard" or n == "rs_inboard" then
			INSIDE[p.id] = true
		end
	end
end

local Car = {}
Car.__index = Car
Car.HUB, Car.RH0, Car.WHEEL, Car.INSIDE = HUB, RH0, WHEEL, INSIDE

local function hex(s)
	return Color3.fromHex(s)
end

--- parent: where the car's model goes. detail: "full" or "far".
function Car.new(parent: Instance, detail: string?)
	local model = Instance.new("Model")
	model.Name = "Car"
	model.Parent = parent
	local self = setmetatable({
		model = model,
		detail = detail or "full",
		at = CFrame.identity,
		items = {},
		slots = {},
		want = {},
		busy = 0,
		config = nil,
		compound = "soft",
		hF = RH0.f,
		hR = RH0.r,
		roll = 0,
		steer = 0,
		spin = 0,
		apart = 0,
		front = 0,
		rear = 0,
		angles = { fw1 = 0, fw2 = 0, rw1 = 0, rw2 = 0 },
		glowF = 0,
		glowR = 0,
		hidden = {},
		moved = {},
		parts = {},
		frames = {},
		changed = Instance.new("BindableEvent"),
	}, Car)
	-- the chosen part and the part under the pointer live in their own folders, because an outline is drawn around a whole folder
	for _, q in { { "marked", "lineMark", "#ff5a4d" }, { "hinted", "lineHint", "#8fd9ea" } } do
		local m = Instance.new("Model")
		m.Name = q[1]
		m.Parent = model
		local h = Instance.new("Highlight")
		h.FillTransparency, h.OutlineColor, h.OutlineTransparency = 1, Color3.fromHex(q[3]), 0.15
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Enabled = false
		h.Adornee = m
		h.Parent = m
		self[q[1]], self[q[2]] = m, h
	end
	-- a soft shade on the ground. Roblox draws no shadows on slower devices, and without one the car seems to float.
	local shade = Instance.new("Part")
	shade.Name, shade.Transparency, shade.Size = "Shade", 1, Vector3.new(6.4, 2.9, 0.004) * STUD
	shade.Anchored, shade.CanCollide, shade.CanQuery, shade.CanTouch, shade.CastShadow = true, false, false, false, false
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.LightInfluence, gui.SizingMode = Enum.NormalId.Back, 0, Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize, gui.Active, gui.MaxDistance = Vector2.new(320, 144), false, 900
	gui.Parent = shade
	local dark = Instance.new("ImageLabel")
	dark.BackgroundTransparency, dark.BorderSizePixel, dark.Size = 1, 0, UDim2.fromScale(1, 1)
	dark.Parent = gui
	self.shade, self.dark = shade, dark
	return self
end

local ZERO = Vector3.zero
-- the shape changes each component file holds
local SHAPES = {
	nose = { "tip" },
	front_wing = { "chord", "camber", "load" },
	rear_wing = { "chord", "camber" },
	sidepods = { "undercut", "width", "downwash", "inlet", "louvres" },
	engine_cover = { "fin", "tight" },
	floor = { "edge" },
	diffuser = { "height" },
}

-- Solid Glass is Roblox's only material with the tight highlight and bright edge of clear varnish, and it keeps the picture underneath.
local GLOSS, SATIN, POLISHED = Enum.Material.Glass, Enum.Material.SmoothPlastic, Enum.Material.Foil
-- Aston Martin's 2026 green is a satin finish; the others are shown in gloss, as Ferrari and Red Bull returned to it that year
local SATIN_PAINT = { aston = true }
-- the class of tread that belongs to a compound
local TREAD = { intermediate = "inter", wet = "wet" }

--- Colours and surface for one finish.
local function dress(part, finish, team, compound)
	local T = Teams[team]
	part.Color = Color3.new(1, 1, 1)
	if finish == "weave" then -- bare carbon under a thin satin varnish
		part.TextureContent, part.Reflectance = Assets.image("weave"), 0.02
	elseif finish == "weavegloss" then
		part.TextureContent, part.Material, part.Reflectance = Assets.image("weave"), GLOSS, 0.02
	elseif string.sub(finish, 1, 5) == "paint" or string.sub(finish, 1, 4) == "pfar" then
		part.TextureContent = Assets.image(`{team}_{finish}`)
		if SATIN_PAINT[team] then
			part.Reflectance = 0.03
		else
			part.Material, part.Reflectance = GLOSS, 0.03
		end
	elseif finish == "tyre" then -- smooth plastic shone like chrome in a low sun
		part.TextureContent, part.Material = Assets.image(`tyre_{compound}`), Enum.Material.Rubber
	elseif finish == "tread" then
		part.TextureContent, part.Material = Assets.image(`tread:{TREAD[compound] or "slick"}`), Enum.Material.Rubber
	elseif finish == "panel" then
		part.TextureContent = Assets.image("wheel_face")
	elseif finish == "gloss" then
		part.Material, part.Reflectance = GLOSS, 0.03
	elseif finish == "metal" then
		part.Material, part.Reflectance = POLISHED, 0.08
	elseif finish == "cast" then
		part.TextureContent, part.Reflectance = Assets.image("cast"), 0.07
	elseif finish == "glow" then
		part.Material = Enum.Material.Neon
	elseif finish == "helmet" then
		local light = if T.helmet == "#f2f2f0" then "1b1b1d" else "f4f4f1"
		part.TextureContent = Assets.image(`helmet:{string.sub(T.helmet, 2)},{string.sub(T.accent, 2)},{light}`)
		part.Material, part.Reflectance = GLOSS, 0.03
	elseif finish == "suit" then
		part.TextureContent, part.Material = Assets.image(`cloth:{string.sub(T.suit, 2)}`), Enum.Material.Fabric
	elseif finish == "cloth" then
		part.TextureContent, part.Material = Assets.image("cloth:"), Enum.Material.Fabric
	elseif finish == "ring" then
		part.TextureContent, part.Reflectance = Assets.image(`skin_ring_{team}`), 0.03
	elseif finish == "accent" then
		part.Color, part.Material, part.Reflectance = hex(NUT[team] or T.accent), POLISHED, 0.1
	end
end

function Car:clear(slot)
	for _, it in self.slots[slot] or {} do
		it.part:Destroy()
		if it.plain then
			it.plain:Destroy()
			it.plain = nil -- the wind tunnel would try to bring it back
		end
	end
	self.slots[slot] = nil
	self:gather()
end

function Car:gather()
	table.clear(self.items)
	for _, list in self.slots do
		for _, it in list do
			table.insert(self.items, it)
		end
	end
	self.parts, self.frames = table.create(#self.items), table.create(#self.items)
	for i, it in self.items do
		self.parts[i] = it.part
	end
end

--- One mesh of the car with everything needed to place it.
function Car:item(j, i, e, corner, front, side)
	local mirror = corner > 0 and side < 0
	local part = Assets.part(j.name, i, mirror)
	dress(part, e.finish, j.team, self.compound)
	local mid = (e.lo + e.hi) / 2
	if mirror then
		mid = Vector3.new(mid.X, mid.Y, -mid.Z)
	end
	return {
		part = part,
		mesh = e,
		id = e.part,
		group = e.group,
		side = e.side,
		finish = e.finish,
		corner = corner,
		front = front,
		lr = side,
		mid = CFrame.new(mid * STUD),
		pivot = e.pivot * STUD,
		flap = string.match(e.group, "^[fr]w[12]$"),
		spin = string.find(e.group, "_spin$") ~= nil,
		color = part.Color,
		team = j.team,
	}
end

--- The file of one component, with the shape changes of its specification and of the setup. Settings that change a shape do so in quarter steps.
local function step(v)
	return math.round(v * 4) / 4
end
function Car.fileFor(config, cat)
	local part, s = config.parts[cat], config.setup
	local m = Variants.modOf(cat, part.variant)
	local list = {}
	for _, k in SHAPES[cat] or {} do
		local v = m[k] or 0
		if k == "louvres" then
			v += step((s.cooling - 45) / 40)
		elseif k == "edge" then
			v += step((s.floorSeal - 55) / 60)
		elseif k == "height" then
			v += step((s.diffuserKick - 50) / 55)
		end
		if math.abs(v) > 1e-3 then
			table.insert(list, string.format("%s=%.3g", k, v))
		end
	end
	local name = `{part.team}_{cat}`
	return if #list > 0 then `{name}@{table.concat(list, ",")}` else name
end

--- The files one configuration needs, in the order they are worth having.
function Car.filesFor(config, detail)
	local shell, w = config.parts.engine_cover.team, WHEEL[config.parts.wheels.team]
	if detail == "far" then
		return { `{shell}_far`, "common_far", `wheels_{w}_far` }
	end
	local names = {}
	for _, cat in CATS do
		table.insert(names, Car.fileFor(config, cat))
	end
	table.insert(names, "common")
	table.insert(names, `wheels_{w}`)
	return names
end

--- Shows a configuration. Only what differs from the car on screen is loaded. Waits until it is complete.
function Car:setConfig(config, compound: string?, progress: ((number) -> ())?)
	self.config = config
	self.compound = compound or self.compound
	local far = self.detail == "far"
	local shell, wt = config.parts.engine_cover.team, config.parts.wheels.team
	local jobs = {}
	local function put(slot, name, team, wheels)
		local sig = `{name}|{team}|{if wheels then self.compound else ""}`
		if self.want[slot] ~= sig then
			self.want[slot] = sig
			table.insert(jobs, { slot = slot, name = name, team = team, wheels = wheels, sig = sig })
		end
	end
	if far then
		put("body", `{shell}_far`, shell)
		put("common", "common_far", shell)
		put("wheels", `wheels_{WHEEL[wt]}_far`, wt, true)
	else
		for _, cat in CATS do
			put(cat, Car.fileFor(config, cat), config.parts[cat].team)
		end
		put("common", "common", shell)
		put("wheels", `wheels_{WHEEL[wt]}`, wt, true)
	end
	self:setAngles(config)
	if #jobs == 0 then
		if progress then
			progress(1)
		end
		return
	end
	self.busy += 1
	local names = {}
	for _, j in jobs do
		table.insert(names, (string.gsub(j.name, "@.*", "")))
	end
	task.spawn(Assets.fetch, names)
	local failed
	local done = 0
	local function run(j)
		local ok, err = pcall(function()
			local list = Assets.meshes(j.name)
			local made, open, problem = {}, 0, nil
			for i, e in list do
				for _, corner in if j.wheels then { 1, 2, 3, 4 } else { 0 } do
					local front, side = corner <= 2, if corner % 2 == 1 then 1 else -1
					if corner > 0 and (string.sub(e.group, 1, 2) == "wf") ~= front then
						continue
					end
					open += 1
					task.spawn(function()
						local ok, it = pcall(function()
							return self:item(j, i, e, corner, front, side)
						end)
						if ok then
							table.insert(made, it)
						else
							problem = problem or it
							warn(`AERO {j.name} mesh {i}: {it}`)
						end
						open -= 1
					end)
				end
			end
			while open > 0 do
				task.wait()
			end
			if problem then
				for _, it in made do
					it.part:Destroy()
				end
				error(problem, 0)
			end
			-- also when the car is out of sight just now: it would never be asked for again (a destroyed car wants nothing)
			if self.want[j.slot] == j.sig then
				self:clear(j.slot)
				self.slots[j.slot] = made
				self:gather()
				self:place()
				for _, it in made do
					it.part.Parent = self.model
					it.home = self.model
				end
				self:show()
			else
				for _, it in made do
					it.part:Destroy()
				end
			end
		end)
		if not ok then
			self.want[j.slot] = nil
			failed = err
		end
		done += 1
		if progress then
			progress(done / #jobs)
		end
	end
	for _, j in jobs do
		task.spawn(run, j)
	end
	while done < #jobs do
		task.wait()
	end
	self.busy -= 1
	if self.busy == 0 then
		Assets.tidy(36, 40)
	end
	self.changed:Fire()
	if self.shade and not self.shaded then
		self.shaded = true
		-- the car is complete without it, so a failure here is not one of the car
		local fine, picture = pcall(Assets.image, "shade")
		if fine and self.shade then
			self.dark.ImageContent = picture
			self.shade.Parent = self.model
		end
	end
	if failed then
		error(failed, 0)
	end
end

function Car:setAngles(config)
	local s = config.setup
	local fm, rm = Variants.modOf("front_wing", config.parts.front_wing.variant), Variants.modOf("rear_wing", config.parts.rear_wing.variant)
	local fa, ra = (fm.angle or 0) + s.fwAngle, (rm.angle or 0) + s.rwAngle
	self.angles = { fw1 = fa, fw2 = fa + s.fwFlap, rw1 = ra, rw2 = ra + s.rwFlap }
end

local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- Works out where everything is now. Call after changing any of the car's numbers.
function Car:place()
	local at, T = self.at, self.apart
	local body = at * CFrame.new(0, self.hF * STUD, 0) * CFrame.Angles(self.roll, 0, math.atan2(self.hR - self.hF, 3.4))
	local corner = {}
	local slide = ease(T * 1.55 - 0.25 * 0.55)
	for c = 1, 4 do
		local front, side = c <= 2, if c % 2 == 1 then 1 else -1
		local h, rh = if front then HUB.f else HUB.r, if front then RH0.f else RH0.r
		local x = h.x + (if front then Parts.AXLE_SPREAD.f else Parts.AXLE_SPREAD.r) * slide
		local root = at * CFrame.new(x * STUD, (h.z + rh) * STUD, -side * h.y * STUD)
		if front and self.steer ~= 0 then
			root *= CFrame.Angles(0, self.steer, 0)
		end
		corner[c] = { root, root * CFrame.Angles(0, 0, self.spin % (2 * math.pi)) }
	end
	local D = math.pi / 180
	local a, onlyLast = self.angles, self.config and Parts.LAST_FLAP_ONLY[self.config.parts.front_wing.team]
	local turn = {
		fw1 = CFrame.Angles(0, 0, (a.fw1 - (if onlyLast then 0 else ACTIVE.fw1) * self.front) * D),
		fw2 = CFrame.Angles(0, 0, (a.fw2 - ACTIVE.fw2 * self.front) * D),
		rw1 = CFrame.Angles(0, 0, (a.rw1 - ACTIVE.rw1 * self.rear) * D),
		rw2 = CFrame.Angles(0, 0, (a.rw2 - ACTIVE.rw2 * self.rear) * D),
	}
	local offset = {}
	if T > 0 then
		for _, p in Parts.PARTS do
			local t = ease(T * 1.55 - p.step * 0.55)
			offset[p.id] = Vector3.new(p.explode[1] * t, p.explode[3] * t, p.explode[2] * t) * STUD
		end
	end
	local frames = self.frames
	for i, it in self.items do
		local o = offset[it.id] or ZERO
		if it.corner > 0 then
			local c = corner[it.corner]
			local base = if it.spin then c[2] else c[1]
			if T > 0 then
				-- wheel parts slide along the axle, away from the car
				base = base * CFrame.new(0, 0, -it.lr * o.Z) + Vector3.new(0, o.Y, 0)
			end
			frames[i] = base * it.mid
		elseif T == 0 and not it.flap then
			frames[i] = body * it.mid
		else
			local z = if it.side == "L" then o.Z elseif it.side == "R" then -o.Z else 0
			local m = body * CFrame.new(it.pivot + Vector3.new(o.X, o.Y, -z))
			if it.flap then
				m *= turn[it.flap]
			end
			frames[i] = m * it.mid
		end
	end
	workspace:BulkMoveTo(self.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	if self.shade then
		self.shade.CFrame = at * CFrame.new(1.7 * STUD, 0.014 * STUD, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
		self.dark.ImageTransparency = if self.only or self.fade then 1 else math.min(1, 0.1 + T * 2.4)
	end
end

--- Which parts are drawn: hidden parts, one part alone, bodywork faded, and parts inside a closed car.
function Car:show()
	local closed = self.apart == 0 and not self.xray and not self.only and not next(self.hidden) and not self.open
	for _, it in self.items do
		local on = not self.hidden[it.id]
		if self.only and not self.only[it.id] then
			on = false
		end
		if closed and INSIDE[it.id] and self.slots.sidepods and self.slots.engine_cover then
			on = false
		end
		if self.headless and it.id == "helmet" then
			on = false
		end
		local t = if on then 0 else 1
		if on and self.xray and self.xray[it.id] then
			t = self.xray[it.id]
		end
		if on and self.fade then
			t = self.fade
		end
		if on and self.dim and self.dim.id ~= it.id then
			t = math.max(t, self.dim.by)
		end
		local home = self.model
		if t < 1 and self.mark == it.id then
			home = self.marked
		elseif t < 1 and self.hint == it.id then
			home = self.hinted
		end
		if it.shown ~= t or it.home ~= home then
			it.shown, it.home = t, home
			it.part.Transparency = t
			it.part.CastShadow = t == 0 and not (INSIDE[it.id] or it.mesh.t < 60)
			-- a part that is not drawn costs nothing once it is out of the scene
			it.part.Parent = if t >= 1 then nil else home
		end
	end
	self.lineMark.Enabled = self.mark ~= nil and self.mark ~= false
	self.lineHint.Enabled = self.hint ~= nil and self.hint ~= false and self.hint ~= self.mark
end

--- Disc colour from temperature in C.
function Car:setBrakeGlow(f, r)
	if math.abs(f - self.glowF) < 8 and math.abs(r - self.glowR) < 8 then
		return
	end
	self.glowF, self.glowR = f, r
	for _, it in self.items do
		if it.finish == "disc" then
			local k = math.clamp(((if it.front then f else r) - 380) / 520, 0, 1)
			it.part.Material = if k > 0.05 then Enum.Material.Neon else SATIN
			it.part.Color = if k > 0.05 then Color3.new(0.25 + 0.75 * k, 0.05 + 0.28 * k * k, 0.02):Lerp(it.color, 0) else it.color
		end
	end
end

--- Paints the whole car one colour, for a ghost or a comparison car.
function Car:setGhost(color: Color3?, transparency: number?)
	self.fade = transparency
	if color and self.shade then
		self.shade:Destroy()
		self.shade = nil
	end
	for _, it in self.items do
		if color then
			it.part.TextureContent = Content.none
			it.part.Color = color
			it.part.Material = Enum.Material.SmoothPlastic
			it.part.Reflectance = 0
			it.part.CastShadow = false
		end
	end
	self:show()
end

function Car:destroy()
	for _, it in self.items do
		it.part:Destroy()
	end
	self.items, self.slots, self.want = {}, {}, {}
	self.model:Destroy()
	self.changed:Destroy()
end

return Car
