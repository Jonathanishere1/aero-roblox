--!strict
--!nolint
--[[ What the 2026 rulebook calls each part, who may design it, and how the eleven cars differ to look at. Written by hand for the Roblox
	version; Parts, Sources and Describe (translated from AERO) pass through here before the app sees them.

	Names and article numbers: FIA 2026 Formula 1 Regulations, Section C (Technical), Issue 17 of 28 April 2026. Classes: Appendix C6, and
	Appendix C5 for the power unit. SEEN holds what photographs of the cars show. Those are observations, not team data. ]]
local Real = {}

Real.CLASS = {
	LTC = { "Team's own design", "A listed team component. Every team must design it itself." },
	TRC = { "May be bought in", "A transferable component. A team may buy it from another team." },
	OSC = { "Open source", "An open source component. The design is shared with every team." },
	SSC = { "Same for every car", "A standard supply component. One supplier serves all the teams." },
	DSC = { "One set design", "A defined specification component. Every team fits the same design." },
	LPUC = { "Engine maker's design", "A listed power unit component. The power unit maker designs it." },
} :: { [string]: { string } }

-- part = { name shown in the app, name in the rules, article, class }
local RULE = {
	nose = { "Nose", "Nose and Front Impact Structure", "C3.7.1, C13.6", "LTC" },
	fw_main = {
		"Front wing mainplane",
		"Front Wing Profiles, forwardmost element, with Pylons and Strakes",
		"C3.10.1",
		"LTC",
	},
	fw_flaps = { "Front wing flaps", "FW Primary Flap and FW Secondary Flap", "C3.10.10", "LTC" },
	fw_endplates = { "Front wing endplates", "Front Wing Endplate with Footplates and Diveplane", "C3.10.6", "LTC" },
	front_suspension = { "Front wishbones", "Outboard Suspension inside Suspension Fairings", "C10.3, C3.17", "TRC" },
	front_springs = { "Front rods, rockers and springs", "Inboard Front Suspension", "C10.4", "TRC" },
	steering_arms = { "Track rods", "Track rods of the steering", "C10.5", "TRC" },
	monocoque = { "Survival cell", "Survival Cell, inside Forward Chassis and Mid Chassis", "C12.2, C3.7.2", "LTC" },
	halo = { "Halo", "Secondary Roll Structure", "C12.4", "DSC" },
	steering_wheel = { "Steering wheel", "Steering Wheel and Quick Release", "C10.5", "OSC" },
	driver = { "Driver", "Driver", "C4.6", nil },
	seat = { "Seat", "Seat", "C12.8", nil },
	headrest = { "Headrest", "Cockpit Padding", "C12.6", nil },
	mirrors = { "Mirrors", "Mirror", "C3.7.5", "LTC" },
	sidepods = { "Sidepods", "Sidepod", "C3.8.1", "LTC" },
	inlets = { "Sidepod inlets", "Apertures", "C3.16", "LTC" },
	radiators = { "Radiators", "Primary Heat Exchangers", "C7.4", "LTC" },
	engine_cover = { "Engine cover", "Engine Cover", "C3.8.2", "LTC" },
	air_intake = { "Airbox and roll hoop", "Roll Hoop over the Principal Roll Structure", "C3.7.4, C12.4", "LTC" },
	camera = { "T-camera", "TV Camera on the Roll Hoop", "C8.16", "SSC" },
	floor = { "Floor", "Main Floor with Floor Bib, Winglets, Fence and Plank", "C3.5, C3.6", "LTC" },
	floorboard = { "Floor boards", "Floor Board", "C3.5.5", "LTC" },
	diffuser = { "Diffuser", "Rear of the Floor Body, with the Floor Corner", "C3.5.1, C3.5.10", "LTC" },
	rw_main = { "Rear wing mainplane", "Rear Wing Profiles, forwardmost element", "C3.11.1", "LTC" },
	rw_pylons = { "Rear wing pylons", "Rear Wing Pylon", "C3.11.4", "LTC" },
	rw_flaps = { "Rear wing flap", "RW Flap", "C3.11.6", "LTC" },
	rw_endplates = { "Rear wing endplates", "Rear Wing Endplate Body", "C3.11.2", "LTC" },
	rear_suspension = { "Rear wishbones", "Outboard Suspension inside Suspension Fairings", "C10.3, C3.17", "TRC" },
	rear_springs = { "Rear push rods, rockers and springs", "Inboard Rear Suspension", "C10.4", "TRC" },
	toe_links = { "Rear toe links", "Suspension member that sets rear toe", "C10.3", "TRC" },
	driveshafts = { "Driveshafts", "Drive Shaft inside a Driveshaft Fairing", "C9.10, C3.17", "OSC" },
	engine = { "Combustion engine (ICE)", "Internal Combustion Engine", "C5.1", "LPUC" },
	turbo = { "Turbocharger (TC)", "Turbo Charger", "C5.3", "LPUC" },
	exhaust = { "Exhaust manifolds", "Exhausts", "C5.8", "LPUC" },
	tailpipe = { "Exhaust tailpipe", "Exhaust Tailpipe", "C3.9.2", "TRC" },
	mguk = { "MGU-K", "Motor Generator Unit, Kinetic", "C5.18", "LPUC" },
	energy_store = { "Energy store (ES) and fuel cell", "Energy Store and Fuel Bladder", "C5.19, C6.1", "LPUC" },
	control = { "Control electronics (CU-K)", "MGU-K Control Unit, part of the PU-CE", "C5.13", "LPUC" },
	gearbox = { "Gearbox", "Gearbox Case and Internals", "C9.5", "TRC" },
	crash_rear = { "Rear impact structure and light", "Rear Impact Structure inside the Tail", "C13.7, C3.9.1", "TRC" },
	tyres = { "Tyres", "Tyres", "C10.8", "SSC" },
	wheels = { "Wheel rims", "Wheel Rims with closing panels", "C10.7", "OSC" },
	brakes = { "Brake discs", "Brake Discs and Pads", "C11.3", "OSC" },
	calipers = { "Brake calipers", "Brake Callipers", "C11.2", "OSC" },
	uprights = { "Uprights and hubs", "Suspension Uprights", "C10.6", "TRC" },
	brake_ducts = { "Brake ducts and drums", "Drum, Lip and Scoop", "C3.14", "LTC" },
} :: { [string]: { any } }

