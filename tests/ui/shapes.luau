-- Shows one car in several specifications and reports how far the bodywork moves. Usage: lune run tests/ui/shapes <specification>
local process = require("@lune/process")
local Fake = require("./fake")
local want = process.args[1] or "street"
Fake.start({})
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local Store, Rig, Assets, Car = Fake.module("Store"), Fake.module("Rig"), Fake.module("Assets"), Fake.module("Car")
	Store.newFrom(Store.active(), "Shapes")
	for _, cat in { "nose", "front_wing", "rear_wing", "sidepods", "engine_cover", "floor", "diffuser" } do
		Store.setPart(cat, "ferrari", want)
	end
	local t0 = os.clock()
	Fake.wait(0.6)
	Fake.until_(function()
		return not Rig.isLoading()
	end, 60, "the car")
	print(string.format("%s in %.1f s", want, os.clock() - t0))
	local c = Store.active()
	for _, cat in { "nose", "front_wing", "rear_wing", "sidepods", "engine_cover", "floor", "diffuser" } do
		local name = Car.fileFor(c, cat)
		local far, moved, shared = 0, 0, 0
		if string.find(name, "@") then
			local a, b = Assets.meshes((string.gsub(name, "@.*", ""))), Assets.meshes(name)
			for i, e in a do
				if e == b[i] then
					shared += 1
				else
					moved += 1
					for j = 1, e.n do
						far = math.max(far, math.sqrt((e.x[j] - b[i].x[j]) ^ 2 + (e.y[j] - b[i].y[j]) ^ 2 + (e.z[j] - b[i].z[j]) ^ 2))
					end
				end
			end
		end
		print(string.format("  %-60s %2d meshes change, %2d shared, up to %.0f mm", name, moved, shared, far * 1000))
	end
	print(Fake.scene(`build/ui/shape-{want}`))
end, function(e)
	return `{e}\n{debug.traceback()}`
end)
print(ok, err, #Fake.warnings, "warnings")
Fake.stopped = true
process.exit(0)
