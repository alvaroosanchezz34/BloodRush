local Engine = require("../harness/Engine")
local check = require("../harness/check")

local DT = 1 / 30

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local CellMotion = sandbox:Require("Shared/Simulation/CellMotion")

	local function motion(x: number, z: number, mass: number?): any
		return { X = x, Z = z, VX = 0, VZ = 0, Mass = mass or Config.Cell.StartMass }
	end
	-- Distance from the centre of the arena to the farthest point of the cell.
	local function reach(state: any): number
		return math.sqrt(state.X ^ 2 + state.Z ^ 2) + CellMath.radius(state.Mass)
	end
	local function speed(state: any): number
		return math.sqrt(state.VX ^ 2 + state.VZ ^ 2)
	end

	test("bigger cells are slower, down to the minimum speed", function()
		check.near(CellMath.maxSpeed(Config.Cell.StartMass), Config.Cell.BaseSpeed, 1e-9)
		local previous = math.huge
		for mass = Config.Cell.StartMass, Config.Cell.MaxMass, 100 do
			local current = CellMath.maxSpeed(mass)
			check.that(current <= previous and current >= Config.Cell.MinSpeed, `speed at mass {mass}`)
			previous = current
		end
	end)

	test("the area of a cell is proportional to its mass", function()
		check.near((CellMath.radius(400) / CellMath.radius(100)) ^ 2, 4, 1e-9)
	end)

	test("a cell reaches its top speed quickly and never exceeds it", function()
		local state = motion(0, 0)
		local top = CellMath.maxSpeed(state.Mass)
		for tick = 1, 60 do
			CellMotion.step(state, 1, 0, DT)
			check.that(speed(state) <= top + 1e-9, `too fast at tick {tick}`)
			if tick == 10 then
				check.that(speed(state) > 0.9 * top, "still slow after a third of a second")
			end
		end
	end)

	test("half the throttle gives half the speed, and none stops the cell", function()
		local state = motion(0, 0)
		for _ = 1, 60 do
			CellMotion.step(state, 0, 0.5, DT)
		end
		check.near(state.VZ, CellMath.maxSpeed(state.Mass) / 2, 0.01)
		for _ = 1, 60 do
			CellMotion.step(state, 0, 0, DT)
		end
		check.near(speed(state), 0, 0.01)
	end)

	test("no cell can leave the arena, whatever its size and direction", function()
		for _, mass in { Config.Cell.StartMass, 500, Config.Cell.MaxMass } do
			for degrees = 0, 350, 10 do
				local state = motion(0, 0, mass)
				local x, z = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
				for _ = 1, 2400 do
					CellMotion.step(state, x, z, DT)
					check.that(reach(state) <= Config.Arena.Radius + 1e-6, `mass {mass} left the arena`)
				end
				check.near(reach(state), Config.Arena.Radius, 0.01, `mass {mass} at the border`)
			end
		end
	end)

	test("a cell slides along the border instead of sticking to it", function()
		local state = motion(Config.Arena.Radius - CellMath.radius(20), 0)
		for _ = 1, 30 do
			CellMotion.step(state, math.sqrt(0.5), math.sqrt(0.5), DT)
		end
		check.that(state.Z > 15, `only advanced {state.Z} studs along the border`)
	end)

	test("a cell that grows next to the border is pushed inside", function()
		local state = motion(Config.Arena.Radius - CellMath.radius(20), 0)
		state.Mass = 2000
		CellMotion.step(state, 0, 0, DT)
		check.near(reach(state), Config.Arena.Radius, 1e-6)
	end)

	test("a big cell loses mass little by little and a new one never does", function()
		local big, new = motion(0, 0, Config.Cell.StartMass + 1000), motion(0, 0)
		for _ = 1, 60 / DT do
			CellMotion.step(big, 0, 0, DT)
			CellMotion.step(new, 0, 0, DT)
		end
		local expected = 1000 * math.exp(-Config.Cell.DecayRate * 60)
		check.near(big.Mass - Config.Cell.StartMass, expected, 0.1, "what is left after a minute")
		check.equal(new.Mass, Config.Cell.StartMass)
	end)
end
