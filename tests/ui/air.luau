-- Whether the stored air answers to ride height, speed and yaw. Usage: lune run tests/ui/air
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 60, "the app to start")
local App, Store, Flow, Tunnel = Fake.module("App"), Fake.module("Store"), Fake.module("Flow"), Fake.module("Tunnel")
App.open("aero")
local function settle()
	Fake.wait(0.8)
	Fake.until_(function()
		return Tunnel.settled()
	end, 60, "the air")
end
local function show(name)
	settle()
	local r = Tunnel.point(Store.active()).r
	local u, _, w, p = Flow.sample(2, 0.3, 0.06)
	local u2, _, w2 = Flow.sample(4.2, 0, 0.3)
	local u3 = Flow.sample(-0.6, 0.5, 0.2)
	print(string.format("%-26s floor load %.2f  under the car u %.2f Cp %.2f  behind the diffuser u %.2f up %.2f  front wing u %.2f  exact %s", name, r.comp.floor.l + r.comp.diffuser.l, u, p, u2, w2, u3, tostring(Flow.exact)))
end
show("settled, 250 km/h")
Tunnel.put({ hF = 0.016, hR = 0.02 })
show("rear at 20 mm")
Tunnel.put({ hF = 0.04, hR = 0.07 })
show("high, 40 and 70 mm")
Tunnel.put({ hF = false, hR = false, speed = 340 })
show("settled, 340 km/h")
Tunnel.put({ speed = 250, yaw = 8 })
show("yaw 8 degrees")
Fake.stopped = true
process.exit(0)