-- better or more exact wording than the original where the 2026 car differs
local HOW = {
	fw_flaps = "In Corner Mode the flaps stand up and push the air upwards, which presses the nose down. In Straight Mode they lie flat so the car slips through the air. Where the nose is fixed to the second element, as on the Mercedes and the Aston Martin, only the last flap can move. Mechanics also change the angle to fix a car that will not turn, or turns too much.",
	fw_endplates = "Without them, high-pressure air above the wing would spill round the tips to the low-pressure side and the wing would lose load. The footplate along the bottom and the diveplane on the side start turning the air outwards so that it misses the spinning tyre behind.",
	front_springs = "When a wheel moves, a thin diagonal rod works a rocker inside the car. A push rod runs up from the wheel, a pull rod runs down from it. The rocker twists a bar that acts as the spring, and a damper stops the bouncing. Hiding these parts inside the car keeps them out of the air.",
	rw_flaps = "Two elements that turn together as one flap. In Corner Mode they turn the air sharply upwards, which adds load and drag. In Straight Mode they lie flat and much of the drag goes away. They move together with the front flaps so the car stays balanced.",
	floorboard = "Spinning tyres leave slow, tumbling air behind them. These upright boards are new for 2026. They take that air and turn it, so that cleaner air reaches the front of the floor. Each team slots and stacks them in its own way.",
	diffuser = "The tunnel gets taller towards the back, so the air spreads out and slows. That draws more air through the narrow gap under the floor and lowers the pressure there. Several teams cut an opening in its side wall, called a mousehole, to feed it more air.",
	wheels = "They are 18-inch rims held by a single nut, so a crew can change all four in a few seconds. A deep dish or a flat panel closes most of the outside, which smooths the air passing the wheel. The painted ring is the quickest way to tell some teams apart.",
	camera = "The T-shaped housing sits on top of the airbox, the highest point of the bodywork. Its colour also helps people tell a team's two cars apart.",
} :: { [string]: string }

