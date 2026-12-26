-- Presses the buttons that start long calculations and waits for them: a race, the strategy finder and a setup search.
-- Usage: lune run tests/ui/jobs [race|plan|search]
local process = require("@lune/process")
local Fake = require("./fake")
local what = process.args[1] or "race"
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 60, "the app to start")
local App, Store = Fake.module("App"), Fake.module("Store")
local S = Store.S
local t = os.clock()
if what == "search" then
	App.open("develop")
	Fake.wait(1)
	Fake.press("Start search")
	local D = Fake.module("Develop")
	Fake.wait(1)
	Fake.until_(function()
		return not S.devBusy
	end, 90, "the search")
	local r = D.run
	print(string.format("search %.1f s, error %s, %d cars tried, %d on the shortlist", os.clock() - t, tostring(S.devError), #r.cands, #r.top))
	Fake.html("build/ui/jobs-search.html")
else
	App.open("circuit")
	Fake.until_(function()
		return not S.busy and S.a
	end, 40, "the lap")
	App.tab("bottom", "Race distance")
	Fake.wait(0.5)
	Fake.press(if what == "race" then "Run race" else "Find strategies")
	Fake.wait(0.5)
	Fake.until_(function()
		return not S.race.busy
	end, 200, "the race")
	Fake.wait(0.5)
	print(string.format("%s %.1f s, error %s", what, os.clock() - t, tostring(S.race.error)))
	if what == "race" then
		print(string.format("race time %.1f s over %d laps", S.race.a.total, #S.race.a.laps))
	else
		print(#S.race.options, "strategies")
	end
	Fake.html(`build/ui/jobs-{what}.html`)
end
print("warnings", #Fake.warnings)
Fake.stopped = true
process.exit(0)
