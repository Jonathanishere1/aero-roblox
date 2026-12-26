--!strict
-- Where the sun stands over a circuit. Calculated from the race date in the calendar, the usual start time and the place on the map;
-- accurate to about a tenth of a degree, which is far finer than the start times are.
local Sun = {}

-- the usual start in local time, and that day's distance from universal time, in hours
local START: { [string]: { number } } = {
	["albert-park"] = { 15, 11 },
	["shanghai"] = { 15, 8 },
	["suzuka"] = { 14, 9 },
	["miami"] = { 16, -4 },
	["montreal"] = { 16, -4 },
	["monaco"] = { 15, 2 },
	["barcelona"] = { 15, 2 },
	["red-bull-ring"] = { 15, 2 },
	["silverstone"] = { 15, 1 },
	["spa"] = { 15, 2 },
	["hungaroring"] = { 15, 2 },
	["zandvoort"] = { 15, 2 },
	["monza"] = { 15, 2 },
	["madring"] = { 15, 2 },
	["baku"] = { 15, 4 },
	["sepang"] = { 15, 8 },
	["marina-bay"] = { 20, 8 },
	["cota"] = { 14, -5 },
	["mexico-city"] = { 14, -6 },
	["interlagos"] = { 14, -3 },
	["las-vegas"] = { 20, -8 },
	["lusail"] = { 19, 3 },
	["yas-marina"] = { 17, 4 },
	["sakhir"] = { 18, 3 },
	["jeddah"] = { 20, 3 },
}
local MONTH = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }

--- Height above the horizon and direction (from north over east), in degrees. hour is universal time and may lie outside 0 to 24.
function Sun.at(lat: number, lon: number, year: number, month: number, day: number, hour: number): (number, number)
	local y, m = year, month
	if m <= 2 then
		y, m = y - 1, m + 12
	end
	local a = y // 100
	local julian = math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + day + (2 - a + a // 4) - 1524.5
	local d = julian + hour / 24 - 2451545
	local g = math.rad((357.529 + 0.98560028 * d) % 360)
	local q = (280.459 + 0.98564736 * d) % 360
	local l = math.rad(q + 1.915 * math.sin(g) + 0.02 * math.sin(2 * g))
	local e = math.rad(23.439 - 0.00000036 * d)
	local ra = math.atan2(math.cos(e) * math.sin(l), math.cos(l))
	local dec = math.asin(math.sin(e) * math.sin(l))
	local sidereal = math.rad((280.46061837 + 360.98564736629 * d + lon) % 360)
	local h = sidereal - ra
	local p = math.rad(lat)
	local up = math.asin(math.sin(p) * math.sin(dec) + math.cos(p) * math.cos(dec) * math.cos(h))
	local az = math.atan2(-math.sin(h), math.tan(dec) * math.cos(p) - math.sin(p) * math.cos(h))
	return math.deg(up), math.deg(az) % 360
end

--- The sun over a circuit a quarter of an hour into the race. dates: as in the calendar ("06-08 Mar"); nil when the circuit has none.
function Sun.race(id: string, dates: string?, lat: number, lon: number): (number?, number?)
	local start = START[id]
	local day, month = string.match(dates or "", "(%d+) (%a+)$")
	if not start or not day or not MONTH[month :: string] then
		return nil, nil
	end
	local d = tonumber(day) :: number
	return Sun.at(lat, lon, 2026, MONTH[month :: string], d, start[1] + 0.25 - start[2])
end

--- Local start time as text, for example "15:00".
function Sun.start(id: string): string?
	local s = START[id]
	return if s then string.format("%02d:00", s[1]) else nil
end

return Sun
