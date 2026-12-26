-- Opens the app in the stand-in, walks through labs and tabs, and writes pictures.
-- Usage: lune run tests/ui/smoke [cars] [scene] [team=mclaren] [lab[:main tab][:bottom tab] …]   e.g. circuit "circuit:G-force map:Corners"
local process = require("@lune/process")
local fs = require("@lune/fs")
local Fake = require("./fake")
local cars, compare, scene, walks = false, false, false, {}
local wide = ""
local team -- the whole car from one team, or "mix" for a part from each
local apart = false
for _, a in process.args do
	if a == "cars" then
		cars = true
	elseif string.find(a, "^team=") then
		team = string.sub(a, 6)
	elseif a == "scene" then
		scene = true -- also write the 3D view of each stop
	elseif a == "wide" then
		Fake.setViewport(1920, 1040) -- a full screen instead of a small window
		wide = "-wide"
	elseif a == "small" then
		Fake.setViewport(800, 541) -- the game window inside Studio with its side panels open
		wide = "-small"
	elseif a == "ultra" then
		Fake.setViewport(2560, 1080) -- a very wide screen
		wide = "-ultra"
	elseif string.find(a, "^%d+x%d+$") then
		local x, y = string.match(a, "(%d+)x(%d+)")
		Fake.setViewport(tonumber(x), tonumber(y))
		wide = "-" .. a
	elseif a == "noactors" then
		Fake.noActors = true -- worker threads do not start
	elseif a == "apart" then
		apart = true -- the garage shows the car in pieces
	elseif a == "compare" then
		compare = true -- a second car, so that differences show
	else
		table.insert(walks, a)
	end
end
if #walks == 0 then
	walks = { "garage" }
end
local out = "build/ui"
if not fs.isDir(out) then
	fs.writeDir(out)
end
local t0 = os.clock()
-- "saved" starts with cars that were stored on the server in an earlier visit, one of them damaged
local saves
if table.find(walks, "saved") then
	table.remove(walks, table.find(walks, "saved") :: number)
	local serde = require("@lune/serde")
	saves = {
		cars = serde.encode("json", {
			cars = {
				{ id = "mine1", name = "Monza car", parts = { rear_wing = { team = "williams", variant = "low_drag" } }, setup = { rwAngle = 4 } },
				{ id = "mine2", name = "Broken", parts = { rear_wing = { team = "nobody", variant = "?" }, front_wing = 7 }, setup = { rwAngle = "x", fwFlap = 1e9 } },
			},
			active = "mine1",
			compare = "mine2",
			circuit = "monza",
		}),
	}
