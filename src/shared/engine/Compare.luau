--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/compare.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.JS)
local LapM = require(script.Parent.Lap)
local deltaTrace, cornerDeltas

-- Cumulative time of a minus time of b at each sample of a. Positive means a is behind.
deltaTrace = function(a, b)
	local out = table.create(#a.s, 0)
	local j = 0
	for i = 0, #out - 1 do
		while (j < #b.s - 2) and (b.s[j + 2] < a.s[i + 1]) do
			j += 1
		end
		local f = (a.s[i + 1] - b.s[j + 1]) / math.max(0.000001, b.s[j + 2] - b.s[j + 1])
		out[i + 1] = a.t[i + 1] - (b.t[j + 1] + (b.t[j + 2] - b.t[j + 1]) * math.min(1, math.max(0, f)))
	end
	return out
end
local kph = 3.6
-- Splits the lap into one section per corner (from the previous corner's exit to this corner's exit) and explains each difference.
cornerDeltas = function(f, A, B)
	local a = A.ch
	local b = B.ch
	local n = #a.s
	local d = deltaTrace(a, b)
	local cs = f.corners
	local L = f.length
	local ds = L / n
	local function ix(s)
		return math.max(0, math.min(n - 1, math.floor(s / ds + 0.5)))
	end
	local function D(i)
		return (if i >= n then A.time - B.time else d[i + 1])
	end
	local groups = {}
	for _, c in cs do
		local l = groups[#groups]
		if l and (c.s - l.s < 45) then
			l.n ..= ("–" .. c.n)
			l.name = (l.name or c.name)
		else
			table.insert(groups, { n = c.n, name = c.name, s = c.s })
		end
	end
	return JS.map(groups, function(c, g)
		local prev = (if g ~= 0 then groups[g].s else 0)
		local next_ = (if g < #groups - 1 then groups[g + 2].s else L)
		local from = (if g ~= 0 then prev + math.min(90, (c.s - prev) / 3) else 0)
		local to = (if g < #groups - 1 then c.s + math.min(90, (next_ - c.s) / 3) else L)
		local i0 = ix(from)
		local i1 = (if g == #groups - 1 then n else ix(to))
		local q = math.max(4, math.floor(45 / ds + 0.5))
		local ia = ix(c.s)
		local function low(ch)
			local m = ia
			for i = math.max(i0, ia - q), math.min(i1, ia + q) - 1 do
				if ch.v[i + 1] < ch.v[m + 1] then
					m = i
				end
			end
			return m
		end
		local function top(ch)
			local m = 0
			for i = i0, math.min(ia, n - 1) do
				m = math.max(m, ch.v[i + 1])
			end
			return m
		end
		local function brk(ch)
			for i = i0, ia - 1 do
				if ch.brake[i + 1] > 3 then
					return ch.s[i + 1]
				end
			end
			return nil
		end
		local function sum(ch, k)
			local e = 0
			for i = i0, math.min(i1, n) - 2 do
				e += math.max(0, ch[k][i + 1]) * (ch.t[i + 2] - ch.t[i + 1])
			end
			return e / 1000
		end
		local la = low(a)
		local lb = low(b)
		local dt = D(i1) - D(i0)
		local vA = a.v[la + 1] * kph
		local vB = b.v[lb + 1] * kph
		local function load(ch, i)
			return ch.aeroF[i + 1] + ch.aeroR[i + 1]
		end
		local ex = math.min(n - 1, (if i1 == n then n - 1 else i1))
		local tA = math.max(a.tFL[la + 1], a.tFR[la + 1])
		local tB = math.max(b.tFL[lb + 1], b.tFR[lb + 1])
		local o = {
			n = c.n,
			name = c.name,
			from = from,
			to = to,
			apex = c.s,
			dt = dt,
			vA = vA,
			vB = vB,
			brakeA = brk(a),
			brakeB = brk(b),
			exitA = a.v[ex + 1] * kph,
			exitB = b.v[ex + 1] * kph,
			loadA = load(a, la),
			loadB = load(b, lb),
			tempA = tA,
			tempB = tB,
			ersA = sum(a, "ers"),
			ersB = sum(b, "ers"),
			topA = top(a) * kph,
			topB = top(b) * kph,
			limA = LapM.LIMIT[a.lim[la + 1] + 1],
			limB = LapM.LIMIT[b.lim[lb + 1] + 1],
			why = {},
		}
		local w = o.why
		local function sg(x, p)
			if p == nil then
				p = 1
			end
			return (if x > 0 then "+" else "") .. JS.fixed(x, p)
		end
		local function ch(x)
			return (if x > 0 then "higher" else "lower")
		end
		if math.abs(dt) < 0.004 then
			table.insert(w, "No meaningful difference here.")
			return o
		end
		local dv = vA - vB
		if math.abs(dv) > 0.5 then
			local dl = (o.loadA / math.max(1, o.loadB) * (vB / vA) ^ 2 - 1) * 100
			table.insert(w, ("Apex speed is " .. sg(dv) .. " km/h (" .. JS.fixed(vA, 0) .. " against " .. JS.fixed(vB, 0) .. ")."))
			if (math.abs(dl) > 0.6) and (math.sign(dl) == math.sign(dv)) then
				table.insert(
					w,
					("The car makes " .. JS.fixed(math.abs(dl), 1) .. "% " .. (if dl > 0 then "more" else "less") .. " downforce at the same speed.")
				)
			elseif o.limA ~= o.limB then
				table.insert(
					w,
					(
						"The limit moved from "
						.. string.lower(o.limB)
						.. " to "
						.. string.lower(o.limA)
						.. ", so balance rather than total load decides this corner."
					)
				)
			else
				table.insert(w, ("Aero load is similar, so the change comes from mechanical grip and balance (" .. string.lower(o.limA) .. ")."))
			end
		end
		if ((o.brakeA ~= nil) and (o.brakeB ~= nil)) and (math.abs(o.brakeA - o.brakeB) > 3) then
			table.insert(
				w,
				("Braking starts " .. JS.fixed(math.abs(o.brakeA - o.brakeB), 0) .. " m " .. (if o.brakeA > o.brakeB then "later" else "earlier") .. ".")
			)
		end
		if math.abs(o.topA - o.topB) > 1.5 then
			table.insert(w, ("Approach speed is " .. ch(o.topA - o.topB) .. " by " .. JS.fixed(math.abs(o.topA - o.topB), 1) .. " km/h."))
		end
		if math.abs(o.ersA - o.ersB) > 0.06 then
			table.insert(
				w,
				(
					"It spends "
					.. JS.fixed(math.abs(o.ersA - o.ersB), 2)
					.. " MJ "
					.. (if o.ersA > o.ersB then "more" else "less")
					.. " electrical energy in this section."
				)
			)
		end
		if math.abs(tA - tB) > 4 then
			table.insert(w, ("Front tyres run " .. JS.fixed(math.abs(tA - tB), 0) .. " C " .. (if tA > tB then "hotter" else "cooler") .. "."))
		end
		if not (#w ~= 0) then
			table.insert(w, ("Small speed differences along the section add up to " .. sg(dt * 1000, 0) .. " ms."))
		end
		return o
	end)
end

return {
	deltaTrace = deltaTrace,
	cornerDeltas = cornerDeltas,
}
