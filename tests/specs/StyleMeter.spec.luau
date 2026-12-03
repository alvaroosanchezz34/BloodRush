local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StyleMeter = require(ReplicatedStorage.Shared.Combat.StyleMeter)
local StyleConfig = require(ReplicatedStorage.Shared.Config.StyleConfig)

local function rankId(meter)
	return StyleMeter.rank(meter).Id
end

return function()
	describe("StyleMeter", function()
		it("starts at D with an empty meter", function()
			local meter = StyleMeter.new(StyleConfig)
			expect(meter.Value).to.equal(0)
			expect(rankId(meter)).to.equal("D")
		end)

		it("awards points and climbs ranks immediately", function()
			local meter = StyleMeter.new(StyleConfig)
			StyleMeter.award(meter, "Parry", 0)
			expect(meter.Value).to.equal(StyleConfig.Events.Parry.Points)
			expect(rankId(meter)).to.equal("C")
			StyleMeter.award(meter, "Kill", 0)
			StyleMeter.award(meter, "Interrupt", 0)
			expect(rankId(meter)).to.equal("B")
		end)

		it("gives diminishing returns for repeated events inside the window", function()
			local meter = StyleMeter.new(StyleConfig)
			local base = StyleConfig.Events.Kill.Points
			local multipliers = StyleConfig.Repetition.Multipliers
			expect(StyleMeter.award(meter, "Kill", 0)).to.equal(base * multipliers[1])
			expect(StyleMeter.award(meter, "Kill", 1)).to.equal(base * multipliers[2])
			expect(StyleMeter.award(meter, "Kill", 2)).to.equal(base * multipliers[3])
			expect(StyleMeter.award(meter, "Kill", 3)).to.equal(base * multipliers[#multipliers])
			expect(StyleMeter.award(meter, "Kill", 4)).to.equal(base * multipliers[#multipliers])
			-- After the window the event is fresh again.
			expect(StyleMeter.award(meter, "Kill", 4 + StyleConfig.Repetition.Window + 0.1)).to.equal(base)
		end)

		it("values variety over spam", function()
			local spam = StyleMeter.new(StyleConfig)
			local varied = StyleMeter.new(StyleConfig)
			for i = 1, 4 do
				StyleMeter.award(spam, "Kill", i * 0.1)
			end
			for i, name in { "Kill", "AerialKill", "CloseRangeKill", "WeakpointKill" } do
				StyleMeter.award(varied, name, i * 0.1)
				StyleMeter.award(varied, "Kill", i * 0.1 + 0.05)
			end
			expect(varied.Value > spam.Value).to.equal(true)
		end)

		it("decays at the current rank's rate and drops only after the grace", function()
			local meter = StyleMeter.new(StyleConfig)
			StyleMeter.award(meter, "Parry", 0) -- 150 -> C
			local decay = StyleMeter.rank(meter).DecayPerSecond
			StyleMeter.step(meter, 0.1, 0.1)
			expect(meter.Value).to.be.near(150 - decay * 0.1, 1e-6)
			-- Below the C threshold but inside the grace: still C.
			expect(rankId(meter)).to.equal("C")
			StyleMeter.step(meter, 0.1, StyleConfig.RankDropGrace + 0.01)
			expect(rankId(meter)).to.equal("D")
		end)

		it("loses points when damaged and never goes negative", function()
			local meter = StyleMeter.new(StyleConfig)
			StyleMeter.award(meter, "Parry", 0)
			StyleMeter.damage(meter, 10)
			expect(meter.Value).to.equal(150 - 10 * StyleConfig.DamagePenaltyPerHealth)
			StyleMeter.damage(meter, 1000)
			expect(meter.Value).to.equal(0)
		end)

		it("multiplies score by the rank at the time of the award and caps the meter", function()
			local meter = StyleMeter.new(StyleConfig)
			for i = 1, 60 do
				StyleMeter.award(meter, "Parry", i * 10)
				StyleMeter.award(meter, "NoDamageEncounter", i * 10)
			end
			expect(meter.Value).to.equal(StyleConfig.MaxMeter)
			expect(rankId(meter)).to.equal("SSS")
			local before = meter.Score
			StyleMeter.award(meter, "Kill", 10000)
			expect(meter.Score - before).to.be.near(StyleConfig.Events.Kill.Points * 3, 1e-6)
		end)

		it("ignores unknown events", function()
			local meter = StyleMeter.new(StyleConfig)
			expect(StyleMeter.award(meter, "Nope", 0)).to.equal(0)
			expect(meter.Value).to.equal(0)
		end)
	end)
end
