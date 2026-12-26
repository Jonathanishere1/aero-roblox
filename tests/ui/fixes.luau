-- Faults that were found and mended on 25 December 2026 stay mended.
-- Usage: lune run tests/ui/fixes garage | tunnel | water | race
local process = require("@lune/process")
local ltask = require("@lune/task")
local Fake = require("./fake")
local what = process.args[1] or "garage"
Fake.setViewport(1360, 760)
Fake.start({ cars = what == "garage" or what == "tunnel" })
local warned = 0
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local App, Store, Rig = Fake.module("App"), Fake.module("Store"), Fake.module("Rig")
	local S = Store.S
	local function car()
		Fake.wait(0.2)
		Fake.until_(function()
			return not Rig.isLoading()
		end, 40, "the car")
		Fake.wait(0.3)
	end
	local function lab(id)
		App.open(id)
		assert(App.current.id == id and S.lab == id, `{id} did not open`)
	end
	local function shown(id)
		for _, it in Rig.car().items do
			if it.id == id then
				return it.part.Parent ~= nil and it.part.Transparency < 1
			end
		end
		error(`no part {id}`)
	end
	if what == "garage" then
		local PART = Fake.shared("data.Parts").PART
		car()
		-- the quiz does not name what is under the pointer
		Fake.press("Take apart")
		Fake.wait(0.3)
		Fake.press("Quiz me")
		local id
		for q in PART do
			if q ~= S.selected and #Fake.find(PART[q].label) <= 1 then
				id = q
				break
			end
		end
		local n = #Fake.find(PART[id].label)
		Store.set({ hover = id })
		Fake.wait(0.2)
		assert(#Fake.find(PART[id].label) == n, `the quiz shows "{PART[id].label}" under the pointer`)
		Store.set({ hover = false })
		-- side by side by key does what the button does
		Fake.key("K")
		assert(S.compare == true and S.explode == 0 and S.selected == false, "K did not put the car together again")
		Fake.key("K")
		assert(S.compare == false, "K did not take the other car away")
		-- the floor comes back when the view from below ends
		Fake.press("Underfloor")
		assert(Fake.module("Stage").room.root.Parent == nil, "the floor hides the car from below")
		Fake.press("Take apart")
		Fake.wait(0.2)
		assert(S.underfloor == false and Fake.module("Stage").room.root.Parent ~= nil, "the floor did not come back")
		-- the parts inside are there after a visit to another lab, and the chosen part is outlined in the garage only
		Fake.wait(1.5)
		assert(shown("engine"), "the engine is not on show when the car is taken apart")
		Store.set({ selected = "engine" })
		lab("power")
		car()
		assert(Rig.car().mark == nil, "the chosen part keeps its outline in the power unit lab")
		lab("garage")
		for _, it in Rig.car().items do
			if it.id == "engine" then
				it.part.Parent = nil
			end
		end
		Fake.wait(0.05)
		car()
		assert(shown("engine"), "the engine is missing when the garage is opened again")
		-- clearing the part while it is shown on the car takes the car apart again, as its button says
		Store.set({ selected = false })
		Fake.module("Labs.Garage").takeApart(true)
		Store.set({ selected = "engine" })
		Fake.wait(0.2)
		Fake.press("See it on the car")
		assert(Rig.locate == true, "the part is not shown on the car")
		Fake.key("Backspace")
		assert(Rig.locate == false and S.selected == false, "Backspace leaves the car half taken apart")
		-- going back to the usual view brings the floor back
		Store.set({ underfloor = true })
		Fake.module("Labs.Garage").takeApart(false)
		assert(S.underfloor == false, "the floor is gone in the usual view")
		Fake.key("K")
		Store.set({ underfloor = true })
		Fake.key("K")
		assert(S.underfloor == false, "the floor is gone after comparing side by side")
		-- keys do nothing behind a dialog
		App.cars()
		Fake.key("Two")
		assert(S.lab == "garage", "a key worked behind a dialog")
		Fake.module("UI").veil:Destroy()
		-- leaving the drive goes back to where the player came from
		Fake.press("Drive")
		Fake.wait(0.5)
		assert(App.driving == true, "driving did not start")
		Fake.press("Leave")
		Fake.wait(0.5)
		assert(S.lab == "garage" and App.current.id == "garage", `leaving the drive opened {S.lab}`)
	elseif what == "tunnel" then
		lab("aero")
		car()
		local Tunnel = Fake.module("Tunnel")
		-- space stops the air, not the lap
		local running, playing = S.tun.running, S.playing
		Fake.key("Space")
		assert(S.tun.running ~= running and S.playing == playing, "space did not pause the air alone")
		Fake.key("Space")
		-- coloured bodywork, then another part, then another lab
		Tunnel.put({ surface = true })
		local painted = false
		Fake.until_(function()
			for _, it in Rig.car().items do
				painted = painted or it.plain ~= nil
			end
			return painted
		end, 60, "the coloured bodywork")
		Store.setPart("rear_wing", "mclaren")
		Store.setPart("front_wing", "mclaren")
		car()
		Tunnel.put({ surface = false })
		Fake.wait(1)
		Tunnel.put({ surface = true })
		Fake.wait(1)
		Store.setPart("rear_wing", "williams")
		Fake.wait(0.6)
		lab("garage")
		lab("dynamics")
	elseif what == "water" then
		local Circuit = Fake.module("Circuit")
		local terrain = Fake.game.Workspace.Terrain
		local function pools()
			local n = 0
			for _, c in terrain:GetChildren() do
				n += if c:IsA("BasePart") then 1 else 0
			end
			return n
		end
		local function built(id)
			Fake.until_(function()
				return Circuit.track and Circuit.track.file.id == id and Circuit.state == nil
			end, 120, id)
			Fake.wait(1)
		end
		Store.setCircuit("montreal")
		lab("circuit")
		built("montreal")
		local n = pools()
		assert(n > 0, "Montréal has no water")
		lab("library")
		assert(pools() == 0, "the water stays behind")
		lab("circuit")
		Fake.wait(2)
		assert(pools() == n, `{pools()} of {n} pieces of water came back`)
		-- a circuit that is given up half way leaves nothing
		Store.setCircuit("yas-marina")
		Fake.wait(4)
		Store.setCircuit("silverstone")
		built("silverstone")
		assert(pools() == 0, "water of the circuit before")
	else
		lab("circuit")
		local function lapOf()
			Fake.until_(function()
				return not S.busy and S.a
			end, 40, "the lap")
			return S.a
		end
		local soft = lapOf()
		-- a change that is taken back at once does not leave the other lap on show
		Store.set({ compound = "hard" })
		Fake.wait(0.25)
		Store.set({ compound = "soft" })
		Fake.wait(1.5)
		assert(math.abs(lapOf().time - soft.time) < 1e-9, "the lap of the tyres before is on show")
		-- stops stand in order, each on a lap of its own
		local Race = Fake.module("RaceSim")
		Race.setPlan({ laps = 10, stops = { { lap = 9, compound = "hard" }, { lap = 9, compound = "soft" }, { lap = 3, compound = "medium" } } })
		local l = {}
		for i, q in S.race.plan.stops do
			l[i] = q.lap
		end
		assert(table.concat(l, ",") == "3,8,9", `the stops are on laps {table.concat(l, ",")}`)
		Race.setPlan({ weather = Race.rain(4, 10) })
		assert(S.race.plan.weather[4].lap == 8, "the shower does not fit the race")
		-- water on the road now has no say in a race whose rain is planned
		local seen
		local Sim = Fake.module("Sim")
		local race = Sim.race
		Sim.race = function(_, _, cond)
			seen = cond.wetness
			error("stopped", 0)
		end
		local c = table.clone(S.cond)
		c.wetness = 0.65
		Store.set({ cond = c })
		Race.run()
		assert(seen == 0, "the race started with the water of the lap before it")
		Sim.race = race
		c = table.clone(c)
		c.wetness = 0
		Store.set({ cond = c })
		-- a new comparison car is named in the panel at once
		Store.newFrom(Store.active(), "Other car")
		local other = S.activeId
		Store.set({ activeId = "ferrari-sf26-baseline" })
		Store.set({ activeId = Store.find("none").id, compareId = other })
		Fake.wait(0.3)
		assert(#Fake.find("Against: Other car") >= 1, "the comparison car has its old name")
		-- a lap from a race does not lend its tyres and its name to a driven one
		Store.set({ lapNote = "Race lap 20 of 58", tyre = { age = 20 } })
		Store.showLap({
			id = "x",
			circuit = S.circuit,
			carId = S.activeId,
			carName = "x",
			number = 1,
			lap = lapOf(),
			opts = { compound = "soft", cond = S.cond, fuel = 5, mode = "qualifying" },
		})
		assert(S.lapNote == false and S.tyre == false, "the race lap stays over the driven one")
		Store.showLap(false)
		lapOf()
		-- the search works without accents and says when there is nothing
		local box
		for _, o in Fake.playerGui:GetDescendants() do
			if o:IsA("TextBox") and o.PlaceholderText == "Find a circuit" then
				box = o
			end
		end
		box.Text = "sao paulo"
		Fake.wait(0.2)
		assert(#Fake.find("São Paulo") == 1 and #Fake.find("Archive") == 0, "São Paulo was not found")
		box.Text = "nowhere"
		Fake.wait(0.2)
		assert(#Fake.find("No circuit has this name.") == 1, "nothing is said about an empty list")
		box.Text = ""
		-- a corner has one speed, in the circuit lab as in Telemetry
		local Config = Fake.shared("data.Config")
		Store.newFrom(Config.teamConfig("mclaren", "Another"), "Another")
		Store.set({ compareId = Config.BASELINE_ID })
		Fake.wait(0.6)
		lapOf()
		Fake.press("Corners")
		Fake.wait(0.3)
		local same = 0
		for _, q in S.corners do
			for _, t in Fake.find(`{q.n}{if q.name then ` {q.name}` else ""}`, "TextLabel") do
				local cells = t.Parent:GetChildren()
				if #cells >= 9 and cells[1] == t then
					local said = string.format("%.0f", q.vA)
					assert(cells[5].Text == said, `turn {q.n}: {cells[5].Text} km/h in the circuit lab, {said} in Telemetry`)
					same += 1
				end
			end
		end
		assert(same > 6, `only {same} corners were compared`)
		-- the wet tyres do not go along to a dry circuit
		Store.set({ compound = "wet" })
		Store.setCircuit("monza")
		assert(S.compound == "soft", "wet tyres on a dry circuit")
		-- a lab that is asked for while another opens is not forgotten
		local enter = App.labs.power.enter
		App.labs.power.enter = function()
			Fake.wait(0.3)
			return enter()
		end
		ltask.spawn(App.open, "power")
		Fake.wait(0.1)
		App.open("library")
		Fake.until_(function()
			return App.current and App.current.id == "library" and S.lab == "library"
		end, 10, "the lab that was asked for last")
	end
end, debug.traceback)
warned = Fake.warnings and #Fake.warnings or 0
print(if ok then `fixes {what} PASS, {warned} warnings` else `fixes {what} FAIL {err}`)
process.exit(if ok then 0 else 1)
