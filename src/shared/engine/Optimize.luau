--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/optimize.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Optimisers used by the development laboratory. Each one asks for candidates in batches and is told the scores, so evaluation can run in parallel.
local JS = require(script.Parent.JS)
local MathM = require(script.Parent.Math)
local gridSearch, latin, cmaes, evolution, dominates, paretoFront, nsga2

local function cl(v)
	return (if v < 0 then JS.rem(-v, 1) elseif v > 1 then 1 - (JS.rem((v - 1), 1)) else v)
end
-- Full factorial grid over up to three dimensions.
gridSearch = function(sp, res)
	local pts = {}
	local idx = JS.fill(JS.blank(sp.n), 0)
	do
		while true do
			table.insert(pts, { x = JS.map(idx, function(i)
				return i / (res - 1)
			end), c = JS.map(sp.cats, function()
				return 0
			end) })
			local k = 0
			while k < sp.n do
				idx[k + 1] += 1
				if idx[k + 1] ~= res then
					break
				end
				idx[k + 1] = 0
				k += 1
			end
			if k == sp.n then
				break
			end
		end
	end
	local at = 0
	local B = 24
	local o
	o = {
		name = "Grid search",
		generation = 0,
		ask = function()
			return JS.slice(pts, at, at + B)
		end,
		tell = function()
			at += B
			o.generation += 1
		end,
		done = function()
			return at >= #pts
		end,
	}
	return o
end
-- Latin hypercube screening: spreads samples evenly over every dimension.
latin = function(sp, count, seed)
	local r = MathM.rng(seed)
	local function perm()
		local a = JS.build(count, function(_, i)
			return i
		end)
		for i = count - 1, 1, -1 do
			local j = r.int(i + 1)
			a[i + 1], a[j + 1] = a[j + 1], a[i + 1]
		end
		return a
	end
	local P = JS.build(sp.n, perm)
	local pts = JS.build(count, function(_, i)
		return { x = JS.map(P, function(p)
			return (p[i + 1] + r.u()) / count
		end), c = JS.map(sp.cats, function(n)
			return r.int(n)
		end) }
	end)
	local at = 0
	local o
	o = {
		name = "Latin hypercube",
		generation = 0,
		ask = function()
			return JS.slice(pts, at, at + 24)
		end,
		tell = function()
			at += 24
			o.generation += 1
		end,
		done = function()
			return at >= count
		end,
	}
	return o
