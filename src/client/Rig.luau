--!native
-- The car (and the comparison car) shown in the studio, shared by every lab that needs them, with taking apart, x-ray,
-- selection, wing movement and suspension movement.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Parts = require(Shared.data.Parts)
local Config = require(Shared.data.Config)
local Assets = require(script.Parent.Assets)
local Car = require(script.Parent.Car)
local Pick = require(script.Parent.Pick)
local Room = require(script.Parent.Room)
local Stage = require(script.Parent.Stage)
local Store = require(script.Parent.Store)
local UI = require(script.Parent.UI)
local STUD = Assets.STUD
local S = Store.S

local CX = 1.45 -- the car is centred on the scene by moving it this far forward
local Rig: any = { CX = CX, compound = "soft" }
local XRAY = {
	nose = 0.8,
	monocoque = 0.75,
	sidepods = 0.84,
	engine_cover = 0.84,
	floor = 0.72,
	inlets = 0.8,
	air_intake = 0.8,
	camera = 0.8,
	floorboard = 0.75,
	diffuser = 0.72,
	gearbox_shell = 0.6,
}
Rig.XRAY = XRAY

local floorPart
local cars = {}
local anim = { ex = 0, act = 0, t = 0 }
Rig.anim = anim
local force -- a lab's own view settings
local wantCar, loading = nil, false

local function make(i)
	if not cars[i] then
		cars[i] = Car.new(Stage.world, "full")
	end
	return cars[i]
end
Rig.make = make
function Rig.car()
	return cars[1]
end
function Rig.other()
	return cars[2]
end

function Rig.get(key)
	if force and force[key] ~= nil then
		return force[key]
	end
	return S[key]
end

--- Draws parts according to the current view: x-ray, taken apart, the selected part, or one group alone.
function Rig.show()
	local apart, sel, hov = Rig.get("explode") > 0, S.selected, S.hover
	for _, c in cars do
		c.xray = if Rig.get("xray") then XRAY else nil
		c.dim = if Rig.locate and sel then { id = sel, by = 0.86 } elseif apart and sel and not Rig.quiz then { id = sel, by = 0.9 } else nil
		c.only = Rig.only
		c.open = Rig.open
		-- only the garage, where a part can be chosen, outlines the chosen one
		c.mark, c.hint = if Rig.click then sel or nil else nil, if apart or not Rig.click then hov or nil else nil
		c:show()
	end
end

local function sync()
	if not Rig.active then
		return
	end
	loading = true
	local mine = wantCar or Store.active()
	local compare = Rig.get("compare")
	local other = if compare then (Rig.beside or Store.other()) else nil
	local ok, err = pcall(function()
		local a = make(1)
		local first = #a.items == 0
		if first and Rig.progress then
			a:setConfig(mine, S.compound, Rig.progress)
		else
			a:setConfig(mine, S.compound)
		end
		if other then
			make(2):setConfig(other, S.compound)
		end
	end)
	loading = false
	if not ok then
		warn("AERO car:", err)
		UI.toast(`A component model could not be loaded. {err}`, true)
	end
	Rig.show()
	if Rig.changed then
		Rig.changed()
	end
end
local queued = false
function Rig.sync()
	if queued then
		return
	end
	queued = true
	task.defer(function()
		while loading do
			task.wait()
		end
		queued = false
		sync()
	end)
end
function Rig.isLoading()
	return loading or queued
end

--[[ Puts the car in the studio. o: car = another configuration, force = view settings this lab always uses, floor = false for none,
	drive = function(car, dt) that poses the car each frame after the defaults, click = what a click on a part does ]]
