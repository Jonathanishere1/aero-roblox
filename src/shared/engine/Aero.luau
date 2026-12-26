--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/aero.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Reduced-order aerodynamics.
--
-- Wings: non-linear lifting line with ground images; each spanwise station is a slotted multi-element section whose lift comes from
-- thin-aerofoil flap theory, a ground-effect factor and a stall limit. Floor: one-dimensional duct with continuity, edge leakage,
-- friction and boundary-layer blockage, closed by the base pressure behind the car. Body, wheels and cooling: area-based drag with
-- coefficients calibrated to public estimates of 2026 downforce and drag levels. Components are coupled through dynamic pressure,
-- wake quality, base pressure and edge sealing, so their loads are not additive.
--
-- This is not CFD and is not validated against a real car. Coefficients are areas (m2): F = 0.5 rho v2 ClA. Downforce is positive.
local JS = require(script.Parent.JS)
local GeometryM = require(script.Parent.Parent.data.Geometry)
local MetricsM = require(script.Parent.Parent.data.Metrics)
local VariantsM = require(script.Parent.Parent.data.Variants)
local MathM = require(script.Parent.Math)
local buildWing, solveWing, stockOutwash, EP_OUT, traits, buildAero, solveFloor, evalAero, buildMap, readMap, aeroUncertainty, interactions

local L = 3.4
local GEO = GeometryM
local ON = { fwFloor = 1, tyreFloor = 1, rwDiffuser = 1, podRear = 1, fwCooling = 1, podSeal = 1 }
local function tau(E)
	local th = math.acos(MathM.clamp(2 * E - 1, -1, 1))
	return 1 - (th - math.sin(th)) / math.pi
end
-- Straight-mode flap rotations in degrees; must match ACTIVE_ANGLE in the 3D rig.
local ACTIVE = { fw1 = 15, fw2 = 26, rw1 = 17, rw2 = 30 }
buildWing = function(kind, cfg)
	local front = kind == "front"
	local ref = cfg.parts[(if front then "front_wing" else "rear_wing")]
	local g = GEO[ref.team][(if front then "front_wing" else "rear_wing")]
	local m = VariantsM.modOf((if front then "front_wing" else "rear_wing"), ref.variant)
	local s = cfg.setup
	local n = 12
	local half = (if front then 0.675 else 0.555)
	local y = table.create(n, 0)
	local dy = table.create(n, 0)
	local c = table.create(n, 0)
	local slope = table.create(n, 0)
	local a0 = table.create(n, 0)
	local aAct = table.create(n, 0)
	local cm = table.create(n, 0)
	local cmA = table.create(n, 0)
	local z = table.create(n, 0)
	local ck = 1 + 0.16 * (m.chord or 0)
	local cb = 1 + (if front then 0.45 else 0.5) * (m.camber or 0)
	local A = (m.angle or 0) + (if front then s.fwAngle else s.rwAngle)
	local F = (if front then s.fwFlap else s.rwFlap)
	local d1 = (if front then (if (ref.team == "aston") or (ref.team == "mercedes") then 0 else ACTIVE.fw1) else ACTIVE.rw1)
	local d2 = (if front then ACTIVE.fw2 else ACTIVE.rw2)
	local e0 = 0
	for i = 0, n - 1 do
		local e1 = half * math.sin(((i + 1) / n) * math.pi / 2)
		local yy = (e0 + e1) / 2
		y[i + 1] = yy
		dy[i + 1] = e1 - e0
		e0 = e1
		local cM
		local aM
		local c1
		local a1
		local c2
		local a2
		local camber
		local zz
		if front then
			local on = MathM.smooth(0.09, 0.15, yy)
			local tw = (m.load or 0) * math.sin(math.pi * MathM.clamp((yy - 0.1) / 0.57, 0, 1))
			cM = MathM.interp(g.chord, yy)
			aM = MathM.interp(g.alpha, yy)
			c1 = MathM.interp(g.f1, yy) * ck * on
			a1 = MathM.interp(g.a1, yy) + 3 * tw
			c2 = MathM.interp(g.f2, yy) * ck * on
			a2 = MathM.interp(g.a2, yy) + 4 * tw
			camber = g.camber * cb
			zz = MathM.interp(g.z, yy)
		else
			local q = (yy / 0.55) ^ 4
			cM = g.main[1]
			aM = g.main[2] - 2 * q
			c1 = g.f1[1] * ck
			a1 = g.f1[2] - 4 * q
			c2 = g.f2[1] * ck
			a2 = g.f2[2] - 5 * q
			camber = g.main[3] * cb
			zz = g.z0 - g.dip * (1 - (yy / 0.55) ^ 2.5)
		end
		local C = cM + c1 * 0.9 + c2 * 0.88
		local E1 = (c1 + c2) / C
		local E2 = c2 / C
		local function eff(x1, x2, ma)
			return (ma + 0.8 * tau(E1) * (x1 - ma) + 0.74 * tau(E2) * (x2 - x1)) * MathM.D2R + 2 * camber * (cM / C) + 1.1 * camber * E1
		end
		local mainA = (if front then aM else aM + A * 0.5)
		a0[i + 1] = eff(a1 + A, a2 + A + F, mainA)
		aAct[i + 1] = eff(a1 + A - d1, a2 + A + F - d2, mainA)
		c[i + 1] = C
		slope[i + 1] = 2 * math.pi * 0.92
		local slots = (if c1 > 0.02 then 1 else 0) + (if c2 > 0.02 then 1 else 0)
		cm[i + 1] = (if front then 1.17 else 1.12) + 0.66 * slots + 3.2 * (camber - 0.06)
		cmA[i + 1] = 1.05 + 0.45 * slots
		z[i + 1] = zz
	end
	local plate = (if front then 0.3 else 0.55)
	return {
		n = n,
		y = y,
		dy = dy,
		b = 2 * half,
		c = c,
		slope = slope,
		a0 = a0,
		aAct = aAct,
		clmax = cm,
		clmaxAct = cmA,
		z = z,
		x = (if front then -0.9 else 3.8),
		plate = plate,
		camber = (if front then g.camber else g.main[3]),
	}