end
-- Covariance matrix adaptation. Best for the continuous setup when parts are fixed.
cmaes = function(sp, start, budget, seed, sigma0)
	if sigma0 == nil then
		sigma0 = 0.18
	end
	local n = sp.n
	local r = MathM.rng(seed)
	local lam = math.max(12, 4 + math.floor(3 * math.log(n)) + (if n > 12 then 6 else 2))
	local mu = math.floor(lam / 2)
	local w0 = JS.build(mu, function(_, i)
		return math.log(mu + 0.5) - math.log(i + 1)
	end)
	local sw = JS.reduce(w0, function(a, b)
		return a + b
	end, 0)
	local w = JS.map(w0, function(v)
		return v / sw
	end)
	local me = 1 / JS.reduce(w, function(a, b)
		return a + b * b
	end, 0)
	local cs = (me + 2) / (n + me + 5)
	local ds = 1 + 2 * math.max(0, math.sqrt((me - 1) / (n + 1)) - 1) + cs
	local cc = (4 + me / n) / (n + 4 + 2 * me / n)
	local c1 = 2 / ((n + 1.3) ^ 2 + me)
	local cm = math.min(1 - c1, 2 * (me - 2 + 1 / me) / ((n + 2) ^ 2 + me))
	local chi = math.sqrt(n) * (1 - 1 / (4 * n) + 1 / (21 * n * n))
	local m = table.clone(start)
	local sig = sigma0
	local C = JS.build(n, function(_, i)
		return JS.build(n, function(_, j)
			return (if i == j then 1 else 0)
		end)
	end)
	local pc = JS.fill(JS.blank(n), 0)
	local ps = JS.fill(JS.blank(n), 0)
	local B = JS.map(C, function(q)
		return table.clone(q)
	end)
	local D = JS.fill(JS.blank(n), 1)
	local used = 0
	local Y = {}
	local function eig()
		local A = JS.map(C, function(q)
			return table.clone(q)
		end)
		B = JS.map(A, function(_, i)
			return JS.map(A, function(_, j)
				return (if i == j then 1 else 0)
			end)
		end)
		for s = 0, 39 do
			local off = 0
			for p = 0, n - 1 do
				for q = p + 1, n - 1 do
					off += A[p + 1][q + 1] ^ 2
					if math.abs(A[p + 1][q + 1]) < 1e-14 then
						continue
					end
					local th = (A[q + 1][q + 1] - A[p + 1][p + 1]) / (2 * A[p + 1][q + 1])
					local t = math.sign((if th ~= 0 then th else 1)) / (math.abs(th) + math.sqrt(th * th + 1))
					local c = 1 / math.sqrt(t * t + 1)
					local k = t * c
					for i = 0, n - 1 do
						local a = A[i + 1][p + 1]
						local b = A[i + 1][q + 1]
						A[i + 1][p + 1] = c * a - k * b
						A[i + 1][q + 1] = k * a + c * b
					end
					for i = 0, n - 1 do
						local a = A[p + 1][i + 1]
						local b = A[q + 1][i + 1]
						A[p + 1][i + 1] = c * a - k * b
						A[q + 1][i + 1] = k * a + c * b
					end
					for i = 0, n - 1 do
						local a = B[i + 1][p + 1]
						local b = B[i + 1][q + 1]
						B[i + 1][p + 1] = c * a - k * b
						B[i + 1][q + 1] = k * a + c * b
					end
				end
			end
			if off < 1e-18 then
				break
			end
		end
		D = JS.map(A, function(q, i)
			return math.sqrt(math.max(q[i + 1], 1e-12))
		end)
	end
	local o
	o = {
		name = "CMA-ES",
		generation = 0,
		ask = function()
			Y = {}
			local out = {}
			if o.generation == 0 then
				table.insert(Y, JS.fill(JS.blank(n), 0))
				table.insert(out, { x = table.clone(m), c = JS.map(sp.cats, function()
					return 0
				end) })
			end
			while #out < lam do
				local z = JS.map(D, function(d)
					return d * r.n()
				end)
				local y = JS.map(B, function(q)
					return JS.reduce(q, function(a, b, j)
						return a + b * z[j + 1]
					end, 0)
				end)
				local x = JS.map(m, function(v, i)
					return cl(v + sig * y[i + 1])
				end)
				table.insert(
					Y,
					JS.map(x, function(v, i)
						return (v - m[i + 1]) / sig
					end)
				)
				table.insert(out, { x = x, c = JS.map(sp.cats, function()
					return 0
				end) })
			end
			return out
		end,
		tell = function(s)
			local ord = JS.map(
				JS.slice(
					JS.sort(
						JS.map(s, function(v, i)
							return { v[1], i }
						end),
						function(a, b)
							return a[1] - b[1]
						end
					),
					0,
					mu
				),
				function(q)
					return q[2]
				end
			)
			local yw = JS.fill(JS.blank(n), 0)
			JS.each(ord, function(k, i)
				for j = 0, n - 1 do
					yw[j + 1] += w[i + 1] * Y[k + 1][j + 1]
				end
			end)
			m = JS.map(m, function(v, i)
				return MathM.clamp(v + sig * yw[i + 1], 0, 1)
			end)
			local Bt = JS.map(B[1], function(_, j)
				return JS.reduce(B, function(a, q, i)
					return a + q[j + 1] * yw[i + 1]
				end, 0) / D[j + 1]
			end)
			local cy = JS.map(B, function(q)
				return JS.reduce(q, function(a, b, j)
					return a + b * Bt[j + 1]
				end, 0)
			end)
			ps = JS.map(ps, function(v, i)
				return (1 - cs) * v + math.sqrt(cs * (2 - cs) * me) * cy[i + 1]
			end)
			local nps = JS.hypot(table.unpack(ps))
			local hs = (if nps / math.sqrt(1 - (1 - cs) ^ (2 * (o.generation + 1))) < (1.4 + 2 / (n + 1)) * chi then 1 else 0)
			pc = JS.map(pc, function(v, i)
				return (1 - cc) * v + hs * math.sqrt(cc * (2 - cc) * me) * yw[i + 1]
			end)
			C = JS.map(C, function(q, i)
				return JS.map(q, function(v, j)
					return (1 - c1 - cm) * v
						+ c1 * (pc[i + 1] * pc[j + 1] + (1 - hs) * cc * (2 - cc) * v)
						+ cm * JS.reduce(ord, function(a, k, t)
							return a + w[t + 1] * Y[k + 1][i + 1] * Y[k + 1][j + 1]
						end, 0)
				end)
			end)
			sig = math.min(0.5, sig * math.exp(cs / ds * (nps / chi - 1)))
			used += #s
			o.generation += 1
			eig()
		end,
		done = function()
			return (used >= budget or (sig < 0.002))
		end,
	}
	return o
