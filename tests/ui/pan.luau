-- Plays a stretch of a lap and reports how often the car leaves the picture of the TV and trackside cameras.
-- Usage: lune run tests/ui/pan <circuit> <from in s> <seconds>
local process = require("@lune/process")
local Fake = require("./fake")
local id, from, long = process.args[1] or "lusail", tonumber(process.args[2]) or 0, tonumber(process.args[3]) or 8
Fake.start({ cars = false })
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 90, "the app to start")
	local App, Store, Circuit, Stage = Fake.module("App"), Fake.module("Store"), Fake.module("Circuit"), Fake.module("Stage")
	local S = Store.S
	App.open("circuit")
	if S.circuit ~= id then
		Store.setCircuit(id)
	end
	Fake.until_(function()
		return type(S.a) == "table" and not S.busy and S.file.id == id
	end, 60, "the lap")
	Fake.until_(function()
		return Circuit.state == nil and Circuit.track
	end, 90, "the scene")
	local path = Circuit.track.path
	for _, cam in { "tv", "trackside" } do
		Store.set({ cam = cam })
		Store.seekT(from)
		Fake.wait(0.6)
		Store.set({ playing = true })
		local out, n, worst, fast = 0, 0, 0, 0
		while S.t < from + long and n < 5000 do
			Fake.wait(1 / 60)
			local v, size, c = Stage.view, Stage.camera.ViewportSize, Stage.camera
			local p = path:at(S.s, { x = 0, y = 0, z = 0, h = 0, pitch = 0, bank = 0 })
			local q = c.CFrame:PointToObjectSpace(Fake.env.Vector3.new(p.x, p.y + 0.5, p.z) / 0.28)
			local k = math.tan(math.rad(c.FieldOfView / 2))
			local x = size.X / 2 + q.X / -q.Z / k * size.Y / 2
			local off = math.abs(x - (v.x0 + v.x1) / 2) / ((v.x1 - v.x0) / 2)
			worst, n = math.max(worst, off), n + 1
			fast = math.max(fast, S.a.ch.v[Store.indexAt(S.a, S.t)] * 3.6)
			if off > 1 then
				out += 1
			end
		end
		Store.set({ playing = false })
		print(string.format("%s %s: %d frames up to %.0f km/h, car outside the picture in %.1f %%, furthest %.2f of the way to the edge", id, cam, n, fast, out / math.max(1, n) * 100, worst))
	end
end, debug.traceback)
print(ok, err)
Fake.stopped = true
process.exit(if ok then 0 else 1)
