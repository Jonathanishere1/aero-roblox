-- The menus in the garage and wind tunnel toolbars do what they say. Usage: lune run tests/ui/menus
local process = require("@lune/process")
local Fake = require("./fake")
Fake.setViewport(1360, 760)
Fake.start({ cars = true })
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local App, Store, Stage = Fake.module("App"), Fake.module("Store"), Fake.module("Stage")
	local S = Store.S
	local look, n = Stage.look, 0
	Stage.look = function(...)
		n += 1
		return look(...)
	end
	App.open("garage")
	Fake.wait(1)
	n = 0
	for i = 1, 2 do -- the same view twice: it has to come back after the camera was moved by hand
		Fake.press("View")
		Fake.press("Rear")
		assert(n == i, "the garage view did not move the camera")
	end
	assert(#Fake.find("View") == 1, "the menu lost its name")
	Fake.press("Wings: Corner mode")
	Fake.press("Straight mode")
	assert(S.active == 1, "the wings did not open")
	Fake.press("Wings: Straight mode")
	Fake.press("Opening and closing")
	assert(S.autoActive == true, "the wings do not cycle")
	Fake.press("X-ray")
	assert(S.xray == true, "X-ray did not switch on")
	App.open("aero")
	Fake.wait(1.5)
	Fake.press("Show: Velocity")
	Fake.press("Wake")
	Fake.wait(0.3)
	assert(S.tun.flow == "wake", "the wind tunnel did not change")
	n = 0
	Fake.press("View")
	Fake.press("Top")
	assert(n == 1, "the tunnel view did not move the camera")
end, debug.traceback)
print(if ok then "menus PASS" else `menus FAIL {err}`)
process.exit(if ok then 0 else 1)
