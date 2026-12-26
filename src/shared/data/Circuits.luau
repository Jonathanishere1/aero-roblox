--!nocheck
-- The 2026 calendar, circuit traits and the loader for circuit files. Counterpart of aero/src/data/circuits.ts.
local Calendar = require(script.Parent.Calendar)
local JS = require(script.Parent.Parent.engine.JS)

local Circuits = {}
Circuits.CIRCUITS = Calendar.events
Circuits.CIRCUIT = {}
Circuits.SEASON = {}
Circuits.ARCHIVE = {}
for _, c in Calendar.events do
	Circuits.CIRCUIT[c.id] = c
	table.insert(if c.archived then Circuits.ARCHIVE else Circuits.SEASON, c)
end

function Circuits.traitsOf(id: string)
	return JS.merge(Calendar.traits._default, Calendar.traits[id])
end

local mem = {}
--- Reads a circuit file. The last two are kept, since a race weekend moves between few circuits.
function Circuits.load(id: string)
	for i, e in mem do
		if e.id == id then
			table.insert(mem, table.remove(mem, i))
			return e
		end
	end
	local source = script.Parent.Parent.circuits:FindFirstChild(id)
	if not source then
		error(`Circuit file {id} is missing`, 0)
	end
	local file = game:GetService("HttpService"):JSONDecode(require(source))
	table.insert(mem, file)
	if #mem > 2 then
		table.remove(mem, 1)
	end
	return file
end

--- Session weather to start from: the 2026 event maximum where recorded, standard atmosphere at the circuit's altitude.
function Circuits.defaultWeather(id: string, zMin: number?)
	local c = Circuits.CIRCUIT[id]
	return {
		trackTemp = c and c.trackMax or 38,
		airTemp = c and c.airMax or 25,
		pressure = math.floor(1013.25 * (1 - 2.25577e-5 * (zMin or 0)) ^ 5.2559 + 0.5),
		humidity = 50,
		wind = 0,
		windDir = 0,
		wetness = 0,
		evolution = 1,
	}
end

return Circuits
