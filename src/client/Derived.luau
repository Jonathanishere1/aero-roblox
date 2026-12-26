--!native
-- Channels worked out from the others and from the circuit: total g, power at the wheels, aero balance, the line taken and the road itself.
local Derived = {}
Derived.CHANNELS = { "g", "grip", "power", "abal", "ld", "pos", "alt", "slope" }

--- Adds the channels to a lap once. Works for simulated and driven laps.
function Derived.fill(r, file)
	local c = r.ch
	if not c or c.g then
		return
	end
	local n, N, ds = #c.s, file.n, file.length / file.n
	local z, off = file.z, file.off
	local g, power, abal, ld = table.create(n, 0), table.create(n, 0), table.create(n, 0), table.create(n, 0)
	local pos, alt, slope = table.create(n, 0), table.create(n, 0), table.create(n, 0)
	local reach = math.max(1, math.floor(20 / ds + 0.5))
	for i = 1, n do
		local j = math.floor(c.s[i] / file.length * N + 0.5) % N
		local down = c.aeroF[i] + c.aeroR[i]
		g[i] = math.sqrt(c.ax[i] ^ 2 + c.ay[i] ^ 2)
		power[i] = c.ice[i] + c.ers[i]
		abal[i] = if down > 1 then c.aeroF[i] / down * 100 else 50
		ld[i] = if c.drag[i] > 1 then down / c.drag[i] else 0
		pos[i] = if c.off then c.off[i] else off[j + 1]
		alt[i] = z[j + 1]
		slope[i] = (z[(j + reach) % N + 1] - z[(j - reach) % N + 1]) / (2 * reach * ds) * 100
	end
	c.g, c.power, c.abal, c.ld, c.pos, c.alt, c.slope = g, power, abal, ld, pos, alt, slope
end

--- Figures of a whole lap, weighted by time.
function Derived.stats(r)
	local c = r.ch
	local n = #c.s
	local o = {
		full = 0,
		part = 0,
		coast = 0,
		brake = 0,
		shifts = 0,
		throttle = 0,
		gear = { 0, 0, 0, 0, 0, 0, 0, 0 },
		over300 = 0,
		straight = 0,
		g = 0,
		hard = 0,
		tF = 0,
		tR = 0,
		tMax = 0,
		socMin = 1e9,
		abal = 0,
		ld = 0,
		lossDrag = 0,
		brakes = 0,
		hF = 1e9,
		hR = 1e9,
	}
	local was, stopping = c.gear[1], false
	local dist = 0
	for i = 1, n do
		local dt = (if i < n then c.t[i + 1] else r.time) - c.t[i]
		local w, th, br = dt / r.time, c.throttle[i], c.brake[i]
		if br > 2 then
			o.brake += w
		elseif th >= 98 then
			o.full += w
		elseif th > 5 then
			o.part += w
		else
			o.coast += w
		end
		if br > 6 and not stopping then
			o.brakes += 1
			stopping = true
		elseif br < 1 then
			stopping = false
		end
		o.throttle += w * th
		local gear = math.clamp(math.floor(c.gear[i] + 0.5), 1, 8)
		o.gear[gear] += w
		if gear ~= was then
			o.shifts += 1
			was = gear
		end
		if c.v[i] * 3.6 > 300 then
			o.over300 += w
		end
		o.straight += w * c.mode[i]
		o.g += w * c.g[i]
		if c.grip and c.grip[i] > 90 then
			o.hard += w
		end
		o.tF += w * (c.tFL[i] + c.tFR[i]) / 2
		o.tR += w * (c.tRL[i] + c.tRR[i]) / 2
		o.tMax = math.max(o.tMax, c.tFL[i], c.tFR[i], c.tRL[i], c.tRR[i])
		o.socMin = math.min(o.socMin, c.soc[i])
		o.abal += w * c.abal[i]
		o.ld += w * c.ld[i]
		o.lossDrag += c.drag[i] * c.v[i] * dt / 1e6
		o.hF, o.hR = math.min(o.hF, c.hF[i]), math.min(o.hR, c.hR[i])
		dist += c.v[i] * dt
	end
	return o
end

--- The stretches where the car turns with more than 1.3 g, as { from, to } in metres.
function Derived.turns(r)
	local c, out, from = r.ch, {}, nil
	for i, v in c.ay do
		local on = math.abs(v) > 1.3
		if on and not from then
			from = c.s[i]
		elseif not on and from then
			table.insert(out, { from, c.s[i] })
			from = nil
		end
	end
	if from then
		table.insert(out, { from, c.s[#c.s] })
	end
	return out
end

--- Time spent in each of count equal pieces of the lap.
function Derived.pieces(r, length, count)
	local c = r.ch
	local out, n, j, before = table.create(count, 0), #c.s, 1, 0
	for k = 1, count do
		local t = r.time
		if k < count then
			local s = length * k / count
			while j < n - 1 and c.s[j + 1] < s do
				j += 1
			end
			t = c.t[j] + (c.t[j + 1] - c.t[j]) * math.clamp((s - c.s[j]) / math.max(1e-6, c.s[j + 1] - c.s[j]), 0, 1)
		end
		out[k] = t - before
		before = t
	end
	return out
end
return Derived
