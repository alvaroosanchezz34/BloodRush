local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)

return function()
	describe("Signal", function()
		it("passes arguments to connected handlers", function()
			local signal = Signal.new()
			local received = {}
			signal:Connect(function(a, b)
				received = { a, b }
			end)
			signal:Fire(1, "two")
			expect(received[1]).to.equal(1)
			expect(received[2]).to.equal("two")
		end)

		it("stops calling a handler after Disconnect", function()
			local signal = Signal.new()
			local calls = 0
			local connection = signal:Connect(function()
				calls += 1
			end)
			signal:Fire()
			connection:Disconnect()
			signal:Fire()
			expect(calls).to.equal(1)
			expect(connection.Connected).to.equal(false)
		end)

		it("runs Once handlers exactly once", function()
			local signal = Signal.new()
			local calls = 0
			signal:Once(function()
				calls += 1
			end)
			signal:Fire()
			signal:Fire()
			expect(calls).to.equal(1)
		end)

		it("resumes Wait with the fired arguments", function()
			local signal = Signal.new()
			local result
			task.spawn(function()
				result = signal:Wait()
			end)
			signal:Fire("ready")
			expect(result).to.equal("ready")
		end)

		it("isolates erroring handlers from the others", function()
			local signal = Signal.new()
			local reached = false
			signal:Connect(function()
				error("intentional test error")
			end)
			signal:Connect(function()
				reached = true
			end)
			signal:Fire()
			expect(reached).to.equal(true)
		end)

		it("allows disconnecting during Fire", function()
			local signal = Signal.new()
			local calls = 0
			local first
			first = signal:Connect(function()
				first:Disconnect()
			end)
			signal:Connect(function()
				calls += 1
			end)
			signal:Fire()
			signal:Fire()
			expect(calls).to.equal(2)
		end)

		it("disconnects everything on DisconnectAll", function()
			local signal = Signal.new()
			local calls = 0
			signal:Connect(function()
				calls += 1
			end)
			signal:Connect(function()
				calls += 1
			end)
			signal:DisconnectAll()
			signal:Fire()
			expect(calls).to.equal(0)
		end)
	end)
end