end
-- Differential evolution with categorical inheritance: searches parts and setup together.
evolution = function(sp, start, budget, seed, NP)
	if NP == nil then
		NP = 32
	end
	local r = MathM.rng(seed)
	local pop = {}
	local fit = {}
	local trial = {}
	local used = 0
	local function rnd()
		return { x = JS.build(sp.n, function()
			return r.u()
		end), c = JS.map(sp.cats, function(n)
			return r.int(n)
		end) }
	end
	local o
	o = {
		name = "Evolutionary search",
		generation = 0,
		ask = function()
			if not (#pop ~= 0) then
				trial = JS.concat(
					{ start },
					JS.build(NP - 1, function(_, i)
						if i < NP / 3 then
							return {
								x = JS.map(start.x, function(v)
									return cl(v + r.n() * 0.12)
								end),
								c = JS.map(start.c, function(v, k)
									return (if r.u() < 0.3 then r.int(sp.cats[k + 1]) else v)
								end),
							}
						end
						return rnd()
					end)
				)
				return trial
			end
			local best = JS.sort(table.clone(JS.indices(fit)), function(a, b)
				return fit[a + 1] - fit[b + 1]
			end)
			trial = JS.map(pop, function(p, i)
				local a = pop[best[(r.int(math.max(2, math.ceil(NP * 0.2)))) + 1] + 1]
				local b = pop[r.int(NP) + 1]
				local c = pop[r.int(NP) + 1]
				local F = 0.35 + r.u() * 0.45
				local CR = 0.55 + r.u() * 0.4
				local j = r.int(math.max(1, sp.n))
				return {
					x = JS.map(p.x, function(v, k)
						return (if (r.u() < CR) or (k == j) then cl(v + F * (a.x[k + 1] - v) + F * (b.x[k + 1] - c.x[k + 1])) else v)
					end),
					c = JS.map(p.c, function(v, k)
						local q = r.u()
						return (if q < 0.42 then a.c[k + 1] elseif q < 0.55 then b.c[k + 1] elseif q < 0.62 then r.int(sp.cats[k + 1]) else v)
					end),
				}
			end)
			return trial
		end,
		tell = function(s)
			local f = JS.map(s, function(q)
				return q[1]
			end)
			if not (#pop ~= 0) then
				pop = trial
				fit = f
			else
				for i = 0, #pop - 1 do
					if f[i + 1] <= fit[i + 1] then
						pop[i + 1] = trial[i + 1]
						fit[i + 1] = f[i + 1]
					end
				end
			end
			used += #s
			o.generation += 1
		end,
		done = function()
			return used >= budget
		end,
	}
	return o
end
dominates = function(a, b)
	local s = false
	for i = 0, #a - 1 do
		if a[i + 1] > b[i + 1] then
			return false
		end
		if a[i + 1] < b[i + 1] then
			s = true
		end
	end
	return s
end
paretoFront = function(F)
	return JS.filter(
		JS.map(F, function(_, i)
			return i
		end),
		function(i)
			return not (JS.some(F, function(g, j)
				return (j ~= i and dominates(g, F[i + 1]))
			end))
		end
	)
end
-- NSGA-II: evolves a whole trade-off curve between two objectives.
nsga2 = function(sp, start, budget, seed, NP)
	if NP == nil then
		NP = 40
	end
	local r = MathM.rng(seed)
	local pop = {}
	local F = {}
	local rank = {}
	local crowd = {}
	local trial = {}
	local used = 0
	local function sort(G)
		local N = #G
		local rk = JS.fill(JS.blank(N), -1)
		local cd = JS.fill(JS.blank(N), 0)
		local left = JS.map(G, function(_, i)
			return i
		end)
		local k = 0
		while #left ~= 0 do
			local fr = JS.filter(left, function(i)
				return not (JS.some(left, function(j)
					return (j ~= i and dominates(G[j + 1], G[i + 1]))
				end))
			end)
			for _, i in fr do
				rk[i + 1] = k
			end
			for m = 0, #G[1] - 1 do
				local s = JS.sort(table.clone(fr), function(a, b)
					return G[a + 1][m + 1] - G[b + 1][m + 1]
				end)
				local rg = (if (G[s[#s] + 1][m + 1] - G[s[1] + 1][m + 1]) ~= 0 then G[s[#s] + 1][m + 1] - G[s[1] + 1][m + 1] else 1)
				cd[s[#s] + 1] = 1000000000
				cd[s[1] + 1] = 1000000000
				for q = 1, #s - 2 do
					cd[s[q + 1] + 1] += (G[s[q + 2] + 1][m + 1] - G[s[q] + 1][m + 1]) / rg
				end
			end
			left = JS.filter(left, function(i)
				return rk[i + 1] < 0
			end)
			k += 1
		end
		return { rk = rk, cd = cd }
	end
	local function pick()
		local a = r.int(#pop)
		local b = r.int(#pop)
		return (if (rank[a + 1] < rank[b + 1]) or ((rank[a + 1] == rank[b + 1]) and (crowd[a + 1] > crowd[b + 1])) then pop[a + 1] else pop[b + 1])
	end
	local o
	o = {
		name = "NSGA-II",
		generation = 0,
		ask = function()
			trial = (
				if not (#pop ~= 0)
					then JS.concat(
						{ start },
						JS.build(NP - 1, function(_, i)
							return (
								if i < NP / 2
									then {
										x = JS.map(start.x, function(v)
											return cl(v + r.n() * 0.2)
										end),
										c = JS.map(start.c, function(v, k)
											return (if r.u() < 0.4 then r.int(sp.cats[k + 1]) else v)
										end),
									}
									else {
										x = JS.map(start.x, function()
											return r.u()
										end),
										c = JS.map(sp.cats, function(n)
											return r.int(n)
										end),
									}
							)
						end)
					)
					else JS.build(NP, function()
						local a = pick()
						local b = pick()
						return {
							x = JS.map(a.x, function(v, k)
								local t = r.u() * 1.4 - 0.2
								local q = v + t * (b.x[k + 1] - v)
								if r.u() < 0.16 then
									q += r.n() * 0.09
								end
								return cl(q)
							end),
							c = JS.map(a.c, function(v, k)
								return (if r.u() < 0.06 then r.int(sp.cats[k + 1]) elseif r.u() < 0.5 then v else b.c[k + 1])
							end),
						}
					end)
			)
			return trial
		end,
		tell = function(s)
			local P = JS.concat(pop, trial)
			local G = JS.concat(F, s)
			local _d1 = sort(G)
			local rk = _d1.rk
			local cd = _d1.cd
			local keep = JS.slice(
				JS.sort(
					JS.map(G, function(_, i)
						return i
					end),
					function(a, b)
						return (if (rk[a + 1] - rk[b + 1]) ~= 0 then rk[a + 1] - rk[b + 1] else cd[b + 1] - cd[a + 1])
					end
				),
				0,
				NP
			)
			pop = JS.map(keep, function(i)
				return P[i + 1]
			end)
			F = JS.map(keep, function(i)
				return G[i + 1]
			end)
			rank = JS.map(keep, function(i)
				return rk[i + 1]
			end)
			crowd = JS.map(keep, function(i)
				return cd[i + 1]
			end)
			used += #s
			o.generation += 1
		end,
		done = function()
			return used >= budget
		end,
	}
	return o
end

return {
	gridSearch = gridSearch,
	latin = latin,
	cmaes = cmaes,
	evolution = evolution,
	dominates = dominates,
	paretoFront = paretoFront,
	nsga2 = nsga2,
}