end
-- Lifting-line solution for one wing. h = local ground clearance offset added to the station heights. q = dynamic pressure ratio, da = inflow angle change.
solveWing = function(w, mode, dh, q, da, ground, detail)
	local n = w.n
	local A = table.create(n * n, 0)
	local b = table.create(n, 0)
	local gam = table.create(n, 0)
	local ge = table.create(n, 0)
	local al = table.create(n, 0)
	local cm = table.create(n, 0)
	local kEnd = 1 / (1 + 1.9 * w.plate / w.b)
	local W = table.create(n * n, 0)
	for i = 0, n - 1 do
		for j = 0, n - 1 do
			local yi = w.y[i + 1]
			local y1 = w.y[j + 1] - w.dy[j + 1] / 2
			local y2 = w.y[j + 1] + w.dy[j + 1] / 2
			local H = 2 * math.max(w.z[j + 1] + dh, 0.02)
			local function v(d)
				return 1 / d - (if ground then d / (d * d + H * H) else 0)
			end
			W[(i * n + j) + 1] = ((v(y2 - yi) - v(y1 - yi)) + (v(yi + y2) - v(yi + y1))) / (4 * math.pi) * kEnd
		end
	end
	for i = 0, n - 1 do
		local hc = math.max(w.z[i + 1] + dh, 0.008) / w.c[i + 1]
		ge[i + 1] = (if ground then (1 + 0.5 * math.exp(-hc / 0.3)) * (1 - math.exp(-hc / 0.024)) else 1)
		al[i + 1] = MathM.lerp(w.a0[i + 1], w.aAct[i + 1], mode) + da
		cm[i + 1] = MathM.lerp(w.clmax[i + 1], w.clmaxAct[i + 1], mode) * (if ground then 1 + 0.22 * math.exp(-hc / 0.3) else 1)
	end
	for i = 0, n - 1 do
		local k = 0.5 * w.c[i + 1] * w.slope[i + 1] * ge[i + 1]
		for j = 0, n - 1 do
			A[(i * n + j) + 1] = k * W[(i * n + j) + 1] + (if i == j then 1 else 0)
		end
		b[i + 1] = k * al[i + 1]
	end
	MathM.solve(A, b, n)
	for i = 0, n - 1 do
		gam[i + 1] = b[i + 1]
	end
	local l = 0
	local d = 0
	local st = 0
	local S = 0
	local cls = {}
	local load = {}
	for it = 0, 1 do
		for i = 0, n - 1 do
			local cl = 2 * gam[i + 1] / w.c[i + 1]
			local r = math.abs(cl) / cm[i + 1]
			local lim = cl / (1 + r ^ 7) ^ (1 / 7) * (1 - 0.22 * MathM.smooth(1, 1.55, r))
			gam[i + 1] = 0.5 * lim * w.c[i + 1]
		end
	end
	for i = 0, n - 1 do
		local wi = 0
		for j = 0, n - 1 do
			wi += W[(i * n + j) + 1] * gam[j + 1]
		end
		local cl = 2 * gam[i + 1] / w.c[i + 1]
		local raw = 2 * b[i + 1] / w.c[i + 1]
		local sep = MathM.smooth(0.92, 1.45, math.abs(raw) / cm[i + 1])
		local cd = 0.012 + 0.017 * cl * cl * (0.55 + 0.45 * (cl / cm[i + 1]) ^ 2) + 0.3 * sep + math.max(0, cl * wi) + 0.006 * math.abs(al[i + 1])
		local a = 2 * w.c[i + 1] * w.dy[i + 1]
		l += cl * a
		d += cd * a
		st += sep * a
		S += a
		if detail then
			table.insert(cls, cl)
			table.insert(load, (cl * w.c[i + 1]))
		end
	end
	local out = { l = l * q, d = d * q, stall = st / S, y = {}, cl = {}, clmax = {}, load = {}, circ = l / w.b, cp = { x = {}, up = {}, lo = {} } }
	if detail then
		out.y = table.clone(w.y)
		out.cl = cls
		out.clmax = table.clone(cm)
		out.load = load
		local i = 6
		local cl = cls[i + 1]
		local gMid = ge[i + 1]
		for k = 0, 40 do
			local x = 0.5 * (1 - math.cos((k / 40) * math.pi))
			local dcp = cl * (0.42 * math.sqrt((1 - x + 0.004) / (x + 0.02)) * 0.62 + 1.18 * math.sqrt(math.max(x * (1 - x), 0)) * 1.15)
			local th = 0.32 * math.sqrt(math.max(x * (1 - x), 0)) * 2
			table.insert(out.cp.x, x)
			table.insert(out.cp.lo, (MathM.clamp(-(dcp * (0.66 + 0.1 * (gMid - 1))) - th * 0.5, -6, 1)))
			table.insert(out.cp.up, MathM.clamp(dcp * 0.34 - th * 0.35, -2, 1))
		end
	end
	return out
