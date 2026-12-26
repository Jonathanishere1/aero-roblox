--!native
--!optimize 2
-- Finds the part of a car under a ray by testing its real triangles.
local Assets = require(script.Parent.Assets)
local STUD = Assets.STUD
local Pick = {}

--- origin and direction in studs. Returns the item and the distance in metres. skip(item) leaves items out.
function Pick.cast(car, origin: Vector3, direction: Vector3, skip)
	local dir = direction.Unit
	local order = {}
	local parts = car.parts
	for i, it in car.items do
		if it.shown == 0 and not (skip and skip(it)) then
			local cf = (parts[i] :: BasePart).CFrame
			local o = cf:PointToObjectSpace(origin) / STUD
			local d = cf:VectorToObjectSpace(dir)
			local h = (it.mesh.hi - it.mesh.lo) / 2
			-- slab test against the bounds
			local t0, t1 = 0, math.huge
			for _, q in { { o.X, d.X, h.X }, { o.Y, d.Y, h.Y }, { o.Z, d.Z, h.Z } } do
				if math.abs(q[2]) < 1e-9 then
					if math.abs(q[1]) > q[3] then
						t1 = -1
					end
				else
					local a, b = (-q[3] - q[1]) / q[2], (q[3] - q[1]) / q[2]
					t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
				end
			end
			if t1 >= t0 then
				table.insert(order, { t0, it, o, d })
			end
		end
	end
	table.sort(order, function(a, b)
		return a[1] < b[1]
	end)
	local best, found = math.huge, nil
	for _, q in order do
		if q[1] > best then
			break
		end
		local it, o, d = q[2], q[3], q[4]
		local e = it.mesh
		local x, y, z, index = e.x, e.y, e.z, e.index
		local s = if it.corner > 0 and it.lr < 0 then -1 else 1
		local cx, cy, cz = (e.lo.X + e.hi.X) / 2, (e.lo.Y + e.hi.Y) / 2, (e.lo.Z + e.hi.Z) / 2
		-- the triangles stay where they are; the ray moves into their space
		local ox, oy, oz, dx, dy, dz = o.X + cx, o.Y + cy, o.Z * s + cz, d.X, d.Y, d.Z * s
		for i = 1, e.t * 3, 3 do
			local a, b, c = index[i], index[i + 1], index[i + 2]
			local ax, ay, az = x[a], y[a], z[a]
			local e1x, e1y, e1z = x[b] - ax, y[b] - ay, z[b] - az
			local e2x, e2y, e2z = x[c] - ax, y[c] - ay, z[c] - az
			local px, py, pz = dy * e2z - dz * e2y, dz * e2x - dx * e2z, dx * e2y - dy * e2x
			local det = e1x * px + e1y * py + e1z * pz
			if det > 1e-12 or det < -1e-12 then
				local inv = 1 / det
				local tx, ty, tz = ox - ax, oy - ay, oz - az
				local u = (tx * px + ty * py + tz * pz) * inv
				if u >= 0 and u <= 1 then
					local qx, qy, qz = ty * e1z - tz * e1y, tz * e1x - tx * e1z, tx * e1y - ty * e1x
					local v = (dx * qx + dy * qy + dz * qz) * inv
					if v >= 0 and u + v <= 1 then
						local t = (e2x * qx + e2y * qy + e2z * qz) * inv
						if t > 0 and t < best then
							best, found = t, it
						end
					end
				end
			end
		end
	end
	return found, best
end

return Pick
