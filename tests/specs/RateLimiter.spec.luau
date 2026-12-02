local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RateLimiter = require(ReplicatedStorage.Shared.Util.RateLimiter)

-- Manual clock so tests are deterministic.
local function fakeClock()
	local clock = { now = 0 }
	function clock.read()
		return clock.now
	end
	return clock
end

return function()
	describe("RateLimiter", function()
		it("allows a full burst and then blocks", function()
			local clock = fakeClock()
			local limiter = RateLimiter.new(10, 3, clock.read)
			expect(limiter:Allow("player")).to.equal(true)
			expect(limiter:Allow("player")).to.equal(true)
			expect(limiter:Allow("player")).to.equal(true)
			expect(limiter:Allow("player")).to.equal(false)
		end)

		it("refills tokens over time without exceeding the burst", function()
			local clock = fakeClock()
			local limiter = RateLimiter.new(10, 3, clock.read)
			for _ = 1, 3 do
				limiter:Allow("player")
			end
			clock.now = 0.1 -- one token at 10/s
			expect(limiter:Allow("player")).to.equal(true)
			expect(limiter:Allow("player")).to.equal(false)
			clock.now = 100 -- long idle refills only up to the burst
			for _ = 1, 3 do
				expect(limiter:Allow("player")).to.equal(true)
			end
			expect(limiter:Allow("player")).to.equal(false)
		end)

		it("tracks keys independently", function()
			local clock = fakeClock()
			local limiter = RateLimiter.new(1, 1, clock.read)
			expect(limiter:Allow("a")).to.equal(true)
			expect(limiter:Allow("a")).to.equal(false)
			expect(limiter:Allow("b")).to.equal(true)
		end)

		it("supports weighted costs", function()
			local clock = fakeClock()
			local limiter = RateLimiter.new(1, 5, clock.read)
			expect(limiter:Allow("player", 4)).to.equal(true)
			expect(limiter:Allow("player", 2)).to.equal(false)
			expect(limiter:Allow("player", 1)).to.equal(true)
		end)

		it("resets a key after Forget", function()
			local clock = fakeClock()
			local limiter = RateLimiter.new(1, 1, clock.read)
			limiter:Allow("player")
			limiter:Forget("player")
			expect(limiter:Allow("player")).to.equal(true)
		end)

		it("rejects invalid construction parameters", function()
			expect(function()
				RateLimiter.new(0, 1)
			end).to.throw()
			expect(function()
				RateLimiter.new(1, 0)
			end).to.throw()
		end)
	end)
end
