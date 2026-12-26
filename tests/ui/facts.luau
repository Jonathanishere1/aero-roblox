-- Prints the facts the app states about circuits, one line each, for checking against published sources.
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 90, "the app to start")
local Circuits = Fake.shared("data.Circuits")
for id, m in Circuits.CIRCUIT do
	local f = Circuits.load(id)
	print(table.concat({ id, m.venue or "?", m.gp or "?", `{m.km} km`, `file {string.format("%.0f", f.length)}`, `{m.laps} laps`, `turns {m.turns or "?"}/{#f.corners}`, m.dates or "-", `pole {m.pole or "-"} {m.poleBy or ""} {m.poleTeam or ""}{if m.wetQ then " wet" else ""}`, f.sectorSource, `{f.zoneSource}:{#f.zones}`, `comp {m.compounds and table.concat(m.compounds, ",") or "-"}` }, " | "))
end
Fake.stopped = true
process.exit(0)
