local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local Joystick = sandbox:Require("Client/Input/Joystick")
	local CameraMath = sandbox:Require("Client/View/CameraMath")

	local JOYSTICK = Config.Input.Joystick
	local CAMERA = Config.Camera

	local function length(x: number, z: number): number
		return math.sqrt(x * x + z * z)
	end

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
			check.near(CameraMath.visibleHeight(CameraMath.altitude(100, aspect)), height, 1e-9)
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

	-- What the controls ask for, with the real controller of a client that is not connected

	local function controller(options: any): (any, any, any)
		local engine = Engine.new({ Wild = false })
		engine:StartServer()
		local client = engine:Join(options)
		engine:Run(0.5)
		local input = client:Require("Client/Controllers/InputController")
		input:SetEnabled(true)
		return engine, client, input
	end

	local function body(places: { { number } }): any
		local Body = sandbox:Require("Shared/Simulation/Body")
		local group = Body.new()
		for _, place in places do
			Body.add(group, place[1], place[2], place[3], 0)
		end
		return group
	end

	test("the cursor points at a place of the arena", function()
		local _, client, input = controller({ Screen = roblox.Vector2.new(1600, 900) })
		client.Camera.CFrame = CameraMath.cframe(40, -70, CameraMath.altitude(90, 16 / 9))
		client.Mouse = roblox.Vector2.new(1600, 900)
		local x, z = input:GetTarget(body({ { 0, 0, 20 } }))
		check.near(x, 120, 0.01)
		check.near(z, -25, 0.01)
	end)

	test("the joystick asks for the speed that its distance means", function()
		local _, client, input = controller({ Screen = roblox.Vector2.new(844, 390), Touch = true })
		local finger = client:Touch(150, 200)
		local group = body({ { 100, 50, 400 } })
		local radius = CellMath.radius(400)
		local x, z = input:GetTarget(group)
		check.near(length(x - 100, z - 50), 0, 1e-9, "a finger that has not moved")
		finger:Move(150 + 500, 200)
		x, z = input:GetTarget(group)
		check.near(x - 100, Config.Cell.FullSpeed * radius, 1e-6, "at full speed")
		check.near(z - 50, 0, 1e-6)
		finger:Lift()
		x, z = input:GetTarget(group)
		check.near(length(x - 100, z - 50), 0, 1e-9, "after lifting the finger")
	end)

	test("with the joystick, the cells of a group go to the same place", function()
		local _, client, input = controller({ Screen = roblox.Vector2.new(844, 390), Touch = true })
		client:Touch(150, 200):Move(150, 700)
		local group = body({ { 0, 0, 200 }, { 80, 0, 200 } })
		local x, z = input:GetTarget(group)
		check.near(x, 40, 1e-6)
		-- Far enough for both to go at full speed and get closer to each other.
		check.that(z > Config.Cell.FullSpeed * CellMath.radius(200) + 40, `the place is only {z} studs away`)
	end)

	test("keys and mouse buttons do each action once, and throwing repeats", function()
		local KeyCode, UserInputType = roblox.Enum.KeyCode, roblox.Enum.UserInputType
		local _, client, input = controller({})
		for _, key in { KeyCode.Space, UserInputType.MouseButton1 } :: { any } do
			client:Press(key)
			check.equal(table.concat({ input:TakeActions() }, " "), "1 0", tostring(key))
			check.equal(table.concat({ input:TakeActions() }, " "), "0 0", "a second time")
		end
		for _, key in { KeyCode.W, KeyCode.E, UserInputType.MouseButton2 } :: { any } do
			local release = client:Hold(key)
			check.equal(table.concat({ input:TakeActions() }, " "), "2 2", tostring(key))
			check.equal(table.concat({ input:TakeActions() }, " "), "0 2", "while it is held")
			release()
			check.equal(table.concat({ input:TakeActions() }, " "), "0 0", "once released")
			client:Press(key)
			check.equal(table.concat({ input:TakeActions() }, " "), "2 0", "a very short press")
		end
	end)

	test("keys that belong to a text box or to the interface do nothing", function()
		local _, client, input = controller({})
		client:Hold(roblox.Enum.KeyCode.Space, true)
		client:Hold(roblox.Enum.KeyCode.W, true)
		check.equal(table.concat({ input:TakeActions() }, " "), "0 0")
	end)

	test("nothing stays pressed when the controls are turned off", function()
		local _, client, input = controller({})
		client:Hold(roblox.Enum.KeyCode.W)
		client:Press(roblox.Enum.KeyCode.Space)
		input:SetEnabled(false)
		check.equal(table.concat({ input:TakeActions() }, " "), "0 0")
		client:Press(roblox.Enum.KeyCode.Space)
		check.equal(table.concat({ input:TakeActions() }, " "), "0 0", "while they are off")
	end)

	test("the controls follow the device in use", function()
		local engine, client, input = controller({})
		check.equal(input.Scheme, "Pointer")
		client:SetTouch(true)
		engine:Run(0.1)
		check.equal(input.Scheme, "Touch")
		client:SetDevice("Gamepad")
		check.equal(input.Scheme, "Gamepad")
		client:SetTouch(false)
		check.equal(input.Scheme, "Pointer")
	end)
end
