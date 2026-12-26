--!native
--!optimize 2
-- People beside the track, made of a few rounded limbs: marshals, pit crews, photographers. For the middle distance; the garage has its own.
local People = {}

local SKIN = { { 0.55, 0.33, 0.21 }, { 0.42, 0.24, 0.14 }, { 0.62, 0.40, 0.28 }, { 0.2, 0.105, 0.06 }, { 0.3, 0.16, 0.09 } }

--- A round body part between two points in the person's own axes: x to their left, y up, z the way they look.
local function limb(m, at, a, b, r1, r2, sides, c, c2, caps)
	local x, y, z, cs, sn, k = at[1], at[2], at[3], at[4], at[5], at[6]
	m:rod(
		x + (a[1] * cs + a[3] * sn) * k,
		y + a[2] * k,
		z + (-a[1] * sn + a[3] * cs) * k,
		x + (b[1] * cs + b[3] * sn) * k,
		y + b[2] * k,
		z + (-b[1] * sn + b[3] * cs) * k,
		r1 * k,
		r2 * k,
		sides,
		c,
		caps ~= false,
		c2
	)
end

--- turn: the direction they look, about the vertical (0 looks along +z). o: suit, trousers, vest, hat (colours), pose ("stand", "flag",
--- "fold", "camera", "sit"), flag (colour), seed.
function People.add(m, x, y, z, turn, o)
	local r = (o.seed or 1) * 0.618 % 1
	local at = { x, y, z, math.cos(turn), math.sin(turn), 0.95 + 0.09 * r }
	local skin = SKIN[math.floor(r * 97) % #SKIN + 1]
	local suit, legs = o.suit, o.trousers or o.suit
	local dark = { suit[1] * 0.75, suit[2] * 0.75, suit[3] * 0.75 }
	local boot = { 0.012, 0.012, 0.013 }
	local pose = o.pose or "stand"
	local hip = if pose == "sit" then 0.52 else 0.92
	local wide = 0.09 + 0.06 * (r * 3 % 1)
	for sg = -1, 1, 2 do
		local step = sg * 0.05 * (r * 7 % 1)
		if pose == "sit" then
			limb(m, at, { 0.1 * sg, hip, 0 }, { 0.12 * sg, hip + 0.02, 0.42 }, 0.085, 0.07, 6, legs)
			limb(m, at, { 0.12 * sg, hip, 0.42 }, { 0.12 * sg, 0.08, 0.46 }, 0.065, 0.05, 6, legs)
		else
			limb(m, at, { 0.09 * sg, hip, 0 }, { (0.09 + wide * 0.4) * sg, 0.5, step + 0.02 }, 0.092, 0.07, 6, legs)
			limb(m, at, { (0.09 + wide * 0.4) * sg, 0.5, step + 0.02 }, { wide * 1.4 * sg, 0.09, step }, 0.068, 0.052, 6, legs)
			limb(m, at, { wide * 1.4 * sg, 0.05, step - 0.07 }, { wide * 1.4 * sg, 0.04, step + 0.17 }, 0.055, 0.042, 5, boot)
		end
	end
	local top = hip + 0.52
	-- body: hips, waist, chest, shoulders
	limb(m, at, { 0, hip - 0.06, 0 }, { 0, hip + 0.18, 0.01 }, 0.155, 0.145, 8, legs, suit)
	limb(m, at, { 0, hip + 0.16, 0.01 }, { 0, top - 0.08, 0.015 }, 0.145, 0.178, 8, o.vest or suit)
	limb(m, at, { 0, top - 0.09, 0.015 }, { 0, top + 0.02, 0 }, 0.178, 0.075, 8, o.vest or suit, dark)
	if o.vest then
		limb(m, at, { 0, hip + 0.27, 0.012 }, { 0, hip + 0.32, 0.012 }, 0.168, 0.171, 8, { 0.62, 0.64, 0.62 }, nil, false)
	end
	limb(m, at, { 0, top, 0 }, { 0, top + 0.1, 0.01 }, 0.056, 0.056, 6, skin)
	-- head: two halves, then what is on it
	limb(m, at, { 0, top + 0.08, 0.015 }, { 0, top + 0.2, 0.02 }, 0.062, 0.098, 8, skin)
	limb(m, at, { 0, top + 0.2, 0.02 }, { 0, top + 0.31, 0.015 }, 0.098, 0.05, 8, if o.hat then o.hat else { 0.03, 0.02, 0.014 })
	if o.hat then
		limb(m, at, { 0, top + 0.21, 0.06 }, { 0, top + 0.2, 0.19 }, 0.075, 0.05, 5, o.hat)
	end
	-- arms
	local sh = 0.215
	for sg = -1, 1, 2 do
		local el, ha = { (sh + 0.07) * sg, top - 0.33, -0.02 }, { (sh + 0.05) * sg, top - 0.58, 0.07 }
		if pose == "fold" then
			el, ha = { (sh + 0.05) * sg, top - 0.29, 0.06 }, { -0.03 * sg, top - 0.27, 0.23 }
		elseif pose == "camera" then
			el, ha = { (sh + 0.05) * sg, top - 0.25, 0.14 }, { 0.06 * sg, top + 0.13, 0.22 }
		elseif pose == "flag" and sg == 1 then
			el, ha = { sh + 0.22, top - 0.08, 0.1 }, { sh + 0.36, top + 0.16, 0.18 }
		elseif pose == "sit" then
			el, ha = { (sh + 0.05) * sg, top - 0.28, 0.08 }, { 0.12 * sg, hip + 0.16, 0.34 }
		end
		limb(m, at, { sh * 0.86 * sg, top - 0.04, 0 }, el, 0.066, 0.052, 6, suit)
		limb(m, at, el, ha, 0.052, 0.038, 6, suit)
		limb(m, at, ha, { ha[1], ha[2] + 0.01, ha[3] + 0.07 }, 0.042, 0.034, 5, o.gloves or skin)
	end
	if pose == "camera" then
		limb(m, at, { 0, top + 0.16, 0.16 }, { 0, top + 0.16, 0.3 }, 0.07, 0.06, 6, boot)
		limb(m, at, { 0, top + 0.16, 0.3 }, { 0, top + 0.15, 0.62 }, 0.05, 0.065, 8, { 0.55, 0.55, 0.53 })
	elseif pose == "flag" then
		local hx, hy, hz = sh + 0.36, top + 0.16, 0.18
		limb(m, at, { hx, hy - 0.15, hz }, { hx + 0.08, hy + 0.75, hz + 0.05 }, 0.012, 0.012, 4, { 0.5, 0.4, 0.25 })
		local c = o.flag or { 0.75, 0.5, 0.02 }
		local ids = {}
		for q = 0, 3 do
			for w = 0, 1 do
				local px, py, pz = hx + 0.06 + 0.19 * q, hy + 0.2 + 0.52 * w - 0.03 * q, hz + 0.05 + 0.05 * math.sin(q * 2.1)
				local s = if q % 2 == 0 then 1 else 0.75
				ids[q * 2 + w + 1] = m:v(
					at[1] + (px * at[4] + pz * at[5]) * at[6],
					at[2] + py * at[6],
					at[3] + (-px * at[5] + pz * at[4]) * at[6],
					at[5],
					0.2,
					at[4],
					c[1] * s,
					c[2] * s,
					c[3] * s
				)
			end
		end
		for q = 0, 2 do
			m:quad(ids[q * 2 + 1], ids[q * 2 + 3], ids[q * 2 + 2], ids[q * 2 + 4])
			-- the other side of the cloth
			m:quad(ids[q * 2 + 3], ids[q * 2 + 1], ids[q * 2 + 4], ids[q * 2 + 2])
		end
	end
end

return People
