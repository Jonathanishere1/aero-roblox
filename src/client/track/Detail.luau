--!strict
-- Switches small things off when the camera is too far away to see them, so that a circuit with this much on it stays smooth. How far they
-- reach adapts to the time one picture takes on this computer.
local RunService = game:GetService("RunService")
local StatsService = game:GetService("Stats")
local Assets = require(script.Parent.Parent.Assets)

local Detail = {}
-- metres from the camera to the edge of the part; what is not listed is always drawn
local REACH: { [string]: number } = {
	Tufts = 110,
	Meadow = 150,
	Wear = 300,
	Loops = 160,
	Cables = 130,
	Marshals = 260,
	Crew = 260,
	Garages = 420,
	PitLamps = 420,
	PitPaint = 380,
	PitKit = 520,
	PostKit = 420,
	PostLamps = 420,
	Signs = 420,
	StandKit = 620,
	StandLamps = 500,
	StandBoards = 600,
	Crowd = 900,
	Tree = 620,
	Shops = 560,
	Wire = 380,
	Posts = 480,
	Marks = 420,
	Boats = 1500,
}

--- Watches the circuit until it is destroyed. T.model must be complete.
function Detail.watch(T: any)
	local parts: { BasePart }, reach: { number }, on: { boolean } = {}, {}, {}
	for _, p in T.model:GetChildren() do
		local r = if p:IsA("BasePart") then REACH[p.Name] else nil
		if r then
			table.insert(parts, p)
			table.insert(reach, r)
			table.insert(on, true)
		end
	end
	local share, since, busy = 1, 0, 0
	T.detail = RunService.Heartbeat:Connect(function(dt: number)
		since += dt
		if since < 0.25 then
			return
		end
		since = 0
		local camera = workspace.CurrentCamera
		if not camera or not T.model.Parent then
			return
		end
		-- the time the computer needs for one picture; the frame rate itself says little, since it may be limited
		local ok, cost = pcall(function()
			-- in milliseconds; the processor's time contains the wait for the screen, so only a clear excess counts
			local cpu, gpu = (StatsService :: any).RenderCPUFrameTime * 1000, (StatsService :: any).RenderGPUFrameTime * 1000
			return if cpu > 21 then math.max(cpu, gpu) else gpu
		end)
		if ok and type(cost) == "number" and cost > 0 then
			busy += (cost - busy) * 0.2
			if busy > 15 then
				share = math.max(0.4, share * 0.96)
			elseif busy < 11 then
				share = math.min(1, share * 1.02)
			end
		end
		-- a long lens brings distant things near
		local at, lens = camera.CFrame.Position, math.clamp(math.tan(math.rad(35)) / math.tan(math.rad(camera.FieldOfView / 2)), 0.6, 3)
		for i, p in parts do
			local d = ((p.Position - at).Magnitude - p.Size.Magnitude / 2) * Assets.STUD
			local far = reach[i] * share * lens
			-- a little slack, or a part on the border would flicker
			local want = d < (if on[i] then far * 1.06 else far)
			if want ~= on[i] then
				on[i] = want
				p.LocalTransparencyModifier = if want then 0 else 1
			end
		end
	end)
	T.detailShare = function()
		return share, busy
	end
end

return Detail
