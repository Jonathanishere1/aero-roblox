--!native
--!optimize 2
-- The few JavaScript behaviours the translated simulation relies on. Lists are 1-based here; positions handed to callbacks stay 0-based, as the original code expects.
local JS = {}

function JS.truthy(v: any): boolean
	return v ~= nil and v ~= false and v ~= 0 and v ~= "" and v == v
end
function JS.either(a: any, b: any): any
	if a ~= nil then
		return a
	end
	return b
end
function JS.typeof(v: any): string
	local t = type(v)
	return if t == "nil" then "undefined" elseif t == "table" then "object" else t
end
function JS.finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
function JS.num(v: any): number
	if type(v) == "boolean" then
		return if v then 1 else 0
	end
	return tonumber(v) or 0 / 0
end
function JS.str(v: any): string
	if v == nil then
		return "undefined"
	end
	if v == 0 then
		return "0"
	end
	return tostring(v)
end
function JS.dig(v: any, ...: any): any
	for i = 1, select("#", ...) do
		if v == nil then
			return nil
		end
		v = v[(select(i, ...))]
	end
	return v
end
function JS.rem(a: number, b: number): number
	return math.fmod(a, b)
end
function JS.hypot(...: number): number
	local s = 0
	for i = 1, select("#", ...) do
		local v = (select(i, ...))
		s += v * v
	end
	return math.sqrt(s)
end
--- toFixed: like %.nf, except that an exact tie rounds away from zero.
function JS.fixed(x: number, d: number): string
	local a = math.abs(x)
	local s = a * 10 ^ d
	if s < 2 ^ 52 and s - math.floor(s) == 0.5 and (a * 2 ^ (d + 1)) % 1 == 0 then
		return (if x < 0 then "-" else "") .. string.format("%." .. d .. "f", (math.floor(s) + 1) / 10 ^ d)
	end
	return string.format("%." .. d .. "f", x)
end

-- lists -------------------------------------------------------------------------------------------------------------------
function JS.blank(n: number): { any }
	return table.create(n, 0)
end
function JS.build(n: number, f: (any, number) -> any): { any }
	local o = table.create(n)
	for i = 1, n do
		o[i] = f(nil, i - 1)
	end
	return o
