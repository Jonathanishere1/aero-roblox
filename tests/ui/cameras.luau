-- How far the chosen replay cameras are from the car over a lap. Usage: lune run tests/ui/cameras <circuit>…
local process = require("@lune/process")
local Fake = require("./fake")
Fake.start({ cars = false })
Fake.until_(function()
	return Fake.ready
end, 60, "the app to start")
local ok, err = xpcall(function()
	local Track, Circuits = Fake.module("Track"), Fake.shared("data.Circuits")
	for _, id in process.args do
		local t = Track.new(Circuits.load(id), false, nil)
		local P, out = t.path, {}
		for _, kind in { "tv", "trackside" } do
			local cams, far, sum, n, over = if kind == "tv" then t.tv else t.low, 0, 0, 0, 0
			for i = 1, P.n, 10 do
				local c = cams[t:shotAt(kind, P.s and P.s[i] or (i - 1) / P.n * t.file.length)]
				local d = math.sqrt((c.X - P.x[i]) ^ 2 + (c.Z - P.z[i]) ^ 2)
				far, sum, n = math.max(far, d), sum + d, n + 1
				if d > 200 then
					over += 1
					if over % 8 == 1 then
						local near, nk = 1e9, 0
						for k, q in cams do
							local e = math.sqrt((q.X - P.x[i]) ^ 2 + (q.Z - P.z[i]) ^ 2)
							if e < near then
								near, nk = e, k
							end
						end
						local q, y = cams[nk], P.y[i] + 0.7
						local block = ""
						for _, b in t.solid do
							local dx, dz = P.x[i] - q.X, P.z[i] - q.Z
							local u = math.clamp(((b[1] - q.X) * dx + (b[2] - q.Z) * dz) / (near * near + 1), 0, 1)
							if (q.X + dx * u - b[1]) ^ 2 + (q.Z + dz * u - b[2]) ^ 2 < b[3] ^ 2 and q.Y + (y - q.Y) * u < b[4] then
								block = string.format("solid radius %.0f top %.0f at share %.2f", b[3], b[4], u)
							end
						end
						for u = 0.15, 0.89, 0.15 do
							local h = t.height(q.X + (P.x[i] - q.X) * u, q.Z + (P.z[i] - q.Z) * u)
							if h > q.Y + (y - q.Y) * u - 0.2 then
								block ..= string.format(" ground %.1f over the line at %.2f", h - (q.Y + (y - q.Y) * u), u)
								break
							end
						end
						print(string.format("   %s %s at %d m: %.0f m away, nearest is %.0f m: %s", id, kind, (i - 1) / P.n * t.file.length, d, near, block))
					end
				end
			end
			table.insert(out, string.format("%s: %d cameras, mean %.0f m, furthest %.0f m, over 200 m for %.0f %% of the lap", kind, #cams, sum / n, far, over / n * 100))
		end
		print(id, table.concat(out, "   "))
		t:destroy()
	end
end, debug.traceback)
print(ok, err)
Fake.stopped = true
process.exit(if ok then 0 else 1)