end
local stock = {}
-- Outwash of the front end that a team's own sidepods were designed behind.
stockOutwash = function(t)
	local v = stock[t]
	if v == nil then
		local fw = GEO[t].front_wing
		local fl = GEO[t].floor
		v = MathM.clamp(
			EP_OUT[fw.ep]
				+ (if JS.truthy(fw.dive) then 0.03 else 0)
				+ (fw.foot - 0.885) * 2.2
				+ 0.018 * (fl.slats - 4)
				+ 0.3 * (fl.board_h - 0.505)
				- 0.02 * (fw.strakes - 2),
			0,
			1
		)
		stock[t] = v
	end
	return v
end
-- Sizes read from the drawn models exaggerate real differences between teams, so cooling and diffuser dimensions are pulled towards the reference car.
local function tame(v, ref)
	return ref + 0.4 * (v - ref)
end
EP_OUT = { ferrari = 0.56, tall = 0.6, swept = 0.53, cut = 0.63 }
traits = function(cfg)
	local fw = GEO[cfg.parts.front_wing.team].front_wing
	local sp = GEO[cfg.parts.sidepods.team].sidepods
	local ec = GEO[cfg.parts.engine_cover.team].engine_cover
	local fl = GEO[cfg.parts.floor.team].floor
	local df = GEO[cfg.parts.diffuser.team].diffuser
	local no = GEO[cfg.parts.nose.team].nose
	local mS = VariantsM.modOf("sidepods", cfg.parts.sidepods.variant)
	local mE = VariantsM.modOf("engine_cover", cfg.parts.engine_cover.variant)
	local mN = VariantsM.modOf("nose", cfg.parts.nose.variant)
	local D = sp.derived
	local M = MetricsM
	local function fr(c)
		return M[cfg.parts[c].team][c].front
	end
	local undercut = D.undercut + 0.045 * (mS.undercut or 0)
	local outwash = MathM.clamp(
		EP_OUT[fw.ep]
			+ (if JS.truthy(fw.dive) then 0.03 else 0)
			+ (fw.foot - 0.885) * 2.2
			+ 0.018 * (fl.slats - 4)
			+ 0.3 * (fl.board_h - 0.505)
			- 0.02 * (fw.strakes - 2)
			+ 0.1 * (VariantsM.modOf("front_wing", cfg.parts.front_wing.variant).load or 0) * -0.4,
		0,
		1
	)
	return {
		outwash = outwash,
		outwashNeed = MathM.clamp(stockOutwash(cfg.parts.sidepods.team) + 0.8 * (undercut - D.undercut), 0.3, 0.9),
		undercut = undercut,
		deckDrop = D.deckDrop + 0.055 * (mS.downwash or 0),
		waist = D.waist,
		inlet = tame(D.inletArea, GEO.ferrari.sidepods.derived.inletArea) * (1 + 0.18 * (mS.inlet or 0)),
		exit = 0.082 + 0.036 * (mS.louvres or 0),
		podArea = D.maxArea * (1 + 0.1 * (mS.width or 0)),
		rearArea = D.rearArea,
		fin = ec.derived.finArea * (1 - 0.5 * math.max(0, (mE.fin or 0))),
		noseClear = no.tip_z - 0.13 - 0.15 * (no.tip_w - 0.112) * 0.5 - 0.01 * (mN.tip or 0),
		fences = df.fences,
		wlets = df.wlets,
		slats = fl.slats,
		slots = fl.slots,
		tyreShield = MathM.clamp(0.35 + 0.05 * df.wlets + 0.035 * (fl.slots - 5) + (fl.fence[2] - fl.fence[1] - 0.5) * 0.25, 0, 0.9),
		frontal = {
			nose = fr("nose") * (1 + 0.04 * (mN.tip or 0)),
			sidepods = fr("sidepods") * (1 + 0.07 * (mS.width or 0)),
			engine_cover = fr("engine_cover") * (1 - 0.06 * (mE.tight or 0)),
		},
		pushF = GEO[cfg.parts.front_suspension.team].front_suspension.rod == "push",
		antidive = GEO[cfg.parts.front_suspension.team].front_suspension.antidive,
		antisquat = GEO[cfg.parts.rear_suspension.team].rear_suspension.antisquat,
	}