function Rig.enter(o)
	o = o or {}
	Rig.active = true
	wantCar, force, Rig.drive, Rig.click, Rig.locate, Rig.quiz = o.car, o.force, o.drive, o.click, nil, nil
	Rig.only, Rig.open, Rig.beside, Rig.changed, Rig.spot = o.only, o.open, o.beside, o.changed, o.spot
	anim.ex = Rig.get("explode")
	for _, c in cars do
		c.model.Parent = Stage.world
		c.apart = anim.ex -- or the parts inside stay hidden when the car is shown taken apart
		c.steer, c.spin, c.roll = 0, 0, 0
		c:setBrakeGlow(0, 0)
	end
	if not floorPart then
		Stage.room = Room.new(Stage.world)
		floorPart = Stage.room.root
	end
	floorPart.Parent = if o.floor == false then nil else Stage.world
	if Stage.mood ~= "studio" then
		Stage.light("studio")
	end
	Stage.fov = 32
	Stage.onFrame = Rig.frame
	Rig.sync()
end
function Rig.leave()
	Rig.active = false
	for _, c in cars do
		c.model.Parent = nil
	end
	if floorPart then
		floorPart.Parent = nil
	end
end
function Rig.setCar(c)
	wantCar = c
	Rig.sync()
end
function Rig.set(o)
	for k, v in o do
		if k == "force" then
			force = v
		else
			Rig[k] = v
		end
	end
	Rig.sync()
end
--- Changes the view settings a lab always uses, without loading anything.
function Rig.force(o)
	force = o
	Rig.show()
end
function Rig.floor(on)
	if floorPart then
		floorPart.Parent = if on then Stage.world else nil
	end
end

function Rig.frame(dt)
	local a = anim
	dt = math.min(dt, 0.05)
	a.t += dt
	local to = if Rig.locate then 0 else Rig.get("explode")
	local moved = a.ex ~= to
	if moved then
		local d = to - a.ex
		local was = a.ex
		a.ex += math.sign(d) * math.min(math.abs(d), dt / 1.6)
		if (was == 0) ~= (a.ex == 0) then
			for _, c in cars do
				c.apart = a.ex
			end
			Rig.show()
		end
	end
	local act = if Rig.get("autoActive") then (if math.sin(a.t * 1.3) > 0 then 1 else 0) else Rig.get("active")
	a.act += (act - a.act) * (1 - math.exp(-dt * 7))
	local bounce = if Rig.get("bounce") then 1 else 0
	local compare = Rig.get("compare")
	for i, c in cars do
		local cfg = c.config
		if cfg then
			local s = cfg.setup
			c.at = if Rig.spot
				then CFrame.new(Rig.spot(i) * STUD)
				else CFrame.new(-CX * STUD, 0, (if compare then (if i == 1 then 1.55 else -1.55) else 0) * STUD)
			c.apart, c.front, c.rear = a.ex, a.act, a.act
			c.hF = s.rhF / 1000 + bounce * (0.014 * math.sin(a.t * 5.2) + 0.008)
			c.hR = s.rhR / 1000 + bounce * (0.018 * math.sin(a.t * 5.2 - 1.1) + 0.01)
			c.roll = bounce * 0.013 * math.sin(a.t * 3.1)
			c.steer = bounce * 0.10 * math.sin(a.t * 1.7)
			if i == 2 then
				c.model.Parent = if compare then Stage.world else nil
			end
			if i == 1 and Rig.drive then
				Rig.drive(c, dt)
			end
			if i == 1 or compare then
				c:place()
			end
		end
	end
end

--- The part under a ray, or nil.
function Rig.pick(ray)
	local c = cars[1]
	if not c or #c.items == 0 then
		return nil
	end
	local it, d = Pick.cast(c, ray.Origin, ray.Direction)
	if it then
		return it.id, it, d
	end
	return nil
end

--- car axes (x rear, y right, z up) to scene axes
function Rig.scene(p)
	return Vector3.new(p[1] - CX, p[3] + 0.035, -p[2])
end