end
Fake.start({ cars = cars, saves = saves })
local ok, err = pcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	Fake.wait(0.4)
	print(string.format("ready after %.1f s", os.clock() - t0))
	local App, Store = Fake.module("App"), Fake.module("Store")
	local Circuit = Fake.module("Circuit")
	if compare then
		Store.newFrom(Store.active(), "Test car")
		Store.setPart("engine_cover", "mclaren")
		Store.setPart("front_wing", "mclaren")
	end
	if team then
		local ids = { "mercedes", "mclaren", "redbull", "aston", "alpine", "williams", "haas", "racingbulls", "audi", "cadillac" }
		Store.newFrom(Store.active(), "Team car")
		local k = 0
		for cat in Store.active().parts do
			k += 1
			Store.setPart(cat, if team == "mix" then ids[k % #ids + 1] else team)
		end
	end
	for _, w: any in walks do
		local view -- a view of the tunnel, after an @
		w = string.gsub(w, "@(%w+)", function(v)
			view = v
			return ""
		end)
		local bits = string.split(w, ":")
		local t1 = os.clock()
		App.open(bits[1])
		Fake.until_(function()
			return not Store.S.busy and (Store.S.a or bits[1] == "garage")
		end, 40, "the lap")
		for i, side in { "main", "bottom", "right", "left" } do
			if bits[i + 1] and bits[i + 1] ~= "" then
				local found = false
				for _, t in App.current[side] or {} do
					found = found or t.title == bits[i + 1]
				end
				if not found then
					error(`no {side} tab called {bits[i + 1]}`)
				end
				App.tab(side, bits[i + 1])
			end
		end
		Fake.wait(0.5)
		Fake.until_(function()
			return Circuit.state == nil
		end, 200, "the 3D scene")
		if apart and bits[1] == "garage" then
			Fake.press("Take apart")
			Fake.wait(3)
		end
		Fake.wait(0.5)
		local name = string.lower((string.gsub(w, "[^%w]+", "-")))
		if cars then
			Fake.until_(function()
				return not Fake.module("Rig").isLoading()
			end, 40, "the car")
			Fake.wait(0.6)
		end
		if team then
			name ..= "-" .. team
		end
		name ..= wide
		if string.find(w, "^library") then
			Fake.until_(function()
				return not Fake.module("Rig").isLoading()
			end, 30, "the part")
			Fake.wait(1.2)
		end
		if string.find(w, "Strategies") then
			Fake.until_(function()
				return Store.S.stratDone >= 5
			end, 60, "the strategies")
			Fake.wait(0.5)
		elseif string.find(w, "Power and") or string.find(w, "Acceler") or string.find(w, "Thermal") then
			Fake.wait(1)
		end
		if string.find(w, "^dynamics") then
			if view then
				local n = table.clone(Store.S.dyn)
				n.scenario = view
				n.param = Fake.shared("engine.Dynamics").SCENARIOS[view].def
				Store.set({ dyn = n })
				name ..= "-" .. view
			end
			Fake.until_(function()
				local a = Store.S.dynA
				return a and a.scenario == Store.S.dyn.scenario
			end, 30, "the manoeuvre")
			local a = Store.S.dynA
			Store.set({ dynT = a.ch.t[#a.ch.t] * (if view == "kerb" then 0.3 else 0.62) })
			Fake.wait(2)
		end
		if string.find(w, "Race distance") and view then
			local at = os.clock()
			Fake.press(if view == "plan" then "Find strategies" else "Run race")
			name ..= "-" .. view
			Fake.wait(0.3)
			Fake.until_(function()
				return not Store.S.race.busy
			end, 60, "the race")
			print(string.format("  %s took %.1f s, error %s", view, os.clock() - at, tostring(Store.S.race.error)))
			Fake.wait(1)
		end
		if string.find(w, "^develop") and view then
			local D = Fake.module("Develop")
			Fake.module("Sim").slice = 0.25 -- the stand-in draws slowly, so more is calculated between two frames
			local at = os.clock()
			if view == "diagnose" then
				D.diagnose()
			elseif view == "circuits" then
				D.everywhere()
			elseif view == "mc" then
				D.monteCarlo(100, 2026)
			else
				D.search({ method = view, budget = if view == "grid" then 170 else 200 })
			end
			name ..= "-" .. view
			Fake.wait(0.1)
			Fake.until_(function()
				return Store.S.devBusy == false
			end, 90, "the calculation")
			print(string.format("  %s took %.1f s, workers %s, error %s", view, os.clock() - at, Fake.module("Crew").state, tostring(Store.S.devError)))
			if D.run.sel then
				Fake.until_(function()
					return D.run.ablation ~= nil
				end, 30, "the explanation")
			end
			Fake.wait(2)
		end
		if string.find(w, "^aero") then
			local T = Fake.module("Tunnel")
			local at = os.clock()
			if view then
				T.setFlow(view)
				name ..= "-" .. view
				Fake.wait(0.2)
			end
			Fake.until_(function()
				return T.settled()
			end, 120, "the air")
			print(string.format("  air after %.1f s %s", os.clock() - at, tostring(T.problem or "")))
			Fake.wait(0.6)
		end
		Fake.html(`{out}/{name}.html`)
		if scene then
			print("  scene", Fake.scene(`{out}/{name}-3d`))
		end
		print(string.format("%s in %.1f s -> %s", w, os.clock() - t1, name))
	end
end)
print(ok, err, string.format("%.1f s", os.clock() - t0), #Fake.warnings, "warnings")
Fake.stopped = true
process.exit(if ok and #Fake.warnings == 0 then 0 else 1)