end
buildAero = function(cfg)
	local fl = GEO[cfg.parts.floor.team].floor
	local df = GEO[cfg.parts.diffuser.team].diffuser
	local mF = VariantsM.modOf("floor", cfg.parts.floor.variant)
	local mD = VariantsM.modOf("diffuser", cfg.parts.diffuser.variant)
	local t = traits(cfg)
	return {
		cfg = cfg,
		fw = buildWing("front", cfg),
		rw = buildWing("rear", cfg),
		roof = JS.map(df.roof, function(_a1)
			local x = _a1[1]
			local z = _a1[2]
			return { x, tame(z, MathM.interp(GEO.ferrari.diffuser.roof, x)) }
		end),
		edge = fl.edge,
		lift = fl.lift,
		t = t,
		kick = ((mD.height or 0) + (cfg.setup.diffuserKick - 50) / 55) * 0.035,
		seal0 = MathM.clamp(0.4 + 0.0022 * (cfg.setup.floorSeal - 55) + 0.038 * (mF.edge or 0) + 0.009 * (t.slots - 5) + 0.007 * (t.slats - 4), 0.05, 0.92),
	}
end
-- One-dimensional underfloor flow. head = total pressure ratio at the entry, base = pressure coefficient behind the diffuser.
solveFloor = function(m, hF, hR, head, seal, base, feed, detail)
	local N = 58
	local x0 = 0.62
	local x1 = 3.7
	local dx = (x1 - x0) / N
	local h = table.create(N + 1, 0)
	local w = table.create(N + 1, 0)
	local ed = table.create(N + 1, 0)
	local blk = table.create(N + 1, 0)
	local ideal = table.create(N + 1, 0)
	local st = 0
	for i = 0, N do
		local x = x0 + i * dx
		local gap = hF + (hR - hF) * (x / L)
		local diff = x > 2.86
		local half = (if diff then MathM.lerp(0.555, 0.372, MathM.smooth(2.86, 3.15, x)) else MathM.interp(m.edge, x))
		local inner = (if diff then half else math.min(0.285, half))
		local step = 0.052 + (if diff then 0 else MathM.interp(m.lift, x) * 0.4)
		local roof = (if diff then MathM.interp(m.roof, x) - 0.004 + m.kick * MathM.smooth(2.86, 3.7, x) else 0)
		ideal[i + 1] = math.max(0.006, (if diff then roof + gap else (inner * gap + (half - inner) * (gap + step)) / half + 0.011 * MathM.smooth(1.1, 0.62, x)))
		w[i + 1] = 2 * half
		ed[i + 1] = math.max(0.004, gap + (if diff then 0.052 else step + MathM.interp(m.lift, x) * 0.6))
		blk[i + 1] = 0.0042 * (x - x0 + 0.12) ^ 0.8
	end
	local lim = math.tan((8.8 + 0.4 * math.min(m.t.fences, 2) + 4.2 * feed + 2.5 * seal) * MathM.D2R)
	h[1] = ideal[1]
	local att = 1
	for i = 1, N do
		local g = (ideal[i + 1] - ideal[i]) / dx
		if (g > lim) and (i > 5) then
			local over = (g - lim) / lim
			att = math.max(0.25, att - over * dx * 1.35)
			st = math.max(st, 1 - att)
		end
		h[i + 1] = h[i]
			+ (ideal[i + 1] - ideal[i])
				* (if g > 0 then att * math.min(1, MathM.lerp(1, lim / math.max(g, 0.000001), 0.55 * (if g > lim then 1 else 0))) else 1)
	end
	local thr = math.min(table.unpack(JS.map(JS.slice(table.clone(h), 6, 44), function(v, i)
		return v - 2 * blk[i + 7]
	end)))
	local choke = MathM.smooth(0.04, 0.016, thr)
	local cp = table.create(N + 1, 0)
	local u = table.create(N + 1, 0)
	local lk = table.create(N + 1, 0)
	local function march(u0)
		local mdot = u0 * w[1] * math.max(h[1] - 2 * blk[1], 0.004)
		local loss = 0
		for i = 0, N do
			local eff = math.max(h[i + 1] - 2 * blk[i + 1] * (1 + 1.6 * choke), 0.0035)
			local v = mdot / (w[i + 1] * eff)
			u[i + 1] = v
			cp[i + 1] = head - v * v - loss
			if i < N then
				local dp = math.max(0, 0.02 - cp[i + 1])
				local q = 2 * 0.34 * ed[i + 1] * (1 - seal) * math.sqrt(dp) * dx
				lk[i + 1] = q
				loss += 0.0052 * v * v * dx / eff * (1 + 1.5 * choke) + (q / mdot) * math.max(0, head - loss - 0.55) * 0.55
				mdot += q
			end
		end
		return cp[N + 1]
	end
	local lo = 0.05
	local hi = 3.2
	for k = 0, 23 do
		local mid = (lo + hi) / 2
		if march(mid) > base then
			lo = mid
		else
			hi = mid
		end
	end
	local uin = (lo + hi) / 2
	march(uin)
	local l = 0
	local lD = 0
	local mom = 0
	local momD = 0
	local dD = 0
	for i = 0, N do
		local x = x0 + i * dx
		local a = w[i + 1] * dx * (if (i == 0) or (i == N) then 0.5 else 1)
		local f = (0.055 - cp[i + 1]) * a
		if x > 2.86 then
			lD += f
			momD += f * (1 - x / L)
			dD += f * math.max(0, (ideal[math.min(i + 1, N) + 1] - ideal[math.max(i - 1, 0) + 1]) / (2 * dx)) * 0.3
		else
			l += f
			mom += f * (1 - x / L)
		end
	end
	local out = {
		x = {},
		cp = {},
		u = {},
		h = {},
		w = {},
		leak = {},
		l = l,
		lDiff = lD,
		f = mom / (if l ~= 0 then l else 1),
		fDiff = momD / (if lD ~= 0 then lD else 1),
		d = 0.026 + 0.018 * l + dD + 0.035 * st + 0.03 * math.max(0, (m.cfg.setup.floorSeal - 55) / 45) ^ 2,
		stall = st,
		mass = uin,
		choke = choke,
	}
	if detail then
		for i = 0, N do
			table.insert(out.x, (x0 + i * dx))
			table.insert(out.cp, cp[i + 1])
			table.insert(out.u, u[i + 1])
			table.insert(out.h, h[i + 1])
			table.insert(out.w, w[i + 1])
			table.insert(out.leak, (lk[i + 1] / dx))
		end
	end
	return out
