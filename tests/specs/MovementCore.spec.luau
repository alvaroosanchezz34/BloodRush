local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementCore = require(ReplicatedStorage.Shared.Movement.MovementCore)
local MovementConfig = require(ReplicatedStorage.Shared.Config.MovementConfig)

local UP = Vector3.new(0, 1, 0)
local FORWARD = Vector3.new(0, 0, -1)
local FRAME_RATES = { 1 / 30, 1 / 60, 1 / 144, 1 / 240 }

local GROUND = MovementConfig.Ground
local AIR = MovementConfig.Air
local JUMP = MovementConfig.Jump
local SLIDE = MovementConfig.Slide
local DASH = MovementConfig.Dash
local WALL = MovementConfig.WallJump

local function makeInput(overrides)
	local input = MovementCore.emptyInput()
	for key, value in overrides or {} do
		input[key] = value
	end
	return input
end

local function horizontalSpeed(velocity)
	return Vector3.new(velocity.X, 0, velocity.Z).Magnitude
end

local AIR_ENV = { Ground = nil, WallNormal = nil, CanStand = true }

--[[
	Minimal world: infinite flat floor at Y = 0. Mirrors MovementController: the hover
	keeps a grounded body exactly on the floor, landing is detected one step ahead, and
	the floor stops a falling body (like the physics collision read-back).
]]
local function newSim(startHeight)
	local sim = {
		state = MovementCore.newState(),
		position = Vector3.new(0, startHeight or 0, 0),
		time = 0,
		events = {},
	}

	function sim.step(input, dt, environment)
		local env = environment
		if env == nil then
			local reach = if sim.state.Grounded
				then GROUND.SnapDistance
				else math.max(-sim.state.Velocity.Y, 0) * dt + 0.15
			local onGround = sim.position.Y <= reach
			env = { Ground = if onGround then { Normal = UP } else nil, WallNormal = nil, CanStand = true }
		end
		local result = MovementCore.step(sim.state, input, env, dt)
		local d = result.DisplacementVelocity
		if sim.state.Grounded and env.Ground then
			sim.position = Vector3.new(sim.position.X + d.X * dt, 0, sim.position.Z + d.Z * dt)
		else
			sim.position += d * dt
			if environment == nil and sim.position.Y < 0 then
				sim.position = Vector3.new(sim.position.X, 0, sim.position.Z)
				local v = sim.state.Velocity
				sim.state.Velocity = Vector3.new(v.X, 0, v.Z)
			end
		end
		sim.time += dt
		for _, event in result.Events do
			table.insert(sim.events, event.Name)
		end
		return result
	end

	function sim.run(seconds, dt, inputFn, environment)
		local steps = math.floor(seconds / dt + 0.5)
		for _ = 1, steps do
			sim.step(inputFn and inputFn(sim) or makeInput(), dt, environment)
		end
	end

	function sim.count(name)
		local count = 0
		for _, event in sim.events do
			if event == name then
				count += 1
			end
		end
		return count
	end

	return sim
end

-- Settles a sim on the floor so it starts grounded.
local function groundedSim(dt)
	local sim = newSim(0)
	sim.step(makeInput(), dt)
	assert(sim.state.Grounded, "sim failed to start grounded")
	sim.events = {}
	return sim
end

local function jumpApex(dt)
	local sim = groundedSim(dt)
	sim.step(makeInput({ JumpPressed = true, JumpHeld = true }), dt)
	local apex = sim.position.Y
	for _ = 1, math.ceil(3 / dt) do
		sim.step(makeInput({ JumpHeld = true }), dt)
		apex = math.max(apex, sim.position.Y)
		if sim.state.Grounded then
			break
		end
	end
	return apex
end

local function sprintDistance(dt)
	local sim = groundedSim(dt)
	sim.run(2, dt, function()
		return makeInput({ Move = FORWARD })
	end)
	return -sim.position.Z
end

