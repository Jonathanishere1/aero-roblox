-- Opens the dialogs, the long lists, the garage's quiz and tour, and the drive menu, and fails on a warning or on words that run off.
-- Usage: lune run tests/ui/dialogs [WxH] [touch]. Each is also written to build/ui/dialog-<name>.html.
local process = require("@lune/process")
local Fake = require("./fake")
local w, h = 1440, 773
for _, a in process.args do
	local x, y = string.match(a, "^(%d+)x(%d+)$")
	if x then
		w, h = tonumber(x), tonumber(y)
	elseif a == "touch" then
		Fake.touch()
	end
end
Fake.setViewport(w, h)
Fake.start({ cars = false })
local sticks, n = {}, 0
local function look(name)
	Fake.wait(0.3)
	n += 1
	Fake.html(`build/ui/dialog-{name}.html`)
	for _, q in Fake.outside() do
		table.insert(sticks, `{name}: {q}`)
	end
end
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local App, Store, UI, Drive = Fake.module("App"), Fake.module("Store"), Fake.module("UI"), Fake.module("Drive")
	local S = Store.S
	local function shut()
		UI.closePopup()
		if UI.busy() then
			UI.veil:Destroy()
		end
	end
	Store.newFrom(Store.active(), "My first car")
	App.cars()
	look("cars")
	shut()
	App.help()
	look("controls")
	shut()
	App.sources()
	look("sources")
	shut()
	Fake.press("My first car")
	look("list-cars")
	shut()
	Fake.press(Fake.shared("data.Circuits").CIRCUIT[S.circuit].venue)
	look("list-circuits")
	shut()
	Store.set({ selected = "engine" })
	look("part")
	Store.set({ selected = false })
	local Garage = Fake.module("Labs.Garage")
	Garage.takeApart(true)
	Fake.wait(0.3)
	look("apart")
	Fake.press("Start the tour")
	look("tour")
	Fake.press("Stop the tour")
	Store.set({ selected = false })
	Fake.wait(0.2)
	Fake.press("Quiz me")
	look("quiz")
	App.open("circuit")
	Fake.until_(function()
		return not S.busy and S.a
	end, 40, "the lap")
	App.startDrive()
	Fake.until_(function()
		return Drive.ready
	end, 120, "the drive to be ready")
	look("drive")
end, debug.traceback)
local bad = if ok then Fake.warnings[1] or sticks[1] else err
for _, q in sticks do
	print("sticks out:", q)
end
print(if bad then `dialogs FAIL {bad}` else `dialogs {w}x{h} PASS, {n} screens`)
process.exit(if bad then 1 else 0)
