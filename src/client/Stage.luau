--!native
-- The camera, the light, and the pointer. Positions are given in metres in scene axes (x rearwards, y up, z to the driver's left).
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Assets = require(script.Parent.Assets)
local UI = require(script.Parent.UI)

local STUD = Assets.STUD
local Stage: any = { fov = 32, moved = 0 }
local camera = workspace.CurrentCamera
Stage.camera = camera

-- a long lens: what stands well behind the car is out of focus
local lens = Instance.new("DepthOfFieldEffect")
lens.Enabled, lens.NearIntensity, lens.FarIntensity, lens.InFocusRadius = false, 0, 0.32, 14
lens.Parent = Lighting
Stage.lens = lens

local world = Instance.new("Folder")
world.Name = "AeroWorld"
world.Parent = workspace
Stage.world = world

-- ---- free area --------------------------------------------------------------------------------------------------------------
-- part of the window that no panel covers, in pixels
Stage.view = { x0 = 0, y0 = 0, x1 = 1280, y1 = 720 }
local home -- the last view asked for, until someone moves the camera by hand
local refit
function Stage.setView(x0, y0, x1, y1)
	Stage.view = { x0 = x0, y0 = y0, x1 = math.max(x1, x0 + 60), y1 = math.max(y1, y0 + 60) }
	refit()
end
-- pixels at the top and bottom of that part which buttons and labels cover
local over = { top = 0, bottom = 0 }
function Stage.setOver(top, bottom)
	if math.abs(top - over.top) + math.abs(bottom - over.bottom) > 1.5 then
		over = { top = top, bottom = bottom }
		refit()
		return true
	end
	return false
end
--- Width and height of the part that nothing covers, the height of the window, and the top and bottom of that part.
function Stage.clear()
	local v = Stage.view
	local h = v.y1 - v.y0
	local top = math.min(over.top, h * 0.4)
	local bottom = math.min(over.bottom, h * 0.6 - top)
	return v.x1 - v.x0, h - top - bottom, camera.ViewportSize.Y, v.y0 + top, v.y1 - bottom
end
function Stage.free()
	local v, s = Stage.view, camera.ViewportSize
	return v.x1 - v.x0, v.y1 - v.y0, s.X, s.Y
end

-- ---- orbit camera -----------------------------------------------------------------------------------------------------------
local orbit = { at = Vector3.new(0, 0.4, 0), yaw = 0, pitch = 0.2, dist = 6, min = 0.45, max = 20, floor = true }
Stage.orbit = orbit
local glide -- a move in progress
local shift, wantShift = Vector2.zero, Vector2.zero
local spinYaw, spinPitch = 0, 0
Stage.enabled = true -- false while something else moves the camera

local function polar(v)
	local d = v.Magnitude
	return math.atan2(v.X, v.Z), math.asin(math.clamp(v.Y / math.max(d, 1e-6), -1, 1)), d
end
local function ease(t)
	return if t < 0.5 then 4 * t ^ 3 else 1 - (-2 * t + 2) ^ 3 / 2
end
--- How much further away than drawn a view has to be in this window.
local function reach(o)
	-- the views were drawn for a window 1.35 times as wide as it is high
	local w, h, H = Stage.clear()
	local shape = w / h / 1.35
	local k = H / h * math.max(1, 1 / shape)
	if o.long and shape > 1 then
		k /= math.min(1.32, shape ^ 0.32) -- a car is long and low, so a wide window has room for a closer view
	end
	return math.min(3.4, k) * (o.near or 1)
end
function refit()
	if home then
		local d = home.drawn * reach(home.o)
		if glide then
			glide.dist1 = d
		else
			orbit.dist = d
		end
	end
end
--- Moves the camera to look at a point from a position. o: now, fitted (distance already right for this window), floor, min, max,
--- long (the subject is a whole car), side (share of the free width kept clear on the left for a card), low (share kept clear at the bottom).
function Stage.look(pos: Vector3, at: Vector3, o)
	o = o or {}
	local v = pos - at
	home = nil
	if not o.fitted then
		home = { drawn = v.Magnitude, o = o }
		v *= reach(o)
	end
	local yaw, pitch, dist = polar(v)
	orbit.floor = o.floor ~= false
	orbit.min, orbit.max = o.min or 0.45, o.max or 20
	wantShift = Vector2.new(o.side or 0, o.low or 0)
	spinYaw, spinPitch = 0, 0
	if o.now or not Stage.enabled then
		orbit.at, orbit.yaw, orbit.pitch, orbit.dist = at, yaw, pitch, dist
		glide = nil
		return
	end
	local d = (yaw - orbit.yaw) % (2 * math.pi)
	if d > math.pi then
		d -= 2 * math.pi
	end
	glide = {
		t = 0,
		at0 = orbit.at,
		yaw0 = orbit.yaw,
		pitch0 = orbit.pitch,
		dist0 = orbit.dist,
		at1 = at,
		yaw1 = orbit.yaw + d,
		pitch1 = pitch,
		dist1 = dist,
	}
end
--- The camera placed at a point looking along the orbit direction, shifted so that the subject is in the middle of the free area.
local function orbitFrame()
	local cp = math.cos(orbit.pitch)
	local dir = Vector3.new(math.sin(orbit.yaw) * cp, math.sin(orbit.pitch), math.cos(orbit.yaw) * cp)
	local eye = orbit.at + dir * orbit.dist
	if orbit.floor and eye.Y < 0.05 then
		eye = Vector3.new(eye.X, 0.05, eye.Z)
	end
	local up = if math.abs(dir.Y) > 0.999 then Vector3.new(-math.sin(orbit.yaw), 0, -math.cos(orbit.yaw)) else Vector3.yAxis
	local cf = CFrame.lookAt(eye * STUD, orbit.at * STUD, up)
	local v, s = Stage.view, camera.ViewportSize
	local w, h, _, y0, y1 = Stage.clear()
	local mx = (v.x0 + v.x1) / 2 - s.X / 2 + shift.X * w / 2
	local my = (y0 + y1) / 2 - s.Y / 2 - shift.Y * h / 2
	local k = 2 * math.tan(math.rad(Stage.fov / 2)) * orbit.dist * STUD / s.Y
	return cf * CFrame.new(-mx * k, my * k, 0)
end

--- Points the camera directly, for views that follow a car. fov is for the height of the free part of the window, and the middle
--- of that part looks straight ahead. Everything here is in studs.
Stage.covered = 0 -- pixels at the bottom of the free part that instruments cover
Stage.coveredTop = 0 -- and buttons at its top
function Stage.aim(cf: CFrame, fov: number)
	local v, s = Stage.view, camera.ViewportSize
	-- in a small window the instruments would hide the car, so the picture moves up above them
	local h = v.y1 - v.y0
	local y0 = v.y0 + math.min(Stage.coveredTop, h * 0.3)
	local y1 = v.y1 - math.clamp(Stage.covered - h * 0.28, 0, h * 0.45)
	local k = math.min(1.7, math.tan(math.rad(fov / 2)) * s.Y / math.max(60, y1 - y0))
	local ox, oy = ((v.x0 + v.x1) - s.X) / s.Y, ((y0 + y1) - s.Y) / s.Y
	camera.FieldOfView = math.clamp(math.deg(2 * math.atan(k)), 1, 119)
	camera.CFrame = cf * CFrame.Angles(math.atan(oy * k), math.atan(ox * k), 0)
	camera.Focus = cf * CFrame.new(0, 0, -20)
end

-- ---- pointer ----------------------------------------------------------------------------------------------------------------
Stage.onClick, Stage.onHover = nil, nil -- set by the open lab: function(ray in studs)
local touches, press, last, pinch = {}, nil, nil, nil
local function inside(p)
	local v = Stage.view
	return p.X >= v.x0 and p.X <= v.x1 and p.Y >= v.y0 and p.Y <= v.y1
end
local function at(input)
	local inset = GuiService:GetGuiInset()
	-- pointer positions leave out the bar at the top of the window
	return Vector2.new(input.Position.X, input.Position.Y + inset.Y)
end
function Stage.ray(p: Vector2)
	return camera:ViewportPointToRay(p.X, p.Y)
end
UserInputService.InputBegan:Connect(function(input, taken)
	if taken or not Stage.enabled then
		return
	end
	local k = input.UserInputType
	if k == Enum.UserInputType.MouseButton1 or k == Enum.UserInputType.MouseButton2 or k == Enum.UserInputType.Touch then
		local p = at(input)
		if not inside(p) then
			return
		end
		if k == Enum.UserInputType.Touch then
			touches[input] = p
		end
		glide = nil
		spinYaw, spinPitch = 0, 0
		press = {
			input = input,
			from = p,
			pan = k == Enum.UserInputType.MouseButton2 or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift),
			far = 0,
		}
		last = p
	end
end)
local function drag(d)
	local _, _, _, H = Stage.free()
	home = nil
	if press.pan then
		local cf = camera.CFrame
		local k = 2 * math.tan(math.rad(Stage.fov / 2)) * orbit.dist / H
		orbit.at += (cf.RightVector * -d.X + cf.UpVector * d.Y) * k
	else
		spinYaw, spinPitch = -d.X * 0.0052, d.Y * 0.0052
		orbit.yaw += spinYaw
		orbit.pitch += spinPitch
	end
