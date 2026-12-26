--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/drive.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Real-time car for driving by hand. Same aero tables, tyres, engine and energy limits as the lap simulation, solved forward in time.
-- Scene axes: x east, y up, z south. Heading h points along (-cos h, sin h) and grows in a left turn. Side values are positive to the left.
local JS = require(script.Parent.JS)
local LapM = require(script.Parent.Lap)
local MathM = require(script.Parent.Math)
local RulesM = require(script.Parent.Rules)
local VehicleM = require(script.Parent.Vehicle)
local driveSpec, curve, ghostAt, ghostTime, autopilot

-- Everything about the car and the day that does not change while driving. Grip matches the lap simulation.
driveSpec = function(V, rho, f, m, t, cond, tyre, lap, fuel)
	if fuel == nil then
		fuel = 5
	end
	local soft = (if m.compounds then 5 - JS.num(JS.sub(m.compounds[#m.compounds], 1)) else 0)
	local C = VehicleM.COMPOUNDS[tyre]
	return {
		V = V,
		rho = rho,
		mu = VehicleM.TUNE.mu * C.mu * (1 - 0.0055 * soft) * t.grip * cond.evolution * VehicleM.wetFactor(tyre, cond.wetness),
		bumps = t.bumps,
		fuel = fuel,
		curve = (if m.curve == "rev1" then "rev1" else "base"),
		zones = f.zones,
		lap = lap,
	}
end
-- road wheel angle at full lock with a steering wheel, about 18 degrees
local WHEEL_LOCK = 0.32
local HELP_ALL = { steer = true, traction = true, brakes = true, stability = true, gears = true }
local H = 1 / 500
local A_PEAK = 0.085
local half = VehicleM.TRACK / 2
local function mod(a, n)
	return JS.rem(((JS.rem(a, n)) + n), n)
end
curve = function(a, B)
	return math.sin(1.55 * math.atan(B * a))
end
local DriveCar = {}
DriveCar.__index = DriveCar
function DriveCar.new(road, spec, help, marks)
	local self = setmetatable(
		{
			x = 0,
			y = 0,
			z = 0,
			h = 0,
			u = 0,
			v = 0,
			r = 0,
			sf = 0,
			sr = 0,
			delta = 0,
			pitch = 0,
			bank = 0,
			gear = 1,
			rpm = 4200,
			soc = RulesM.RULES.esWindow,
			ers = 0,
			mode = 0,
			ax = 0,
			ay = 0,
			bF = 350,
			bR = 300,
			spin = 0,
			slip = 0,
			rough = 0,
			locked = false,
			i = 0,
			s = 0,
			l = 0,
			off = false,
			reverse = 0,
			fy = 0,
			lap = 0,
			lapT = 0,
			valid = true,
			last = nil,
			best = nil,
			ghost = nil,
			sectors = {},
			running = false,
			wrong = false,
			events = {},
			grade = nil,
			kz = nil,
			rec = {},
			recT = 0,
			flags = 0,
			left = 0,
			shiftT = 1,
			cap = 30,
			zone = nil,
			hitT = 0,
			offT = 0,
			a = nil,
			b = nil,
			m = nil,
			g1 = { mu = 1, drag = 0, rough = 0, y = 0 },
			w = { 0, 0, 0, 0 },
			wy = { 0, 0, 0, 0 },
		},
		DriveCar
	)
	self.road = road
	self.spec = spec
	self.help = help
	self.marks = marks
	local n = road.n
	local k = 28
	self.grade = table.create(n, 0)
	self.kz = table.create(n, 0)
	self.zone = table.create(n, 0)
	self.a = VehicleM.WB * (1 - spec.V.wdF)
	self.b = VehicleM.WB * spec.V.wdF
	self.m = spec.V.mass - 2 + spec.fuel
	for i = 0, n - 1 do
		local c = road.cy
		local function g(j)
			return c[mod(j, n) + 1]
		end
		self.grade[i + 1] = (g(i + 8) - g(i - 8)) / 16
		self.kz[i + 1] = MathM.clamp((g(i + k) - 2 * c[i + 1] + g(i - k)) / (k * k), -0.0035, 0.0045)
	end
	for _, q in spec.zones do
		for i = 0, n - 1 do
			local s = i / n * road.length
			if if q.from < q.to then (s >= q.from and (s < q.to)) else (s >= q.from or (s < q.to)) then
				self.zone[i + 1] = 1
			end
		end
	end
	return self
end
function DriveCar:place(s, speed)
	local R = self.road
	local i = JS.rem(math.floor(mod(s, R.length) / R.length * R.n + 0.5), R.n)
	local j = JS.rem((i + 3), R.n)
	local q = mod(i - 3, R.n)
	local function X(k)
		return R.cx[k + 1] + R.lx[k + 1] * R.off[k + 1]
	end
	local function Z(k)
		return R.cz[k + 1] + R.lz[k + 1] * R.off[k + 1]
	end
	self.i = i
	self.x = X(i)
	self.z = Z(i)
	self.h = math.atan2(Z(j) - Z(q), -(X(j) - X(q)))
	self.u = speed
	self.ay = 0
	self.ax = 0
	self.delta = 0
	self.sr = 0
	self.sf = 0
	self.r = 0
	self.v = 0
	self.reverse = 0
	self.gear = self:bestGear(speed)
	self:locate()
	self.s = self:where()
	self.y = R.cy[self.i + 1] - self.l * math.tan(R.bank[self.i + 1])
	self.pitch = math.atan(self.grade[self.i + 1])
	self.bank = R.bank[self.i + 1]
end
function DriveCar:roll()
	local c = (if self.spec.lap then self.spec.lap.ch else nil)
	local R = self.road
	local L = R.length
	local n = R.n
	local function dir(i)
		return math.atan2(R.lz[mod(i, n) + 1], R.lx[mod(i, n) + 1])
	end
	local end_ = dir(-1)
	local m = 60
	while m < 420 do
		local e = dir(-m - 20) - end_
		if math.abs(math.atan2(math.sin(e), math.cos(e))) > 0.035 then
			break
		end
		m += 5
	end
	local v = (if c then c.v[math.floor((L - m) / L * #c.v) + 1] * 0.85 else 30)
	self:place(L - m, math.min(60, v))
	self.running = false
	self.lapT = 0
	self.valid = true
	self.flags = 0
	self.sectors = {}
	self.soc = RulesM.RULES.esWindow
	self.mode = 0
end
function DriveCar:reset()
	self:place(self.s, 14)
	self.valid = false
end
function DriveCar:where()
	local R = self.road
	local i = self.i
	local al = (self.x - R.cx[i + 1]) * -R.lz[i + 1] + (self.z - R.cz[i + 1]) * R.lx[i + 1]
	return mod(i + al, R.n) / R.n * R.length
end
function DriveCar:locate()
	local R = self.road
	local b = self.i
	local m = math.huge
	for k = -12, 12 do
		local j = mod(self.i + k, R.n)
		local d = (self.x - R.cx[j + 1]) ^ 2 + (self.z - R.cz[j + 1]) ^ 2
		if d < m then
			m = d
			b = j
		end
	end
	self.i = b
	self.l = (self.x - R.cx[b + 1]) * R.lx[b + 1] + (self.z - R.cz[b + 1]) * R.lz[b + 1]
end
function DriveCar:speedRpm(g, u)
	return math.abs(u) / VehicleM.RW * self.spec.V.ratios[g] * 60 / (2 * math.pi)
end
function DriveCar:bestGear(u)
	local g = 1
	while (g < 8) and (self:speedRpm(g, u) > 12500) do
		g += 1
	end
	return g
end
function DriveCar:shift(d)
	local g = MathM.clamp(self.gear + d, 1, 8)
	if (g == self.gear) or ((d < 0) and (self:speedRpm(g, self.u) > 14200)) then
		return
	end
	self.gear = g
	self.shiftT = 0
	table.insert(self.events, { kind = "shift" })
end
function DriveCar:ground(i, l, o)
	local R = self.road
	local sd = (if l > 0 then 0 else 1)
	local d = math.abs(l) - R.hw[i + 1]
	o.mu = 1
	o.y = 0
	o.rough = 0
	o.drag = 0
	if d <= 0.1 then
		return o
	end
	if (R.kerb[sd + 1][i + 1] > 0.04) and (d < 1.35) then
		o.mu = 0.97
		o.rough = 0.5
		o.y = 0.045 * R.kerb[sd + 1][i + 1] * MathM.smooth(0.1, 0.6, d)
		return o
	end
	if ((R.theme == "street") or ((R.theme == "park") and (d < 0.9))) or ((R.theme == "desert") and (d < R.ext[sd + 1][i + 1] * 0.5)) then
		o.mu = 0.96
		o.rough = 0.12
		return o
	end
	if R.theme == "desert" then
		o.mu = 0.52
		o.drag = 5
		o.rough = 0.7
		return o
	end
	if R.gravel[sd + 1][i + 1] > 0.42 then
		if d < 2.2 then
			o.mu = 0.96
			return o
		end
		o.mu = 0.55
		o.drag = 9
		o.rough = 1
		return o
	end
	o.mu = 0.46
	o.drag = 1.6
	o.rough = 0.7
	return o
end
function DriveCar:plan()
	local c = (if self.spec.lap then self.spec.lap.ch else nil)
	if not c then
		return nil
	end
	local n = #c.s
	return c.ers[math.min(n - 1, math.floor(self.s / self.road.length * n)) + 1] * 1000
end
function DriveCar:step(dt, inp)
	self.left += math.min(dt, 0.1)
	while self.left >= H do
		self.left -= H
		self:tick(inp)
	end
end
function DriveCar:tick(inp)
	local _d1 = self.spec
	local V = _d1.V
	local rho = _d1.rho
	local R = self.road
	local m = self.m
	local i = self.i
	local ch = math.cos(self.h)
	local sh = math.sin(self.h)
	local fx = -ch
	local fz = sh
	local lx = sh
	local lz = ch
	local au = math.abs(self.u)
	local spd = JS.hypot(self.u, self.v)
	local along = fx * -R.lz[i + 1] + fz * R.lx[i + 1]
	local side = fx * R.lx[i + 1] + fz * R.lz[i + 1]
	local drag = 0
	local rough = 0
	local out = 0
	for k = 0, 3 do
		local f = (if k < 2 then self.a else -self.b)
		local t = (if JS.rem(k, 2) ~= 0 then -half else half)
		local o = self:ground(i, self.l + f * side + t * along, self.g1)
		self.w[k + 1] = o.mu
		self.wy[k + 1] = o.y
		drag += o.drag / 4
		rough = math.max(rough, o.rough)
		if math.abs(self.l + f * side + t * along) > R.hw[i + 1] + 0.3 then
			out += 1
		end
	end
	self.off = out == 4
	self.rough = rough * math.min(1, spd / 25)
	local on = (
		if ((((V.cfg.setup.activeAero > 0.5) and (self.zone[i + 1] ~= 0)) and (inp.throttle > 0.5)) and (inp.brake < 0.02)) and (au > 27)
			then math.abs(self.ay) < 1.2 * MathM.G
			else (if (((V.cfg.setup.activeAero > 0.5) and (self.zone[i + 1] ~= 0)) and (inp.throttle > 0.5)) and (inp.brake < 0.02)
				then au > 27
				else (if ((V.cfg.setup.activeAero > 0.5) and (self.zone[i + 1] ~= 0)) and (inp.throttle > 0.5)
					then inp.brake < 0.02
					else (if (V.cfg.setup.activeAero > 0.5) and (self.zone[i + 1] ~= 0)
						then inp.throttle > 0.5
						else (V.cfg.setup.activeAero > 0.5 and self.zone[i + 1]))))
	)
	self.mode = MathM.clamp(self.mode + (if JS.truthy(on) then H else -H) / RulesM.RULES.actuation, 0, (if JS.truthy(on) then 1 else self.mode))
	if inp.brake > 0.1 then
		self.mode = math.max(0, self.mode - H * 6)
	end
	local q = 0.5 * rho * self.u * self.u
	LapM.aeroAt(V, au, self.mode, (if self.ax < 0 then -math.min(1, -self.ax / 35) else math.min(1, self.ax / 11)))
	local bank = R.bank[i + 1] * along
	local N = m * (MathM.G * math.cos(bank) + self.u * self.u * self.kz[i + 1] * along * along + math.abs(self.ay) * math.sin(math.abs(bank)))
	local wt = m * self.ax * VehicleM.H_CG / VehicleM.WB
	local zF = math.max(200, N * V.wdF + q * LapM.Q.lF - wt)
	local zR = math.max(200, N * (1 - V.wdF) + q * LapM.Q.lR + wt)
	local D = m * math.abs(self.ay) * VehicleM.H_CG / VehicleM.TRACK
	local function mix(z, d, a, b)
		local s = MathM.clamp(d / z, 0, 0.5) * math.sign(self.ay)
		return a * (0.5 - s) + b * (0.5 + s)
	end
	local base = self.spec.mu
	local dF = D * V.rollF
	local dR = D * (1 - V.rollF)
	local cF = LapM.axle(zF, dF, LapM.Z0F) * base * (1 - self.spec.bumps * V.bumpF) * mix(zF, dF, self.w[1], self.w[2])
	local cR = LapM.axle(zR, dR, LapM.Z0R) * base * (1 - self.spec.bumps * V.bumpR) * mix(zR, dR, self.w[3], self.w[4])
	local capF = cF * V.muFy
	local capR = cR * V.muRy
	self.cap = math.min(capF / (m * V.wdF), capR / (m * (1 - V.wdF)))
	local help = (self.help.steer and not inp.direct)
	local reach = math.min(0.34, VehicleM.WB * self.cap / math.max(au * au, 60) + A_PEAK)
	local flow = math.atan2(self.v + self.a * self.r, math.max(au, 3))
	local want = (if inp.direct then inp.steer * WHEEL_LOCK elseif help then inp.steer * reach else inp.steer * math.min(0.34, 0.06 + 9 / math.max(au, 20)))
	if help and (au > 8) then
		want = MathM.clamp(want, flow - A_PEAK * 1.25, flow + A_PEAK * 1.25)
	end
	self.delta += MathM.clamp(MathM.clamp(want, -0.38, 0.38) - self.delta, -4 * H, 4 * H)
	self.shiftT += H
	if (self.help.gears and (self.shiftT > 0.16)) and (self.u >= 0) then
		if ((self.gear < 8) and (self:speedRpm(self.gear, self.u) > 12650)) and (inp.brake < 0.05) then
			self:shift(1)
		elseif (self.gear > 1) and (self:speedRpm(self.gear - 1, self.u) < 11700) then
			self:shift(-1)
		end
	end
	local wr = self:speedRpm(self.gear, self.u)
	self.rpm += (math.max(4200 + 3500 * inp.throttle * (if au < 12 then 1 else 0), wr) - self.rpm) * math.min(1, H * 40)
	local eff = VehicleM.TUNE.driveEff
	local thr = (if self.shiftT < 0.035 then 0 else inp.throttle)
	local pw = (if self.reverse > 0.4 then 0 else VehicleM.icePower(V.pu, math.max(4200, self.rpm)) * (if self.rpm > 13800 then 0 else 1) * eff * thr)
	local ers = 0
	local plan = self:plan()
	if inp.brake > 0.02 then
		ers = (if self.soc < RulesM.RULES.esWindow then -math.min(RulesM.RULES.ersPower, inp.brake * 60000 * au * 0.5) else 0)
	elseif thr > 0.2 then
		if inp.boost or (plan == nil) then
			ers = RulesM.deployLimit(au, self.spec.curve, true) * thr
		elseif plan > 0 then
			ers = plan * thr
		elseif (thr > 0.9) and (self.soc < RulesM.RULES.esWindow) then
			ers = math.max(plan, -pw * 0.8)
		end
	elseif (au > 15) and (self.soc < RulesM.RULES.esWindow) then
		ers = -90000
	end
	if (ers > 0) and (self.soc <= 0) then
		ers = 0
	end
	self.soc = MathM.clamp(self.soc - ers * H, 0, RulesM.RULES.esWindow)
	self.ers = ers
	if ers > 0 then
		pw += ers * V.pu.ersEta * eff
	elseif (inp.brake <= 0.02) and (thr > 0.2) then
		pw += ers
	end
	local drive = pw / math.max(au, 7)
		- (if (thr < 0.1) and (au > 3) then 900 + (if (ers < 0) and (inp.brake <= 0.02) then 90000 / math.max(au, 15) else 0) else 0)
	local stop = inp.brake * 58000
	if ((self.u < 0.8) and (inp.brake > 0.3)) and (inp.throttle < 0.05) then
		self.reverse += H
		if self.reverse > 0.4 then
			stop = 0
			drive = (if self.u > -7 then -4200 * inp.brake else 0)
		end
	elseif (inp.throttle > 0.05) or (self.u > 1) then
		self.reverse = 0
	end
	local xF = capF * V.muFx / V.muFy
	local xR = capR * V.muRx / V.muRy
	local uf = curve(self.sf, 15.5)
	local ur = curve(self.sr, 17.5)
	local bf = stop * V.bias
	local br = stop * (1 - V.bias)
	self.locked = false
	local calm = 1 - 0.85 * MathM.smooth(0.085, 0.16, math.abs(self.sr))
	local roomF = xF * 0.965 * math.sqrt(math.max(0.05, 1 - math.min(1, uf * uf) * 0.93))
	local roomR = xR * 0.965 * calm * math.sqrt(math.max(0.05, 1 - math.min(1, ur * ur) * 0.93))
	if self.help.brakes then
		local k = math.min(1, roomF / math.max(1, bf), roomR / math.max(1, br))
		local kR = (if calm < 1 then math.min(1, roomF / math.max(1, bf)) else k)
		bf *= kR
		br = math.min(br * k, roomR)
	else
		if bf > xF then
			bf = xF * 0.8
			self.locked = true
		end
		if br > xR then
			br = xR * 0.8
			self.locked = true
		end
	end
	local sg = (if self.u >= 0 then 1 else -1)
	local hold = (if au < 0.6 then au / 0.6 else 1)
	local fF = -bf * sg * hold
	local fR = drive - br * sg * hold
	local wheelspin = fR - (if self.help.traction then roomR else xR)
	if wheelspin > 0 then
		fR = (if self.help.traction then roomR else xR * 0.9)
	end
	local af = self.delta * sg - math.atan2(self.v + self.a * self.r, math.max(au, 3))
	local ar = -math.atan2(self.v - self.b * self.r, math.max(au, 3))
	local rel = math.min(1, math.max(spd, 4) * H / 0.16)
	self.sf += (af - self.sf) * rel
	self.sr += (ar - self.sr) * rel
	local ef = (if self.locked then 0.25 else math.sqrt(math.max(0.04, 1 - (fF / math.max(1, xF)) ^ 2)))
	local er = math.sqrt(math.max(0.04, 1 - (fR / math.max(1, xR)) ^ 2))
	self.fy = capF * ef * uf
	local yF = self.fy
	local yR = capR * er * ur
	local cd = math.cos(self.delta)
	local sd = math.sin(self.delta)
	self.slip = math.max(
		MathM.smooth(0.09, 0.2, math.abs(self.sr)),
		MathM.smooth(0.1, 0.2, math.abs(self.sf)),
		(if self.locked then 1 else 0),
		(if (wheelspin > 4000) and not self.help.traction then 0.8 else 0)
	) * math.min(1, spd / 12)
	local res = (q * LapM.Q.d + V.crr * (zF + zR)) * sg * hold + m * drag * sg * hold
	local X = fF * cd - yF * sd + fR - res - m * MathM.G * self.grade[i + 1] * along
	local Y = yF * cd + fF * sd + yR + m * MathM.G * math.sin(bank)
	local Mz = self.a * (yF * cd + fF * sd) - self.b * yR
	if self.help.stability and (au > 8) then
		Mz -= 990 * (12 * (self.r - Y / m / au) * MathM.smooth(0.05, 0.1, math.abs(ar)) + 45 * math.sign(ar) * math.max(0, math.abs(ar) - 0.085))
	end
	self.ax += (X / m - self.ax) * math.min(1, H * 60)
	self.ay += (Y / m - self.ay) * math.min(1, H * 60)
	local r0 = self.r
	self.u += (X / m + self.v * r0) * H
	self.v += (Y / m - self.u * r0) * H
	self.r += Mz / 990 * H
	if au < 6 then
		local w = 1 - MathM.smooth(2, 6, au)
		local k = math.min(1, w * H * 25)
		local rk = self.u * math.tan(self.delta) / VehicleM.WB
		self.r += (rk - self.r) * k
		self.v += (rk * self.b - self.v) * k
		if ((au < 0.25) and (drive <= 0)) and not (self.reverse ~= 0) then
			self.u = 0
		end
	end
	self.h += self.r * H
	self.x += (fx * self.u + lx * self.v) * H
	self.z += (fz * self.u + lz * self.v) * H
	self:locate()
	local j = self.i
	local wall = R.hw[j + 1] + R.ext[(if self.l > 0 then 0 else 1) + 1][j + 1] - 0.95 - math.abs(side) * 1.5
	self.hitT += H
	if math.abs(self.l) > wall then
		local g = math.sign(self.l)
		local over = math.abs(self.l) - wall
		self.x -= R.lx[j + 1] * g * over
		self.z -= R.lz[j + 1] * g * over
		self.l = g * wall
		local vx = fx * self.u + lx * self.v
		local vz = fz * self.u + lz * self.v
		local vn = (vx * R.lx[j + 1] + vz * R.lz[j + 1]) * g
		local vt = vx * -R.lz[j + 1] + vz * R.lx[j + 1]
		if vn > 0 then
			local t = math.sign(vt) * math.max(0, math.abs(vt) - vn * 0.55 - 6 * H)
			local n = -vn * 0.18 * g
			vx = -R.lz[j + 1] * t + R.lx[j + 1] * n
			vz = R.lx[j + 1] * t + R.lz[j + 1] * n
			self.u = vx * fx + vz * fz
			self.v = vx * lx + vz * lz
			self.r = self.r * 0.6 - side * g * math.min(2, vn * 0.3) * g * 0.5
			if (vn > 1.2) and (self.hitT > 0.25) then
				self.hitT = 0
				table.insert(self.events, { kind = "hit", force = vn })
			end
		end
	end
	self.spin += self.u * H / VehicleM.RW
	self.pitch = math.atan(self.grade[j + 1]) * along
	self.bank = bank
	self.y = R.cy[j + 1]
		- self.l * math.tan(R.bank[j + 1])
		- math.max(0, math.abs(self.l) - R.hw[j + 1]) * 0.012
		+ (self.wy[1] + self.wy[2] + self.wy[3] + self.wy[4]) / 4
	local function heat(t, P, c)
		return t + (P / c - (t - 60) * (0.1 + 0.006 * au)) * H
	end
	self.bF = MathM.clamp(heat(self.bF, bf * au, 19000), 60, 1100)
	self.bR = MathM.clamp(heat(self.bR, math.max(0, br * au - 250000), 17000), 60, 1000)
	self:timing(along)
end
function DriveCar:timing(along)
	local L = self.road.length
	local p = self.s
	self.s = self:where()
	local s = self.s
	local _d2 = self.marks
	local m1 = _d2[1]
	local m2 = _d2[2]
	self.wrong = along * self.u < -4
	if self.running then
		self.lapT += H
		if self.off then
			self.offT += H
			if self.offT > 0.04 then
				self.valid = false
			end
		else
			self.offT = 0
		end
		self.recT += H
		if self.recT >= 0.05 then
			self.recT -= 0.05
			JS.push(self.rec, self.lapT, self.x, self.y, self.z, self.h, s)
		end
	end
	if (p > L * 0.75) and (s < L * 0.25) then
		local f = MathM.clamp(s / math.max(0.001, s + L - p), 0, 1) * H
		if self.running and (self.flags == 2) then
			local t = self.lapT - f
			local best = (self.valid and (self.best == nil or (t < self.best)))
			self.last = t
			if best then
				self.best = t
				self.ghost = { time = t, d = self.rec }
			end
			table.insert(self.events, { kind = "lap", time = t, valid = self.valid, best = best })
		end
		if not self.running then
			self.soc = RulesM.RULES.esWindow
		end
		self.lap += 1
		self.running = true
		self.lapT = f
		self.valid = not self.off
		self.flags = 0
		self.sectors = {}
		self.rec = { f, self.x, self.y, self.z, self.h, s }
		self.recT = 0
	elseif (p < L * 0.25) and (s > L * 0.75) then
		self.running = false
		self.lapT = 0
		self.flags = 0
	elseif self.running then
		local m = (if self.flags == 0 then m1 elseif self.flags == 1 then m2 else math.huge)
		if ((p < m) and (s >= m)) and (s - p < 40) then
			self.flags += 1
			table.insert(self.sectors, self.lapT)
			table.insert(self.events, { kind = "sector", n = self.flags, time = self.lapT })
		end
	end
end
function DriveCar:heights()
	local x = math.min(math.abs(self.u) / VehicleM.V_STEP, VehicleM.V_N - 1.001)
	local i = math.floor(x)
	local f = x - i
	local A = self.spec.V.att[1][(if self.ax < -8 then 0 else 1) + 1]
	return { A.hF[i + 1] + (A.hF[i + 2] - A.hF[i + 1]) * f, A.hR[i + 1] + (A.hR[i + 2] - A.hR[i + 1]) * f }
end
function DriveCar:grip()
	return self.cap
end
-- Position on a recorded lap.
ghostAt = function(g, t, o)
	local n = #g.d / 6
	local lo = 0
	local hi = n - 1
	while hi - lo > 1 do
		local m = math.floor((lo + hi) / 2)
		if g.d[(m * 6) + 1] <= t then
			lo = m
		else
			hi = m
		end
	end
	local a = lo * 6
	local b = hi * 6
	local f = MathM.clamp((t - g.d[a + 1]) / math.max(0.000001, g.d[b + 1] - g.d[a + 1]), 0, 1)
	local function L(k)
		return g.d[(a + k) + 1] + (g.d[(b + k) + 1] - g.d[(a + k) + 1]) * f
	end
	o.x = L(1)
	o.y = L(2)
	o.z = L(3)
	o.h = L(4)
	o.s = L(5)
	return o
end
-- Time at a place on a recorded lap.
ghostTime = function(g, s)
	local n = #g.d / 6
	local lo = 0
	local hi = n - 1
	while hi - lo > 1 do
		local m = math.floor((lo + hi) / 2)
		if g.d[(m * 6) + 6] <= s then
			lo = m
		else
			hi = m
		end
	end
	local a = lo * 6
	local b = hi * 6
	return g.d[a + 1] + (g.d[b + 1] - g.d[a + 1]) * MathM.clamp((s - g.d[a + 6]) / math.max(0.000001, g.d[b + 6] - g.d[a + 6]), 0, 1)
end
-- A scripted driver that follows the racing line and the speeds of the simulated lap. Used to check the model.
autopilot = function(c, lap, pace, o)
	if pace == nil then
		pace = 0.97
	end
	if o == nil then
		o = { throttle = 0, brake = 0, steer = 0, boost = false }
	end
	local R = c.road
	local d = 7 + c.u * 0.24
	local j = mod(c.i + math.floor(d + 0.5), R.n)
	local dx = R.cx[j + 1] + R.lx[j + 1] * R.off[j + 1] - c.x
	local dz = R.cz[j + 1] + R.lz[j + 1] * R.off[j + 1] - c.z
	local side = dx * math.sin(c.h) + dz * math.cos(c.h)
	local k = 2 * side / (dx * dx + dz * dz)
	o.steer = MathM.clamp(k * c.u * c.u / math.max(5, c:grip()) + (k * c.u - c.r) * 0.5, -1, 1)
	local ch = lap.ch
	local n = #ch.s
	local function at(s)
		return ch.v[(JS.rem(math.floor(mod(s, R.length) / R.length * n), n)) + 1] * pace
	end
	local v = math.min(at(c.s + 2), at(c.s + 2 + c.u * 0.2))
	local e = v - c.u
	local used = math.min(1, math.abs(c.ay) / math.max(5, c:grip()))
	o.throttle = (if e > -0.3 then MathM.clamp(0.35 + e * 0.6, 0, 1) * (1 - 0.3 * used ^ 6) else 0)
	o.brake = (if e < -0.6 then MathM.clamp(-e * 0.22, 0, 1) else 0)
	return o
end

return {
	driveSpec = driveSpec,
	HELP_ALL = HELP_ALL,
	DriveCar = DriveCar,
	ghostAt = ghostAt,
	ghostTime = ghostTime,
	autopilot = autopilot,
}
