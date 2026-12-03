local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatRules = require(ReplicatedStorage.Shared.Combat.CombatRules)
local CombatConfig = require(ReplicatedStorage.Shared.Config.CombatConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Config.WeaponConfig)

local FORWARD = Vector3.new(0, 0, -1)

return function()
	describe("parseFire", function()
		it("accepts a well-formed request and normalises the direction", function()
			local request = CombatRules.parseFire("Rift6", Vector3.new(1, 2, 3), Vector3.new(0, 0, -1.05), 10.5, 3)
			expect(request).to.be.ok()
			expect(request.Direction.Magnitude).to.be.near(1, 1e-6)
			expect(request.ShotIndex).to.equal(3)
		end)

		it("rejects unknown weapons and wrong argument types", function()
			expect(CombatRules.parseFire("Railgun", Vector3.zero, FORWARD, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire(nil, Vector3.zero, FORWARD, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", "here", FORWARD, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, { X = 0 }, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, FORWARD, "now", 0)).never.to.be.ok()
		end)

		it("rejects NaN, infinite and out-of-world vectors", function()
			local nan = 0 / 0
			expect(CombatRules.parseFire("Rift6", Vector3.new(nan, 0, 0), FORWARD, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.new(math.huge, 0, 0), FORWARD, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.new(2e6, 0, 0), FORWARD, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, Vector3.new(0, nan, -1), 0, 0)).never.to.be.ok()
		end)

		it("rejects non-unit directions and invalid shot indices", function()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, FORWARD * 5, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, Vector3.zero, 0, 0)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, FORWARD, 0, 1.5)).never.to.be.ok()
			expect(CombatRules.parseFire("Rift6", Vector3.zero, FORWARD, 0, -1)).never.to.be.ok()
		end)
	end)

	describe("fire validation", function()
		it("enforces the fire interval with tolerance", function()
			local interval = WeaponConfig.Rift6.FireInterval
			local tolerance = CombatConfig.Validation.FireIntervalTolerance
			expect(CombatRules.fireIntervalOk(nil, 0, interval, tolerance)).to.equal(true)
			expect(CombatRules.fireIntervalOk(0, interval * tolerance, interval, tolerance)).to.equal(true)
			expect(CombatRules.fireIntervalOk(0, interval * tolerance * 0.9, interval, tolerance)).to.equal(false)
		end)

		it("rejects shots from impossible origins", function()
			local max = CombatConfig.Validation.MaxShotOriginDeviation
			local head = Vector3.new(10, 5, 10)
			expect(CombatRules.originOk(head + Vector3.new(max - 0.1, 0, 0), head, max)).to.equal(true)
			expect(CombatRules.originOk(head + Vector3.new(max + 0.1, 0, 0), head, max)).to.equal(false)
		end)
	end)

	describe("spreadDirections", function()
		it("returns the aim direction for a precise weapon", function()
			local dirs = CombatRules.spreadDirections(FORWARD, 0, 1, 7, 1)
			expect(#dirs).to.equal(1)
			expect((dirs[1] - FORWARD).Magnitude).to.be.near(0, 1e-6)
		end)

		it("keeps every pellet inside the spread cone", function()
			local cfg = WeaponConfig.Breach12
			local limit = math.cos(math.rad(cfg.SpreadDegrees)) - 1e-6
			for shot = 1, 50 do
				local dirs = CombatRules.spreadDirections(FORWARD, cfg.SpreadDegrees, cfg.Pellets, 1234, shot)
				expect(#dirs).to.equal(cfg.Pellets)
				for _, dir in dirs do
					expect(dir.Magnitude).to.be.near(1, 1e-6)
					expect(dir:Dot(FORWARD) >= limit).to.equal(true)
				end
			end
		end)

		it("is deterministic per (seed, shot) and varies between shots", function()
			local a = CombatRules.spreadDirections(FORWARD, 7, 10, 99, 4)
			local b = CombatRules.spreadDirections(FORWARD, 7, 10, 99, 4)
			local c = CombatRules.spreadDirections(FORWARD, 7, 10, 99, 5)
			local different = false
			for index = 1, 10 do
				expect((a[index] - b[index]).Magnitude).to.be.near(0, 1e-9)
				if (a[index] - c[index]).Magnitude > 1e-3 then
					different = true
				end
			end
			expect(different).to.equal(true)
		end)

		it("works when aiming straight up", function()
			local dirs = CombatRules.spreadDirections(Vector3.yAxis, 7, 10, 5, 1)
			for _, dir in dirs do
				expect(dir.Y > 0.99).to.equal(true)
			end
		end)
	end)

	describe("damage multipliers", function()
		it("applies shotgun falloff between start and end distance", function()
			local falloff = WeaponConfig.Breach12.Falloff
			expect(CombatRules.falloffMultiplier(0, falloff)).to.equal(1)
			expect(CombatRules.falloffMultiplier(falloff.StartDistance, falloff)).to.equal(1)
			local mid = (falloff.StartDistance + falloff.EndDistance) / 2
			expect(CombatRules.falloffMultiplier(mid, falloff)).to.be.near((1 + falloff.MinMultiplier) / 2, 1e-6)
			expect(CombatRules.falloffMultiplier(500, falloff)).to.equal(falloff.MinMultiplier)
			expect(CombatRules.falloffMultiplier(500, nil)).to.equal(1)
		end)

		it("scales splash from full at the centre to the minimum at the edge", function()
			local p = WeaponConfig.Gravemaker.Projectile
			expect(CombatRules.splashMultiplier(0, p.SplashRadius, p.SplashMinMultiplier)).to.equal(1)
			expect(CombatRules.splashMultiplier(p.SplashRadius, p.SplashRadius, p.SplashMinMultiplier)).to.be.near(
				p.SplashMinMultiplier,
				1e-6
			)
			expect(CombatRules.splashMultiplier(p.SplashRadius + 0.01, p.SplashRadius, p.SplashMinMultiplier)).to.equal(
				0
			)
		end)
	end)

	describe("parry", function()
		local parry = CombatConfig.Parry

		it("accepts inside the window before the active frame and during it", function()
			local windup, active = 0.45, 0.12
			expect(CombatRules.parryTimingOk(windup - parry.Window, windup, active, parry.Window, 0)).to.equal(true)
			expect(CombatRules.parryTimingOk(windup + active * 0.5, windup, active, parry.Window, 0)).to.equal(true)
		end)

		it("rejects early and late parries", function()
			local windup, active = 0.45, 0.12
			expect(CombatRules.parryTimingOk(0, windup, active, parry.Window, 0)).to.equal(false)
			expect(CombatRules.parryTimingOk(windup + active + 0.01, windup, active, parry.Window, 0)).to.equal(false)
		end)

		it("widens the window by the latency compensation only", function()
			local windup, active = 0.6, 0.35
			local early = windup - parry.Window - parry.MaxLatencyCompensation
			expect(CombatRules.parryTimingOk(early, windup, active, parry.Window, parry.MaxLatencyCompensation)).to.equal(
				true
			)
			expect(CombatRules.parryTimingOk(early - 0.02, windup, active, parry.Window, parry.MaxLatencyCompensation)).to.equal(
				false
			)
		end)

		it("checks range and the front cone horizontally", function()
			local origin = Vector3.zero
			expect(CombatRules.inFrontCone(origin, FORWARD, Vector3.new(0, 3, -5), 7, 70)).to.equal(true)
			expect(CombatRules.inFrontCone(origin, FORWARD, Vector3.new(0, 0, 5), 7, 70)).to.equal(false)
			expect(CombatRules.inFrontCone(origin, FORWARD, Vector3.new(0, 0, -8), 7, 70)).to.equal(false)
		end)
	end)

	describe("distanceToRay", function()
		it("measures the closest distance to the segment", function()
			expect(CombatRules.distanceToRay(Vector3.zero, FORWARD, 100, Vector3.new(2, 0, -50))).to.be.near(2, 1e-6)
			expect(CombatRules.distanceToRay(Vector3.zero, FORWARD, 10, Vector3.new(0, 0, -13))).to.be.near(3, 1e-6)
			expect(CombatRules.distanceToRay(Vector3.zero, FORWARD, 10, Vector3.new(0, 0, 4))).to.be.near(4, 1e-6)
		end)
	end)

	describe("Blood Engine", function()
		it("heals more the closer the player is", function()
			local blood = CombatConfig.Blood
			expect(CombatRules.bloodHealFraction(blood.CloseRange, blood)).to.equal(blood.CloseHealFraction)
			expect(CombatRules.bloodHealFraction(blood.CloseRange + 1, blood)).to.equal(blood.MidHealFraction)
			expect(CombatRules.bloodHealFraction(blood.MidRange + 1, blood)).to.equal(blood.FarHealFraction)
		end)

		it("caps healing per second and refills over time", function()
			local perSecond = CombatConfig.Blood.MaxHealPerSecond
			local budget = CombatRules.newHealBudget(perSecond)
			expect(CombatRules.takeHeal(budget, perSecond * 3, 0)).to.equal(perSecond)
			expect(CombatRules.takeHeal(budget, 10, 0)).to.equal(0)
			expect(CombatRules.takeHeal(budget, perSecond, 0.5)).to.be.near(perSecond / 2, 1e-6)
			expect(CombatRules.takeHeal(budget, perSecond * 3, 10)).to.equal(perSecond)
			expect(CombatRules.takeHeal(budget, -5, 20)).to.equal(0)
		end)
	end)
end
