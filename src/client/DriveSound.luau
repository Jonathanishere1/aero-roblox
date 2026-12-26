-- Sound for driving, made from the short sounds that come with Roblox so that nothing has to be uploaded.
-- A loop of a few hundredths of a second becomes a steady note whose pitch follows the engine speed.
local SoundService = game:GetService("SoundService")

local DriveSound = {}
DriveSound.__index = DriveSound
local HZ = 50 -- notes a second in the engine loop at normal speed

local function loop(folder, name, file, from, long)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = `rbxasset://sounds/{file}`
	s.Volume = 0
	s.Looped = true
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(from, from + long)
	s.LoopRegion = NumberRange.new(from, from + long)
	s.Parent = folder
	return s
end
local function effect(sound, class, props)
	local e = Instance.new(class)
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = sound
	return e
end

function DriveSound.new()
	local self = setmetatable({ on = false, hush = 0 }, DriveSound)
	local f = Instance.new("Folder")
	f.Name = "AeroDrive"
	f.Parent = SoundService
	self.folder = f
	self.low = loop(f, "EngineLow", "impact_explosion_03.mp3", 0.761, 1 / HZ)
	self.high = loop(f, "EngineHigh", "impact_explosion_03.mp3", 0.1012, 1 / HZ)
	self.low_eq = effect(self.low, "EqualizerSoundEffect", { LowGain = 2, MidGain = 0, HighGain = -8 })
	self.high_eq = effect(self.high, "EqualizerSoundEffect", { LowGain = -10, MidGain = 2, HighGain = 0 })
	effect(self.low, "DistortionSoundEffect", { Level = 0.35, Priority = 1 })
	self.whine = loop(f, "Motor", "volume_slider.ogg", 0.1, 1 / 900)
	effect(self.whine, "EqualizerSoundEffect", { LowGain = -40, MidGain = -6, HighGain = 0 })
	self.wind = loop(f, "Wind", "action_falling.ogg", 2, 7)
	self.squeal = loop(f, "Tyres", "impact_water.mp3", 0.3, 1 / 98)
	effect(self.squeal, "EqualizerSoundEffect", { LowGain = -60, MidGain = 2, HighGain = -6 })
	self.kerb = loop(f, "Kerb", "impact_explosion_03.mp3", 0.38, 0.055)
	effect(self.kerb, "EqualizerSoundEffect", { LowGain = 4, MidGain = -12, HighGain = -40 })
	self.spray = loop(f, "Spray", "action_swim.mp3", 0.6, 3.6)
	self.tone = loop(f, "Tone", "volume_slider.ogg", 0.1, 1 / 420)
	effect(self.tone, "EqualizerSoundEffect", { LowGain = 0, MidGain = -14, HighGain = -50 })
	self.loops = { self.low, self.high, self.whine, self.wind, self.squeal, self.kerb, self.spray }
	local crash = Instance.new("Sound")
	crash.SoundId = "rbxasset://sounds/impact_explosion_03.mp3"
	crash.PlaybackSpeed = 1.7
	effect(crash, "EqualizerSoundEffect", { LowGain = 3, MidGain = -4, HighGain = -16 })
	crash.Parent = f
	self.crash = crash
	return self
end
function DriveSound:start()
	if self.on then
		return
	end
	self.on = true
	for _, s in self.loops do
		s.Volume = 0
		s:Play()
	end
end
local function to(s, volume, dt)
	s.Volume += (volume - s.Volume) * math.min(1, dt * 14)
end
--- c is the driven car, throttle 0 to 1, wet 0 to 1, live is false while the car stands in the menu.
function DriveSound:update(c, throttle, wet, live, dt)
	if not self.on then
		return
	end
	local v = math.abs(c.u)
	local note = math.max(1500, c.rpm) / 120
	self.low.PlaybackSpeed = note / HZ
	self.high.PlaybackSpeed = note / HZ * 1.006
	local k = if live then 1 else 0
	local load = 0.35 + 0.65 * throttle
	local revs = math.clamp((c.rpm - 3000) / 9000, 0, 1)
	to(self.low, k * (0.32 + 0.2 * load), dt)
	to(self.high, k * load * (0.12 + 0.4 * revs), dt)
	self.high_eq.HighGain = -14 + 14 * load * revs
	self.whine.PlaybackSpeed = (900 + 0.19 * c.rpm) / 900
	to(self.whine, k * math.clamp(math.abs(c.ers) / 350000, 0, 1) * 0.05, dt)
	self.wind.PlaybackSpeed = 0.9 + v / 130
	to(self.wind, k * math.min(1, (v / 95) ^ 2) * 5, dt)
	self.squeal.PlaybackSpeed = 9.4 + 1.2 * c.slip
	to(self.squeal, k * (if wet < 0.3 then math.clamp((c.slip - 0.25) * 0.5, 0, 0.35) else 0), dt)
	self.kerb.PlaybackSpeed = (18 + 1.1 * v) * 0.055
	to(self.kerb, k * math.clamp(c.rough, 0, 1) * 0.8, dt)
	to(self.spray, k * wet * math.clamp(v / 40, 0, 1) * 4, dt)
end
function DriveSound:quiet()
	for _, s in self.loops do
		s.Volume = 0
	end
end
function DriveSound:hit(force)
	self.crash.Volume = math.clamp(force / 14, 0.08, 0.7)
	self.crash:Play()
end
--- One of the start tones.
function DriveSound:beep(hz, long)
	self.tone.PlaybackSpeed = hz / 420
	self.tone.Volume = 0.25
	self.tone:Play()
	self.hush += 1
	local mine = self.hush
	task.delay(long or 0.14, function()
		if self.hush == mine and self.tone.Parent then
			self.tone.Volume = 0
			self.tone:Stop()
		end
	end)
end
function DriveSound:stop()
	self.on = false
	for _, s in self.loops do
		s:Stop()
	end
end
function DriveSound:destroy()
	self:stop()
	self.folder:Destroy()
end
return DriveSound