end
-- Global calibration. Chosen once so the baseline lands near public estimates; identical for every team and setup.
local CAL = { fw = 0.69, rw = 1.265, floor = 1.311, wheels = 0.285, susp = 0.046, chassis = 0.08 }
-- Full-car solution at one attitude. hF, hR in metres, yaw in radians, mode 0 corner to 1 straight.
evalAero = function(m, p)
	local hF = p.hF
	local hR = p.hR
	local mode = (p.mode or 0)
	local yaw = math.abs((p.yaw or 0))
	local det = not not p.detail
	local k = JS.merge(ON, p.couplings)
	local t = m.t
	local s = m.cfg.setup
	local rake = (hR - hF) / L
	local fw = solveWing(m.fw, mode, hF + rake * -0.95, CAL.fw * (1 - 0.55 * yaw), 0 + rake * 0.8, true, det)
	local cirF = fw.l / 0.93
	local match = 1 - math.min(0.45, 1.5 * math.abs(t.outwash - t.outwashNeed)) * k.podSeal
	local tyreWake = (0.235 * (1 - 0.78 * t.outwash) + 0.05 * yaw) * k.tyreFloor
	local fwWake = (0.052 * cirF + 0.16 * fw.stall) * k.fwFloor
	local floorHead = MathM.clamp(1 - tyreWake - fwWake + 0.55 * t.noseClear, 0.55, 1.02)
	local seal1 = math.max(0.03, m.seal0 + (0.26 * (t.undercut - 0.225) + 0.2 * (match - 1)) * k.podSeal - 0.9 * yaw)
	local seal = (if seal1 > 0.46 then 0.46 + 0.16 * (1 - math.exp(-(seal1 - 0.46) / 0.16)) else seal1)
	local exit = t.exit + 0.11 * s.cooling / 100
	local podFeed = (0.5 * (t.deckDrop - 0.135) + 0.6 * (t.waist - 0.277) - 0.42 * (t.podArea - 0.55) - 0.3 * (exit - 0.13)) * k.podRear
	local feed = MathM.clamp(0.52 + podFeed + 0.28 * (t.tyreShield - 0.5), 0, 1.1)
	local rearQ = MathM.clamp(0.865 - 0.02 * cirF + 0.22 * podFeed - 0.045 * MathM.smooth(0, 0.3, fw.stall) - 0.2 * yaw + 0.1 * t.fin * yaw * 8, 0.6, 1)
	local rw = solveWing(m.rw, mode, 0, CAL.rw * rearQ * (1 - 0.5 * yaw), -0.03 - 0.018 * cirF + 0.05 * podFeed + rake * 0.6, false, det)
	local base = -(0.105 + 0.088 * rw.l / 0.86 * k.rwDiffuser + 0.055 * feed)
	local fl = solveFloor(m, hF, hR, floorHead, seal, base, feed, det)
	local fc = CAL.floor * (1 - 1.1 * yaw)
	local nose = { l = -0.028 + 0.15 * t.noseClear, d = 0.07 * t.frontal.nose / 0.123 * 0.42, f = 1.15 }
	local sp = {
		l = 0.045 - 0.55 * (t.deckDrop - 0.1) - 0.06 * (t.undercut - 0.2),
		d = 0.118 * t.frontal.sidepods / 0.587 * (1 - 0.55 * (t.waist - 0.267)) * (1 - 0.35 * (t.deckDrop - 0.1)),
		f = 0.52,
	}
	local ec = { l = -0.035, d = 0.04 * t.frontal.engine_cover / 0.1786 + 0.018 * yaw * 6 * t.fin, f = 0.15 }
	local cpIn = 0.88 - 0.3 * tyreWake * k.fwCooling - 0.1 * fwWake * k.fwCooling
	local cpEx = -0.12 - 0.1 * feed
	local r = t.inlet / exit
	local vr = math.sqrt(math.max(0, cpIn - cpEx) / (1.6 + 6.5 * (t.inlet / 0.32) ^ 2 + r * r * 1))
	local uEx = MathM.clamp(vr * r, 0, 1)
	local cd = 2 * t.inlet * vr * math.max(0.12, 1 - uEx * 0.85) * 0.62
	local ca = t.inlet * vr
	local cooling = {
		inlet = t.inlet,
		exit = exit,
		vr = vr,
		massAt = function(v, rho)
			return rho * v * ca
		end,
		capacity = function(v, rho, ta)
			return rho * (v * ca + 0.035 * math.sqrt(v)) * 1006 * 0.7 * math.max(0, 112 - ta)
		end,
	}
	local wh = { l = -0.055, d = CAL.wheels * (1 - 0.1 * (t.outwash - 0.56) - 0.05 * (t.tyreShield - 0.5)) * (1 + 0.55 * yaw), f = 0.5 }
	local su = { l = 0.012, d = CAL.susp * (if t.pushF then 1 else 0.97), f = 0.5 }
	local ch = { l = -0.03, d = CAL.chassis * (1 + 0.8 * yaw), f = 0.55 }
	local comp = {
		front_wing = { l = fw.l, d = fw.d, f = 1 - m.fw.x / L },
		rear_wing = { l = rw.l, d = rw.d, f = 1 - m.rw.x / L - 0.72 * rw.d / math.max(rw.l, 0.05) / L },
		floor = { l = fl.l * fc, d = (fl.d - 0.4 * fl.lDiff * 0.02) * fc + 0.00026 * (s.floorSeal - 55), f = fl.f },
		diffuser = { l = fl.lDiff * fc, d = 0.02 * fl.lDiff, f = fl.fDiff },
		sidepods = sp,
		engine_cover = ec,
		nose = nose,
		wheels = wh,
		suspension = su,
		chassis = ch,
		cooling = { l = -0.12 * (exit - 0.08), d = cd, f = 0.3 },
	}
	local l = 0
	local d = 0
	local lF = 0
	for _, q in
		JS.values(comp, { "nose", "front_wing", "sidepods", "engine_cover", "floor", "diffuser", "rear_wing", "wheels", "suspension", "chassis", "cooling" })
	do
		l += q.l
		d += q.d
		lF += q.l * q.f
	end
	return {
		l = l,
		d = d,
		lF = lF,
		lR = l - lF,
		balance = lF / l,
		ld = l / d,
		comp = comp,
		fw = fw,
		rw = rw,
		floor = fl,
		cooling = cooling,
		flow = { floorHead = floorHead, seal = seal, rearQ = rearQ, base = base, outwash = t.outwash, match = match, diffuserFeed = feed },
	}
