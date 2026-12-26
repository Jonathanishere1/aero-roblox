--!native
-- What happens to the car over a driven lap: tyre heat and wear, fuel, and a full recording of every channel, on the same grid as the
-- simulated lap so that both can be read side by side in the telemetry lab. The tyre and fuel equations are those of the lap simulation.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Aero")
local Compare = require(Shared.engine.Compare)
local Lap = require(Shared.engine.Lap)
local Rules = require(Shared.engine.Rules).RULES
local Vehicle = require(Shared.engine.Vehicle)
local G = 9.81
local LHV = 43.2e6
local clamp = math.clamp

local Driven = {}
Driven.__index = Driven

local KEEP = 6 -- laps held at once, about 2 MB each
-- the channels noted while driving, in this order
local NOTE = {
	"s",
	"t",
	"v",
	"throttle",
	"brake",
	"steer",
	"gear",
	"rpm",
	"ax",
	"ay",
	"tFL",
	"tFR",
	"tRL",
	"tRR",
	"zFL",
	"zFR",
	"zRL",
	"zRR",
	"aeroF",
	"aeroR",
	"drag",
	"ice",
	"ers",
	"soc",
	"wear",
	"mode",
	"hF",
	"hR",
	"bF",
	"bR",
	"bal",
	"lim",
	"fuel",
	"off",
	"turn",
	"grip",
}
-- these jump from one value to the next instead of passing through what lies between
local WHOLE = { gear = true, lim = true }