--- In these cars the nose holds the wing by its second element, so the first flap stays still and only the last one moves.
Real.LAST_FLAP_ONLY = { aston = true, mercedes = true } :: { [string]: boolean }

--- What to look for on the real car: team, then library category.
Real.SEEN = {
	ferrari = {
		nose = "Low and narrow, with a rounded tip.",
		front_wing = "Tall endplates that lean back, with a diveplane half way up.",
		sidepods = "A wide, shallow inlet under a long lip, and a shoulder that stays high to the back.",
		engine_cover = "Five steps down the spine, and a shark fin that stays taller than any other to the back.",
		floor = "A tall single board with a tower of small vanes.",
		diffuser = "A mousehole in the side wall.",
		wheels = "Black dish, ten forked spokes in front, a yellow collar with small screws round the nut.",
	},
	mercedes = {
		nose = "The narrowest nose, set high and fixed to the second element of the wing.",
		front_wing = "No strakes underneath and no diveplane. Only the last flap moves.",
		engine_cover = "The spine falls away behind the airbox in one smooth curve.",
		sidepods = "A high inlet and wide gills along the deck.",
		floor = "Boards made of several stacked blades.",
		diffuser = "A mousehole in the side wall.",
		wheels = "Bare carbon dish, eight broad spokes, a gold nut and no painted ring.",
	},
	mclaren = {
		nose = "Long and low, reaching well past the front of the wing.",
		front_wing = "A strongly curved middle, and small winglets on top of the endplates.",
		sidepods = "Short pods that start further back than on any other car.",
		engine_cover = "Four steps along the fin and a row of gills beside the driver's headrest.",
		diffuser = "No mousehole.",
		wheels = "One colour wash right round the ring, from blue through green, yellow and red. Six broad spokes.",
	},
	redbull = {
		nose = "Wide and high, with a tip that turns up.",
		front_wing = "A flat mainplane.",
		front_suspension = "Push rod by most reports.",
		sidepods = "The inlet is a thin slot, set high and far back.",
		engine_cover = "The spine slopes down in one line and leaves a low fin.",
		diffuser = "The largest mousehole of all.",
		rear_wing = "Swan-neck pylons that hold the wing from above.",
		wheels = "A thin deep blue line at the edge of the dish and a yellow collar round the nut. The rear wheels are closed, with eight slots.",
	},
	aston = {
		nose = "Wide at the root and tapered, fixed to the second element of the wing.",
		front_wing = "Only the last flap moves. One strake underneath.",
		front_suspension = "The rear leg of the upper wishbone drops steeply, which gives strong anti-dive.",
		sidepods = "The smallest inlet of all, facing upwards.",
		engine_cover = "A high, wide deck with nine gills, and a tall fin.",
		diffuser = "A mousehole in the side wall.",
		wheels = "Closed black disc with white lettering round it, and yellow marks near the nut.",
	},
	alpine = {
		nose = "Long, with a broad flat tip.",
		front_wing = "A wavy mainplane with strakes underneath.",
		front_suspension = "Pull rod.",
		sidepods = "A tall inlet, almost a rectangle.",
		rear_wing = "The flap opens by pulling its trailing edge down.",
		wheels = "A pink ring. The front wheel is closed with a carbon disc, the rear has open spokes.",
	},
	williams = {
		nose = "The widest tip, drooping, with a curved underside.",
		front_wing = "The mainplane scoops down beside the nose.",
		front_suspension = "Pull rod.",
		sidepods = "A tall inlet. Only the one on the Audi is taller.",
		engine_cover = "One step in the spine.",
		wheels = "A white and purple chequered ring and an orange collar round the nut.",
	},
	haas = {
		nose = "The longest and lowest nose, with the wing adjuster under it.",
		front_wing = "Small winglets outside the endplates and a high diveplane.",
		floor = "One large upright vane with stacked slats, and the most slots along the edge.",
		engine_cover = "One early step, then a smooth spine.",
		wheels = "Plain black dish with forked spokes and a bare metal nut.",
	},
	racingbulls = {
		nose = "The shortest and highest nose, with an adjuster on each side.",
		front_suspension = "Push rod.",
		sidepods = "A shallow inlet over the deepest undercut.",
		floor = "Boards built like an open box.",
		rear_wing = "Swan-neck pylons that hold the wing from above.",
		wheels = "White line at the edge of a black dish, and a white cover with eight curved slots.",
	},
	audi = {
		nose = "Medium height, with an actuator on each side.",
		front_suspension = "The two legs of the upper wishbone are split wide apart.",
		sidepods = "The tallest inlet by far, and the shallowest undercut.",
		front_wing = "One strake underneath.",
		rear_wing = "The flap opens by pulling its trailing edge down.",
		wheels = "Bare carbon dish, ten black spokes and a red nut.",
	},
	cadillac = {
		nose = "Long, with a narrow rounded tip.",
		front_wing = "Two short diveplanes, one behind the other.",
		front_suspension = "Pull rod with strong anti-dive.",
		engine_cover = "Five steps down the spine.",
		floor = "Plain flat boards.",
		wheels = "A broad white ring. The front wheel is closed with a carbon disc, the rear has open spokes.",
	},
} :: { [string]: { [string]: string } }