end
function JS.indices(l: { any }): { number }
	local o = table.create(#l)
	for i = 1, #l do
		o[i] = i - 1
	end
	return o
end
function JS.map(l: { any }, f: (any, number, { any }) -> any): { any }
	local o = table.create(#l)
	for i, v in ipairs(l) do
		o[i] = f(v, i - 1, l)
	end
	return o
end
function JS.flatMap(l: { any }, f: (any, number) -> { any }): { any }
	local o = {}
	for i, v in ipairs(l) do
		for _, q in ipairs(f(v, i - 1)) do
			table.insert(o, q)
		end
	end
	return o
end
function JS.filter(l: { any }, f: (any, number) -> any): { any }
	local o = {}
	for i, v in ipairs(l) do
		if JS.truthy(f(v, i - 1)) then
			table.insert(o, v)
		end
	end
	return o
end
function JS.compact(l: { any }): { any }
	return JS.filter(l, function(v)
		return v
	end)
end
function JS.each(l: { any }, f: (any, number) -> any)
	for i, v in ipairs(l) do
		f(v, i - 1)
	end
end
function JS.some(l: { any }, f: (any, number) -> any): boolean
	for i, v in ipairs(l) do
		if JS.truthy(f(v, i - 1)) then
			return true
		end
	end
	return false
end
function JS.every(l: { any }, f: (any, number) -> any): boolean
	for i, v in ipairs(l) do
		if not JS.truthy(f(v, i - 1)) then
			return false
		end
	end
	return true
end
function JS.find(l: { any }, f: (any, number) -> any): any
	for i, v in ipairs(l) do
		if JS.truthy(f(v, i - 1)) then
			return v
		end
	end
	return nil
end
function JS.reduce(l: { any }, f: (any, any, number) -> any, a: any): any
	for i, v in ipairs(l) do
		a = f(a, v, i - 1)
	end
	return a
end
--- Stable merge sort in place, as in JavaScript. table.sort is not stable.
function JS.sort(l: { any }, cmp: (any, any) -> number): { any }
	local n = #l
	local a, b = l, table.create(n)
	local w = 1
	while w < n do
		for lo = 1, n, 2 * w do
			local mid, hi = math.min(lo + w, n + 1), math.min(lo + 2 * w, n + 1)
			local i, j = lo, mid
			for k = lo, hi - 1 do
				if i < mid and (j >= hi or cmp(a[i], a[j]) <= 0) then
					b[k] = a[i]
					i += 1
				else
					b[k] = a[j]
					j += 1
				end
			end
		end
		a, b = b, a
		w *= 2
	end
	if a ~= l then
		table.move(a, 1, n, 1, l)
	end
	return l
end
function JS.slice(l: { any }, a: number?, b: number?): { any }
	local n = #l
	local from, to = a or 0, b or n
	if from < 0 then
		from = math.max(0, n + from)
	end
	if to < 0 then
		to = n + to
	end
	to = math.min(to, n)
	if to <= from then
		return {}
	end
	return table.move(l, from + 1, to, 1, table.create(to - from))
end
function JS.fill(l: { any }, v: any): { any }
	for i = 1, #l do
		l[i] = v
	end
	return l
end
function JS.push(l: { any }, ...: any)
	for i = 1, select("#", ...) do
		table.insert(l, (select(i, ...)))
	end
end
function JS.concat(...: { any }): { any }
	local o = {}
	for i = 1, select("#", ...) do
		for _, v in ipairs((select(i, ...))) do
			table.insert(o, v)
		end
	end
	return o
end
function JS.join(l: { any }, s: string): string
	return table.concat(JS.map(l, JS.str), s)
end

function JS.set(l: { any }): { [any]: boolean }
	local o = {}
	for _, v in ipairs(l) do
		o[v] = true
	end
	return o
end

-- objects -----------------------------------------------------------------------------------------------------------------
function JS.merge(...: any): any
	local o = {}
	for i = 1, select("#", ...) do
		local t = (select(i, ...))
		if t then
			for k, v in pairs(t) do
				o[k] = v
			end
		end
	end
	return o
end
function JS.assign(o: any, ...: any): any
	for i = 1, select("#", ...) do
		for k, v in pairs((select(i, ...))) do
			o[k] = v
		end
	end
	return o
end
function JS.keys(o: any): { any }
	local l = {}
	for k in pairs(o) do
		table.insert(l, k)
	end
	table.sort(l, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return l
end
function JS.values(o: any, keys: { any }?): { any }
	local l = {}
	for _, k in ipairs(keys or JS.keys(o)) do
		if o[k] ~= nil then
			table.insert(l, o[k])
		end
	end
	return l
end
function JS.entries(o: any, keys: { any }?): { any }
	local l = {}
	for _, k in ipairs(keys or JS.keys(o)) do
		if o[k] ~= nil then
			table.insert(l, { k, o[k] })
		end
	end
	return l
end
function JS.fromEntries(l: { any }): any
	local o = {}
	for _, e in ipairs(l) do
		o[e[1]] = e[2]
	end
	return o
end

-- text --------------------------------------------------------------------------------------------------------------------
function JS.sub(s: string, a: number, b: number?): string
	local n = #s
	local from, to = a, b or n
	if from < 0 then
		from = math.max(0, n + from)
	end
	if to < 0 then
		to = n + to
	end
	return string.sub(s, from + 1, to)
end
function JS.pad(s: string, n: number, c: string): string
	return string.rep(c, n - #s) .. s
end

-- 32-bit arithmetic -------------------------------------------------------------------------------------------------------
local U = 4294967296
local function imul(a: number, b: number): number
	return ((a // 65536 * b % 65536) * 65536 + a % 65536 * b) % U
end
JS.imul = imul
--- mulberry32: the same sequence as the original for the same seed.
function JS.rng(seed: number)
	local a = seed % U
	local function u(): number
		a = (a + 0x6d2b79f5) % U
		local t = imul(bit32.bxor(a, bit32.rshift(a, 15)), bit32.bor(1, a))
		t = bit32.bxor((t + imul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(61, t))) % U, t)
		return bit32.bxor(t, bit32.rshift(t, 14)) / U
	end
	return {
		u = u,
		n = function(): number
			local r = math.sqrt(-2 * math.log(1 - u()))
			return r * math.cos(2 * math.pi * u())
		end,
		int = function(n: number): number
			return math.floor(u() * n)
		end,
	}
end
--- FNV-1a over a text, as eight hexadecimal digits.
function JS.fnv(s: string): string
	local h = 2166136261
	for i = 1, #s do
		h = imul(bit32.bxor(h, string.byte(s, i)), 16777619)
	end
	return string.format("%08x", h)
end

--- Called now and then by long calculations. The client replaces it with one that lets the screen draw a frame.
function JS.rest() end

return JS
