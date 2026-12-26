-- Cars stored in an earlier visit come back whole, and a renamed car can always be stored. Usage: lune run tests/ui/saved
local process = require("@lune/process")
local serde = require("@lune/serde")
local Fake = require("./fake")
local own = { id = "mine1", name = string.rep("é", 60), notes = "", parts = {}, setup = { rwAngle = 4 } }
for _, c in
	{
		"nose",
		"front_wing",
		"front_suspension",
		"sidepods",
		"engine_cover",
		"floor",
		"diffuser",
		"rear_wing",
		"rear_suspension",
		"power_unit",
		"wheels",
	}
do
	own.parts[c] = { team = "ferrari", variant = "standard" }
end
own.parts.rear_wing = { team = "williams", variant = "low_drag" }
Fake.start({
	cars = true,
	saves = {
		cars = serde.encode("json", {
			cars = { own, { id = "mine2", name = "Broken", parts = { rear_wing = { team = "nobody" } }, setup = {} } },
			active = "mine1",
			compare = "mine2",
			circuit = "monza",
		}),
	},
})
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	Fake.wait(1)
	local Store = Fake.module("Store")
	local S = Store.S
	assert(#S.configs == 2, `{#S.configs} cars instead of the baseline and the good one`)
	local c = Store.active()
	assert(c.id == "mine1" and c.name == own.name, "the saved car is not the chosen one, or lost its name")
	assert(c.parts.rear_wing.team == "williams" and c.parts.rear_wing.variant == "low_drag", "the saved car lost its rear wing")
	assert(c.setup.rwAngle == 4, "the saved car lost its setup")
	assert(S.circuit == "monza", "the saved circuit did not come back")
	-- a long name of characters that take two bytes each is cut between two of them, and undo keeps it
	Store.setPart("front_wing", "mclaren")
	Store.rename("mine1", "a" .. string.rep("ü", 70))
	local name = Store.active().name
	assert(utf8.len(name) == 60, `the name has {utf8.len(name)} characters`)
	Store.undoLast()
	assert(Store.active().name == name, "undo took the new name away")
	assert(Store.active().parts.front_wing.team ~= "mclaren", "undo did nothing")
	Fake.wait(4)
	local disk = serde.decode("json", Fake.saves.cars)
	assert(disk.active == "mine1" and #disk.cars == 1, `{#disk.cars} cars were stored`)
	assert(disk.cars[1].name == name, "the new name was not stored")
end, debug.traceback)
print(if ok then "saved PASS" else `saved FAIL {err}`)
process.exit(if ok then 0 else 1)