local BOARD = {
	tower = "one tall vane with a tower of small ones",
	blades = "stacked blades",
	panel = "slotted panel",
	carbon = "plain carbon panel",
	plate = "flat plate",
	box = "open box",
	column = "one vane with slats",
	fin = "curved fin",
} :: { [string]: string }
function Real.board(style: string): string
	return BOARD[style] or style
end

--- Where the rules treat a part and who may design it, as one line.
function Real.article(p: any): string
	local c = p.class and Real.CLASS[p.class]
	local where = if string.find(p.article, ",") then `Articles {string.gsub(p.article, ", ", " and ")}.` else `Article {p.article}.`
	return if c then `{where} {c[2]}` else where
end

--- What to look for on the real car, or nil.
function Real.seen(team: string, category: string?): string?
	local t = Real.SEEN[team]
	return t and category and t[category] or nil
end

--- Puts the real names on the translated part list.
function Real.parts(M: any)
	for _, p in M.PARTS do
		local r = RULE[p.id]
		if r then
			p.label, p.rule, p.article, p.class = r[1], r[2], r[3], r[4]
		end
		p.how = HOW[p.id] or p.how
	end
	M.LAST_FLAP_ONLY = Real.LAST_FLAP_ONLY
	return M
end

--- Adds the sources behind the corrected suspension layouts, and says where they disagree.
function Real.sources(M: any)
	local function add(id, title, publisher, url, used)
		local s = { id = id, title = title, publisher = publisher, url = url, used = used, read = "2026-12-25" }
		table.insert(M.SOURCES, s)
		M.SOURCE[id] = s
	end
	add(
		"fia-c17",
		"2026 F1 Regulations, Section C (Technical), Issue 17",
		"FIA",
		"https://api.fia.com/system/files/documents/fia_2026_f1_regulations_-_section_c_technical_-_iss_17_-_2026-04-28.pdf",
		"Official part names, article numbers and who may design each part."
	)
	add(
		"pf1-rb22",
		"RB22 suspension and design details",
		"PlanetF1",
		"https://www.planetf1.com/news/red-bull-rb22-ford-f1-2026-design-details-suspension",
		"Front suspension layout of the RB22."
	)
	add(
		"race-26",
		"2026 car design differences",
		"The Race",
		"https://www.the-race.com/formula-1/zeropods-blown-diffuser-gary-andersons-verdict-on-2026-red-bull.md",
		"Layouts that set the 2026 cars apart."
	)
	add(
		"commons-austria",
		"FIA F1 Austria 2026 photographs",
		"Wikimedia Commons",
		"https://commons.wikimedia.org/wiki/Category:Ferrari_SF-26",
		"Side views measured for the shape of every car, and the look of the wheels. Studied only. No photograph is shipped."
	)
	local D = M.DOCUMENTED
	D.redbull.front_suspension = {
		{ t = "Push rod in the technical reports. Wikipedia lists a pull rod, so sources disagree.", src = "pf1-rb22" },
	}
	D.racingbulls.front_suspension = { { t = "Push rod.", src = "race-26" } }
	D.cadillac.front_suspension = { { t = "Pull rod, with a lot of anti-dive.", src = "race-26" } }
	return M
end

return Real
