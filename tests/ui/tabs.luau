-- Opens every tab of every lab once and fails on any warning. Usage: lune run tests/ui/tabs [WxH] [touch] [compare] [draw] [lab …]
-- With "draw" each tab is also written to build/ui/tab-<lab>-<number>.html, to look at in a browser.
local process = require("@lune/process")
local Fake = require("./fake")
local compare, draw, labs, size = false, false, {}, "1360x760"
for _, a in process.args do
	if string.find(a, "^%d+x%d+$") then
		size = a
	elseif a == "compare" then
		compare = true
	elseif a == "draw" then
		draw = true
	elseif a == "touch" then
		Fake.touch()
	else
		table.insert(labs, a)
	end
end
local w, h = string.match(size, "(%d+)x(%d+)")
Fake.setViewport(tonumber(w), tonumber(h))
Fake.start({ cars = false })
local n = 0
local seen, sticks = {}, {}
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local App, Store = Fake.module("App"), Fake.module("Store")
	local S = Store.S
	if compare then
		Store.newFrom(Store.active(), "A & <B> car")
		Store.setPart("front_wing", "mclaren")
	end
	if #labs == 0 then
		labs = { "garage", "library", "aero", "power", "dynamics", "circuit", "telemetry", "develop" }
	end
	for _, id in labs do
		App.open(id)
		Fake.until_(function()
			return not S.busy and S.a
		end, 40, "the lap")
		for _, side in { "left", "right", "bottom", "main" } do
			for _, t in App.current[side] or {} do
				if t.three and side == "main" and id ~= "garage" and t.title == "Replay" then
					continue -- builds a whole circuit; smoke and replay do that
				end
				App.tab(side, t.title)
				Fake.wait(0.35)
				n += 1
				if draw then
					Fake.html(string.format("build/ui/tab-%s-%s-%s.html", id, side, (string.gsub(string.lower(t.title), "%W+", "-"))))
				end
				for _, q in Fake.outside() do
					if not seen[q] then
						seen[q] = true
						table.insert(sticks, `{id}, {t.title}: {q}`)
					end
				end
			end
		end
	end
	App.help()
	Fake.wait(0.1)
end, debug.traceback)
local bad = if ok then nil else err
for _, q in Fake.warnings do
	bad = bad or q
end
for _, q in sticks do
	print("sticks out:", q)
end
bad = bad or sticks[1]
print(if bad then `tabs {table.concat(process.args, " ")} FAIL {#Fake.warnings} warnings {bad}` else `tabs {table.concat(process.args, " ")} PASS, {n} tabs`)
process.exit(if bad then 1 else 0)
