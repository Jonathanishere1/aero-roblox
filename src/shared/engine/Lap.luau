--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/lap.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Quasi-steady lap simulation.
--
-- Each sample of the racing line is solved for the highest speed the tyres allow on each axle, then a forward pass applies engine,
-- electrical and traction limits and a backward pass applies braking. Electrical energy is placed with an adjoint of the forward
-- pass: it gives the lap time saved per joule at every metre, so one threshold decides where to deploy and where to recharge.
local JS = require(script.Parent.JS)
local MathM = require(script.Parent.Math)
local RulesM = require(script.Parent.Rules)
local VehicleM = require(script.Parent.Vehicle)
local buildTrack, scratch, aeroAt, simulateLap, tyres, detail

buildTrack = function(f, m, t, step)
	if step == nil then
		step = 1
	end
	local n = math.floor(f.n / step)
	local N = f.n
	local function at(a, i)
		return a[(JS.rem(((JS.rem(i, N)) + N), N)) + 1]
	end
	local function F()
		return table.create(n, 0)
	end
	local o = {
		id = f.id,
		n = n,
		length = f.length,
		s = F(),
		seg = F(),
		k = F(),
		kz = F(),
		grade = F(),
		bank = F(),
		heading = F(),
		zone = table.create(n, 0),
		alt = table.create(n, 0),
		grip = t.grip,
		bumps = t.bumps,
		abrasion = t.abrasion,
		soft = (if m.compounds then 5 - JS.num(JS.sub(m.compounds[#m.compounds], 1)) else 0),
		sectors = f.sectors,
		curve = (if m.curve == "rev1" then "rev1" else "base"),
		altCurve = (m.alt or (if m.curve == "rev1" then "rev1" else "base")),
		recharge = m.recharge,
		otAct = m.otAct,
	}
	local w = math.max(6, math.floor(28 / f.ds + 0.5))
	for i = 0, n - 1 do
		local j = i * step
		local sg = 0
		local k = 0
		local last = (if i == n - 1 then N - j else step)
		for q = 0, last - 1 do
			sg += f.seg[(j + q) + 1]
			k += f.k[(j + q) + 1]
		end
		o.s[i + 1] = j * f.ds
		o.seg[i + 1] = sg
		o.k[i + 1] = k / last
		o.grade[i + 1] = (at(f.z, j + 3) - at(f.z, j - 3)) / (6 * f.ds)
		o.kz[i + 1] = MathM.clamp((at(f.z, j + w) - 2 * f.z[j + 1] + at(f.z, j - w)) / (w * f.ds) ^ 2, -0.0035, 0.0045)
		o.bank[i + 1] = (if f.bank then f.bank[j + 1] * MathM.D2R else 0)
		o.heading[i + 1] = math.atan2(at(f.y, j + 1) - at(f.y, j - 1), at(f.x, j + 1) - at(f.x, j - 1))
	end
	local function mark(a, from, to)
		for i = 0, n - 1 do
			if if from < to then (o.s[i + 1] >= from and (o.s[i + 1] < to)) else (o.s[i + 1] >= from or (o.s[i + 1] < to)) then
				a[i + 1] = 1
			end
		end
	end
	for _, z in f.zones do
		mark(o.zone, z.from, z.to)
	end
	for _, _e1 in (m.altWindows or {}) do
		local a = _e1[1]
		local b = _e1[2]
		mark(o.alt, a, b)
	end
	return o
end
local LIMIT = { "Engine power", "Traction", "Front grip", "Rear grip", "Front braking", "Rear braking", "Part throttle" }
local CHANNELS = {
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
	"gain",
}
local LHV = 43200000
-- state-of-charge feedback strength of the energy manager
local BETA = 0.8
local S = {}
local SN = 0
scratch = function(n)
	if SN < n then
		S = {}
		for _, k in { "cap0", "cap1", "vb", "vf", "v", "pe", "ph", "g", "md", "fb", "lim", "need", "avail", "va", "wc", "axp", "acc", "pt" } do
			S[k] = table.create(n, 0)
		end
		SN = n
	end
	return S
end
-- Loads and capacity shared by every pass; written to module scope to avoid allocation in the inner loop.
local Q = { lF = 0, lR = 0, d = 0, hF = 0, hR = 0 }
aeroAt = function(V, va, mode, phase)
	local x = math.min(va / VehicleM.V_STEP, VehicleM.V_N - 1.001)
	local i = math.floor(x)
	local f = x - i
	local p0 = (if phase < 0 then 0 else 1)
	local w = math.min(1, math.abs(phase))
	local A = V.att
	local function g(k)
		local function r(m)
			local a = A[m + 1][2][k]
			local b = A[m + 1][(p0 * 2) + 1][k]
			local s = a[i + 1] + (a[i + 2] - a[i + 1]) * f
			return (if w ~= 0 then s + (b[i + 1] + (b[i + 2] - b[i + 1]) * f - s) * w else s)
		end
		return (if mode <= 0 then r(0) elseif mode >= 1 then r(1) else r(0) * (1 - mode) + r(1) * mode)
	end
	Q.lF = g("lF")
	Q.lR = g("lR")
	Q.d = g("d")
end
local Z0F = 3600
local Z0R = 5000
-- Axle grip (force per unit friction) with load sensitivity and lateral load transfer D.
local function axle(Z, D, z0)
	if Z <= 0 then
		return 0
	end
	local h = Z / 2
	local o = math.min(Z, h + D)
	local i = Z - o
	local k = VehicleM.TUNE.load
	return math.max(0.2 * Z, o * (1 - k * (o - z0) / z0) + i * (1 - k * (i - z0) / z0))
end
simulateLap = function(V, T, o)
	local BAL
	local n = T.n
	local _d2 = scratch(n)
	local cap0 = _d2.cap0
	local cap1 = _d2.cap1
	local vb = _d2.vb
	local vf = _d2.vf
	local v = _d2.v
	local pe = _d2.pe
	local ph = _d2.ph
	local g = _d2.g
	local md = _d2.md
	local fb = _d2.fb
	local lim = _d2.lim
	local va = _d2.va
	local axp = _d2.axp
	local pt = _d2.pt
	local C = VehicleM.COMPOUNDS[o.compound]
	local c = o.cond
	local rho = VehicleM.airDensity(c)
	local quali = o.mode ~= "race"
	local overtake = (quali or not not o.overtake)
	local m = V.mass + (if o.mode == "qualifying" then -2 else 0) + o.fuel
	local wF = V.wdF
	local wR = 1 - wF
	local driver = VehicleM.TUNE.driver * (if o.mode == "race" then 0.984 else 1)
	local base = VehicleM.TUNE.mu * C.mu * (1 - 0.0055 * T.soft) * T.grip * c.evolution * VehicleM.wetFactor(o.compound, c.wetness) * (o.grip or 1)
	local bump = T.bumps
	local st = (o.tyre or { wearF = 0, wearR = 0, tF = C.tOpt - 6, tR = C.tOpt - 6 })
	local function wearG(w)
		return 1 - 0.042 * w - 0.3 * math.max(0, w - 0.55) ^ 2
	end
	local kL = (o.lift or 1)
	local kD = (o.drag or 1)
	local eta = V.pu.ersEta
	local eff = VehicleM.TUNE.driveEff
	local gTF = 1
	local gTR = 1
	local derate = 1
	local wx = math.cos(c.windDir * MathM.D2R) * c.wind
	local wy = math.sin(c.windDir * MathM.D2R) * c.wind
	for i = 0, n - 1 do
		va[i + 1] = wx * math.cos(T.heading[i + 1]) + wy * math.sin(T.heading[i + 1])
	end
	local PN = 221
	local ice = table.create(PN, 0)
	local function engine()
		for i = 0, PN - 1 do
			ice[i + 1] = VehicleM.icePower(V.pu, math.max(VehicleM.gearFor(V, i * 0.5).rpm, 4200), derate) * eff
		end
	end
	local function pIce(u)
		local x = math.min(u * 2, PN - 1.001)
		local i = math.floor(x)
		return ice[i + 1] + (ice[i + 2] - ice[i + 1]) * (x - i)
	end
	local function muF()
		return base * wearG(st.wearF) * gTF * (1 - bump * V.bumpF)
	end
	local function muR()
		return base * wearG(st.wearR) * gTR * (1 - bump * V.bumpR)
	end
	local function lateral(i, u, mode, m1, m2)
		local k = math.abs(T.k[i + 1])
		local b = T.bank[i + 1]
		local w = math.max(u + va[i + 1], 5)
		local q = 0.5 * rho * w * w
		aeroAt(V, w, mode, 0)
		local N = m * (MathM.G * math.cos(b) + u * u * (T.kz[i + 1] + k * math.sin(b)))
		local dem = math.max(u * u * k * math.cos(b) - MathM.G * math.sin(b), 0)
		local zF = N * wF + q * Q.lF * kL
		local zR = N * wR + q * Q.lR * kL
		local D = m * dem * VehicleM.H_CG / VehicleM.TRACK
		local cF = axle(zF, D * V.rollF, Z0F) * m1
		local cR0 = axle(zR, D * (1 - V.rollF), Z0R) * m2
		local fx = q * Q.d * kD + V.crr * (zF + zR)
		local r = math.min(0.95, fx / (cR0 * V.muRx / V.muRy))
		local aF = cF / (m * wF)
		local aR = cR0 * math.sqrt(1 - r * r) / (m * wR)
		local os = aF / aR
		BAL = os
		return math.min(aF, aR) * driver * (1 - 0.55 * MathM.clamp(os - 0.965, 0, 0.25)) - dem
	end
	BAL = 1
	local function caps(cap, mode, first)
		local m1 = muF() * V.muFy
		local m2 = muR() * V.muRy
		for i = 0, n - 1 do
			if math.abs(T.k[i + 1]) < 0.0006 then
				cap[i + 1] = 200
				continue
			end
			if (mode ~= 0) and not (T.zone[i + 1] ~= 0) then
				cap[i + 1] = 0
				continue
			end
			local lo = (if first then 8 else math.max(8, cap[i + 1] * 0.97))
			local hi = (if first then 104 else math.min(104, cap[i + 1] * 1.03))
			if not first then
				if cap[i + 1] >= 104 then
					cap[i + 1] = 200
					continue
				end
				if lateral(i, lo, mode, m1, m2) < 0 then
					lo = 8
				end
				if lateral(i, hi, mode, m1, m2) > 0 then
					hi = 104
				end
			end
			if lateral(i, hi, mode, m1, m2) > 0 then
				cap[i + 1] = 200
				continue
			end
			do
				local q = (if first then 11 else 6)
				while q ~= 0 do
					q -= 1
					local x = (lo + hi) / 2
					if lateral(i, x, mode, m1, m2) > 0 then
						lo = x
					else
						hi = x
					end
				end
			end
			cap[i + 1] = (lo + hi) / 2
		end
	end
	local limitJ = (if quali then T.recharge.quali elseif o.overtake then T.recharge.raceOvertake else T.recharge.race) * 1000000
	local soc0 = (o.soc0 or (if quali then RulesM.RULES.esWindow else RulesM.RULES.esWindow * 0.55))
	local target = (if quali then 0.03 * RulesM.RULES.esWindow else soc0)
	local active = V.cfg.setup.activeAero > 0.5
	local function dLim(i, u)
		return RulesM.deployLimit(u, (if (T.alt[i + 1] ~= 0) and (o.mode == "race") then T.altCurve else T.curve), overtake)
	end
	local function passes()
		local m1 = muF()
		local m2 = muR()
		local fF = m1 * V.muFx
		local fR = m2 * V.muRx
		local yF = m1 * V.muFy
		local yR = m2 * V.muRy
		local bias = V.bias
		local a0 = 0
		for i = 1, n - 1 do
			if cap0[i + 1] < cap0[a0 + 1] then
				a0 = i
			end
		end
		local u = cap0[a0 + 1]
		local ax = 0
		local act = md[a0 + 1]
		for q = 0, n - 1 do
			local i = JS.rem((a0 + q), n)
			local k = math.abs(T.k[i + 1])
			local b = T.bank[i + 1]
			local want = (if ((active and (T.zone[i + 1] ~= 0)) and (cap1[i + 1] > u * 1.015)) and (u > 27) then 1 else 0)
			act = MathM.clamp(act + (if want ~= 0 then 1 else -1) * T.seg[i + 1] / math.max(u, 5) / RulesM.RULES.actuation, 0, (if want ~= 0 then 1 else act))
			md[i + 1] = act
			local cp = (if act > 0.5 then math.min((if cap1[i + 1] ~= 0 then cap1[i + 1] else cap0[i + 1]), 200) else cap0[i + 1])
			if u > cp then
				u = cp
			end
			vf[i + 1] = u
			local w = math.max(u + va[i + 1], 3)
			local dq = 0.5 * rho * w * w
			aeroAt(V, w, act, math.max(0, ax / 11))
			local N = m * (MathM.G * math.cos(b) + u * u * (T.kz[i + 1] + k * math.sin(b)))
			local dem = math.max(u * u * k * math.cos(b) - MathM.G * math.sin(b), 0)
			local wt = m * ax * VehicleM.H_CG / VehicleM.WB
			local zF = math.max(0, N * wF + dq * Q.lF * kL - wt)
			local zR = N * wR + dq * Q.lR * kL + wt
			local D = m * dem * VehicleM.H_CG / VehicleM.TRACK
			local cR = axle(zR, D * (1 - V.rollF), Z0R)
			local r = math.min(1, m * dem * wR / (cR * yR * driver))
			local tract = cR * fR * 0.97 * math.sqrt(1 - r * r)
			local res = dq * Q.d * kD + V.crr * (zF + zR)
			local pw = pIce(u) + pe[i + 1] * eta * eff - ph[i + 1]
			local F = math.min(pw / math.max(u, 4), tract)
			lim[i + 1] = (if pw / math.max(u, 4) > tract then 1 else 0)
			ax = (F - res) / m - MathM.G * T.grade[i + 1]
			local u2 = u * u + 2 * ax * T.seg[i + 1]
			axp[i + 1] = ax
			u = math.sqrt(math.max(u2, 9))
		end
		u = cap0[a0 + 1]
		ax = -20
		for q = 1, n do
			local i = JS.rem((a0 - q + 2 * n), n)
			local k = math.abs(T.k[i + 1])
			local b = T.bank[i + 1]
			local w = math.max(u + va[i + 1], 3)
			local dq = 0.5 * rho * w * w
			aeroAt(V, w, 0, -math.min(1, -ax / 35))
			local N = m * (MathM.G * math.cos(b) + u * u * (T.kz[i + 1] + k * math.sin(b)))
			local dem = math.max(u * u * k * math.cos(b) - MathM.G * math.sin(b), 0)
			local wt = -m * ax * VehicleM.H_CG / VehicleM.WB
			local zF = N * wF + dq * Q.lF * kL + wt
			local zR = math.max(0, N * wR + dq * Q.lR * kL - wt)
			local D = m * dem * VehicleM.H_CG / VehicleM.TRACK
			local cF = axle(zF, D * V.rollF, Z0F)
			local cR = axle(zR, D * (1 - V.rollF), Z0R)
			local rF = math.min(1, m * dem * wF / (cF * yF * driver))
			local rR = math.min(1, m * dem * wR / (cR * yR * driver))
			local bF = cF * fF * 0.965 * math.sqrt(1 - rF * rF) / bias
			local bR = cR * fR * 0.965 * math.sqrt(1 - rR * rR) / (1 - bias)
			local F = math.min(bF, bR)
			fb[i + 1] = (if bF < bR then 4 else 5)
			local dec = (F + dq * Q.d * kD + V.crr * (zF + zR)) / m + MathM.G * T.grade[i + 1]
			ax = -dec
			u = math.min(math.sqrt(u * u + 2 * math.max(dec, 0) * T.seg[i + 1]), cap0[i + 1])
			vb[i + 1] = u
		end
		for i = 0, n - 1 do
			v[i + 1] =
				math.min(vf[i + 1], (if md[i + 1] > 0.5 then (if vb[i + 1] < vf[i + 1] then vb[i + 1] else vf[i + 1]) else math.min(vb[i + 1], cap0[i + 1])))
			if vb[i + 1] < vf[i + 1] - 0.000001 then
				md[i + 1] = 0
			end
		end
	end
	local function adjoint()
		local l = 0
		for q = 0, (2 * n) - 1 do
			local i = JS.rem((2 * n - 1 - q), n)
			local j = JS.rem((i + 1), n)
			local u = v[i + 1]
			local free = (vf[i + 1] <= vb[i + 1] + 0.000001 and (u < (if md[i + 1] > 0.5 then cap1[i + 1] else cap0[i + 1]) - 0.05))
			if not free then
				l = 0
				g[i + 1] = 0
				continue
			end
			local w = math.max(u + va[i + 1], 3)
			aeroAt(V, w, md[i + 1], 0.5)
			local P = pIce(u) + pe[i + 1] * eta * eff - ph[i + 1]
			local dF = (if lim[i + 1] ~= 0 then 0 else -P / (u * u))
			local dD = rho * w * Q.d * kD
			local a = 1 + T.seg[i + 1] * (dF - dD) / (m * u)
			l = l * MathM.clamp(a, 0, 1) + T.seg[i + 1] / (u * u * u)
			g[i + 1] = (if (lim[i + 1] ~= 0) or (j < 0) then 0 else l / m)
		end
	end
	local E = { dep = 0, brk = 0, part = 0, clip = 0, soc = 0, max = 0 }
	local gM = table.create(n, 0)
	local hv = V.cfg.setup.harvest / 100
	local bi = V.cfg.setup.deployBias / 100
	local function prep()
		local gx = 1e-12
		local c1 = 0
		local c2 = 0
		for i = 0, n - 1 do
			if g[i + 1] > 0 then
				c1 += g[i + 1] * g[i + 1]
				c2 += g[i + 1]
			end
		end
		gx = (if c2 ~= 0 then 1.7 * c1 / c2 else 1)
		local s = 0
		while (s < n) and (g[s + 1] > 0) do
			s += 1
		end
		do
			local q = 0
			while q < n do
				local i = JS.rem((s + q), n)
				if g[i + 1] <= 0 then
					gM[i + 1] = 0
					q += 1
					continue
				end
				local e = q
				local mx = 0
				while (e < n) and (g[JS.rem((s + e), n) + 1] > 0) do
					mx = math.max(mx, g[JS.rem((s + e), n) + 1])
					e += 1
				end
				do
					while q < e do
						local j = JS.rem((s + q), n)
						gM[j + 1] = bi * g[j + 1] / gx + (1 - bi) * g[j + 1] / mx
						q += 1
					end
				end
			end
		end
		for i = 0, n - 1 do
			local u = v[i + 1]
			pt[i + 1] = 0
			if (g[i + 1] > 0) or (vb[i + 1] < vf[i + 1] - 0.000001) then
				continue
			end
			aeroAt(V, math.max(u + va[i + 1], 3), md[i + 1], 0)
			local need = (
				0.5 * rho * (u + va[i + 1]) ^ 2 * Q.d * kD
				+ V.crr * m * MathM.G * 1.6
				+ m * math.max(0, (v[JS.rem((i + 1), n) + 1] - u) * u / T.seg[i + 1])
				+ m * MathM.G * T.grade[i + 1]
			) * u
			pt[i + 1] = MathM.clamp(pIce(u) - need, 0, RulesM.RULES.ersPower) * hv * 0.8
		end
	end
	local function follow(th, write)
		local soc = soc0
		local rec = 0
		E.clip = 0
		E.part = 0
		E.brk = 0
		E.dep = 0
		E.max = soc
		for i = 0, n - 1 do
			local u = v[i + 1]
			local dt = T.seg[i + 1] / u
			local d = 0
			local h = 0
			local tx = th * (1 + BETA * (0.5 - soc / RulesM.RULES.esWindow))
			local clipAt = tx * 0.82 * (0.25 + 0.75 * hv)
			local wd = 0.1 + 0.16 * tx
			if vb[i + 1] < vf[i + 1] - 0.000001 then
				local F = m * math.max(0, (u * u - v[JS.rem((i + 1), n) + 1] ^ 2) / (2 * T.seg[i + 1]))
				local P = math.min(RulesM.RULES.ersPower, F * (1 - V.bias) * u * 0.9)
				h = P * eta * eta
				E.brk += h * dt
			elseif (g[i + 1] > 0) and (gM[i + 1] > tx - wd / 2) then
				d = math.min(dLim(i, u) * math.min(1, (gM[i + 1] - tx) / wd + 0.5), (soc + 1) / dt)
			elseif pt[i + 1] > 0 then
				h = pt[i + 1] * eta
				E.part += h * dt
			elseif ((g[i + 1] > 0) and (gM[i + 1] < clipAt + wd / 2)) and (u > 52) then
				h = 250000 * hv * MathM.clamp((clipAt - gM[i + 1]) / wd + 0.5, 0, 1) * MathM.clamp((u - 52) / 8, 0, 1)
				E.clip += h * dt
				h *= eta
			end
			if h > 0 then
				local room = math.min(RulesM.RULES.esWindow - soc, limitJ - rec)
				if h * dt > room then
					h = math.max(0, room / dt)
				end
				soc += h * dt
				rec += h * dt
			end
			if d > 0 then
				if d * dt > soc then
					d = math.max(0, soc / dt)
				end
				soc -= d * dt
				E.dep += d * dt
			end
			E.max = math.max(E.max, soc)
			if write ~= 0 then
				pe[i + 1] += (d - pe[i + 1]) * write
				local cl = (if ((g[i + 1] > 0) and (h > 0)) and (vb[i + 1] >= vf[i + 1] - 0.000001) then h / eta else 0)
				ph[i + 1] += (cl - ph[i + 1]) * write
			end
		end
		E.soc = soc
		return { soc = soc, rec = rec }
	end
	JS.fill(pe, 0)
	JS.fill(ph, 0)
	JS.fill(md, 0)
	engine()
	caps(cap0, 0, true)
	if active then
		caps(cap1, 1, true)
	else
		JS.fill(cap1, 0)
	end
	passes()
	local iters = (o.iters or 6)
	local th = 0.5
	local info = { soc = 0, rec = 0 }
	local temps = { tF = st.tF, tR = st.tR, gF = 1, gR = 1, slipF = 0, slipR = 0 }
	for it = 0, iters - 1 do
		JS.rest()
		adjoint()
		prep()
		local lo = 0
		local hi = 1.6
		for q = 0, 16 do
			th = (lo + hi) / 2
			if follow(th, 0).soc > target then
				hi = th
			else
				lo = th
			end
		end
		info = follow(th, (if it == 0 then 1 else math.max(0.22, 0.62 - 0.09 * it)))
		if (it == 1) or (it == 3) then
			JS.rest()
			temps = tyres(V, T, o, v, st, rho, m, base)
			gTF += (temps.gF - gTF) * 0.8
			gTR += (temps.gR - gTR) * 0.8
			local vm = 0
			for i = 0, n - 1 do
				vm += T.seg[i + 1] / v[i + 1]
			end
			vm = T.length / vm
			derate = VehicleM.cooling(V, vm, rho, c.airTemp, 0.93).derate
			engine()
			caps(cap0, 0, false)
			if active then
				caps(cap1, 1, false)
			end
		end
		passes()
	end
	local t = 0
	local t1 = 0
	local t2 = 0
	local vMax = 0
	local vMin = 1000000000
	local fuel = 0
	local share = JS.fill(JS.blank(7), 0)
	for i = 0, n - 1 do
		local j = JS.rem((i + 1), n)
		local dt = 2 * T.seg[i + 1] / (v[i + 1] + v[j + 1])
		t += dt
		if T.s[i + 1] < T.sectors[1] then
			t1 = t
		end
		if T.s[i + 1] < T.sectors[2] then
			t2 = t
		end
		vMax = math.max(vMax, v[i + 1])
		vMin = math.min(vMin, v[i + 1])
		local brake = vb[i + 1] < vf[i + 1] - 0.000001
		local free = (g[i + 1] > 0 or lim[i + 1])
		local thr = (
			if brake then 0 elseif JS.truthy(free) then 1 else MathM.clamp(1 - pt[i + 1] / math.max(1, pIce(v[i + 1])) / math.max(0.2, hv * 0.8), 0.12, 1)
		)
		fuel += dt * (if brake then 105000 else (0.12 + 0.88 * thr) * RulesM.RULES.fuelMJh * 1000000 / 3600 * math.min(1, derate + 0.02)) / LHV
		local q = (
			if brake
				then fb[i + 1]
				elseif math.abs(v[i + 1] - (if md[i + 1] > 0.5 then cap1[i + 1] else cap0[i + 1])) < 0.12 then 2
				elseif lim[i + 1] ~= 0 then 1
				else 0
		)
		if q == 2 then
			lateral(i, v[i + 1], md[i + 1], muF() * V.muFy, muR() * V.muRy)
			q = (if BAL > 1 then 3 else 2)
		end
		lim[i + 1] = q
		share[q + 1] += dt
	end
	local tm = tyres(V, T, o, v, st, rho, m, base)
	local wk = T.abrasion
		* C.wear
		* (1 - 0.13 * T.soft)
		* (if o.mode == "race" then 0.82 else 1.15)
		* (if (c.wetness > 0.15) and ((o.compound == "intermediate") or (o.compound == "wet")) then 0.45 else 1)
	local wF_ = tm.slipF * 2.05e-8 * wk * V.wearF
	local wR_ = tm.slipR * 1.55e-8 * wk * V.wearR
	local cool = VehicleM.cooling(V, T.length / t, rho, c.airTemp, 0.93)
	local bs = 0
	local bw = 0
	for i = 0, n - 1 do
		if (lim[i + 1] == 2) or (lim[i + 1] == 3) then
			lateral(i, v[i + 1], md[i + 1], muF() * V.muFy, muR() * V.muRy)
			local w = T.seg[i + 1] / v[i + 1]
			bs += (BAL - 1) * w
			bw += w
		end
	end
	local r = {
		time = t,
		sectors = { t1, t2 - t1, t - t2 },
		vMax = vMax,
		vMin = vMin,
		vMean = T.length / t,
		energy = {
			deployed = E.dep,
			harvested = info.rec,
			braking = E.brk,
			partThrottle = E.part,
			superclip = E.clip,
			soc0 = soc0,
			socEnd = E.soc,
			threshold = th,
			limit = limitJ,
		},
		tyre = { wearF = math.min(1, st.wearF + wF_), wearR = math.min(1, st.wearR + wR_), tF = tm.tF, tR = tm.tR },
		wearLap = (wF_ + wR_) / 2,
		fuelUsed = fuel,
		coolant = cool.coolant,
		derate = cool.derate,
		balance = (if bw ~= 0 then bs / bw else 0),
		brakeMax = 0,
		share = JS.map(share, function(x)
			return x / t
		end),
		peak = { lat = 0, brake = 0, accel = 0 },
	}
	if o.detail then
		detail(
			r,
			V,
			T,
			o,
			{ v = v, vb = vb, vf = vf, md = md, g = g, pe = pe, ph = ph, pt = pt, lim = lim, va = va },
			rho,
			m,
			st,
			base,
			derate,
			ice,
			wF_,
			wR_,
			fuel,
			hv
		)
	end
	return r
end
-- Two-node tyre temperatures. Returns the axle means used for grip plus slip energy used for wear.
tyres = function(V, T, o, v, st, rho, m, mu, out)
	local C = VehicleM.COMPOUNDS[o.compound]
	local n = T.n
	local ta = o.cond.airTemp
	local tt = o.cond.trackTemp
	local wet = o.cond.wetness
	local s = { st.tF, st.tF, st.tR, st.tR }
	local b = { st.tF - 4, st.tF - 4, st.tR - 3, st.tR - 3 }
	local laps = (if (o.mode == "race") and not out then 2 else 1)
	local gF = 0
	local gR = 0
	local wsF = 0
	local wsR = 0
	local eF = 0
	local eR = 0
	for lap = 0, laps - 1 do
		eR = 0
		eF = 0
		wsR = 0
		wsF = 0
		gR = 0
		gF = 0
		for i = 0, n - 1 do
			local u = v[i + 1]
			local j = JS.rem((i + 1), n)
			local dt = 2 * T.seg[i + 1] / (u + v[j + 1])
			local ax = (v[j + 1] * v[j + 1] - u * u) / (2 * T.seg[i + 1])
			local ay = u * u * T.k[i + 1]
			local w = math.max(u + 0, 3)
			local q = 0.5 * rho * w * w
			aeroAt(V, w, 0, 0)
			local D = m * ay * VehicleM.H_CG / VehicleM.TRACK
			local wt = m * ax * VehicleM.H_CG / VehicleM.WB
			local zF = math.max(500, m * MathM.G * V.wdF + q * Q.lF - wt)
			local zR = math.max(500, m * MathM.G * (1 - V.wdF) + q * Q.lR + wt)
			local fxT = m * ax + q * Q.d + V.crr * (zF + zR)
			local fxF = (if fxT < 0 then fxT * V.bias else 0)
			local fxR = (if fxT < 0 then fxT * (1 - V.bias) else fxT)
			local fyF = m * ay * V.wdF
			local fyR = m * ay * (1 - V.wdF)
			for k = 0, 3 do
				local fr = k < 2
				local right = (JS.rem(k, 2)) == 1
				local Z = (if fr then zF else zR)
				local d = (if fr then V.rollF else 1 - V.rollF) * D * (if right then 1 else -1)
				local z = MathM.clamp(Z / 2 + d, 60, Z)
				local f = JS.hypot((if fr then fxF else fxR), (if fr then fyF else fyR)) * z / Z
				local util = math.min(1.1, f / (z * mu))
				local slip = 0.008 + 0.042 * util * util * util
				local P = f * u * slip * (if fr then V.heatF * 1.02 else V.heatR * 0.8)
				local cs = (if fr then 2650 else 3500)
				local cb = (if fr then 13500 else 18000)
				local h = (if fr then 25 else 34) * (0.38 + u / 88) * (1 + 3.2 * wet)
				s[k + 1] += dt * (P * 0.58 - h * (s[k + 1] - ta) - 32 * (s[k + 1] - tt) - 210 * (s[k + 1] - b[k + 1])) / cs
				b[k + 1] += dt * (210 * (s[k + 1] - b[k + 1]) + f * u * 0.0011 - 26 * (b[k + 1] - ta)) / cb
				local gt = 1 - 0.1 * math.min(1.6, math.abs(s[k + 1] - C.tOpt) / C.tW) ^ 2 * (if s[k + 1] > C.tOpt then 1.15 else 1)
				if fr then
					gF += gt * f * dt
					wsF += f * dt
					eF += P * dt * (1 + 0.9 * MathM.clamp((s[k + 1] - C.tOpt - 12) / 40, 0, 1))
				else
					gR += gt * f * dt
					wsR += f * dt
					eR += P * dt * (1 + 0.9 * MathM.clamp((s[k + 1] - C.tOpt - 12) / 40, 0, 1))
				end
				if out then
					local _o3 = (if k == 0 then out.tFL elseif k == 1 then out.tFR elseif k == 2 then out.tRL else out.tRR)
					_o3[i + 1] = s[k + 1]
					local _o4 = (if k == 0 then out.zFL elseif k == 1 then out.zFR elseif k == 2 then out.zRL else out.zRR)
					_o4[i + 1] = z
				end
			end
		end
	end
	return {
		tF = (s[1] + s[2]) / 2,
		tR = (s[3] + s[4]) / 2,
		gF = (if wsF ~= 0 then gF / wsF else 1),
		gR = (if wsR ~= 0 then gR / wsR else 1),
		slipF = eF,
		slipR = eR,
	}
end
detail = function(r, V, T, o, a, rho, m, st, mu, derate, ice, wF, wR, fuel, hv)
	local n = T.n
	local c = {}
	for _, k in JS.concat(CHANNELS, { "s", "t" }) do
		c[k] = table.create(n, 0)
	end
	local v = a.v
	local vb = a.vb
	local vf = a.vf
	local md = a.md
	local g = a.g
	local pe = a.pe
	local ph = a.ph
	local pt = a.pt
	local lim = a.lim
	tyres(V, T, o, v, st, rho, m, mu, c)
	local t = 0
	local soc = r.energy.soc0
	local tbF = 420
	local tbR = 380
	local fu = 0
	local rec = 0
	local wt = 0
	local sTot = 0
	for i = 0, n - 1 do
		sTot += T.seg[i + 1]
	end
	for pass = 0, 1 do
		for i = 0, n - 1 do
			local u = v[i + 1]
			local j = JS.rem((i + 1), n)
			local dt = 2 * T.seg[i + 1] / (u + v[j + 1])
			local ax = (v[j + 1] * v[j + 1] - u * u) / (2 * T.seg[i + 1])
			local ay = u * u * T.k[i + 1]
			local brake = vb[i + 1] < vf[i + 1] - 0.000001
			local w = math.max(u + a.va[i + 1], 3)
			local q = 0.5 * rho * w * w
			aeroAt(V, w, md[i + 1], (if brake then -MathM.clamp(-ax / 35, 0, 1) else MathM.clamp(ax / 11, 0, 1)))
			local drag = q * Q.d * (o.drag or 1)
			local Fb = (if brake then math.max(0, -m * ax - drag - m * MathM.G * T.grade[i + 1]) else 0)
			local ke = (if brake then -math.min(RulesM.RULES.ersPower, Fb * (1 - V.bias) * u * 0.9) else 0)
			local PbF = Fb * V.bias * u
			local PbR = math.max(0, Fb * (1 - V.bias) * u + ke)
			tbF += dt * (PbF - (26 + 1.55 * u) * (tbF - o.cond.airTemp) - 2.1e-8 * ((tbF + 273) ^ 4 - 9000000000)) / (2.1 * 1450)
			tbR += dt * (PbR - (13 + 0.62 * u) * (tbR - o.cond.airTemp) - 1.8e-8 * ((tbR + 273) ^ 4 - 9000000000)) / (1.5 * 1450)
			if pass == 0 then
				continue
			end
			local gr = VehicleM.gearFor(V, u)
			local x = math.min(u * 2, 219)
			local pi = ice[math.floor(x) + 1]
			local free = (g[i + 1] > 0 or (lim[i + 1] == 1))
			local pSurplus = pt[i + 1] / math.max(0.05, hv * 0.8)
			local thr = (if brake then 0 elseif free then 1 else MathM.clamp(1 - pSurplus / math.max(1, pi), 0.08, 1))
			local h = (if brake then -ke * V.pu.ersEta ^ 2 elseif not free then pt[i + 1] * V.pu.ersEta else ph[i + 1] * V.pu.ersEta)
			local dep = (if (pe[i + 1] > 2000) and not brake then math.min(pe[i + 1], soc / dt) else 0)
			local hh = math.min(h, (RulesM.RULES.esWindow - soc) / dt, (r.energy.limit - rec) / dt)
			if hh < 0 then
				hh = 0
			end
			soc += (hh - dep) * dt
			rec += hh * dt
			fu += dt * (if brake then 105000 else (0.12 + 0.88 * thr) * RulesM.RULES.fuelMJh * 1000000 / 3600) / LHV
			wt += T.seg[i + 1] / sTot
			c.s[i + 1] = T.s[i + 1]
			c.t[i + 1] = t
			c.v[i + 1] = u
			c.throttle[i + 1] = thr * 100
			c.brake[i + 1] = math.min(100, Fb / 360)
			c.gear[i + 1] = gr.gear
			c.rpm[i + 1] = gr.rpm
			c.ax[i + 1] = ax / MathM.G
			c.ay[i + 1] = ay / MathM.G
			c.steer[i + 1] = (VehicleM.WB * T.k[i + 1] + math.sign(T.k[i + 1]) * 0.0009 * math.abs(ay) / MathM.G) * 180 / math.pi * 13.5
			c.aeroF[i + 1] = q * Q.lF * (o.lift or 1)
			c.aeroR[i + 1] = q * Q.lR * (o.lift or 1)
			c.drag[i + 1] = drag
			c.ice[i + 1] = (if brake then 0 else pi * thr / 1000)
			c.ers[i + 1] = (dep - hh) / 1000
			c.soc[i + 1] = soc / 1000000
			c.mode[i + 1] = md[i + 1]
			c.bF[i + 1] = tbF
			c.bR[i + 1] = tbR
			c.lim[i + 1] = lim[i + 1]
			c.gain[i + 1] = g[i + 1] * 1000000 * 1000
			c.fuel[i + 1] = fu * fuel / math.max(fu, fuel)
			c.wear[i + 1] = ((st.wearF + st.wearR) / 2 + (wF + wR) / 2 * wt) * 100
			local phz = (if brake then 0 elseif ax > 2 then 2 else 1)
			local xi = math.min(w / VehicleM.V_STEP, VehicleM.V_N - 1.001)
			local ii = math.floor(xi)
			local function hz(k, md0)
				local A = V.att[md0 + 1][phz + 1][k]
				local B = V.att[md0 + 1][2][k]
				local ff = xi - ii
				return 0.6 * (A[ii + 1] + (A[ii + 2] - A[ii + 1]) * ff) + 0.4 * (B[ii + 1] + (B[ii + 2] - B[ii + 1]) * ff)
			end
			c.hF[i + 1] = (hz("hF", 0) * (1 - md[i + 1]) + hz("hF", 1) * md[i + 1]) * 1000
			c.hR[i + 1] = (hz("hR", 0) * (1 - md[i + 1]) + hz("hR", 1) * md[i + 1]) * 1000
			r.peak.lat = math.max(r.peak.lat, math.abs(ay) / MathM.G)
			r.peak.brake = math.max(r.peak.brake, -ax / MathM.G)
			r.peak.accel = math.max(r.peak.accel, ax / MathM.G)
			r.brakeMax = math.max(r.brakeMax, tbF)
			t += dt
		end
	end
	r.ch = c
end

return {
	buildTrack = buildTrack,
	LIMIT = LIMIT,
	CHANNELS = CHANNELS,
	Q = Q,
	aeroAt = aeroAt,
	Z0F = Z0F,
	Z0R = Z0R,
	axle = axle,
	simulateLap = simulateLap,
}
