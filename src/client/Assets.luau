--!native
--!optimize 2
-- Fetches the packed car files from the server and turns them into mesh parts and images.
-- The file layout is described in tools/models.mjs and tools/textures.mjs.
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Assets = {}
local STUD = 1 / 0.28 -- studs in a metre
Assets.STUD = STUD

local remote = ReplicatedStorage:WaitForChild("AeroFetch")
local raw, waiting = {}, {}

--- Gets files from the server. Names already here or on their way are not asked for again.
function Assets.fetch(names: { string })
	local need = {}
	for _, n in names do
		if raw[n] == nil and not waiting[n] then
			waiting[n] = true
			table.insert(need, n)
		end
	end
	-- a few files at a time, so that progress can be shown and no single message is huge
	local jobs = 0
	for i = 1, #need, 3 do
		local batch = table.move(need, i, math.min(#need, i + 2), 1, {})
		jobs += 1
		task.spawn(function()
			for attempt = 1, 3 do
				local ok, got = pcall(remote.InvokeServer, remote, batch)
				if ok and type(got) == "table" then
					for _, n in batch do
						local f = got[n]
						raw[n] = if f
							then {
								head = f.head,
								data = EncodingService:DecompressBuffer(f.packed, Enum.CompressionAlgorithm.Zstd),
							}
							else false
					end
					break
				end
				task.wait(attempt)
			end
			for _, n in batch do
				if raw[n] == nil then
					raw[n] = false
				end
				waiting[n] = nil
			end
			jobs -= 1
		end)
	end
	while true do
		local open = false
		for _, n in names do
			if raw[n] == nil then
				open = true
				break
			end
		end
		if not open then
			break
		end
		task.wait()
	end
end

local function file(name)
	Assets.fetch({ name })
	local f = raw[name]
	if not f then
		raw[name] = nil
		error(`The model file {name} could not be loaded.`, 0)
	end
	return f
end

Assets.file = file

local readu8 = buffer.readu8
local function delta16(b, at, n)
	local out, p = table.create(n), 0
	for i = 0, n - 1 do
		p = (p + readu8(b, at + i) + readu8(b, at + n + i) * 256) % 65536
		out[i + 1] = p
	end
	return out
end

local clock = os.clock
local frame, seen, began, long = 0, -1, 0, 0.0167
RunService.Heartbeat:Connect(function(dt)
	frame += 1
	long += ((dt or 0.0167) - long) * 0.2
end)
Assets.budget = 0.014
Assets.eager = false -- true behind a loading cover, where smooth frames do not matter
--- Gives the screen a turn when this frame has had enough work. Shared by everything that loads at the same time.
local function breathe()
	while true do
		if seen ~= frame then
			seen, began = frame, clock()
		end
		-- long frames (a slow or limited screen) get a larger share, or loading would take several times as long there
		if clock() - began < (if Assets.eager then 0.045 else math.clamp(long * 0.5, Assets.budget, 0.045)) then
			return
		end
		task.wait()
	end
end
Assets.breathe = breathe

--[[ Reads every mesh in a file. Each result keeps its triangles as plain numbers, which is what part picking uses:
	{ part, group, side, finish, x, y, z (metres), index, lo, hi, colours … } ]]
local decoded = {}
local used = {} -- file or shaped file → when it was last asked for
--[[ The same meshes after a specification's shape changes. The name carries them: "ferrari_front_wing@chord=0.9,camber=0.8".
	A mesh that none of the changes touch is shared with the plain file. ]]
local function shaped(plain: string, changes: string)
	local weight = {}
	for k, v in string.gmatch(changes, "(%w+)=([%-%d%.]+)") do
		weight[k] = tonumber(v)
	end
	local list = {}
	for i, e in Assets.meshes(plain) do
		local x, y, z
		for _, q in e.shapes or {} do
			local w = (weight[q[1]] or 0) * q[2]
			if w ~= 0 then
				breathe()
				if not x then
					x, y, z = table.clone(e.x), table.clone(e.y), table.clone(e.z)
				end
				local b, at, n = e.buffer, q[3], e.n
				for j = 1, n do
					x[j] += (readu8(b, at + j - 1) - 128) * w
					y[j] += (readu8(b, at + n + j - 1) - 128) * w
					z[j] += (readu8(b, at + 2 * n + j - 1) - 128) * w
				end
			end
		end
		if x then
			local f = table.clone(e)
			f.x, f.y, f.z, f.plain = x, y, z, false
			local ax, ay, az, bx, by, bz = x[1], y[1], z[1], x[1], y[1], z[1]
			for j = 2, e.n do
				ax, ay, az = math.min(ax, x[j]), math.min(ay, y[j]), math.min(az, z[j])
				bx, by, bz = math.max(bx, x[j]), math.max(by, y[j]), math.max(bz, z[j])
			end
			f.lo, f.hi = Vector3.new(ax, ay, az), Vector3.new(bx, by, bz)
			list[i] = f
		else
			list[i] = e
		end
	end
	return list
end
function Assets.meshes(name: string)
	used[name] = clock()
	if decoded[name] then
		while decoded[name] == "busy" do
			task.wait()
		end
		if decoded[name] then
			return decoded[name]
		end
	end
	decoded[name] = "busy"
	local ok, result = pcall(function()
		local plain, changes = string.match(name, "^(.-)@(.+)$")
		if plain and changes then
			return shaped(plain, changes)
		end
		local f = file(name)
		local b, at, list = f.data, 0, {}
		for _, m in f.head.m do
			breathe()
			local n, t, o, k = m.n, m.t * 3, m.o, m.k
			local x = delta16(b, at, n)
			local y = delta16(b, at + 2 * n, n)
			local z = delta16(b, at + 4 * n, n)
			for i = 1, n do
				x[i], y[i], z[i] = x[i] * k[1] + o[1], y[i] * k[2] + o[2], z[i] * k[3] + o[3]
			end
			local e = {
				part = m.p,
				group = m.g,
				side = m.s,
				finish = m.f,
				file = name,
				n = n,
				t = m.t,
				x = x,
				y = y,
				z = z,
				pivot = Vector3.new(m.v[1], m.v[2], m.v[3]),
			}
			e.lo = Vector3.new(o[1], o[2], o[3])
			e.hi = Vector3.new(o[1] + 65535 * k[1], o[2] + 65535 * k[2], o[3] + 65535 * k[3])
			e.buffer, e.normalAt, e.colourAt, e.channels = b, at + 6 * n, at + 10 * n, m.c
			at += (10 + m.c) * n
			if m.u then
				e.u, e.v = delta16(b, at, n), delta16(b, at + 2 * n, n)
				at += 4 * n
			end
			if m.q then
				e.shapes = {}
				for _, q in m.q do
					table.insert(e.shapes, { q[1], q[2], at })
					at += 3 * n
				end
			end
			local top, index = 1, table.create(t)
			local p = 0
			for i = 0, t - 1 do
				p = (p + readu8(b, at + i) + readu8(b, at + t + i) * 256) % 65536
				index[i + 1] = top - p
				if p == 0 then
					top += 1
				end
			end
			at += 2 * t
			e.index = index
			table.insert(list, e)
		end
		return list
	end)
	decoded[name] = if ok then result else nil
	if not ok then
		error(result, 0)
	end
	return result
end

-- Roblox keeps room for only a handful of meshes and images that can still be changed. Each one is therefore turned into finished
-- content as soon as it is filled, and the changeable copy is dropped.
local open, OPEN_MAX = 0, 5
--- Makes a changeable object, fills it, and returns it as finished content.
local function finished(make, fill): Content
	while open >= OPEN_MAX do
		task.wait()
	end
	open += 1
	local object
	local ok, content = pcall(function()
		for _ = 1, 40 do
			object = make()
			if object then
				break
			end
			task.wait(0.1)
		end
		if not object then
			error("Roblox has no memory left for more models.", 0)
		end
		fill(object)
		local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(object))
		if result ~= Enum.CreateContentResult.Success then
			error(`Roblox could not finish a model ({result.Name}).`, 0)
		end
		return content
	end)
	if object then
		object:Destroy()
	end
	open -= 1
	if not ok then
		error(content, 0)
	end
	return content
end

Assets.finished = finished
--- Builds one mesh part. mirror: the same part for the other side of the car (z changes sign).
--- tint(i, nx, ny, nz) → r, g, b (0 to 1) gives every point another colour than its own.
-- Surfaces with a repeating picture laid flat on them, and the metres it covers. Weave: two repeats of a 2 x 2 twill with 2.6 mm strips.
local FLAT = { weave = 0.0208, weavegloss = 0.0208, suit = 0.022, cloth = 0.022, cast = 0.09 }
-- pictures that wrap round a part: how the packed numbers become picture coordinates (scale and start, along and across)
local WRAP = { tread = { 12, -6, 1, 0 }, helmet = { 2, -1, 1, 0 } }
local function fillMesh(em, e, mirror: boolean, tint: any?)
	local n, b, s = e.n, e.buffer, if mirror then -1 else 1
	local v, nn, c, u = table.create(n), table.create(n), table.create(n), nil
	local x, y, z = e.x, e.y, e.z
	-- around its own middle, so that the part's position and its bounds agree
	local cx, cy, cz = (e.lo.X + e.hi.X) / 2, (e.lo.Y + e.hi.Y) / 2, (e.lo.Z + e.hi.Z) / 2
	for i = 1, n do
		v[i] = em:AddVertex(Vector3.new((x[i] - cx) * STUD, (y[i] - cy) * STUD, (z[i] - cz) * s * STUD))
	end
	breathe()
	local seenN, seenC = {}, {}
	local nx, ny = delta16(b, e.normalAt, n), delta16(b, e.normalAt + 2 * n, n)
	local cr, cg, cb = e.colourAt, e.colourAt + n, e.colourAt + 2 * n
	local grey = e.channels == 1
	for i = 1, n do
		local a, d = nx[i], ny[i]
		local key = a * 65536 + d
		local id = seenN[key]
		if not id then
			local ox, oy = (a - 32768) / 32000, (d - 32768) / 32000
			local oz = 1 - math.abs(ox) - math.abs(oy)
			if oz < 0 then
				ox, oy = (1 - math.abs(oy)) * (if ox >= 0 then 1 else -1), (1 - math.abs(ox)) * (if oy >= 0 then 1 else -1)
			end
			id = em:AddNormal(Vector3.new(ox, oy, oz * s).Unit)
			seenN[key] = id
		end
		nn[i] = id
		local r = readu8(b, cr + i - 1)
		local g, bl = r, r
		if not grey then
			g, bl = readu8(b, cg + i - 1), readu8(b, cb + i - 1)
		end
		if tint then
			local ox, oy = (a - 32768) / 32000, (d - 32768) / 32000
			local oz = 1 - math.abs(ox) - math.abs(oy)
			if oz < 0 then
				ox, oy = (1 - math.abs(oy)) * (if ox >= 0 then 1 else -1), (1 - math.abs(ox)) * (if oy >= 0 then 1 else -1)
			end
			local l = 1 / math.sqrt(ox * ox + oy * oy + oz * oz)
			local q, s1, s2 = tint(i, ox * l, oy * l, oz * l, if grey then r / 63 else 1)
			r, g, bl = (q * 63 + 0.5) // 1, (s1 * 63 + 0.5) // 1, (s2 * 63 + 0.5) // 1
			if i % 256 == 0 then
				breathe()
			end
		end
		local ck = r * 4096 + g * 64 + bl
		local ci = seenC[ck]
		if not ci then
			ci = em:AddColor(Color3.new(r / 63, g / 63, bl / 63), 1)
			seenC[ck] = ci
		end
		c[i] = ci
	end
	breathe()
	if e.u and not tint then
		u = table.create(n)
		local q = WRAP[e.finish] or { 1, 0, 1, 0 }
		local wu, au, wv, av = q[1] / 65535, q[2], q[3] / 65535, q[4]
		if e.finish == "tyre" and mirror then
			wu, au = -wu, 1 -- the lettering must still read forwards on the mirrored side
		end
		local ring = e.finish == "ring" and mirror
		for i = 1, n do
			local at = e.u[i] * wu + au
			if ring then -- front and rear wheel share the picture, each half is turned round by itself
				at = (if at < 0.5 then 0.5 else 1.5) - at
			end
			u[i] = em:AddUV(Vector2.new(at, e.v[i] * wv + av))
		end
	end
	local index = e.index
	-- carbon and cloth: the picture lies flat on the plane each face points at, at its real size
	local weave = if tint then nil else FLAT[e.finish]
	local flat = { {}, {}, {} }
	local function thread(axis, k)
		local id = flat[axis][k]
		if not id then
			local a, d = if axis == 1 then z[k] else x[k], if axis == 2 then z[k] else y[k]
			id = em:AddUV(Vector2.new(a / weave, d / weave))
			flat[axis][k] = id
		end
		return id
	end
	for i = 1, e.t * 3, 3 do
		local p, q, r = index[i], index[i + 1], index[i + 2]
		if mirror then
			q, r = r, q
		end
		local f = em:AddTriangle(v[p], v[q], v[r])
		em:SetFaceNormals(f, { nn[p], nn[q], nn[r] })
		em:SetFaceColors(f, { c[p], c[q], c[r] })
		if u then
			em:SetFaceUVs(f, { u[p], u[q], u[r] })
		elseif weave then
			local ux, uy, uz = x[q] - x[p], y[q] - y[p], z[q] - z[p]
			local vx, vy, vz = x[r] - x[p], y[r] - y[p], z[r] - z[p]
			local ax, ay, az = math.abs(uy * vz - uz * vy), math.abs(uz * vx - ux * vz), math.abs(ux * vy - uy * vx)
			local axis = if ax > ay and ax > az then 1 elseif ay > az then 2 else 3
			em:SetFaceUVs(f, { thread(axis, p), thread(axis, q), thread(axis, r) })
		end
		if i % 768 == 1 then
			breathe()
		end
	end
end
local function build(e, mirror: boolean, tint: any?)
	local content = finished(function()
		return AssetService:CreateEditableMesh({ FixedSize = false })
	end, function(em)
		fillMesh(em, e, mirror, tint)
	end)
	local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = true, false, false, false, true
	part.Material = Enum.Material.SmoothPlastic
	return part
end

Assets.build = build

local built = {}
--- A mesh part for one mesh of a file. The first call builds it; later calls copy it. Safe to call from many threads at once.
function Assets.part(name: string, i: number, mirror: boolean?): MeshPart
	local e = Assets.meshes(name)[i]
	if e.plain == nil then
		name = e.file -- a mesh the shape changes do not touch
	end
	used[name] = clock()
	local key = `{name}#{i}{if mirror then "m" else ""}`
	while built[key] == "busy" do
		task.wait()
	end
	if not built[key] then
		built[key] = "busy"
		local ok, part = pcall(build, e, mirror == true)
		built[key] = if ok then part else nil
		if not ok then
			error(part, 0)
		end
	end
	return built[key]:Clone()
end

local images = {}
--- Lets go of the models and images that have waited longest, beyond the most recent ones. Parts already on screen keep their content.
function Assets.tidy(files: number, pictures: number)
	local list = {}
	for name, t in used do
		table.insert(list, { name, t })
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	local old, n, m = {}, 0, 0
	for _, q in list do
		if images[q[1]] then
			-- the surfaces of the circuits are shared by all of them and stay
			local keep = string.sub(q[1], 1, 5) == "skin_"
			m += if keep then 0 else 1
			if m > pictures and not keep and images[q[1]] ~= "busy" then
				images[q[1]], used[q[1]] = nil, nil
			end
		else
			n += 1
			old[q[1]] = n > files
		end
	end
	for key, q in built do
		if q ~= "busy" and old[string.match(key, "^(.-)#")] then
			q:Destroy()
			built[key] = nil
		end
	end
	for name, over in old do
		if over and decoded[name] ~= "busy" then
			decoded[name], used[name] = nil, nil
			if not string.find(name, "@", 1, true) then
				raw[name] = nil
			end
		end
	end
end

-- ---- pictures drawn here ----------------------------------------------------------------------------------------------------
-- Everything that repeats or depends on the team is drawn at run time instead of being shipped as a file.
--- Even noise between 0 and 1 that joins up at the edges: cells across and down.
local function noise(seed: number, nx: number, ny: number)
	local r, g = Random.new(seed), table.create(nx * ny)
	for i = 1, nx * ny do
		g[i] = r:NextNumber()
	end
	return function(u, v)
		local a, d = u * nx, v * ny
		local i, j = math.floor(a), math.floor(d)
		local f, h = a - i, d - j
		f, h = f * f * (3 - 2 * f), h * h * (3 - 2 * h)
		local i1, j1 = (i + 1) % nx, (j + 1) % ny
		i, j = i % nx, j % ny
		local p, q = g[j * nx + i + 1], g[j1 * nx + i + 1]
		return (p + (g[j * nx + i1 + 1] - p) * f) * (1 - h) + (q + (g[j1 * nx + i1 + 1] - q) * f) * h
	end
end
local function smooth(a, b, x)
	x = math.clamp((x - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end
type Paint = (number, number) -> (number, number?, number?, number?)
local PAINTERS: { [string]: (string) -> (number, number, Paint) } = {}
--- Woven carbon: strips two over, two under, each made of fine threads that run along it.
function PAINTERS.weave()
	local thread, broad = noise(3, 256, 8), noise(5, 5, 5)
	return 256,
		256,
		function(u, v)
			local a, d = u * 8, v * 8
			local warp = (math.floor(a) + math.floor(d)) % 4 < 2
			local across = (if warp then a % 1 else d % 1) * 2 - 1
			local t = if warp then thread(u, v) else thread(v, u)
			local k = (if warp then 47 else 33) * (1 - 0.5 * across ^ 4) * (0.86 + 0.28 * t) * (0.94 + 0.12 * broad(u, v))
			return k, k, k * 1.05
		end
end
--- Woven cloth for the overalls (in the given colour), gloves and pads (white here; their colour comes with the shape).
function PAINTERS.cloth(colour)
	local soft = noise(11, 6, 6)
	local c = if colour ~= "" then Color3.fromHex(colour) else Color3.new(1, 1, 1)
	return 128,
		128,
		function(u, v)
			local a, d = u * 16, v * 16
			local over = (math.floor(a) + math.floor(d)) % 2 == 0
			local x = (if over then a % 1 else d % 1) * 2 - 1
			local k = (if over then 246 else 222) * (1 - 0.16 * x * x) * (0.93 + 0.1 * soft(u, v))
			return k * c.R + 6, k * c.G + 6, k * c.B + 6
		end
end
--- Cast and machined metal: faint grain and tool marks.
function PAINTERS.cast()
	local fine, long, broad = noise(17, 64, 64), noise(19, 6, 96), noise(23, 5, 5)
	return 128, 128, function(u, v)
		return 206 + 24 * fine(u, v) + 16 * long(u, v) + 14 * broad(u, v)
	end
end
--- The running surface of a tyre. Along: a twelfth of a turn (19 cm). Across: 46 cm, the rear tyre's full width with room to spare.
local function rubber(kind)
	local grain, drag, broad = noise(29, 96, 128), noise(31, 5, 160), noise(37, 4, 7)
	return function(u, v)
		local w = math.abs(v - 0.5) * 2
		local k = 38 + 9 * grain(u, v) + 9 * drag(u, v) + 9 * broad(u, v)
		if kind == "slick" then
			-- scuffed shoulders, and the small holes that show how much rubber is left
			k += 13 * smooth(0.52, 0.72, w)
			for i = 1, 5 do
				local du, dv = (u - (i * 0.4) % 1 + 0.5) % 1 - 0.5, v - 0.5 - (i - 3) * 0.088
				if du * du * 0.0346 + dv * dv * 0.2116 < 0.0000053 then
					return 12
				end
			end
			return k
		end
		-- grooves point the way the wheel turns
		local side = if v < 0.5 then -1 else 1
		local cut
		if kind == "inter" then
			local a = (u * 4 + w * 1.5 + 0.12 * math.sin(w * 16)) % 1
			local lane = (w * 5.2 + (if side > 0 then 0.5 else 0)) % 1
			cut = a < 0.17 and lane > 0.16 and w < 0.78 or math.abs(w - 0.02) < 0.012
		else
			local a = (u * 3 + w * 1.05 + (if side > 0 then 0.5 else 0)) % 1
			local z = 0.15 + 0.035 * math.abs((u * 6) % 2 - 1)
			cut = a < 0.24 and w > 0.17 or math.abs(w - z) < 0.035 or math.abs(w - 0.47) < 0.022
		end
		return if cut then 13 else k + 5
	end
end
function PAINTERS.tread(kind)
	return 512, 256, rubber(kind)
end
--- The garage floor, 4.75 m square: a sealed concrete slab with a sawn joint round it, cloudy from use, with a few faint tyre marks.
function PAINTERS.floor()
	local cloud, blot, fine, long = noise(41, 4, 4), noise(43, 13, 13), noise(47, 170, 170), noise(53, 3, 60)
	return 512,
		512,
		function(u, v)
			local k = 196 + 26 * cloud(u, v) + 16 * blot(u, v) + 11 * fine(u, v)
			for i = 1, 3 do
				local at = (i * 0.37 + 0.03 * math.sin(u * 2 * math.pi + i)) % 1
				local d = math.abs(v - at) * 4.75
				if d < 0.15 then
					k -= 20 * smooth(0.15, 0.09, d) * long(u, v) * smooth(0.3, 0.7, cloud(u, (v + i * 0.31) % 1))
				end
			end
			local edge = math.min(u, 1 - u, v, 1 - v) * 4.75
			return if edge < 0.006 then 92 else k - 12 * smooth(0.05, 0.006, edge)
		end
end
--- A driver's helmet in the team's colours: crown, sweeping side bands and a dark rim. Along: once round the head, face in the middle.
function PAINTERS.helmet(colours)
	local c = {}
	for h in string.gmatch(colours, "%x%x%x%x%x%x") do
		table.insert(c, Color3.fromHex(h))
	end
	local base, mark, light, rim = c[1], c[2], c[3], Color3.fromRGB(30, 31, 34)
	return 512,
		256,
		function(u, v)
			local turn = math.abs(((u + 0.5) % 1) * 2 - 1) -- 0 at the back of the head, 1 at the face
			local edge, crown = 0.43 + 0.17 * math.cos(turn * math.pi), 0.15 + 0.05 * math.cos(turn * 2 * math.pi)
			-- every band fades over about a pixel, or its edge shows steps from close by
			local function band(k, colour, from, to)
				local on = math.clamp((v - from) * 190 + 0.5, 0, 1) * math.clamp((to - v) * 190 + 0.5, 0, 1)
				return if on <= 0 then k elseif on >= 1 then colour else k:Lerp(colour, on)
			end
			local k = band(base, rim, 0.9, 2)
			k = band(k, light, edge + 0.135, edge + 0.158)
			k = band(k, mark, edge, edge + 0.115)
			k = band(k, light, crown, crown + 0.022)
			k = band(k, mark, -1, crown)
			return k.R * 255, k.G * 255, k.B * 255
		end
end
--- The shade under a standing car, as wide soft lamps or an open sky leave it: black, with only the strength changing. Along: 6.4 m from
--- 1.5 m ahead of the front axle. Across: 2.9 m. Darkest where the tyres touch and under the floor.
local SHADE = {
	-- middle along and across, half the length and width, how soft the edge is (all in metres), strength
	{ 1.55, 0, 2.5, 0.8, 0.55, 0.42 },
	{ 2.05, 0, 1.45, 0.68, 0.16, 0.86 },
	{ -0.78, 0, 0.26, 0.9, 0.17, 0.62 },
	{ -0.2, 0, 0.75, 0.2, 0.3, 0.4 },
	{ 3.85, 0, 0.4, 0.5, 0.3, 0.45 },
	{ 0, 0.8, 0.2, 0.15, 0.24, 0.72 },
	{ 0, 0.8, 0.07, 0.12, 0.07, 0.9 },
	{ 3.4, 0.76, 0.21, 0.19, 0.25, 0.76 },
	{ 3.4, 0.76, 0.075, 0.16, 0.075, 0.92 },
}
function PAINTERS.shade()
	return 320,
		144,
		function(u, v)
			local x, z = u * 6.4 - 1.5, math.abs(v - 0.5) * 2.9
			local open = 1
			for _, q in SHADE do
				local s = q[5]
				open *= 1 - q[6] * smooth(q[3] + s, q[3] - s, math.abs(x - q[1])) * smooth(q[4] + s, q[4] - s, math.abs(z - q[2]))
			end
			-- nothing may be left at the edge of the picture
			local rim = math.min(u * 6.4, (1 - u) * 6.4, v * 2.9, (1 - v) * 2.9)
			return 6, 6, 7, (1 - open) * smooth(0, 0.3, rim)
		end
end
local function draw(name)
	local kind, arg = string.match(name, "^(%l+):?(.*)$")
	local make = PAINTERS[kind]
	if not make then
		return nil
	end
	local w, h, paint = make(arg)
	local px, at, writeu32 = buffer.create(w * h * 4), 0, buffer.writeu32
	for y = 0, h - 1 do
		for x = 0, w - 1 do
			local r, g, b, a = paint((x + 0.5) / w, (y + 0.5) / h)
			r = math.clamp(r, 0, 255) + 0.5
			writeu32(
				px,
				at,
				r // 1
					+ (if g then (math.clamp(g, 0, 255) + 0.5) // 1 else r // 1) * 256
					+ (if b then (math.clamp(b, 0, 255) + 0.5) // 1 else r // 1) * 65536
					+ (if a then (math.clamp(a, 0, 1) * 255 + 0.5) // 1 else 255) * 16777216
			)
			at += 4
		end
		if y % 8 == 0 then
			breathe()
		end
	end
	return w, h, px
end
--- An image by name: a packed palette file, or one of the pictures drawn above ("weave", "tread:slick", "helmet:c8060cffffff111111").
function Assets.image(name: string): Content
	used[name] = clock()
	while images[name] == "busy" do
		task.wait()
	end
	if not images[name] then
		images[name] = "busy"
		local ok, content = pcall(function()
			local w, h, px = draw(name)
			if not w then
				local f = file(name)
				w, h, px = f.head.w, f.head.h, Assets.pixels(f)
				raw[name] = nil
			end
			return finished(function()
				return AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
			end, function(img)
				img:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), px)
			end)
		end)
		images[name] = if ok then content else nil
		if not ok then
			error(content, 0)
		end
	end
	return images[name]
end
--- The pixels of a packed palette file (tools/textures.mjs, tools/skins.py).
function Assets.pixels(f)
	local w, h, b = f.head.w, f.head.h, f.data
	-- three bytes a colour, or four when parts of the picture are see-through
	local size = if f.head.a then 4 else 3
	local colours = table.create(256)
	for i = 0, 255 do
		local at = i * size
		colours[i + 1] = readu8(b, at) + readu8(b, at + 1) * 256 + readu8(b, at + 2) * 65536 + (if size == 4 then readu8(b, at + 3) * 16777216 else 4278190080)
	end
	local px = buffer.create(w * h * 4)
	local writeu32 = buffer.writeu32
	local first = 256 * size
	for i = 0, w * h - 1 do
		writeu32(px, i * 4, colours[readu8(b, first + i) + 1])
		if i % 65536 == 0 then
			breathe()
		end
	end
	return px
end

return Assets