local function dashDistance(dt)
	local sim = groundedSim(dt)
	local start = sim.position
	sim.step(makeInput({ DashPressed = true, Move = FORWARD }), dt)
	local steps = 1
	while sim.state.Mode == "Dashing" do
		sim.step(makeInput({ Move = FORWARD }), dt)
		steps += 1
	end
	return (sim.position - start).Magnitude, steps * dt
end

local function slideDistance(dt)
	local sim = groundedSim(dt)
	sim.step(makeInput({ SlidePressed = true, SlideHeld = true }), dt)
	-- 0.6 s in total, including the start step, at every frame rate.
	sim.run(0.6 - dt, dt, function()
		return makeInput({ SlideHeld = true })
	end)
	return -sim.position.Z
end

local function expectWithin(actual, expected, fraction)
	local tolerance = math.abs(expected) * fraction
	if math.abs(actual - expected) > tolerance then
		error(string.format("expected %.4f to be within %.1f%% of %.4f", actual, fraction * 100, expected), 2)
	end
end

return function()
	describe("ground movement", function()
		it("reaches run speed in MaxSpeed / Acceleration and never exceeds it from input", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			local reachTime = GROUND.MaxSpeed / GROUND.Acceleration
			local maxSeen = 0
			sim.run(2, dt, function(s)
				maxSeen = math.max(maxSeen, horizontalSpeed(s.state.Velocity))
				return makeInput({ Move = FORWARD })
			end)
			expect(maxSeen <= GROUND.MaxSpeed + 1e-6).to.equal(true)

			local timed = groundedSim(dt)
			timed.run(reachTime + dt, dt, function()
				return makeInput({ Move = FORWARD })
			end)
			expect(horizontalSpeed(timed.state.Velocity)).to.be.near(GROUND.MaxSpeed, 1e-6)
		end)

		it("stops quickly without input", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.run(0.5, dt, function()
				return makeInput({ Move = FORWARD })
			end)
			sim.run(GROUND.MaxSpeed / GROUND.Acceleration + 2 * dt, dt)
			expect(horizontalSpeed(sim.state.Velocity)).to.equal(0)
		end)

		it("stops without input after moving above run speed (no glide at MaxSpeed)", function()
			for _, dt in FRAME_RATES do
				local sim = groundedSim(dt)
				sim.state.Velocity = FORWARD * DASH.ExitSpeed
				sim.run(DASH.ExitSpeed / GROUND.Acceleration + 2 * dt, dt)
				expect(horizontalSpeed(sim.state.Velocity)).to.equal(0)
			end
		end)

		it("bleeds momentum above run speed gradually instead of cutting it", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.state.Velocity = FORWARD * 62
			sim.run(0.1, dt, function()
				return makeInput({ Move = FORWARD })
			end)
			local speed = horizontalSpeed(sim.state.Velocity)
			expect(speed > GROUND.MaxSpeed + 10).to.equal(true)
			expect(speed < 62).to.equal(true)
			sim.run(2, dt, function()
				return makeInput({ Move = FORWARD })
			end)
			expect(horizontalSpeed(sim.state.Velocity)).to.be.near(GROUND.MaxSpeed, 0.05)
		end)
	end)

	describe("air movement", function()
		it("preserves momentum above the air control speed", function()
			local dt = 1 / 60
			local sim = newSim(100)
			sim.state.Velocity = FORWARD * 40
			sim.run(0.5, dt, function()
				return makeInput({ Move = FORWARD })
			end, AIR_ENV)
			local expected = AIR.MaxControlSpeed + (40 - AIR.MaxControlSpeed) * math.exp(-AIR.Drag * 0.5)
			expect(horizontalSpeed(sim.state.Velocity)).to.be.near(expected, 0.05)
		end)

		it("cannot be accelerated past the control speed by input alone", function()
			local dt = 1 / 60
			local sim = newSim(1000)
			local maxSeen = 0
			sim.run(2, dt, function(s)
				maxSeen = math.max(maxSeen, horizontalSpeed(s.state.Velocity))
				return makeInput({ Move = FORWARD })
			end, AIR_ENV)
			expect(maxSeen <= AIR.MaxControlSpeed + 1e-6).to.equal(true)
			expect(maxSeen).to.be.near(AIR.MaxControlSpeed, 1e-6)
		end)

		it("caps the fall speed", function()
			local sim = newSim(10000)
			sim.run(5, 1 / 60, nil, AIR_ENV)
			expect(sim.state.Velocity.Y).to.be.near(-AIR.MaxFallSpeed, 1e-6)
		end)
	end)

	describe("jump", function()
		it("reaches the analytic apex height v^2 / 2g", function()
			local expected = JUMP.Velocity ^ 2 / (2 * AIR.Gravity)
			expectWithin(jumpApex(1 / 60), expected, 0.02)
		end)

		it("allows a ground jump inside the coyote window", function()
			local dt = 1 / 120
			local sim = groundedSim(dt)
			sim.step(makeInput(), dt, AIR_ENV) -- walked off a ledge
			sim.run(JUMP.CoyoteTime - 0.03, dt, nil, AIR_ENV)
			sim.step(makeInput({ JumpPressed = true, JumpHeld = true }), dt, AIR_ENV)
			expect(sim.count("Jump")).to.equal(1)
			expect(sim.count("AirJump")).to.equal(0)
			expect(sim.state.AirJumpsLeft).to.equal(JUMP.AirJumps)
		end)

		it("uses the air jump after the coyote window", function()
			local dt = 1 / 120
			local sim = groundedSim(dt)
			sim.step(makeInput(), dt, AIR_ENV)
			sim.run(JUMP.CoyoteTime + 0.03, dt, nil, AIR_ENV)
			sim.step(makeInput({ JumpPressed = true, JumpHeld = true }), dt, AIR_ENV)
			expect(sim.count("Jump")).to.equal(0)
			expect(sim.count("AirJump")).to.equal(1)
		end)

		it("buffers a jump pressed shortly before landing", function()
			local dt = 1 / 120
			-- Dry run to find the landing time from a 6-stud drop.
			local probe = newSim(6)
			probe.state.AirJumpsLeft = 0
			while not probe.state.Grounded do
				probe.step(makeInput(), dt)
			end
			local landingTime = probe.time

			local sim = newSim(6)
			sim.state.AirJumpsLeft = 0
			local pressAt = landingTime - (JUMP.BufferTime - 0.03)
			local pressed = false
			while sim.time < landingTime + 0.05 do
				local press = not pressed and sim.time >= pressAt
				pressed = pressed or press
				sim.step(makeInput({ JumpPressed = press, JumpHeld = press }), dt)
			end
			-- A 6-stud drop lands faster than LandingDipSpeedThreshold: either landing event counts.
			expect(sim.count("Land") + sim.count("LandHard")).to.equal(1)
			expect(sim.count("Jump")).to.equal(1)
			expect(sim.state.Velocity.Y > 0).to.equal(true)
		end)

		it("does not buffer a jump pressed too early", function()
			local dt = 1 / 120
			local sim = newSim(6)
			sim.state.AirJumpsLeft = 0
			sim.step(makeInput({ JumpPressed = true, JumpHeld = true }), dt)
			while not sim.state.Grounded do
				sim.step(makeInput(), dt)
			end
			expect(sim.count("Jump")).to.equal(0)
		end)

		it("allows exactly AirJumps air jumps, refilled on landing", function()
			local dt = 1 / 60
			local sim = newSim(500)
			for _ = 1, JUMP.AirJumps + 2 do
				sim.step(makeInput({ JumpPressed = true }), dt, AIR_ENV)
				sim.run(0.1, dt, nil, AIR_ENV)
			end
			expect(sim.count("AirJump")).to.equal(JUMP.AirJumps)
			expect(sim.state.AirJumpsLeft).to.equal(0)
			-- The extra presses are buffered; let the buffer expire or landing would jump again.
			sim.run(JUMP.BufferTime + 0.05, dt, nil, AIR_ENV)
			sim.state.Velocity = Vector3.new(0, -5, 0) -- falling onto the floor
			sim.step(makeInput(), dt, { Ground = { Normal = UP }, WallNormal = nil, CanStand = true })
			expect(sim.state.Grounded).to.equal(true)
			expect(sim.state.AirJumpsLeft).to.equal(JUMP.AirJumps)
		end)

		it("only shortens jumps on early release when ReleaseCutMultiplier < 1", function()
			local dt = 1 / 60
			local config = table.clone(MovementConfig)
			config.Jump = table.clone(MovementConfig.Jump)
			config.Jump.ReleaseCutMultiplier = 0.5
			local state = MovementCore.newState(config)
			local ground = { Ground = { Normal = UP }, WallNormal = nil, CanStand = true }
			MovementCore.step(state, makeInput(), ground, dt, config)
			MovementCore.step(state, makeInput({ JumpPressed = true, JumpHeld = true }), ground, dt, config)
			local before = state.Velocity.Y
			MovementCore.step(state, makeInput({ JumpHeld = false }), AIR_ENV, dt, config)
			expect(state.Velocity.Y < before * 0.6).to.equal(true)
		end)
	end)

	describe("slide", function()
		it("starts at entry speed and keeps it with low friction", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.step(makeInput({ SlidePressed = true, SlideHeld = true, Move = FORWARD }), dt)
			expect(sim.count("SlideStart")).to.equal(1)
			expect(sim.state.Mode).to.equal("Sliding")
			expect(sim.state.Crouched).to.equal(true)
			expect(horizontalSpeed(sim.state.Velocity)).to.be.near(
				SLIDE.EntrySpeed * math.exp(-SLIDE.Friction * dt),
				1e-6
			)
		end)

		it("ends below the sustain speed and stays crouched while held", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.step(makeInput({ SlidePressed = true, SlideHeld = true }), dt)
			local started = sim.time
			while sim.state.Mode == "Sliding" and sim.time < 5 do
				sim.step(makeInput({ SlideHeld = true }), dt)
			end
			local duration = sim.time - started
			local expected = math.log(SLIDE.EntrySpeed / SLIDE.MinSustainSpeed) / SLIDE.Friction
			expectWithin(duration, expected, 0.05)
			expect(sim.state.Crouched).to.equal(true)
			sim.run(0.5, dt, function()
				return makeInput({ SlideHeld = true, Move = FORWARD })
			end)
			-- Speed above CrouchSpeed decays exponentially toward it.
			expect(horizontalSpeed(sim.state.Velocity)).to.be.near(SLIDE.CrouchSpeed, 0.05)
		end)

		it("does not gain speed from steering", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.step(makeInput({ SlidePressed = true, SlideHeld = true }), dt)
			local before = horizontalSpeed(sim.state.Velocity)
			sim.step(makeInput({ SlideHeld = true, Move = Vector3.new(1, 0, 0) }), dt)
			expect(horizontalSpeed(sim.state.Velocity) <= before + 1e-6).to.equal(true)
		end)

		it("keeps momentum on slide-jump", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.step(makeInput({ SlidePressed = true, SlideHeld = true }), dt)
			sim.run(0.1, dt, function()
				return makeInput({ SlideHeld = true })
			end)
			local before = horizontalSpeed(sim.state.Velocity)
			sim.step(makeInput({ JumpPressed = true, JumpHeld = true, SlideHeld = true }), dt)
			expect(sim.count("SlideEnd")).to.equal(1)
			expect(sim.state.Mode).to.equal("Airborne")
			expect(horizontalSpeed(sim.state.Velocity) >= before * 0.99).to.equal(true)
		end)

		it("stays crouched under a low ceiling after releasing slide", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			local blocked = { Ground = { Normal = UP }, WallNormal = nil, CanStand = false }
			sim.step(makeInput({ SlidePressed = true, SlideHeld = true }), dt, blocked)
			sim.step(makeInput(), dt, blocked)
			expect(sim.state.Mode).to.equal("Grounded")
			expect(sim.state.Crouched).to.equal(true)
			local open = { Ground = { Normal = UP }, WallNormal = nil, CanStand = true }
			sim.step(makeInput(), dt, open)
			expect(sim.state.Crouched).to.equal(false)
		end)

		it("accelerates down slopes", function()
			local dt = 1 / 60
			local slope = math.rad(30)
			-- Normal of a slope descending toward -Z.
			local normal = Vector3.new(0, math.cos(slope), -math.sin(slope))
			local env = { Ground = { Normal = normal }, WallNormal = nil, CanStand = true }
			local sim = newSim(0)
			sim.step(makeInput(), dt, env)
			sim.step(makeInput({ SlidePressed = true, SlideHeld = true, Move = FORWARD }), dt, env)
			local before = horizontalSpeed(sim.state.Velocity)
			sim.run(0.5, dt, function()
				return makeInput({ SlideHeld = true })
			end, env)
			local after = horizontalSpeed(sim.state.Velocity)
			expect(after > before).to.equal(true)
			expect(after <= SLIDE.MaxSlopeSpeed + 1e-6).to.equal(true)
		end)
	end)

	describe("dash", function()
		it("covers Speed x Duration plus the exit speed for the rest of the last step", function()
			local dt = 1 / 60
			local distance, elapsed = dashDistance(dt)
			local expected = DASH.Speed * DASH.Duration + DASH.ExitSpeed * (elapsed - DASH.Duration)
			expectWithin(distance, expected, 0.01)
		end)

		it("is horizontal and consumes one charge", function()
			local dt = 1 / 60
			local sim = newSim(100)
			sim.state.Velocity = Vector3.new(0, -30, 0)
			sim.step(makeInput({ DashPressed = true, Move = FORWARD }), dt, AIR_ENV)
			expect(sim.state.Mode).to.equal("Dashing")
			expect(sim.state.Velocity.Y).to.equal(0)
			expect(horizontalSpeed(sim.state.Velocity)).to.be.near(DASH.Speed, 1e-6)
			expect(math.floor(sim.state.DashCharges)).to.equal(DASH.Charges - 1)
		end)

		it("exits at ExitSpeed", function()
			local dt = 1 / 60
			local sim = newSim(1000)
			sim.step(makeInput({ DashPressed = true, Move = FORWARD }), dt, AIR_ENV)
			while sim.state.Mode == "Dashing" do
				sim.step(makeInput(), dt, AIR_ENV)
			end
			expect(horizontalSpeed(sim.state.Velocity)).to.be.near(DASH.ExitSpeed, 0.5)
		end)

		it("cannot dash without charges and recharges over time", function()
			local dt = 1 / 60
			local sim = newSim(1000)
			sim.state.DashCharges = 0
			sim.step(makeInput({ DashPressed = true, Move = FORWARD }), dt, AIR_ENV)
			expect(sim.count("Dash")).to.equal(0)
			sim.run(DASH.RechargeTime, dt, nil, AIR_ENV)
			sim.step(makeInput({ DashPressed = true, Move = FORWARD }), dt, AIR_ENV)
			expect(sim.count("Dash")).to.equal(1)
		end)

		it("dashes toward the look direction without move input", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			sim.step(makeInput({ DashPressed = true, Forward = Vector3.new(1, 0, 0) }), dt)
			expect(sim.state.Velocity.X).to.be.near(DASH.Speed, 1e-6)
		end)
	end)

	describe("impulses", function()
		it("an upward impulse lifts a grounded body and is not cancelled by the hover", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			MovementCore.applyImpulse(sim.state, Vector3.new(0, 40, 10))
			expect(sim.state.Grounded).to.equal(false)
			sim.step(makeInput(), dt)
			expect(sim.position.Y > 0).to.equal(true)
			expect(sim.state.Mode).to.equal("Airborne")
			-- Apex follows the normal ballistic arc of the impulse.
			local apex = 0
			sim.run(1, dt, function(s)
				apex = math.max(apex, s.position.Y)
				return makeInput()
			end)
			expectWithin(apex, 40 ^ 2 / (2 * AIR.Gravity), 0.05)
		end)

		it("a horizontal impulse on the ground keeps the body grounded", function()
			local dt = 1 / 60
			local sim = groundedSim(dt)
			MovementCore.applyImpulse(sim.state, Vector3.new(-26, 0, 0))
			sim.step(makeInput(), dt)
			expect(sim.state.Grounded).to.equal(true)
			expect(horizontalSpeed(sim.state.Velocity) > 20).to.equal(true)
		end)
	end)

	describe("wall jump", function()
		local function wallEnv(normal)
			return { Ground = nil, WallNormal = normal, CanStand = true }
		end

		it("pushes away from the wall and up", function()
			local dt = 1 / 60
			local sim = newSim(100)
			sim.state.Velocity = Vector3.new(-10, -5, -15) -- moving into a wall whose normal is +X
			sim.step(makeInput({ JumpPressed = true }), dt, wallEnv(Vector3.new(1, 0, 0)))
			expect(sim.count("WallJump")).to.equal(1)
			-- Air drag already acts within the jump step, hence the small tolerance.
			expect(sim.state.Velocity.X).to.be.near(WALL.AwayVelocity, 0.1)
			expect(sim.state.Velocity.Z).to.be.near(-15, 0.1) -- tangential momentum kept
			expect(sim.state.Velocity.Y).to.be.near(WALL.UpVelocity - AIR.Gravity * dt, 1e-6)
		end)

		it("is limited to MaxPerAirtime, then falls back to the air jump", function()
			local dt = 1 / 60
			local sim = newSim(100)
			for _ = 1, WALL.MaxPerAirtime + 1 do
				sim.step(makeInput({ JumpPressed = true }), dt, wallEnv(Vector3.new(1, 0, 0)))
			end
			expect(sim.count("WallJump")).to.equal(WALL.MaxPerAirtime)
			expect(sim.count("AirJump")).to.equal(1)
		end)

		it("ignores surfaces that are not steep enough to be walls", function()
			local dt = 1 / 60
			local sim = newSim(100)
			local slopeNormal = Vector3.new(0.5, math.sqrt(0.75), 0)
			sim.step(makeInput({ JumpPressed = true }), dt, wallEnv(slopeNormal))
			expect(sim.count("WallJump")).to.equal(0)
			expect(sim.count("AirJump")).to.equal(1)
		end)
	end)

	describe("frame-rate independence", function()
		it("keeps jump apex within 3% across 30-240 FPS", function()
			local reference = jumpApex(1 / 240)
			for _, dt in FRAME_RATES do
				expectWithin(jumpApex(dt), reference, 0.03)
			end
		end)

		it("keeps sprint distance within 3% across 30-240 FPS", function()
			local reference = sprintDistance(1 / 240)
			for _, dt in FRAME_RATES do
				expectWithin(sprintDistance(dt), reference, 0.03)
			end
		end)

		it("keeps slide distance within 3% across 30-240 FPS", function()
			local reference = slideDistance(1 / 240)
			for _, dt in FRAME_RATES do
				expectWithin(slideDistance(dt), reference, 0.03)
			end
		end)

		it("keeps dash distance within 3% across 30-240 FPS", function()
			for _, dt in FRAME_RATES do
				local distance, elapsed = dashDistance(dt)
				local expected = DASH.Speed * DASH.Duration + DASH.ExitSpeed * (elapsed - DASH.Duration)
				expectWithin(distance, expected, 0.03)
			end
		end)
	end)
end