end
local HF = { 0.003, 0.009, 0.015, 0.022, 0.031, 0.043, 0.06 }
local HR = { 0.01, 0.024, 0.038, 0.054, 0.074, 0.1 }
-- Tabulate the car over ride height for both active-aero modes. The lap simulator reads this map.
buildMap = function(cfg)
	local m = buildAero(cfg)
	local n = #HF * #HR
	local function mk()
		return { table.create(n, 0), table.create(n, 0) }
	end
	local lF = mk()
	local lR = mk()
	local d = mk()
	local ca = 0
	local exit = 0
	for q = 0, 1 do
		for i = 0, #HF - 1 do
			for j = 0, #HR - 1 do
				local r = evalAero(m, { hF = HF[i + 1], hR = HR[j + 1], mode = q })
				local k = i * #HR + j
				lF[q + 1][k + 1] = r.lF
				lR[q + 1][k + 1] = r.lR
				d[q + 1][k + 1] = r.d
				if ((q == 0) and (i == 4)) and (j == 2) then
					ca = r.cooling.inlet * r.cooling.vr
					exit = r.cooling.exit
				end
			end
		end
	end
	return { hF = HF, hR = HR, lF = lF, lR = lR, d = d, cool = { ca = ca, exit = exit }, model = m }
end
readMap = function(m, hF, hR, mode, out)
	local nI = #m.hF
	local nJ = #m.hR
	local i = 0
	while (i < nI - 2) and (m.hF[i + 2] < hF) do
		i += 1
	end
	local j = 0
	while (j < nJ - 2) and (m.hR[j + 2] < hR) do
		j += 1
	end
	local a = MathM.clamp((hF - m.hF[i + 1]) / (m.hF[i + 2] - m.hF[i + 1]), 0, 1)
	local b = MathM.clamp((hR - m.hR[j + 1]) / (m.hR[j + 2] - m.hR[j + 1]), 0, 1)
	local k = i * nJ + j
	local w0 = (1 - a) * (1 - b)
	local w1 = (1 - a) * b
	local w2 = a * (1 - b)
	local w3 = a * b
	local function g(t)
		local c = t[1]
		local s = t[2]
		local v = c[k + 1] * w0 + c[k + 2] * w1 + c[(k + nJ) + 1] * w2 + c[(k + nJ) + 2] * w3
		return (if mode <= 0 then v else v + (s[k + 1] * w0 + s[k + 2] * w1 + s[(k + nJ) + 1] * w2 + s[(k + nJ) + 2] * w3 - v) * mode)
	end
	out.lF = g(m.lF)
	out.lR = g(m.lR)
	out.d = g(m.d)
