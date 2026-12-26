--!native
--!optimize 2
--!nolint
-- Made from aero/src/three/path.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.JS)
local MathM = require(script.Parent.Math)
local blur, maxAbs, roadOf

local NIGHT = JS.set({ "sakhir", "jeddah", "marina-bay", "las-vegas", "lusail", "yas-marina" })
local STREET = JS.set({ "monaco", "baku", "jeddah", "marina-bay", "las-vegas", "miami", "madring" })
local DESERT = JS.set({ "sakhir", "lusail", "yas-marina" })
local PINE = JS.set({ "red-bull-ring", "spa", "suzuka", "montreal" })
local PALM = JS.set({ "miami", "jeddah", "yas-marina", "sepang", "marina-bay", "monaco" })
local function lookOf(id)
	local theme = (if STREET[id] == true then "street" elseif DESERT[id] == true then "desert" else "park")
	local night = (NIGHT[id] == true)
	return {
		theme = theme,
		night = night,
		ground = (if theme == "desert"
			then "#8a7350"
			elseif theme == "street" then "#43474a"
			elseif ((id == "cota") or (id == "barcelona")) or (id == "interlagos") then "#666a3e"
			else "#4b5a33"),
		sky = (if night then { "#04060a", "#10141c" } else { "#3f74b5", "#b9cbdb" }),
		sun = (if night then { 0.25, 0.9, 0.35 } else { -0.45, 0.62, 0.5 }),
		tree = (
			if (theme == "desert") and (id ~= "yas-marina") then "none" elseif PALM[id] == true then "palm" elseif PINE[id] == true then "pine" else "broad"
		),
		hills = (if theme == "street" then 0.25 elseif (id == "spa") or (id == "red-bull-ring") then 2.4 else 1),
	}
