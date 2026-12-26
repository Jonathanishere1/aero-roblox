-- the server's saving code against a slow pretend data store
local process, fs, task_, serde = require("@lune/process"), require("@lune/fs"), require("@lune/task"), require("@lune/serde")
local src = fs.readFile("src/server/init.server.luau")
local a, b = string.find(src, "-- ---- saved cars and laps", 1, true), #src
local db, order, fails = {}, {}, 1
local function event() local fns = {}; return { Connect = function(_, f) table.insert(fns, f) end, fire = function(...) for _, f in fns do task_.spawn(f, ...) end end } end
local store = {
	SetAsync = function(_, k, v) task_.wait(0.5); if fails > 0 then fails -= 1; error("busy") end; db[k] = v; table.insert(order, k) end,
	GetAsync = function(_, k) task_.wait(0.1); return db[k] end,
}
local removing, close, made = event(), nil, {}
local env = {
	game = { GetService = function() return { GetDataStore = function() return store end } end, BindToClose = function(_, f) close = f end },
	Players = { PlayerRemoving = removing }, ReplicatedStorage = {}, task = task_, os = os, string = string, table = table, next = next, pcall = pcall, type = type, warn = print,
	HttpService = { JSONDecode = function(_, t) return serde.decode("json", t) end },
	Instance = { new = function() local o = { OnServerEvent = event() }; table.insert(made, o); return o end },
}
require("@lune/luau").load(string.sub(src, a, b), { environment = setmetatable(env, { __index = getfenv() }), debugName = "server" })()
local load, save = made[1], made[2]
local p = { UserId = 7 }
save.OnServerEvent.fire(p, "cars", '{"a":1}'); save.OnServerEvent.fire(p, "lap:spa:wet", "[1]")
save.OnServerEvent.fire(p, "lap:../x:dry", "[1]"); save.OnServerEvent.fire(p, "drive", "not json"); save.OnServerEvent.fire(p, "drive", string.rep("1", 3000))
print("read back before writing", load.OnServerInvoke(p, "cars"))
task_.wait(4.3)
save.OnServerEvent.fire(p, "drive", '{"cam":"nose"}') -- arrives while the first write runs
removing.fire(p) -- and the player leaves at once
close()
task_.wait(0.5)
print("stored", table.concat(order, " "), "drive:", db["7/drive"], "cars:", db["7/cars"], "lap:", db["7/lap:spa:wet"])
print("another player sees", load.OnServerInvoke({ UserId = 8 }, "cars"))
process.exit(0)
