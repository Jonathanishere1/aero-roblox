-- Builds circuits in the stand-in, reports size and time, and writes the scene. Usage: lune run tests/ui/track <id> [wet]
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false, only = true })
local id = process.args[1] or "monza"
local STUD = 1 / 0.28
local ok, err = xpcall(function()
	local Track = Fake.module("Track")
	local Circuits = Fake.env.require(Fake.service("ReplicatedStorage").Aero.data.Circuits)
	local t0 = os.clock()
	local last = t0
	local t = Track.new(Circuits.load(id), tonumber(process.args[2]) or 0, function(k)
		local now = os.clock()
		print(string.format("  %3d%%  %.2f s", k * 100, now - last))
		last = now
	end)
	t.model.Parent = Fake.service("Workspace")
	local n, tris = Fake.scene(`build/ui/{id}`)
	print(string.format("%s: %.2f s, %d parts, %d triangles, radius %d m, mood %s", id, os.clock() - t0, n, tris, t.radius, t:mood()))
	-- camera positions for the pictures, in studs
	local function cam(s, back, up, ahead, side)
		local p = t.path:at(s, { x = 0, y = 0, z = 0, h = 0, pitch = 0, bank = 0 })
		local fx, fz = -math.cos(p.h), math.sin(p.h)
		return string.format(
			"cam=%.1f,%.1f,%.1f,%.1f,%.1f,%.1f",
			(p.x - fx * back + fz * (side or 0)) * STUD,
			(p.y + up) * STUD,
			(p.z - fz * back - fx * (side or 0)) * STUD,
			(p.x + fx * ahead) * STUD,
			(p.y + 0.7) * STUD,
			(p.z + fz * ahead) * STUD
		)
	end
	print("A", cam(0, 24, 3, 30))
	local c = t.file.corners[3]
	print("B", cam(c.s - 40, 6, 1.8, 30))
	-- further cameras: s,left,up,s,left,up (metres round the lap, left of the middle, above the road) from the third argument on
	for q = 3, #process.args do
		local v = {}
		for x in string.gmatch(process.args[q], "[^,]+") do
			table.insert(v, tonumber(x))
		end
		local out = {}
		for w = 1, 4, 3 do
			local x, y, z = t.on(v[w], v[w + 1], v[w + 2])
			for _, a in { x, y, z } do
				table.insert(out, string.format("%.1f", a * STUD))
			end
		end
		print(q - 2, "cam=" .. table.concat(out, ","))
	end
	print("C", string.format("cam=%.0f,%.0f,%.0f,%.0f,%.0f,%.0f", t.centre.X * STUD, (t.centre.Y + t.radius * 1.9) * STUD, (t.centre.Z + t.radius * 1.4) * STUD, t.centre.X * STUD, t.centre.Y * STUD, t.centre.Z * STUD))
end, function(e)
	return `{e}\n{debug.traceback()}`
end)
if not ok then
	print("FAILED", err)
end
for _, w in Fake.warnings do
	print("note:", w)
end
process.exit(if ok then 0 else 1)