end
local hoverAt = 0
UserInputService.InputChanged:Connect(function(input, taken)
	if not Stage.enabled then
		return
	end
	local k = input.UserInputType
	if k == Enum.UserInputType.MouseMovement or k == Enum.UserInputType.Touch then
		local p = at(input)
		if k == Enum.UserInputType.Touch and touches[input] then
			touches[input] = p
			local a, b
			for _, q in touches do
				if a then
					b = q
				else
					a = q
				end
			end
			if b then
				local d = (a - b).Magnitude
				if pinch then
					home = nil
					orbit.dist = math.clamp(orbit.dist * pinch / math.max(d, 1), orbit.min, orbit.max)
				end
				pinch = d
				if press then
					press.far = 99
				end
				last = p
				return
			end
		end
		if press then
			if k == Enum.UserInputType.Touch and press.input ~= input then
				return
			end
			local d = p - last
			press.far += d.Magnitude
			if press.far > 4 then
				drag(d)
			end
			last = p
		elseif Stage.onHover and os.clock() - hoverAt > 0.05 and k == Enum.UserInputType.MouseMovement then
			hoverAt = os.clock()
			if inside(p) and not taken then
				Stage.onHover(Stage.ray(p), p)
			else
				Stage.onHover(nil)
			end
		end
	elseif k == Enum.UserInputType.MouseWheel and not taken and inside(at(input)) then
		glide, home = nil, nil
		orbit.dist = math.clamp(orbit.dist * 0.9 ^ input.Position.Z, orbit.min, orbit.max)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	touches[input] = nil
	if pinch then
		-- the finger that stays goes on from where it is
		pinch, press = nil, nil
		local rest, p = next(touches)
		if rest then
			press = { input = rest, from = p, pan = false, far = 99 }
			last = p
		end
		return
	end
	if press and press.input == input then
		local p = press
		press = nil
		if p.far <= 4 and Stage.enabled and Stage.onClick and input.UserInputType ~= Enum.UserInputType.MouseButton2 and inside(p.from) then
			Stage.onClick(Stage.ray(p.from), p.from)
		end
	end
end)