--- car: a DriveCar. o: { compound, cond, track, mode, path, constant }. The car's vehicle is copied, so the simulation keeps its own.
function Driven.new(car, o)
	local V = table.clone(car.spec.V)
	car.spec = table.clone(car.spec)
	car.spec.V = V
	local C, T, w = Vehicle.COMPOUNDS[o.compound], o.track, o.cond.wetness
	local wet = w > 0.15 and (o.compound == "intermediate" or o.compound == "wet")
	local self = setmetatable({
		car = car,
		V = V,
		C = C,
		o = o,
		muF = { V.muFy, V.muFx },
		muR = { V.muRy, V.muRx },
		wearRate = T.abrasion * C.wear * (1 - 0.13 * T.soft) * (if o.mode == "race" then 0.82 else 1.15) * (if wet then 0.45 else 1),
		full = car.m, -- with all the fuel that was put in
		z = { 0, 0, 0, 0 },
		row = table.create(#NOTE, 0),
	}, Driven)
	self:fresh()
	return self
end
--- New tyres, warmed as they are at the start of a simulated lap, and a full tank.
function Driven:fresh()
	local t = self.C.tOpt - 6
	self.surf, self.core = { t, t, t, t }, { t - 4, t - 4, t - 3, t - 3 }
	self.wearF, self.wearR, self.burnt, self.sinceFull = 0, 0, 0, 0
	self.gF, self.gR = 1, 1
	self.discF, self.discR, self.open = 420, 380, 0
	self:forget()
	self:apply()
end
function Driven:forget()
	self.rows, self.count, self.startWear, self.startFuel = nil, 0, nil, 0
end
function Driven:fuelLeft()
	return self.car.spec.fuel - self.burnt
end
local function worn(w)
	return 1 - 0.042 * w - 0.30 * math.max(0, w - 0.55) ^ 2
end
function Driven:apply()
	local V, F, R = self.V, self.muF, self.muR
	local f, r = 1, 1
	if not self.constant then
		f, r = worn(self.wearF) * self.gF, worn(self.wearR) * self.gR
	end
	V.muFy, V.muFx, V.muRy, V.muRx = F[1] * f, F[2] * f, R[1] * r, R[2] * r
	self.car.m = self.full - self.burnt
end

--- Opens and closes the wings. The drive model shuts them above 1.2 g wherever the car is. The lap simulation keeps them open in a
--- straight-mode zone for as long as the tyres can hold the car with less downforce, so that rule is used here as well.
function Driven:wings(dt, inp)
	local car, V = self.car, self.V
	local u = math.abs(car.u)
	local on = V.cfg.setup.activeAero > 0.5 and car.zone[car.i + 1] == 1 and inp.throttle > 0.5 and inp.brake < 0.02 and u > 27
	if on then
		local q, m, mu = 0.5 * car.spec.rho * u * u, car.m, car.spec.mu
		Lap.aeroAt(V, u, 1, 0)
		local Q = Lap.Q
		local N, D = m * (G + u * u * car.kz[car.i + 1]), m * math.abs(car.ay) * Vehicle.H_CG / Vehicle.TRACK
		local cF = Lap.axle(math.max(200, N * V.wdF + q * Q.lF), D * V.rollF, Lap.Z0F) * mu * V.muFy
		local cR = Lap.axle(math.max(200, N * (1 - V.wdF) + q * Q.lR), D * (1 - V.rollF), Lap.Z0R) * mu * V.muRy
		local hold = math.min(cF / (m * V.wdF), cR / (m * (1 - V.wdF)))
		on = math.abs(car.ay) < hold * (if self.open > 0.5 then 0.88 else 0.78)
	end
	self.open = clamp(self.open + (if on then dt else -dt) / Rules.actuation, 0, 1)
	if inp.brake > 0.1 then
		self.open = math.max(0, self.open - dt * 6)
	end
	car.mode = self.open
end

local L = { aeroF = 0, aeroR = 0, drag = 0, brake = 0, ice = 0, bal = 1, lim = 0, grip = 0 }
--- One frame of driving. Call it after the car has moved.
function Driven:update(dt, inp)
	local car, V, C, cond = self.car, self.V, self.C, self.o.cond
	local u, ax, ay, m, rho = math.abs(car.u), car.ax, car.ay, car.m, car.spec.rho
	local q = 0.5 * rho * u * u
	self:wings(dt, inp)
	Lap.aeroAt(V, math.max(u, 3), car.mode, if ax < 0 then -math.min(1, -ax / 35) else math.min(1, ax / 11))
	local Q = Lap.Q
	local lF, lR, drag = q * Q.lF, q * Q.lR, q * Q.d
	local i = car.i + 1
	local N = m * (G + u * u * car.kz[i])
	local shift = m * ax * Vehicle.H_CG / Vehicle.WB
	local zF, zR = math.max(500, N * V.wdF + lF - shift), math.max(500, N * (1 - V.wdF) + lR + shift)
	local D = m * ay * Vehicle.H_CG / Vehicle.TRACK
	local grade = math.tan(car.pitch)
	local fx = m * (ax + G * grade) + drag + V.crr * (zF + zR)
	local fxF, fxR = if fx < 0 then fx * V.bias else 0, if fx < 0 then fx * (1 - V.bias) else fx
	local fyF, fyR = m * ay * V.wdF, m * ay * (1 - V.wdF)
	local mu = car.spec.mu
	-- sliding heats a tyre much faster than rolling at its limit
	local slideF = 0.6 * math.max(0, math.abs(car.sf) - 0.085) + (if car.locked then 0.25 else 0)
	local slideR = 0.6 * math.max(0, math.abs(car.sr) - 0.085) + (if car.slip >= 0.79 and inp.throttle > 0.3 and not car.locked then 0.15 else 0)
	local ta, tt = cond.airTemp, cond.trackTemp
	local eF, eR, gF, gR, sumF, sumR, utilF, utilR = 0, 0, 0, 0, 0, 0, 0, 0
	local n = math.max(1, math.ceil(dt / 0.02))
	local h = dt / n
	for k = 1, 4 do
		local front, right = k < 3, k % 2 == 0
		local Z = if front then zF else zR
		local d = (if front then V.rollF else 1 - V.rollF) * D * (if right then 1 else -1)
		local z = clamp(Z / 2 + d, 60, Z)
		local f = math.sqrt((if front then fxF else fxR) ^ 2 + (if front then fyF else fyR) ^ 2) * z / Z
		local util = math.min(1.1, f / (z * mu))
		local slip = 0.008 + 0.042 * util ^ 3 + math.min(0.3, if front then slideF else slideR)
		local P = f * u * slip * (if front then V.heatF * 1.02 else V.heatR * 0.80)
		local cs, cb = if front then 2650 else 3500, if front then 13500 else 18000
		local cool = (if front then 25 else 34) * (0.38 + u / 88) * (1 + 3.2 * cond.wetness)
		local s, b = self.surf[k], self.core[k]
		for _ = 1, n do
			s += h * (P * 0.58 - cool * (s - ta) - 32 * (s - tt) - 210 * (s - b)) / cs
			b += h * (210 * (s - b) + f * u * 0.0011 - 26 * (b - ta)) / cb
		end
		s = math.min(s, 220)
		self.surf[k], self.core[k], self.z[k] = s, b, z
		local gt = 1 - 0.10 * math.min(1.6, math.abs(s - C.tOpt) / C.tW) ^ 2 * (if s > C.tOpt then 1.15 else 1)
		local work = P * dt * (1 + 0.9 * clamp((s - C.tOpt - 12) / 40, 0, 1))
		if front then
			eF, gF, sumF = eF + work, gF + gt * z, sumF + z
			utilF = math.max(utilF, util)
		else
			eR, gR, sumR = eR + work, gR + gt * z, sumR + z
			utilR = math.max(utilR, util)
		end
	end
	-- the simulation uses the lap's mean grip, so the change from moment to moment is smoothed over a second
	local ease = math.min(1, dt)
	self.gF += (gF / sumF - self.gF) * ease
	self.gR += (gR / sumR - self.gR) * ease
	self.wearF = math.min(1, self.wearF + eF * 2.05e-8 * self.wearRate * V.wearF)
	self.wearR = math.min(1, self.wearR + eR * 1.55e-8 * self.wearRate * V.wearR)
	local braking = inp.brake > 0.02
	local flow = if braking then 105e3 else (0.12 + 0.88 * inp.throttle) * Rules.fuelMJh * 1e6 / 3600
	-- the tank never runs dry, so that nobody is left standing on the road
	self.burnt = math.min(math.max(0, car.spec.fuel - 0.5), self.burnt + dt * flow / LHV)
	self:apply()
	-- the discs, heated by the brakes less what the motor takes, as in the simulation
	local stop = if braking and car.u > 0.8 then math.max(0, -fx) else 0
	local pF = stop * V.bias * u
	local pR = math.max(0, stop * (1 - V.bias) * u + math.min(0, car.ers))
	local a, b = self.discF, self.discR
	a += dt * (pF - (26 + 1.55 * u) * (a - ta) - 2.1e-8 * ((a + 273) ^ 4 - 9e9)) / (2.1 * 1450)
	b += dt * (pR - (13 + 0.62 * u) * (b - ta) - 1.8e-8 * ((b + 273) ^ 4 - 9e9)) / (1.5 * 1450)
	self.discF, self.discR = clamp(a, ta, 1200), clamp(b, ta, 1200)
	car.bF, car.bR = self.discF, self.discR

	if not car.running then
		if self.rows then
			self:forget()
		end
		return
	end
	-- the pressure is worked out from the braking force, as in the simulation, whatever the pedal does
	L.brake = if braking then clamp(-fx / 360, 0, 100) else 0
	L.aeroF, L.aeroR, L.drag = lF, lR, drag
	L.ice = if braking or car.reverse > 0.4 then 0 else Vehicle.icePower(V.pu, math.max(4200, car.rpm)) * Vehicle.TUNE.driveEff * inp.throttle / 1000
	local cF = Lap.axle(zF, math.abs(D) * V.rollF, Lap.Z0F) * mu * V.muFy
	local cR = Lap.axle(zR, math.abs(D) * (1 - V.rollF), Lap.Z0R) * mu * V.muRy
	local pull = math.min(0.95, math.max(0, drag + V.crr * (zF + zR)) / (cR * V.muRx / V.muRy))
	L.bal = (cF / V.wdF) / (cR * math.sqrt(1 - pull * pull) / (1 - V.wdF))
	local cx, cy = fxF * V.muFy / V.muFx, fxR * V.muRy / V.muRx
	L.grip = 100 * math.min(1, math.max(math.sqrt(cx * cx + fyF * fyF) / cF, math.sqrt(cy * cy + fyR * fyR) / cR))
	-- what holds the car back at this moment
	L.lim = if L.brake > 4
		then (if utilF >= utilR then 4 else 5)
		elseif math.max(utilF, utilR) > 0.93 and math.abs(ay) > 12 then (if utilF >= utilR then 2 else 3)
		elseif inp.throttle < 0.97 then (if math.max(utilF, utilR) > 0.85 and math.abs(ay) > 8 then (if utilF >= utilR then 2 else 3) else 6)
		elseif utilR > 0.93 then 1
		else 0
	self:note(inp)
end

local at: any = {}
function Driven:note(inp)
	local car = self.car
	if not self.rows then
		self.rows, self.count = {}, 0
		self.startWear, self.startFuel = { self.wearF, self.wearR }, self.burnt
	end
	local rows = self.rows
	local n = self.count
	if n > 0 then
		local before = rows[n]
		if car.lapT - before[2] < 1 / 75 or car.s <= before[1] then
			return -- keeps the distance rising, also when the car slides back or faces the wrong way
		end
	end
	local path = self.o.path
	path:at(car.s, at)
	local surf, z, hts = self.surf, self.z, car:heights()
	self.count = n + 1
	rows[n + 1] = {
		car.s,
		car.lapT,
		math.abs(car.u),
		inp.throttle * 100,
		L.brake,
		math.deg(car.delta) * 13.5,
		car.gear,
		car.rpm,
		car.ax / G,
		car.ay / G,
		surf[1],
		surf[2],
		surf[3],
		surf[4],
		z[1],
		z[2],
		z[3],
		z[4],
		L.aeroF,
		L.aeroR,
		L.drag,
		L.ice,
		car.ers / 1000,
		car.soc / 1e6,
		(self.wearF + self.wearR) * 50,
		car.mode,
		hts[1] * 1000,
		hts[2] * 1000,
		car.bF,
		car.bR,
		L.bal,
		L.lim,
		self.burnt - self.startFuel,
		car.l,
		(car.h - at.h + math.pi) % (2 * math.pi) - math.pi,
		L.grip,
	}
end

--- Turns the recording into a lap like those of the simulation. Call it when the line has been crossed, before the next update.
--- info: { time, sectors, valid, like } where like is a simulated lap of the same circuit.
function Driven:finish(info)
	local rows, n = self.rows, self.count
	local startWear, startFuel = self.startWear, self.startFuel
	self:forget()
	if not rows or n < 200 or rows[1][1] > 60 then
		return nil
	end
	local like, time = info.like.ch, info.time
	local N, length = #like.s, self.o.track.length
	local ch = {}
	for _, k in NOTE do
		ch[k] = table.create(N, 0)
	end
	-- the lap begins and ends on the line, between two frames
	local first, last = table.clone(rows[1]), table.clone(rows[n])
	first[1], first[2], last[1], last[2] = 0, 0, length, time
	table.insert(rows, 1, first)
	table.insert(rows, last)
	n += 2
	local j = 1
	for i = 1, N do
		local s = like.s[i]
		while j < n - 1 and rows[j + 1][1] <= s do
			j += 1
		end
		local a, b = rows[j], rows[j + 1]
		local f = clamp((s - a[1]) / math.max(1e-6, b[1] - a[1]), 0, 1)
		for k, name in NOTE do
			ch[name][i] = if WHOLE[name] then (if f < 0.5 then a[k] else b[k]) else a[k] + (b[k] - a[k]) * f
		end
		ch.s[i] = s
	end
	local lap = {
		time = time,
		sectors = {
			info.sectors[1] or 0,
			(info.sectors[2] or 0) - (info.sectors[1] or 0),
			time - (info.sectors[2] or 0),
		},
		vMax = 0,
		vMin = math.huge,
		vMean = length / time,
		energy = {
			deployed = 0,
			harvested = 0,
			braking = 0,
			partThrottle = 0,
			superclip = 0,
			soc0 = ch.soc[1] * 1e6,
			socEnd = ch.soc[N] * 1e6,
			threshold = 0,
			limit = info.like.energy.limit,
		},
		tyre = {
			wearF = self.wearF,
			wearR = self.wearR,
			tF = (self.surf[1] + self.surf[2]) / 2,
			tR = (self.surf[3] + self.surf[4]) / 2,
		},
		fuelUsed = self.burnt - startFuel,
		coolant = info.like.coolant,
		derate = info.like.derate,
		balance = 0,
		brakeMax = 0,
		share = { 0, 0, 0, 0, 0, 0, 0 },
		peak = { lat = 0, brake = 0, accel = 0 },
		wearLap = (self.wearF - startWear[1] + self.wearR - startWear[2]) / 2,
		valid = info.valid,
		driven = true,
		ch = ch,
	}
	local E, P, bs, bw = lap.energy, lap.peak, 0, 0
	for i = 1, N do
		local dt = (if i < N then ch.t[i + 1] else time) - ch.t[i]
		local v, k = ch.v[i], ch.lim[i] + 1
		lap.vMax, lap.vMin, lap.brakeMax = math.max(lap.vMax, v), math.min(lap.vMin, v), math.max(lap.brakeMax, ch.bF[i])
		P.lat, P.brake, P.accel = math.max(P.lat, math.abs(ch.ay[i])), math.max(P.brake, -ch.ax[i]), math.max(P.accel, ch.ax[i])
		lap.share[k] += dt / time
		if k == 3 or k == 4 then
			bs += (ch.bal[i] - 1) * dt
			bw += dt
		end
		local J = ch.ers[i] * 1000 * dt
		if J > 0 then
			E.deployed += J
		else
			E.harvested -= J
			if ch.brake[i] > 0 then
				E.braking -= J
			elseif ch.throttle[i] > 90 then
				E.superclip -= J
			else
				E.partThrottle -= J
			end
		end
	end
	lap.balance = if bw > 0 then bs / bw else 0
	return lap
end

-- ---- the laps of this visit -------------------------------------------------------------------------------------------------
local laps = {}
--- Newest first. Each is { id, circuit, number, lap, config, opts, at, stint }.
function Driven.laps(circuit)
	local out = {}
	for _, q in laps do
		if q.circuit == circuit then
			table.insert(out, q)
		end
	end
	return out
end
function Driven.find(id)
	for _, q in laps do
		if q.id == id then
			return q
		end
	end
	return nil
end
local made = 0
function Driven.keep(entry)
	made += 1
	entry.id = `drive:{made}`
	table.insert(laps, 1, entry)
	if #laps > KEEP then
		-- the best lap of a circuit stays; the oldest of the others makes room
		local best = {}
		for _, q in laps do
			local b = best[q.circuit]
			if q.lap.valid and (not b or q.lap.time < b.lap.time) then
				best[q.circuit] = q
			end
		end
		local out = #laps
		for i = #laps, 2, -1 do
			if best[laps[i].circuit] ~= laps[i] then
				out = i
				break
			end
		end
		table.remove(laps, out)
	end
	return entry
end
--- The corners where a driven lap lost most against another lap, worst first.
function Driven.losses(file, lap, other, count)
	local list = {}
	for _, q in Compare.cornerDeltas(file, lap, other) do
		if q.dt > 0.02 then
			table.insert(list, q)
		end
	end
	table.sort(list, function(a, b)
		return a.dt > b.dt
	end)
	for i = #list, (count or 3) + 1, -1 do
		list[i] = nil
	end
	return list
end

return Driven
