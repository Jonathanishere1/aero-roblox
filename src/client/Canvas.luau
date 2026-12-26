--!native
--!optimize 2
-- A drawing surface for graphs: smooth lines, filled shapes and heat maps written into a picture, with real text on top.
-- Coordinates are interface units from the top left.
local AssetService = game:GetService("AssetService")
local UI = require(script.Parent.UI)

local Canvas = {}
Canvas.__index = Canvas
local readu32, writeu32 = buffer.readu32, buffer.writeu32

function Canvas.new(parent, w: number, h: number, zindex)
	local k = math.min(UI.scale, 1024 / w, 1024 / h)
	local W, H = math.max(1, math.floor(w * k + 0.5)), math.max(1, math.floor(h * k + 0.5))
	local self = setmetatable({ w = w, h = h, k = k, W = W, H = H, px = buffer.create(W * H * 4), labels = 0 }, Canvas)
	self.image = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
	self.gui = UI.new("ImageLabel", { Size = UI.px(w, h), ZIndex = zindex or 1, Parent = parent })
	if self.image then
		self.gui.ImageContent = Content.fromObject(self.image)
	end
	return self
end

local function rgb(c)
	return c.R * 255, c.G * 255, c.B * 255
end
Canvas.rgb = rgb

local function blend(b, at, r, g, bl, a)
	local q = readu32(b, at)
	local a0 = (q // 16777216) / 255
	if a0 <= 0 then
		writeu32(b, at, (r + 0.5) // 1 + ((g + 0.5) // 1) * 256 + ((bl + 0.5) // 1) * 65536 + ((a * 255 + 0.5) // 1) * 16777216)
		return
	end
	local out = a + a0 * (1 - a)
	local k = a / out
	local r0, g0, b0 = q % 256, (q // 256) % 256, (q // 65536) % 256
	writeu32(
		b,
		at,
		(r0 + (r - r0) * k + 0.5) // 1
			+ ((g0 + (g - g0) * k + 0.5) // 1) * 256
			+ ((b0 + (bl - b0) * k + 0.5) // 1) * 65536
			+ ((out * 255 + 0.5) // 1) * 16777216
	)
end

local function segment(b, W, H, x0, y0, x1, y1, r, g, bl, a, hw)
	local dx, dy = x1 - x0, y1 - y0
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-6 or len ~= len then
		return
	end
	if math.abs(dx) >= math.abs(dy) then
		if dx < 0 then
			x0, y0, x1, y1, dx, dy = x1, y1, x0, y0, -dx, -dy
		end
		local m = dy / dx
		local half = hw * len / dx
		for x = math.max(0, math.floor(x0 + 0.5)), math.min(W - 1, math.ceil(x1 + 0.5) - 1) do
			local xc = x + 0.5
			local cover = math.min(xc + 0.5, x1 + 0.001) - math.max(xc - 0.5, x0)
			if cover > 0 then
				local yc = y0 + (xc - x0) * m
				for y = math.max(0, math.floor(yc - half - 0.5)), math.min(H - 1, math.ceil(yc + half)) do
					local c = half + 0.5 - math.abs(y + 0.5 - yc)
					if c > 0 then
						blend(b, (y * W + x) * 4, r, g, bl, a * math.min(1, c, 2 * half) * math.min(1, cover))
					end
				end
			end
		end
	else
		if dy < 0 then
			x0, y0, x1, y1, dx, dy = x1, y1, x0, y0, -dx, -dy
		end
		local m = dx / dy
		local half = hw * len / dy
		for y = math.max(0, math.floor(y0 + 0.5)), math.min(H - 1, math.ceil(y1 + 0.5) - 1) do
			local yc = y + 0.5
			local cover = math.min(yc + 0.5, y1 + 0.001) - math.max(yc - 0.5, y0)
			if cover > 0 then
				local xc = x0 + (yc - y0) * m
				for x = math.max(0, math.floor(xc - half - 0.5)), math.min(W - 1, math.ceil(xc + half)) do
					local c = half + 0.5 - math.abs(x + 0.5 - xc)
					if c > 0 then
						blend(b, (y * W + x) * 4, r, g, bl, a * math.min(1, c, 2 * half) * math.min(1, cover))
					end
				end
			end
		end
	end
end

function Canvas:line(x0, y0, x1, y1, color, width, alpha)
	local k = self.k
	local r, g, b = rgb(color)
	segment(self.px, self.W, self.H, x0 * k, y0 * k, x1 * k, y1 * k, r, g, b, alpha or 1, math.max(0.35, (width or 1) * k / 2))
end
--- xs and ys are lists of equal length. color may be a function(i) for a line whose colour changes.
function Canvas:path(xs, ys, color, width, alpha, closed)
	local k, W, H, px, hw = self.k, self.W, self.H, self.px, math.max(0.35, (width or 1.5) * self.k / 2)
	local live = type(color) == "function"
	local r, g, b
	if not live then
		r, g, b = rgb(color)
	end
	for i = 2, #xs do
		if live then
			r, g, b = rgb(color(i))
		end
		segment(px, W, H, xs[i - 1] * k, ys[i - 1] * k, xs[i] * k, ys[i] * k, r, g, b, alpha or 1, hw)
	end
	if closed and #xs > 2 then
		segment(px, W, H, xs[#xs] * k, ys[#xs] * k, xs[1] * k, ys[1] * k, r, g, b, alpha or 1, hw)
	end
end
function Canvas:rect(x, y, w, h, color, alpha)
	local k, W, H, px = self.k, self.W, self.H, self.px
	local r, g, b = rgb(color)
	local a = alpha or 1
	local x0, y0, x1, y1 = x * k, y * k, (x + w) * k, (y + h) * k
	for j = math.max(0, math.floor(y0)), math.min(H - 1, math.ceil(y1) - 1) do
		local cy = math.min(j + 1, y1) - math.max(j, y0)
		if cy > 0.02 then
			for i = math.max(0, math.floor(x0)), math.min(W - 1, math.ceil(x1) - 1) do
				local cx = math.min(i + 1, x1) - math.max(i, x0)
				if cx > 0.02 then
					blend(px, (j * W + i) * 4, r, g, b, a * cx * cy)
				end
			end
		end
	end
end
function Canvas:dot(x, y, radius, color, alpha, ring)
	local k, W, H, px = self.k, self.W, self.H, self.px
	local r, g, b = rgb(color)
	local cx, cy, R = x * k, y * k, radius * k
	for j = math.max(0, math.floor(cy - R - 1)), math.min(H - 1, math.ceil(cy + R)) do
		for i = math.max(0, math.floor(cx - R - 1)), math.min(W - 1, math.ceil(cx + R)) do
			local d = math.sqrt((i + 0.5 - cx) ^ 2 + (j + 0.5 - cy) ^ 2)
			local c = if ring then math.clamp(ring * k / 2 + 0.5 - math.abs(d - R), 0, 1) else math.clamp(R + 0.5 - d, 0, 1)
			if c > 0 then
				blend(px, (j * W + i) * 4, r, g, b, (alpha or 1) * c)
			end
		end
	end
end
--- Fills a closed shape. Even-odd rule, four lines per pixel.
function Canvas:fill(xs, ys, color, alpha)
	local k, W, H, px, n = self.k, self.W, self.H, self.px, #xs
	local r, g, b = rgb(color)
	local lo, hi = math.huge, -math.huge
	for i = 1, n do
		lo, hi = math.min(lo, ys[i] * k), math.max(hi, ys[i] * k)
	end
	local cover = table.create(W, 0)
	for j = math.max(0, math.floor(lo)), math.min(H - 1, math.ceil(hi)) do
		local from, to = W, -1
		for sub = 0, 3 do
			local y = j + (sub + 0.5) / 4
			local hits = {}
			local xp, yp = xs[n] * k, ys[n] * k
			for i = 1, n do
				local x, q = xs[i] * k, ys[i] * k
				if (q > y) ~= (yp > y) then
					hits[#hits + 1] = x + (y - q) / (yp - q) * (xp - x)
				end
				xp, yp = x, q
			end
			table.sort(hits)
			for h = 1, #hits - 1, 2 do
				local a, c = math.max(0, hits[h]), math.min(W, hits[h + 1])
				local i0, i1 = math.floor(a), math.ceil(c) - 1
				for i = i0, math.min(W - 1, i1) do
					cover[i + 1] += (math.min(i + 1, c) - math.max(i, a)) / 4
				end
				from, to = math.min(from, i0), math.max(to, math.min(W - 1, i1))
			end
		end
		for i = from, to do
			local c = cover[i + 1]
			if c > 0.01 then
				blend(px, (j * W + i) * 4, r, g, b, (alpha or 1) * math.min(1, c))
			end
			cover[i + 1] = 0
		end
	end
end
--- A heat map: value(u, v) in 0..1 across the rectangle returns r, g, b (0..255) and alpha.
function Canvas:field(x, y, w, h, value)
	local k, W, H, px = self.k, self.W, self.H, self.px
	local x0, y0 = math.floor(x * k + 0.5), math.floor(y * k + 0.5)
	local n, m = math.floor(w * k + 0.5), math.floor(h * k + 0.5)
	for j = 0, m - 1 do
		if y0 + j >= 0 and y0 + j < H then
			for i = 0, n - 1 do
				if x0 + i >= 0 and x0 + i < W then
					local r, g, b, a = value((i + 0.5) / n, (j + 0.5) / m)
					if r then
						blend(px, ((y0 + j) * W + x0 + i) * 4, r, g, b, a or 1)
					end
				end
			end
		end
	end
end
function Canvas:text(text, x, y, align, color, size, font)
	self.labels += 1
	return UI.new("TextLabel", {
		Text = text,
		TextSize = size or 13,
		FontFace = font or UI.F.text,
		TextColor3 = color or UI.C.ink3,
		TextXAlignment = if align == "right"
			then Enum.TextXAlignment.Right
			elseif align == "center" then Enum.TextXAlignment.Center
			else Enum.TextXAlignment.Left,
		Size = UI.px(200, 16),
		AnchorPoint = Vector2.new(if align == "right" then 1 elseif align == "center" then 0.5 else 0, 0.5),
		Position = UI.px(x, y),
		ZIndex = 3,
		Parent = self.gui,
	})
end
--- Shows what has been drawn.
function Canvas:flush()
	if self.image then
		self.image:WritePixelsBuffer(Vector2.zero, Vector2.new(self.W, self.H), self.px)
	end
	return self
end
function Canvas:clear()
	buffer.fill(self.px, 0, 0)
	for _, c in self.gui:GetChildren() do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
end
function Canvas:destroy()
	if self.image then
		self.image:Destroy()
		self.image = nil
	end
	self.gui:Destroy()
end

-- ---- colour scales ----------------------------------------------------------------------------------------------------------
local function ramp(stops)
	return function(t)
		t = math.clamp(t, 0, 1) * (#stops - 1)
		local i = math.min(#stops - 1, math.floor(t) + 1)
		local f = t - (i - 1)
		local a, b = stops[i], stops[i + 1]
		return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
	end
end
--- slow or suction in cyan, neutral dark, fast or pressure in red
Canvas.div = ramp({ { 124, 224, 247 }, { 42, 143, 170 }, { 45, 50, 57 }, { 184, 48, 38 }, { 255, 138, 115 } })
Canvas.seq = ramp({ { 17, 35, 43 }, { 24, 86, 105 }, { 58, 160, 188 }, { 160, 226, 240 } })
Canvas.amber = ramp({ { 24, 22, 18 }, { 98, 63, 16 }, { 214, 140, 28 }, { 255, 226, 160 } })
Canvas.red = ramp({ { 30, 34, 39 }, { 78, 30, 28 }, { 186, 42, 32 }, { 255, 150, 125 } })
function Canvas.color(f, t)
	local r, g, b = f(t)
	return Color3.fromRGB(r, g, b)
end

return Canvas