--- Called every frame before drawing: function(dt). One at a time, owned by the open lab.
Stage.onFrame = nil
RunService:BindToRenderStep("AeroCamera", Enum.RenderPriority.Camera.Value, function(dt)
	dt = math.min(dt, 0.1)
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if Stage.onFrame then
		Stage.onFrame(dt)
	end
	if not Stage.enabled then
		return
	end
	if glide then
		glide.t = math.min(1, glide.t + math.min(dt, 0.05) / 0.85)
		local e = ease(glide.t)
		orbit.at = glide.at0:Lerp(glide.at1, e)
		orbit.yaw = glide.yaw0 + (glide.yaw1 - glide.yaw0) * e
		orbit.pitch = glide.pitch0 + (glide.pitch1 - glide.pitch0) * e
		orbit.dist = glide.dist0 + (glide.dist1 - glide.dist0) * e
		if glide.t >= 1 then
			glide = nil
		end
	elseif not press then
		local k = math.exp(-dt * 7)
		spinYaw *= k
		spinPitch *= k
		orbit.yaw += spinYaw * dt * 40
		orbit.pitch += spinPitch * dt * 40
	else
		-- a view that is held still before it is let go stays where it is
		local k = math.exp(-dt * 14)
		spinYaw *= k
		spinPitch *= k
	end
	orbit.pitch = math.clamp(orbit.pitch, if orbit.floor then 0.01 else -1.5, 1.53)
	shift += (wantShift - shift) * (1 - math.exp(-dt * 6))
	camera.FieldOfView = Stage.fov
	camera.CFrame = orbitFrame()
	camera.Focus = CFrame.new(orbit.at * STUD)
	if lens.Enabled then
		lens.FocusDistance = orbit.dist * STUD
	end
	if Stage.room then
		Stage.room.see(camera.CFrame.Position / STUD)
	end
end)

