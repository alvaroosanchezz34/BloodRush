local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cleanup = require(ReplicatedStorage.Shared.Util.Cleanup)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

return function()
	describe("Cleanup", function()
		it("calls functions in reverse order of registration", function()
			local cleanup = Cleanup.new()
			local order = {}
			cleanup:Add(function()
				table.insert(order, "first")
			end)
			cleanup:Add(function()
				table.insert(order, "second")
			end)
			cleanup:Clean()
			expect(order[1]).to.equal("second")
			expect(order[2]).to.equal("first")
		end)

		it("destroys instances", function()
			local cleanup = Cleanup.new()
			local folder = cleanup:Add(Instance.new("Folder"))
			folder.Parent = workspace
			cleanup:Clean()
			expect(folder.Parent).to.equal(nil)
		end)

		it("disconnects RBXScriptConnections and Signal connections", function()
			local cleanup = Cleanup.new()
			local bindable = Instance.new("BindableEvent")
			local signal = Signal.new()
			local calls = 0
			cleanup:Add(bindable.Event:Connect(function()
				calls += 1
			end))
			cleanup:Add(signal:Connect(function()
				calls += 1
			end))
			cleanup:Clean()
			bindable:Fire()
			signal:Fire()
			task.wait()
			expect(calls).to.equal(0)
			bindable:Destroy()
		end)

		it("cancels suspended threads", function()
			local cleanup = Cleanup.new()
			local finished = false
			local thread = task.delay(0.05, function()
				finished = true
			end)
			cleanup:Add(thread)
			cleanup:Clean()
			task.wait(0.1)
			expect(finished).to.equal(false)
		end)

		it("keeps releasing after one item errors", function()
			local cleanup = Cleanup.new()
			local reached = false
			cleanup:Add(function()
				reached = true
			end)
			cleanup:Add(function()
				error("intentional test error")
			end)
			cleanup:Clean()
			expect(reached).to.equal(true)
		end)

		it("rejects values it cannot release", function()
			local cleanup = Cleanup.new()
			expect(function()
				cleanup:Add(42 :: any)
			end).to.throw()
		end)

		it("can be reused after Clean", function()
			local cleanup = Cleanup.new()
			local calls = 0
			cleanup:Add(function()
				calls += 1
			end)
			cleanup:Clean()
			cleanup:Clean()
			cleanup:Add(function()
				calls += 1
			end)
			cleanup:Clean()
			expect(calls).to.equal(2)
		end)
	end)
end