local function corners(c, want)
	local out = {}
	for i, it in c.items do
		if it.shown and it.shown < 1 and (not want or want(it)) then
			local cf, h = c.frames[i], (it.mesh.hi - it.mesh.lo) / 2 * STUD
			for q = 0, 7 do
				table.insert(
					out,
					cf:PointToWorldSpace(
						Vector3.new(if q % 2 == 1 then h.X else -h.X, if q // 2 % 2 == 1 then h.Y else -h.Y, if q // 4 == 1 then h.Z else -h.Z)
					) / STUD
				)
			end
		end
	end
	return out
end
local function posed(c, ex, fn)
	local was = c.apart
	c.apart = ex
	c:place()
	local r = fn()
	c.apart = was
	c:place()
	return r
end

--- Lowest and highest corner, in metres, of what car i shows when it stands at the origin.
function Rig.bounds(i)
	local c = cars[i]
	if not c then
		return nil
	end
	local was = c.at
	c.at = CFrame.identity
	c:place()
	local lo, hi = Vector3.one * 99, Vector3.one * -99
	for _, p in corners(c) do
		lo, hi = lo:Min(p), hi:Max(p)
	end
	c.at = was
	c:place()
	return lo, hi
end

--- Camera position that shows the whole spread-out car in the free part of the window.
function Rig.fitApart(dir, side)
	local c = cars[1]
	local pts = posed(c, 1, function()
		return corners(c)
	end)
	local fw, fh, H = Stage.clear()
	fw *= 1 - (side or 0)
	local tan = math.tan(math.rad(Stage.fov / 2))
	local d = dir.Unit
	local right = Vector3.yAxis:Cross(d).Unit
	local up = d:Cross(right)
	local lo, hi = Vector3.one * 99, Vector3.one * -99
	for _, p in pts do
		lo, hi = lo:Min(p), hi:Max(p)
	end
	local at, D = (lo + hi) / 2, 10
	if #pts == 0 then
		return Vector3.new(0, 1, 0), Vector3.new(-6, 5, 8)
	end
	for _ = 1, 8 do
		local a, b, e, f = 9, -9, 9, -9
		for _, p in pts do
			local v = p - at
			local z = D - v:Dot(d)
			local x, y = v:Dot(right) / z / tan, v:Dot(up) / z / tan
			a, b, e, f = math.min(a, x), math.max(b, x), math.min(e, y), math.max(f, y)
		end
		at += right * ((a + b) / 2 * D * tan) + up * ((e + f) / 2 * D * tan)
		D *= math.max((b - a) / (2 * (fw - 30) / H), (f - e) / (2 * (fh * 0.94 - 8) / H))
	end
	return at, at + d * D
end

--- Camera position that shows one part as large as the free space allows.
function Rig.fitPart(id, ex, side)
	local c, p = cars[1], Parts.PART[id]
	if not c or not p then
		return nil
	end
	local wheel = p.group == "Corners"
	local pts = posed(c, ex, function()
		return corners(c, function(it)
			-- of the four wheels the front left one, which is on the side the camera looks from
			return it.id == id and (it.corner == 0 or it.corner == 2) and not (it.side == "R" and ex > 0 and p.explode[2] ~= 0)
		end)
	end)
	if #pts == 0 then
		return nil
	end
	local lo, hi = Vector3.one * 99, Vector3.one * -99
	for _, q in pts do
		lo, hi = lo:Min(q), hi:Max(q)
	end
	local at, r = (lo + hi) / 2, 0.12
	for _, q in pts do
		r = math.max(r, (q - at).Magnitude)
	end
	local fw, fh, H = Stage.clear()
	fw *= 1 - (side or 0)
	local f = p.from
	local dir = Vector3.new(f[1], f[3], if wheel then math.abs(f[2]) + 0.3 else math.abs(f[2])).Unit
	local tan = math.tan(math.rad(Stage.fov / 2))
	local D = math.max(0.5, r * 1.05 * H / (tan * math.min(fw - 40, fh * 0.94 - 8)))
	local eye = at + dir * D
	return at, Vector3.new(eye.X, math.max(0.12, eye.Y), eye.Z)
end

Store.on({ "configs", "activeId", "compareId", "compound", "compare" }, function()
	if Rig.active then
		Rig.sync()
	end
end)
Store.on({ "selected", "hover", "xray", "explode" }, function()
	if Rig.active then
		Rig.show()
	end
end)
Rig.hash = Config.configHash
return Rig