-- ---- light ------------------------------------------------------------------------------------------------------------------
local function put(class, props)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = Lighting
	return o
end
local sky = put("Sky", { CelestialBodiesShown = false, StarCount = 0 })
local air = put("Atmosphere", { Density = 0, Haze = 0, Glare = 0 })
local bloom = put("BloomEffect", { Intensity = 0.25, Size = 18, Threshold = 1.6 })
local grade = put("ColorCorrectionEffect", { Contrast = 0.06, Saturation = -0.04 })
Stage.sky, Stage.air, Stage.bloom, Stage.grade = sky, air, bloom, grade

-- What the paint reflects. Roblox draws a sky made of run-time pictures black, so these are pictures that come with Roblox itself:
-- plain light walls, and a strip lamp overhead, as in a photo studio. If they are missing, the indoor sky takes their place.
local function indoorSky()
	for face, name in { Bk = "bk", Dn = "dn", Ft = "ft", Lf = "lf", Rt = "rt", Up = "up" } do
		sky["Skybox" .. face] = `rbxasset://textures/sky/indoor512_{name}.tex`
	end
end
indoorSky()
task.spawn(function()
	local wall, lamp = "rbxasset://textures/ui/LuaApp/graphic/light_bg@3x.png", "rbxasset://textures/gradient.png"
	local good = 0
	pcall(function()
		ContentProvider:PreloadAsync({ wall, lamp }, function(_, status)
			good += if status == Enum.AssetFetchStatus.Success then 1 else 0
		end)
	end)
	if good >= 2 then
		for _, face in { "Bk", "Ft", "Lf", "Rt" } do -- the darker floor of the indoor sky stays, or undersides would shine
			sky["Skybox" .. face] = wall
		end
		sky.SkyboxUp = lamp
	end
end)