end
-- One-sigma model uncertainty per component, as a fraction. Judgement, not measurement.
local AERO_SIGMA = {
	front_wing = 0.07,
	rear_wing = 0.06,
	floor = 0.12,
	diffuser = 0.14,
	sidepods = 0.25,
	engine_cover = 0.25,
	nose = 0.25,
	wheels = 0.12,
	suspension = 0.2,
	chassis = 0.15,
	cooling = 0.2,
}
aeroUncertainty = function(r)
	local l = 0
	local d = 0
	for _, _e2 in
		JS.entries(r.comp, { "nose", "front_wing", "sidepods", "engine_cover", "floor", "diffuser", "rear_wing", "wheels", "suspension", "chassis", "cooling" })
	do
		local k = _e2[1]
		local q = _e2[2]
		l += (q.l * AERO_SIGMA[k]) ^ 2
		d += (q.d * AERO_SIGMA[k]) ^ 2
	end
	return { l = math.sqrt(l), d = math.sqrt(d) }
end
local COUPLING_LABEL = {
	fwFloor = { "front_wing", "floor", "Front wing wake lowers the pressure energy entering the floor" },
	tyreFloor = { "wheels", "floor", "Front tyre wake enters the floor unless outwash carries it away" },
	rwDiffuser = { "rear_wing", "diffuser", "Rear wing suction lowers the pressure behind the diffuser" },
	podRear = { "sidepods", "diffuser", "Sidepod downwash and waist feed the diffuser and rear wing" },
	fwCooling = { "front_wing", "cooling", "Wing and tyre wake reduce radiator inlet pressure" },
	podSeal = { "sidepods", "floor", "Sidepod undercut helps seal the floor edge when it matches the front-end outwash" },
}
-- Worth of each interaction: load with it minus load without it.
interactions = function(m, p)
	local full = evalAero(m, p)
	return JS.map({ "fwFloor", "tyreFloor", "rwDiffuser", "podRear", "fwCooling", "podSeal" }, function(k)
		local o = evalAero(m, JS.merge(p, { couplings = { [k] = 0 } }))
		return {
			key = k,
			from = COUPLING_LABEL[k][1],
			to = COUPLING_LABEL[k][2],
			text = COUPLING_LABEL[k][3],
			dl = full.l - o.l,
			dd = full.d - o.d,
			dBal = full.balance - o.balance,
		}
	end)
end

return {
	L = L,
	ACTIVE = ACTIVE,
	traits = traits,
	buildAero = buildAero,
	evalAero = evalAero,
	buildMap = buildMap,
	readMap = readMap,
	AERO_SIGMA = AERO_SIGMA,
	aeroUncertainty = aeroUncertainty,
	COUPLING_LABEL = COUPLING_LABEL,
	interactions = interactions,
}