end
-- Centreline and racing line at one-metre spacing, in scene axes (x east, y up, z south).
local Path = {}
Path.__index = Path
function Path.new(f)
	local self = setmetatable(
		{
			n = nil,
			x = nil,
			y = nil,
			z = nil,
			h = nil,
			pitch = nil,
			bank = nil,
			cx = nil,
			cy = nil,
			cz = nil,
			lx = nil,
			lz = nil,
			hw = nil,
			off = nil,
			k = nil,
			length = nil,
		},
		Path
	)
	self.f = f
	local N = f.n
	self.n = math.floor(f.length + 0.5)
	local n = self.n
	self.length = f.length
	local function F()
		return table.create(n, 0)
	end
	self.x = F()
	self.y = F()
	self.z = F()
	self.h = F()
	self.pitch = F()
	self.bank = F()
	self.cx = F()
	self.cy = F()
	self.cz = F()
	self.lx = F()
	self.lz = F()
	self.hw = F()
	self.off = F()
	self.k = F()
	local function cr(a, q)
		local i = math.floor(q)
		local t = q - i
		local function g(j)
			return a[(JS.rem(((JS.rem(j, N)) + N), N)) + 1]
		end
		local p0 = g(i - 1)
		local p1 = g(i)
		local p2 = g(i + 1)
		local p3 = g(i + 2)
		return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ^ 3)
	end
	for i = 0, n - 1 do
		local q = i / n * N
		self.cx[i + 1] = cr(f.x, q)
		self.cz[i + 1] = -cr(f.y, q)
		self.cy[i + 1] = cr(f.z, q)
		self.off[i + 1] = cr(f.off, q)
		self.k[i + 1] = cr(f.k, q)
		local w = q / 8
		local a = f.w[JS.rem(math.floor(w), #f.w) + 1]
		local b = f.w[(JS.rem((math.floor(w) + 1), #f.w)) + 1]
		self.hw[i + 1] = MathM.lerp(a, b, JS.rem(w, 1)) / 2
	end
	local kS = blur(self.k, 24)
	for i = 0, n - 1 do
		local a = JS.rem((i - 2 + n), n)
		local b = JS.rem((i + 2), n)
		local dx = self.cx[b + 1] - self.cx[a + 1]
		local dz = self.cz[b + 1] - self.cz[a + 1]
		local L = (if JS.hypot(dx, dz) ~= 0 then JS.hypot(dx, dz) else 1)
		self.lx[i + 1] = dz / L
		self.lz[i + 1] = -dx / L
		self.bank[i + 1] = (if f.bank then cr(f.bank, i / n * N) * math.pi / 180 * math.sign(kS[i + 1]) else 0)
	end
	for i = 0, n - 1 do
		local o = self.off[i + 1]
		self.x[i + 1] = self.cx[i + 1] + self.lx[i + 1] * o
		self.z[i + 1] = self.cz[i + 1] + self.lz[i + 1] * o
		self.y[i + 1] = self.cy[i + 1] - o * math.tan(self.bank[i + 1])
	end
	for i = 0, n - 1 do
		local a = JS.rem((i - 2 + n), n)
		local b = JS.rem((i + 2), n)
		local dx = self.x[b + 1] - self.x[a + 1]
		local dz = self.z[b + 1] - self.z[a + 1]
		self.h[i + 1] = math.atan2(dz, -dx)
		self.pitch[i + 1] = math.atan2(self.y[b + 1] - self.y[a + 1], JS.hypot(dx, dz))
	end
	for i = 1, n - 1 do
		while self.h[i + 1] - self.h[i] > math.pi do
			self.h[i + 1] -= 2 * math.pi
		end
		while self.h[i + 1] - self.h[i] < -math.pi do
			self.h[i + 1] += 2 * math.pi
		end
	end
	return self
end
function Path:at(s, o)
	local n = self.n
	local q = JS.rem(((JS.rem((s / self.length * n), n)) + n), n)
	local i = math.floor(q)
	local j = JS.rem((i + 1), n)
	local t = q - i
	local function L(a)
		return a[i + 1] + (a[j + 1] - a[i + 1]) * t
	end
	local dh = self.h[j + 1] - self.h[i + 1]
	dh -= math.floor(dh / (2 * math.pi) + 0.5) * 2 * math.pi
	o.x = L(self.x)
	o.y = L(self.y)
	o.z = L(self.z)
	o.h = self.h[i + 1] + dh * t
	o.pitch = L(self.pitch)
	o.bank = L(self.bank)
	return o
end
function Path:idx(s)
	return JS.rem(((JS.rem(math.floor(s / self.length * self.n + 0.5), self.n)) + self.n), self.n)
end
blur = function(a, r)
	local n = #a
	local o = table.create(n, 0)
	local s = 0
	for j = -r, r do
		s += a[JS.rem((j + n), n) + 1]
	end
	for i = 0, n - 1 do
		o[i + 1] = s / (2 * r + 1)
		s += a[JS.rem((i + r + 1), n) + 1] - a[JS.rem((i - r + n), n) + 1]
	end
	return o
end
local function minF(a, r)
	local n = #a
	local o = table.create(n, 0)
	for i = 0, n - 1 do
		local m = 1000000000
		for j = -r, r do
			m = math.min(m, a[JS.rem((i + j + n), n) + 1])
		end
		o[i + 1] = m
	end
	return o
end
local function maxF(a, r)
	local n = #a
	local o = table.create(n, 0)
	for i = 0, n - 1 do
		local m = -1000000000
		for j = -r, r do
			m = math.max(m, a[JS.rem((i + j + n), n) + 1])
		end
		o[i + 1] = m
	end
	return o
end
maxAbs = function(a, i, r)
	local m = 0
	local n = #a
	for j = -r, r, 3 do
		m = math.max(m, math.abs(a[JS.rem((i + j + n), n) + 1]))
	end
	return m
end
-- The road as the driving model needs it: width to the barriers, kerbs and gravel, left and right.
roadOf = function(P, L)
	local n = P.n
	local street = L.theme == "street"
	local kc = blur(P.k, 10)
	local want = (if street then 2.6 else 17)
	local lim = { JS.fill(table.create(n, 0), want), JS.fill(table.create(n, 0), want) }
	local cell = 24
	local hash = {}
	local function key(x, z)
		return math.floor(x / cell) * 7919 + math.floor(z / cell)
	end
	for i = 0, n - 1, 3 do
		local k = key(P.cx[i + 1], P.cz[i + 1])
		local l = hash[k]
		if not l then
			l = {}
			hash[k] = l
		end
		table.insert(l, i)
	end
	if not street then
		for i = 0, n - 1 do
			local out = maxAbs(kc, i, 70)
			for _, sd in { 0, 1 } do
				local sg = (if sd ~= 0 then -1 else 1)
				local bend = kc[i + 1] * sg
				lim[sd + 1][i + 1] = 9 + 13 * MathM.smooth(0.004, 0.016, (if bend < 0.002 then out else 0))
			end
		end
	end
	for i = 0, n - 1, 2 do
		for _, sd in { 0, 1 } do
			local sg = (if sd ~= 0 then -1 else 1)
			local hw = P.hw[i + 1]
			local m = lim[sd + 1][i + 1]
			local c = kc[i + 1] * sg
			if c > 0.004 then
				m = math.min(m, math.max(1.2, 0.72 / c - hw))
			end
			for gx = -2, 2 do
				for gz = -2, 2 do
					for _, j in (hash[key(P.cx[i + 1] + gx * cell, P.cz[i + 1] + gz * cell)] or {}) do
						local ds = math.abs(i - j)
						local sep = math.min(ds, n - ds)
						if sep < 70 then
							continue
						end
						local dx = P.cx[j + 1] - P.cx[i + 1]
						local dz = P.cz[j + 1] - P.cz[i + 1]
						local d = JS.hypot(dx, dz)
						local side = (dx * P.lx[i + 1] + dz * P.lz[i + 1]) * sg
						if (side > 0) and (math.abs(P.cy[j + 1] - P.cy[i + 1]) < 4) then
							m = math.min(m, math.max(0.6, (d - hw - P.hw[j + 1]) / 2 - 0.4))
						end
					end
				end
			end
			lim[sd + 1][i + 1] = m
			lim[sd + 1][JS.rem((i + 1), n) + 1] = m
		end
	end
	local ext = { blur(minF(lim[1], 10), 9), blur(minF(lim[2], 10), 9) }
	local kerb = { table.create(n, 0), table.create(n, 0) }
	for i = 0, n - 1 do
		local near = (if maxAbs(kc, i, 24) > 0.0055 then 1 else 0)
		for _, sd in { 0, 1 } do
			kerb[sd + 1][i + 1] = (if (near ~= 0) and (P.off[i + 1] * (if sd ~= 0 then -1 else 1) > P.hw[i + 1] - 2.7) then 1 else 0)
		end
	end
	for _, sd in { 0, 1 } do
		kerb[sd + 1] = blur(maxF(kerb[sd + 1], 9), 5)
	end
	local gravel = { table.create(n, 0), table.create(n, 0) }
	for _, sd in { 0, 1 } do
		local sg = (if sd ~= 0 then -1 else 1)
		for p = 0, math.floor(n / 2) do
			local i = JS.rem((p * 2), n)
			local out = -kc[i + 1] * sg
			local ahead = maxAbs(kc, JS.rem((i + 20), n), 40)
			local gr = (if L.theme == "park" then MathM.smooth(0.0035, 0.009, math.max(out, (if out > -0.001 then ahead * 0.8 else 0))) else 0)
			gravel[sd + 1][i + 1] = gr
			gravel[sd + 1][JS.rem((i + 1), n) + 1] = gr
		end
	end
	return {
		n = n,
		length = P.length,
		cx = P.cx,
		cy = P.cy,
		cz = P.cz,
		lx = P.lx,
		lz = P.lz,
		hw = P.hw,
		off = P.off,
		bank = P.bank,
		ext = ext,
		kerb = kerb,
		gravel = gravel,
		theme = L.theme,
	}
end

return {
	lookOf = lookOf,
	Path = Path,
	roadOf = roadOf,
}
