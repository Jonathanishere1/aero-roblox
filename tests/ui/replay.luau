-- Opens the replay in the stand-in with the real cars, steps through the cameras, and writes the scene and camera strings.
-- Usage: lune run tests/ui/replay <circuit> <time in s> [wet]
local process = require("@lune/process")
local Fake = require("./fake")
local id, at, wet = process.args[1] or "albert-park", tonumber(process.args[2]) or 12, tonumber(process.args[3])
Fake.start({ cars = true })
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 90, "the app to start")
	local App, Store, Circuit, Stage = Fake.module("App"), Fake.module("Store"), Fake.module("Circuit"), Fake.module("Stage")
	local S = Store.S
	Store.newFrom(Store.active(), "Test car")
	Store.setPart("engine_cover", "mclaren")
	Store.setPart("front_wing", "mclaren")
	if S.circuit ~= id then
		Store.setCircuit(id)
	end
	if wet then
		local c = table.clone(S.cond)
		c.wetness = wet
		Store.set({ cond = c, compound = "intermediate" })
	end
	App.open("circuit")
	Fake.until_(function()
		return S.a and S.b ~= S.a and not S.busy and S.file.id == id
	end, 60, "the lap")
	Fake.wait(0.3)
	Fake.until_(function()
		return Circuit.state == nil and Circuit.track
	end, 90, "the scene")
	Store.seekT(at)
	Fake.wait(1)
	for _, cam in { "chase", "cockpit", "onboard", "tv", "trackside", "overhead", "free", "map" } do
		Store.set({ cam = cam })
		Fake.wait(0.5)
		local c = Stage.camera
		local q = {}
		for _, v in { c.CFrame:GetComponents() } do
			table.insert(q, string.format("%.4f", v))
		end
		print(string.format("%s cf=%s&fov=%.2f", cam, table.concat(q, ","), c.FieldOfView))
	end
	Store.set({ cam = "chase" })
	Fake.wait(0.3)
	print("s", S.s, "t", S.t, "speed", S.a.ch.v[Store.indexAt(S.a, S.t)] * 3.6)
	print(Fake.scene("build/ui/replay"))
end, function(e)
	return `{e}\n{debug.traceback()}`
end)
print(ok, err)
for _, w in Fake.warnings do
	print("note:", w)
end
Fake.stopped = true
process.exit(0)
