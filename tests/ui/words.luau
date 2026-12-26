-- The engine's sentences as the game shows them. Usage: lune run tests/ui/words
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
local ok, err = xpcall(function()
	Fake.until_(function()
		return Fake.ready
	end, 60, "the app to start")
	local UI = Fake.module("UI")
	for said, want in
		{
			["Apex speed is -0.7 km/h (209 against 209)."] = "0.7 km/h slower at the apex.",
			["Apex speed is +1.7 km/h (286 against 284)."] = "1.7 km/h faster at the apex (286 against 284).",
			["The car makes 4.3% less downforce at the same speed."] = "The car makes 4.3 % less downforce at the same speed.",
			["Front tyres run 6 C hotter."] = "Front tyres run 6 °C hotter.",
			["Small speed differences along the section add up to -12 ms."] = "Small speed differences along the section add up to \u{2212}12 ms.",
			["Braking starts 5 m later."] = "Braking starts 5 m later.",
		}
	do
		assert(UI.why(said) == want, `"{said}" is shown as "{UI.why(said)}"`)
	end
	for v, want in { [-0.001] = "0.0", [-2.25] = "\u{2212}2.2", [12053] = "12,053.0", [1497] = "1497.0" } do
		assert(UI.num(v, 1) == want, `{v} is shown as {UI.num(v, 1)}`)
	end
end, debug.traceback)
print(if ok then "words PASS" else `words FAIL {err}`)
process.exit(if ok then 0 else 1)
