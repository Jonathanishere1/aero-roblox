--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/math.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
local JS = require(script.Parent.JS)
local interp, solve, rng

local function clamp(v, a, b)
	return (if v < a then a elseif v > b then b else v)
end
local function lerp(a, b, t)
	return a + (b - a) * t
end
local function smooth(a, b, x)
	local t = clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
local D2R = math.pi / 180
local G = 9.80665
-- Piecewise linear lookup through sorted [x, value] pairs.
interp = function(p, x)
	local n = #p
	if x <= p[1][1] then
		return p[1][2]
	end
	if x >= p[n][1] then
		return p[n][2]
	end
	local i = 1
	while p[i + 1][1] < x do
		i += 1
	end
	return lerp(p[i][2], p[i + 1][2], (x - p[i][1]) / (p[i + 1][1] - p[i][1]))
end
-- Solve a small dense system in place (partial pivoting). A is row-major n*n and is destroyed.
solve = function(A, b, n)
	for c = 0, n - 1 do
		local p = c
		for r = c + 1, n - 1 do
			if math.abs(A[(r * n + c) + 1]) > math.abs(A[(p * n + c) + 1]) then
				p = r
			end
		end
		if p ~= c then
			for k = c, n - 1 do
				local t = A[(c * n + k) + 1]
				A[(c * n + k) + 1] = A[(p * n + k) + 1]
				A[(p * n + k) + 1] = t
			end
			local t = b[c + 1]
			b[c + 1] = b[p + 1]
			b[p + 1] = t
		end
		local d = (if A[(c * n + c) + 1] ~= 0 then A[(c * n + c) + 1] else 1e-12)
		for r = c + 1, n - 1 do
			local f = A[(r * n + c) + 1] / d
			if not (f ~= 0) then
				continue
			end
			for k = c, n - 1 do
				A[(r * n + k) + 1] -= f * A[(c * n + k) + 1]
			end
			b[r + 1] -= f * b[c + 1]
		end
	end
	for r = n - 1, 0, -1 do
		local s = b[r + 1]
		for k = r + 1, n - 1 do
			s -= A[(r * n + k) + 1] * b[k + 1]
		end
		b[r + 1] = s / (if A[(r * n + r) + 1] ~= 0 then A[(r * n + r) + 1] else 1e-12)
	end
	return b
end
-- Small, fast, seedable generator (mulberry32). Same seed, same sequence, on every machine.
rng = JS.rng
local function quantile(sorted, q)
	local i = (#sorted - 1) * q
	local a = math.floor(i)
	return lerp(sorted[a + 1], sorted[math.min(a + 1, #sorted - 1) + 1], i - a)
end

return {
	clamp = clamp,
	lerp = lerp,
	smooth = smooth,
	D2R = D2R,
	G = G,
	interp = interp,
	solve = solve,
	rng = rng,
	quantile = quantile,
}