local clouds
--- "studio", "tunnel", "day", "wet" or "night".
function Stage.light(mood: string)
	Stage.mood = mood
	local indoors = mood == "studio" or mood == "tunnel"
	sky.CelestialBodiesShown = not indoors
	sky.Parent = if indoors then Lighting else nil
	local terrain = workspace.Terrain
	clouds = clouds or terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds", terrain)
	clouds.Enabled = not indoors
	lens.Enabled = mood == "studio"
	grade.Contrast, grade.Saturation = if indoors then 0.02 else 0.06, if indoors then 0 else -0.04
	if indoors then
		-- set by eye in Roblox; the lamps of the garage add the highlights in the studio
		local studio = mood == "studio"
		local fill = if studio then Color3.fromRGB(64, 66, 70) else Color3.fromRGB(126, 130, 137)
		Lighting.ClockTime, Lighting.GeographicLatitude = 13.1, 24
		Lighting.Brightness = if studio then 1.4 else 2.4
		Lighting.Ambient, Lighting.OutdoorAmbient = fill, fill
		Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = if studio then 0.55 else 1, 1
		Lighting.ExposureCompensation = if studio then 0 else 0.45
		Lighting.ShadowSoftness = 0.5
		air.Density, air.Haze = 0, 0
		bloom.Intensity, bloom.Threshold = 0.15, 2
	elseif mood == "night" then
		Lighting.ClockTime, Lighting.GeographicLatitude = 22, 20
		Lighting.ShadowSoftness = 0.2
		-- strong even light stands for the floodlights; the ground away from the road is already painted darker (see Track)
		Lighting.Brightness = 3
		Lighting.Ambient, Lighting.OutdoorAmbient = Color3.fromRGB(190, 194, 204), Color3.fromRGB(190, 194, 204)
		Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = 0.3, 1
		Lighting.ExposureCompensation = 0.8
		air.Density, air.Haze, air.Color, air.Decay = 0.2, 0.6, Color3.fromRGB(30, 36, 52), Color3.fromRGB(10, 12, 20)
		bloom.Intensity, bloom.Threshold = 0.5, 1.2
		clouds.Cover, clouds.Density, clouds.Color = 0.35, 0.4, Color3.fromRGB(40, 45, 60)
	else
		local wet = mood == "wet"
		Lighting.ClockTime, Lighting.GeographicLatitude = 14.6, 38
		Lighting.Brightness = if wet then 1.5 else 3
		Lighting.Ambient = if wet then Color3.fromRGB(104, 110, 118) else Color3.fromRGB(70, 71, 74)
		Lighting.OutdoorAmbient = if wet then Color3.fromRGB(120, 126, 134) else Color3.fromRGB(112, 113, 116)
		-- the sky of Roblox is very blue; all of its light would tint every wall in the shade
		Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = if wet then 1 else 0.5, 1
		Lighting.ExposureCompensation = if wet then 0.35 else 0
		Lighting.ShadowSoftness = 0.2
		air.Density, air.Haze = if wet then 0.42 else 0.27, if wet then 2.6 else 1.1
		air.Color, air.Decay =
			if wet then Color3.fromRGB(150, 156, 162) else Color3.fromRGB(190, 205, 220),
			if wet then Color3.fromRGB(120, 126, 132) else Color3.fromRGB(110, 130, 155)
		bloom.Intensity, bloom.Threshold = 0.2, 1.8
		clouds.Cover, clouds.Density, clouds.Color =
			if wet then 0.92 else 0.5, if wet then 0.9 else 0.55, if wet then Color3.fromRGB(150, 154, 160) else Color3.fromRGB(255, 255, 255)
	end
end

-- ---- helpers ----------------------------------------------------------------------------------------------------------------
--- A plain block. size and position in metres.
function Stage.block(parent, size, cf, color, o)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Material = o and o.material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Color = color
	p.Size = size * STUD
	p.CFrame = CFrame.new(cf.Position * STUD) * cf.Rotation
	if o then
		p.Transparency = o.transparency or 0
		p.Reflectance = o.reflectance or 0
		p.CastShadow = o.shadow ~= false
		if o.shape then
			p.Shape = o.shape
		end
	end
	p.Parent = parent
	return p
end

return Stage
