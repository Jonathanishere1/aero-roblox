--!native
-- One worker thread of the crew. Every worker loads its own copy of the engine.
local actor = script:GetActor()
local back = actor:WaitForChild("Back")
local Sim = require(actor.Parent.Sim)
Sim.parallel()

local queue, busy = {}, false
actor:BindToMessage("go", function(id, kind, args)
	table.insert(queue, { id, kind, args })
	if busy then
		return
	end
	busy = true
	while #queue > 0 do
		local q = table.remove(queue, 1)
		local told = os.clock()
		local ok, r = pcall(function()
			-- circuits are loaded first, because that is only allowed while the other threads wait
			Sim.prepare(q[2], q[3])
			task.desynchronize()
			return Sim.work(q[2], q[3], function(share)
				if os.clock() - told > 0.3 then
					told = os.clock()
					task.synchronize()
					back:Fire(q[1], "progress", share)
					task.desynchronize()
				end
			end)
		end)
		task.synchronize()
		back:Fire(q[1], "done", ok, r)
	end
	busy = false
end)
actor:SetAttribute("Ready", true)
