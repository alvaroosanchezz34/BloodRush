local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Freeze = require(ReplicatedStorage.Shared.Util.Freeze)

return function()
	describe("Freeze.deep", function()
		it("freezes nested tables", function()
			local value = Freeze.deep({ a = { b = { c = 1 } } })
			expect(table.isfrozen(value)).to.equal(true)
			expect(table.isfrozen(value.a)).to.equal(true)
			expect(table.isfrozen(value.a.b)).to.equal(true)
		end)

		it("makes writes error", function()
			local value = Freeze.deep({ a = 1 })
			expect(function()
				(value :: any).a = 2
			end).to.throw()
		end)

		it("returns non-table values unchanged", function()
			expect(Freeze.deep(5)).to.equal(5)
			expect(Freeze.deep("text")).to.equal("text")
		end)
	end)

	describe("shipping configuration", function()
		it("is frozen", function()
			local Config = ReplicatedStorage.Shared.Config
			for _, name in
				{
					"GameConfig",
					"MovementConfig",
					"CombatConfig",
					"WeaponConfig",
					"EnemyConfig",
					"StyleConfig",
					"AudioConfig",
					"InputConfig",
				}
			do
				local config = require(Config[name])
				expect(table.isfrozen(config)).to.equal(true)
			end
		end)
	end)
end
