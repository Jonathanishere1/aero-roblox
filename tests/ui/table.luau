-- How far a ride height table is from the full aero model, and what it costs. Usage: lune run tests/ui/table
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 60, "the app to start")
local Aero, Config = Fake.shared("engine.Aero"), Fake.shared("data.Config")
local GRIDS = {
	original = { { 3, 9, 15, 22, 31, 43, 60 }, { 10, 24, 38, 54, 74, 100 } },
	d = { { 3, 9, 15, 22, 34, 60 }, { 10, 17, 19, 21, 23, 25, 28, 31, 35, 54, 100 } },
	e = { { 3, 11, 20, 32, 60 }, { 10, 17, 19, 21, 23, 25, 28, 31, 35, 44, 60, 100 } },
	f = { { 3, 9, 14, 20, 30, 60 }, { 10, 16, 18, 20, 22, 24, 26, 28, 31, 35, 45, 60, 100 } },
	g = { { 3, 9, 14, 20, 30, 43, 60 }, { 10, 14, 17, 19, 21, 23, 25, 27, 29, 32, 38, 54, 74, 100 } },
}
local function build(m, g)
	local o = { hF = {}, hR = {}, lF = { {}, {} }, lR = { {}, {} }, d = { {}, {} } }
	for i, v in g[1] do o.hF[i] = v / 1000 end
	for i, v in g[2] do o.hR[i] = v / 1000 end
	for q = 1, 2 do
		for _, f in o.hF do
			for _, r in o.hR do
				local e = Aero.evalAero(m, { hF = f, hR = r, mode = q - 1 })
				table.insert(o.lF[q], e.lF) table.insert(o.lR[q], e.lR) table.insert(o.d[q], e.d)
			end
		end
	end
	return o
end
for _, t in { "ferrari", "redbull" } do
	local m = Aero.buildAero(Config.teamConfig(t, t, t))
	local pts = {}
	for f = 13, 34, 1.5 do for r = 18, 62, 2 do
		if r > f + 2 and r < f * 2.6 then
			for q = 0, 1 do table.insert(pts, { f / 1000, r / 1000, q, Aero.evalAero(m, { hF = f / 1000, hR = r / 1000, mode = q }) }) end
		end
	end end
	if t == "ferrari" then
		-- the shape of the cliff
		for _, f in { 16, 20 } do local s = `front {f}: ` for r = 18, 44, 2 do s ..= string.format("%d:%.2f/%.2f ", r, Aero.evalAero(m, { hF = f / 1000, hR = r / 1000, mode = 0 }).l, Aero.evalAero(m, { hF = f / 1000, hR = r / 1000, mode = 0 }).floor.stall) end print(s) end
	end
	for name, g in GRIDS do
		local t0 = os.clock()
		local map = build(m, g)
		local dt = os.clock() - t0
		local o, sum, worst, over, bal = {}, 0, 0, 0, 0
		for _, p in pts do
			Aero.readMap(map, p[1], p[2], p[3], o)
			local e = ((o.lF + o.lR) / p[4].l - 1) * 100
			sum += e * e worst = math.max(worst, math.abs(e)) if math.abs(e) > 2 then over += 1 end
			bal = math.max(bal, math.abs(o.lF / (o.lF + o.lR) - p[4].balance) * 100)
		end
		print(string.format("%s %-9s %3d solves %.1f ms  rms %.2f %%  worst %.1f %%  over 2 %%: %d of %d  balance worst %.1f", t, name, #g[1] * #g[2] * 2, dt * 1000, math.sqrt(sum / #pts), worst, over, #pts, bal))
	end
end
Fake.stopped = true
process.exit(0)
