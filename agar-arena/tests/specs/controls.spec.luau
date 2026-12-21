local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local PointerAim = sandbox:Require("Client/Input/PointerAim")
	local Joystick = sandbox:Require("Client/Input/Joystick")
	local CameraMath = sandbox:Require("Client/View/CameraMath")

	local JOYSTICK = Config.Input.Joystick
	local CAMERA = Config.Camera

	local function length(x: number, z: number): number
		return math.sqrt(x * x + z * z)
	end

	-- Mouse

	test("the cell goes towards the cursor and stops on it", function()
		local radius = 10
		check.equal(length(PointerAim.direction(1, 1, radius)), 0, "inside the dead zone")
		local x, z = PointerAim.direction(30, -40, radius)
		check.near(x, 0.6, 1e-9)
		check.near(z, -0.8, 1e-9)
		local previous = 0
		for distance = 0, 30 do
			local throttle = length(PointerAim.direction(distance, 0, radius))
			check.that(throttle >= previous and throttle <= 1 + 1e-9, `throttle at {distance} studs`)
			check.that(throttle - previous < 0.2, "the throttle jumps")
			previous = throttle
		end
		check.equal(previous, 1)
	end)

	-- Joystick

	test("the joystick has a size that suits the screen", function()
		local joystick = Joystick.new()
		for _, case in { { 200, JOYSTICK.MinRadius }, { 500, 75 }, { 3000, JOYSTICK.MaxRadius } } do
			joystick:Begin(0, 0, case[1])
			check.near(joystick.Radius, case[2], 1e-9)
		end
	end)

	test("the joystick gives a direction with a dead zone and a limit", function()
		local joystick = Joystick.new()
		joystick:Begin(300, 200, 400)
		check.equal(length(joystick:Direction()), 0, "before moving")
		joystick:Move(300 + joystick.Radius * JOYSTICK.Deadzone * 0.9, 200)
		check.equal(length(joystick:Direction()), 0, "inside the dead zone")
		joystick:Move(300, 200 + joystick.Radius)
		local x, y = joystick:Direction()
		check.near(x, 0, 1e-9)
		check.near(y, 1, 1e-9)
		joystick:End()
		check.equal(length(joystick:Direction()), 0, "after lifting the finger")
		joystick:Move(900, 900)
		check.equal(length(joystick:Direction()), 0, "moving without a finger")
	end)

	test("the joystick follows the finger, so turning back is immediate", function()
		local joystick = Joystick.new()
		joystick:Begin(300, 200, 400)
		joystick:Move(800, 200)
		check.near(joystick.KnobX - joystick.OriginX, joystick.Radius, 1e-6)
		joystick:Move(800 - 2 * joystick.Radius, 200)
		check.near((joystick:Direction()), -1, 1e-6)
	end)

	-- Camera

	test("the view grows with the cell, less than the cell itself", function()
		check.near(CameraMath.viewHeight(CellMath.radius(Config.Cell.StartMass)), CAMERA.BaseViewHeight, 1e-9)
		local previousView, previousShare = 0, 0
		for mass = Config.Cell.StartMass, Config.Cell.MaxMass, 100 do
			local radius = CellMath.radius(mass)
			local view = CameraMath.viewHeight(radius)
			check.that(view > previousView, "the view shrinks")
			check.that(radius / view > previousShare, "a bigger cell looks smaller")
			previousView, previousShare = view, radius / view
		end
		check.that(previousShare < 0.25, `the biggest cell fills {previousShare} of the screen height`)
	end)

	test("no screen shape sees farther than the reference", function()
		local tangent = math.tan(math.rad(CAMERA.FieldOfView) / 2)
		for _, aspect in { 0.46, 1, 4 / 3, 16 / 10, 16 / 9, 19.5 / 9, 21 / 9, 32 / 9 } do
			local height = 2 * CameraMath.altitude(100, aspect) * tangent
			check.that(height <= 100 + 1e-9, `{aspect}: sees {height} studs from top to bottom`)
			check.that(height * aspect <= 100 * CAMERA.ReferenceAspect + 1e-9, `{aspect}: sees too far to the sides`)
			check.that(
				height >= 100 - 1e-9 or height * aspect >= 100 * CAMERA.ReferenceAspect - 1e-9,
				`{aspect}: sees less than it could`
			)
		end
	end)

	test("right and down on screen are +X and +Z in the world", function()
		local camera = roblox.Instance.new("Camera")
		camera.ViewportSize = roblox.Vector2.new(1600, 900)
		camera.FieldOfView = CAMERA.FieldOfView
		camera.CFrame = CameraMath.cframe(40, -70, CameraMath.altitude(90, 16 / 9))
		for _, case in { { 800, 450, 40, -70 }, { 1600, 450, 120, -70 }, { 800, 900, 40, -25 }, { 0, 0, -40, -115 } } do
			local x, z = CameraMath.floorPoint(camera:ViewportPointToRay(case[1], case[2]))
			check.near(x, case[3], 0.01, `x at pixel {case[1]}, {case[2]}`)
			check.near(z, case[4], 0.01, `z at pixel {case[1]}, {case[2]}`)
		end
	end)
end
