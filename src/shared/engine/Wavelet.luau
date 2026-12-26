--!native
--!optimize 2
--!nolint
-- Made from aero/src/engine/wavelet.ts by tools/ts2luau.mjs. Change that file and run the tool again; do not edit this one.
-- Strength of each rhythm in a signal over time: Morlet wavelet amplitude, wrapped so the lap joins up. Rows run from slow to fast.
local JS = require(script.Parent.JS)
local scalogram

scalogram = function(y, dt, freqs, cols)
	local n = #y
	local mean = 0
	for _, v in y do
		mean += v
	end
	mean /= n
	return JS.map(freqs, function(f)
		local s = 6 / (2 * math.pi * f) / dt
		local w = math.min(math.floor(n / 2), math.ceil(3 * s))
		local re = table.create(2 * w + 1, 0)
		local im = table.create(2 * w + 1, 0)
		local sum = 0
		for k = -w, w do
			local e = math.exp(-0.5 * (k / s) ^ 2)
			local p = 2 * math.pi * f * k * dt
			re[(k + w) + 1] = e * math.cos(p)
			im[(k + w) + 1] = -e * math.sin(p)
			sum += e
		end
		return JS.build(cols, function(_, c)
			local o = math.floor(c / cols * n + 0.5)
			local a = 0
			local b = 0
			for k = -w, w do
				local v = y[JS.rem((o + k + n), n) + 1] - mean
				a += v * re[(k + w) + 1]
				b += v * im[(k + w) + 1]
			end
			return 2 * JS.hypot(a, b) / sum
		end)
	end)
end

return {
	scalogram = scalogram,
}
