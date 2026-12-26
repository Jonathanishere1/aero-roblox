--!native
--!optimize 2
-- Collects points and triangles, and turns them into finished mesh parts. Everything is in metres; colours are linear, as in AERO.
-- A triangle a, b, c faces the side from which its points run against the clock.
local AssetService = game:GetService("AssetService")
local Assets = require(script.Parent.Assets)
local STUD = Assets.STUD

local Mesher = {}
Mesher.__index = Mesher

function Mesher.new()
	return setmetatable({ x = {}, y = {}, z = {}, n = {}, c = {}, u = {}, w = {}, t = {}, count = 0 }, Mesher)
end

--- Linear light to the screen values Roblox uses.
local function screen(v)
	return if v <= 0 then 0 elseif v >= 1 then 1 else v ^ 0.4545
end
function Mesher.rgb(r, g, b)
	return Color3.new(screen(r), screen(g), screen(b))
end
--- A web colour as linear numbers.
function Mesher.linear(hex: string)
	local c = Color3.fromHex(hex)
	return { c.R ^ 2.2, c.G ^ 2.2, c.B ^ 2.2 }
end

--- Adds a point. Returns its number. u, w: where it lies on the picture (0 to 1 is one picture; w runs downwards).
function Mesher:v(x, y, z, nx, ny, nz, r, g, b, u, w)
	local i = self.count + 1
	self.count = i
	self.x[i], self.y[i], self.z[i] = x, y, z
	-- directions and colours repeat a lot, so they are kept as short codes and shared
	self.n[i] = ((nx * 120 + 0.5) // 1 + 128) * 65536 + ((ny * 120 + 0.5) // 1 + 128) * 256 + (nz * 120 + 0.5) // 1 + 128
	self.c[i] = (screen(r) * 255 + 0.5) // 1 * 65536 + (screen(g) * 255 + 0.5) // 1 * 256 + (screen(b) * 255 + 0.5) // 1
	if u then
		self.u[i], self.w[i] = u, w
	end
	return i
end
function Mesher:tri(a, b, c)
	local t = self.t
	local k = #t
	t[k + 1], t[k + 2], t[k + 3] = a, b, c
end
--- Two triangles between two edges: a to b, and the next pair c to d.
function Mesher:quad(a, b, c, d, flip)
	if flip then
		self:tri(a, c, b)
		self:tri(b, c, d)
	else
		self:tri(a, b, c)
		self:tri(b, d, c)
	end
end
--- Joins two rows of points that belong together.
function Mesher:strip(a, b, flip)
	for k = 1, #a - 1 do
		self:quad(a[k], a[k + 1], b[k], b[k + 1], flip)
	end
end
--- How many more triangles fit in this mesh.
function Mesher:room()
	return 20000 - #self.t // 3
end
--- A flat four-sided piece from a corner and two edges (from the corner along, and from the corner up). It faces along × up.
--- uv: { u at the start, w at the top, u at the end, w at the bottom }.
function Mesher:face(x, y, z, ax, ay, az, bx, by, bz, color, uv, k)
	local nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
	local l = math.sqrt(nx * nx + ny * ny + nz * nz)
	l = if l > 0 then 1 / l else 0
	nx, ny, nz = nx * l, ny * l, nz * l
	k = k or 1
	local r, g, b = color[1] * k, color[2] * k, color[3] * k
	local u0, w0, u1, w1 = 0, 0, 1, 1
	if uv then
		u0, w0, u1, w1 = uv[1], uv[2], uv[3], uv[4]
	end
	local p = self:v(x, y, z, nx, ny, nz, r, g, b, u0, w1)
	self:v(x + ax, y + ay, z + az, nx, ny, nz, r, g, b, u1, w1)
	self:v(x + bx, y + by, z + bz, nx, ny, nz, r, g, b, u0, w0)
	self:v(x + ax + bx, y + ay + by, z + az + bz, nx, ny, nz, r, g, b, u1, w0)
	self:tri(p, p + 1, p + 2)
	self:tri(p + 1, p + 3, p + 2)
	return p
end
local FACES = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
--- A box from its middle, size and turn about the vertical, each side with its own plain shade. tile: metres one picture covers; the
--- picture then lies on every side at its real size.
function Mesher:box(cx, cy, cz, sx, sy, sz, color, turn, shade, tile)
	local cs, sn = math.cos(turn or 0), math.sin(turn or 0)
	local r, g, b = color[1], color[2], color[3]
	for _, f in FACES do
		local nx, ny, nz = f[1], f[2], f[3]
		-- two directions across the face
		local ux, uy, uz = if ny ~= 0 then 1 else 0, 0, 0
		if ny == 0 then
			ux, uy, uz = -nz, 0, nx
		end
		local vx, vy, vz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
		local k = if shade then (if ny > 0 then shade[1] elseif ny < 0 then shade[2] else 1) else 1
		local lu, lv = math.abs(ux) * sx + math.abs(uz) * sz, math.abs(vx) * sx + math.abs(vy) * sy + math.abs(vz) * sz
		local id = {}
		for q = 0, 3 do
			local p, w = if q % 2 == 0 then -1 else 1, if q < 2 then -1 else 1
			local lx, ly, lz = (nx + ux * p + vx * w) * sx / 2, (ny + uy * p + vy * w) * sy / 2, (nz + uz * p + vz * w) * sz / 2
			local tu, tw = nil, nil
			if tile then
				tu, tw = (p + 1) / 2 * lu / tile, (1 - w) / 2 * lv / tile
			end
			id[q + 1] = self:v(cx + lx * cs + lz * sn, cy + ly, cz - lx * sn + lz * cs, nx * cs + nz * sn, ny, -nx * sn + nz * cs, r * k, g * k, b * k, tu, tw)
		end
		self:tri(id[1], id[2], id[3])
		self:tri(id[2], id[4], id[3])
	end
end
--- A round or many-sided rod between two points. r1, r2: thickness at the ends (radius); caps: closed ends.
function Mesher:rod(x1, y1, z1, x2, y2, z2, r1, r2, sides, color, caps, color2)
	local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
	local l = math.sqrt(dx * dx + dy * dy + dz * dz)
	if l < 1e-6 then
		return
	end
	dx, dy, dz = dx / l, dy / l, dz / l
	-- two directions across the rod
	local ax, ay, az = 0, 1, 0
	if math.abs(dy) > 0.9 then
		ax, ay, az = 1, 0, 0
	end
	local ux, uy, uz = ay * dz - az * dy, az * dx - ax * dz, ax * dy - ay * dx
	local ul = 1 / math.sqrt(ux * ux + uy * uy + uz * uz)
	ux, uy, uz = ux * ul, uy * ul, uz * ul
	local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
	local d = color2 or color
	local a, b = {}, {}
	for k = 0, sides do
		local t = k / sides * 2 * math.pi
		local c, s = math.cos(t), math.sin(t)
		local nx, ny, nz = ux * c + vx * s, uy * c + vy * s, uz * c + vz * s
		a[k + 1] = self:v(x1 + nx * r1, y1 + ny * r1, z1 + nz * r1, nx, ny, nz, color[1], color[2], color[3], k / sides, 1)
		b[k + 1] = self:v(x2 + nx * r2, y2 + ny * r2, z2 + nz * r2, nx, ny, nz, d[1], d[2], d[3], k / sides, 0)
	end
	for k = 1, sides do
		self:tri(a[k], a[k + 1], b[k])
		self:tri(a[k + 1], b[k + 1], b[k])
	end
	if caps then
		for e = 1, 2 do
			local sg = if e == 1 then -1 else 1
			local px, py, pz, r, c = x1, y1, z1, r1, color
			if e == 2 then
				px, py, pz, r, c = x2, y2, z2, r2, d
			end
			local m = self:v(px, py, pz, dx * sg, dy * sg, dz * sg, c[1], c[2], c[3])
			local last
			for k = 0, sides do
				local t = k / sides * 2 * math.pi
				local cs, sn = math.cos(t) * r, math.sin(t) * r
				local p = self:v(px + ux * cs + vx * sn, py + uy * cs + vy * sn, pz + uz * cs + vz * sn, dx * sg, dy * sg, dz * sg, c[1], c[2], c[3])
				if last then
					if e == 1 then
						self:tri(m, p, last)
					else
						self:tri(m, last, p)
					end
				end
				last = p
			end
		end
	end
end
--- Copies another collection into this one, turned about the vertical, scaled and moved. fn(r, g, b), if given, changes its colours.
function Mesher:add(o, x, y, z, turn, scale)
	local cs, sn, s = math.cos(turn or 0), math.sin(turn or 0), scale or 1
	local first = self.count
	for i = 1, o.count do
		local q = o.x[i] * s
		local r = o.z[i] * s
		local n = o.n[i]
		local nx, ny, nz = (n // 65536 - 128) / 120, (n // 256 % 256 - 128) / 120, (n % 256 - 128) / 120
		local k = first + i
		self.x[k], self.y[k], self.z[k] = x + q * cs + r * sn, y + o.y[i] * s, z - q * sn + r * cs
		nx, nz = nx * cs + nz * sn, nz * cs - nx * sn
		self.n[k] = ((nx * 120 + 0.5) // 1 + 128) * 65536 + ((ny * 120 + 0.5) // 1 + 128) * 256 + (nz * 120 + 0.5) // 1 + 128
		self.c[k], self.u[k], self.w[k] = o.c[i], o.u[i], o.w[i]
	end
	self.count = first + o.count
	local t = self.t
	local k = #t
	for i = 1, #o.t do
		t[k + i] = o.t[i] + first
	end
end

--- Makes the part. o: color, material, transparency, reflectance, shadow, double (drawn from both sides), picture (an image) or skin (the
--- name of a packed one). Points without a place on the picture get it from uv = function(x, y, z, normal), if given.
function Mesher:part(parent, o)
	if #self.t == 0 then
		return nil
	end
	o = o or {}
	local X, Y, Z, N, K, T, U, W = self.x, self.y, self.z, self.n, self.c, self.t, self.u, self.w
	local x0, y0, z0, x1, y1, z1 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	for i = 1, self.count do
		local x, y, z = X[i], Y[i], Z[i]
		if x < x0 then
			x0 = x
		end
		if x > x1 then
			x1 = x
		end
		if y < y0 then
			y0 = y
		end
		if y > y1 then
			y1 = y
		end
		if z < z0 then
			z0 = z
		end
		if z > z1 then
			z1 = z
		end
	end
	local cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
	local breathe = Assets.breathe
	local picture = o.picture
	if o.skin and not picture then
		local ok, got = pcall(Assets.image, `skin_{o.skin}`)
		picture = if ok then got else nil
	end
	local content = Assets.finished(function()
		return AssetService:CreateEditableMesh({ FixedSize = false })
	end, function(em)
		local v, nn, cc = table.create(self.count), {}, {}
		for i = 1, self.count do
			v[i] = em:AddVertex(Vector3.new((X[i] - cx) * STUD, (Y[i] - cy) * STUD, (Z[i] - cz) * STUD))
			local n, c = N[i], K[i]
			if not nn[n] then
				local d = Vector3.new(n // 65536 - 128, n // 256 % 256 - 128, n % 256 - 128)
				nn[n] = em:AddNormal(if d.Magnitude < 0.1 then Vector3.yAxis else d.Unit)
			end
			if not cc[c] then
				cc[c] = em:AddColor(Color3.new(c // 65536 / 255, c // 256 % 256 / 255, c % 256 / 255), 1)
			end
			if i % 512 == 0 then
				breathe()
			end
		end
		local uv = (o.uv or picture) and table.create(self.count)
		if uv then
			-- whole pictures are taken off, so that the numbers stay small and exact
			local u0, w0 = math.floor(U[1] or 0), math.floor(W[1] or 0)
			for i = 1, self.count do
				if o.uv then
					local n = N[i]
					uv[i] = em:AddUV(Vector2.new(o.uv(X[i], Y[i], Z[i], Vector3.new(n // 65536 - 128, n // 256 % 256 - 128, n % 256 - 128) / 120)))
				else
					uv[i] = em:AddUV(Vector2.new((U[i] or 0) - u0, (W[i] or 0) - w0))
				end
				if i % 1024 == 0 then
					breathe()
				end
			end
		end
		for i = 1, #T, 3 do
			local a, b, c = T[i], T[i + 1], T[i + 2]
			local f = em:AddTriangle(v[a], v[b], v[c])
			if uv then
				em:SetFaceUVs(f, { uv[a], uv[b], uv[c] })
			end
			em:SetFaceNormals(f, { nn[N[a]], nn[N[b]], nn[N[c]] })
			em:SetFaceColors(f, { cc[K[a]], cc[K[b]], cc[K[c]] })
			if i % 768 == 1 then
				breathe()
			end
		end
	end)
	local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Material = o.material or Enum.Material.SmoothPlastic
	part.Color = o.color or Color3.new(1, 1, 1)
	if picture then
		part.TextureContent = picture
	end
	part.Transparency, part.Reflectance = o.transparency or 0, o.reflectance or 0
	part.CastShadow = o.shadow == true
	part.DoubleSided = o.double == true
	part.CFrame = CFrame.new(cx * STUD, cy * STUD, cz * STUD)
	part.Name = o.name or "Mesh"
	part.Parent = parent
	return part
end

return Mesher
