--!strict
--[[
	MovementCore
	Pure movement simulation: step(state, input, environment, dt) advances the state
	and returns the velocity to apply during this step plus gameplay events.

	It never touches the 3D world. The MovementController (client) gathers the input,
	queries the world (ground/walls/ceiling) into an Environment table, calls step(),
	and applies the result to the character. Tests drive it with fake environments.

	Conventions
	  * Velocity is world space, studs/s. Y is up.
	  * While grounded, vertical velocity is 0 here; the controller adds a hover
	    correction that keeps the body at its step height above the ground.
	  * StepResult.DisplacementVelocity is the AVERAGE velocity over the step. Using it
	    for integration makes jump arcs and accelerations independent of frame rate.
]]

local MovementConfig = require(script.Parent.Parent.Config.MovementConfig)

export type Mode = "Grounded" | "Airborne" | "Sliding" | "Dashing"

export type Input = {
	Move: Vector3, -- world-space horizontal wish vector, magnitude 0..1
	Forward: Vector3, -- horizontal look direction (used when there is no move input)
	JumpPressed: boolean, -- pressed since the previous step
	JumpHeld: boolean,
	SlidePressed: boolean,
	SlideHeld: boolean,
	DashPressed: boolean,
}

export type Environment = {
	Ground: { Normal: Vector3 }?, -- walkable ground within reach of the hover probe
	WallNormal: Vector3?, -- nearest wall within wall-jump range (only queried while airborne)
	CanStand: boolean, -- false when a ceiling blocks the standing body
}

export type State = {
	Mode: Mode,
	Velocity: Vector3,
	Grounded: boolean,
	Crouched: boolean,
	GroundNormal: Vector3,
	TimeSinceGrounded: number,
	CoyoteAvailable: boolean,
	JumpBuffer: number,
	JumpCutAvailable: boolean,
	SnapSuppress: number,
	AirJumpsLeft: number,
	WallJumpsLeft: number,
	DashCharges: number, -- fractional: the integer part is usable
	DashTimeLeft: number,
	DashDirection: Vector3,
}

export type Event = {
	Name: string, -- Jump, AirJump, WallJump, Dash, SlideStart, SlideEnd, Land, LandHard
	Value: number,
}

export type StepResult = {
	DisplacementVelocity: Vector3,
	Events: { Event },
}

type Config = typeof(MovementConfig)

local UP = Vector3.yAxis
-- After a jump the ground probe is ignored this long so the hover does not re-snap.
local JUMP_SNAP_SUPPRESS = 0.12
-- An airborne body moving up faster than this cannot land (e.g. jumping past a ledge).
local LAND_MAX_UP_SPEED = 1
local EPSILON = 1e-4

local MovementCore = {}

-- Helpers -------------------------------------------------------------------

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function flatUnit(vector: Vector3): Vector3
	local flattened = flat(vector)
	local magnitude = flattened.Magnitude
	if magnitude < EPSILON then
		return Vector3.new(0, 0, -1)
	end
	return flattened / magnitude
end

local function moveTowards(current: Vector3, target: Vector3, maxDelta: number): Vector3
	local difference = target - current
	local distance = difference.Magnitude
	if distance <= maxDelta or distance < EPSILON then
		return target
	end
	return current + difference / distance * maxDelta
end

local function withMagnitude(vector: Vector3, magnitude: number): Vector3
	local current = vector.Magnitude
	if current < EPSILON then
		return Vector3.zero
	end
	return vector * (magnitude / current)
end

-- Public API ----------------------------------------------------------------

function MovementCore.newState(config: Config?): State
	local cfg = config or MovementConfig
	return {
		Mode = "Airborne",
		Velocity = Vector3.zero,
		Grounded = false,
		Crouched = false,
		GroundNormal = UP,
		TimeSinceGrounded = math.huge,
		CoyoteAvailable = false,
		JumpBuffer = 0,
		JumpCutAvailable = false,
		SnapSuppress = 0,
		AirJumpsLeft = cfg.Jump.AirJumps,
		WallJumpsLeft = cfg.WallJump.MaxPerAirtime,
		DashCharges = cfg.Dash.Charges,
		DashTimeLeft = 0,
		DashDirection = Vector3.new(0, 0, -1),
	}
end

function MovementCore.emptyInput(): Input
	return {
		Move = Vector3.zero,
		Forward = Vector3.new(0, 0, -1),
		JumpPressed = false,
		JumpHeld = false,
		SlidePressed = false,
		SlideHeld = false,
		DashPressed = false,
	}
end

-- Advances `state` in place by `dt` seconds.
function MovementCore.step(
	state: State,
	input: Input,
	environment: Environment,
	dt: number,
	config: Config?
): StepResult
	local cfg = config or MovementConfig
	local groundCfg, airCfg, jumpCfg = cfg.Ground, cfg.Air, cfg.Jump
	local slideCfg, dashCfg, wallCfg = cfg.Slide, cfg.Dash, cfg.WallJump
	local events: { Event } = {}

	local function emit(name: string, value: number?)
		table.insert(events, { Name = name, Value = value or 0 })
	end

	-- Wish direction ----------------------------------------------------------
	local wish = flat(input.Move)
	local wishAmount = math.min(wish.Magnitude, 1)
	local wishDir = if wishAmount > EPSILON then wish / wish.Magnitude else Vector3.zero
	local hasInput = wishAmount > 0.1

	-- Timers ------------------------------------------------------------------
	state.SnapSuppress = math.max(state.SnapSuppress - dt, 0)
	state.JumpBuffer = math.max(state.JumpBuffer - dt, 0)
	if input.JumpPressed then
		state.JumpBuffer = jumpCfg.BufferTime
	end
	if state.DashCharges < dashCfg.Charges then
		state.DashCharges = math.min(dashCfg.Charges, state.DashCharges + dt / dashCfg.RechargeTime)
	end

	local velocity = state.Velocity
	local horizontal = flat(velocity)
	local vertical = velocity.Y

	-- Ground ------------------------------------------------------------------
	local wasGrounded = state.Grounded
	local ground = environment.Ground
	local groundAvailable = ground ~= nil and state.SnapSuppress <= 0
	local grounded = if wasGrounded then groundAvailable else groundAvailable and vertical <= LAND_MAX_UP_SPEED
	local justLanded = grounded and not wasGrounded

	if grounded and ground then
		if justLanded then
			local impact = math.max(-vertical, 0)
			emit(if impact >= cfg.Camera.LandingDipSpeedThreshold then "LandHard" else "Land", impact)
			state.AirJumpsLeft = jumpCfg.AirJumps
			state.WallJumpsLeft = wallCfg.MaxPerAirtime
		end
		state.TimeSinceGrounded = 0
		state.CoyoteAvailable = true
		state.GroundNormal = ground.Normal
		state.JumpCutAvailable = false
		vertical = 0
	else
		state.TimeSinceGrounded += dt
	end
	state.Grounded = grounded

	-- Discrete actions (impulses) ---------------------------------------------
	local function endDash()
		if state.Mode == "Dashing" then
			state.DashTimeLeft = 0
			horizontal = state.DashDirection * dashCfg.ExitSpeed
			state.Mode = if grounded then "Grounded" else "Airborne"
		end
	end

	local function endSlide(nextMode: Mode)
		if state.Mode == "Sliding" then
			state.Mode = nextMode
			emit("SlideEnd")
		end
	end

	-- Dash
	if input.DashPressed and state.Mode ~= "Dashing" and state.DashCharges >= 1 then
		state.DashCharges -= 1
		endSlide("Dashing")
		state.Mode = "Dashing"
		state.DashDirection = if hasInput then wishDir else flatUnit(input.Forward)
		state.DashTimeLeft = dashCfg.Duration
		horizontal = state.DashDirection * dashCfg.Speed
		if dashCfg.CancelsGravity then
			vertical = 0
		end
		emit("Dash")
	end

	-- Slide start: fresh press on the ground, or slide held while landing
	local wantsSlide = input.SlidePressed or (input.SlideHeld and justLanded)
	if grounded and wantsSlide and state.Mode ~= "Sliding" and state.Mode ~= "Dashing" then
		local speed = horizontal.Magnitude
		-- Already fast: keep the momentum direction. Otherwise slide where the player
		-- steers, then where they were moving, then where they look.
		local keepMomentum = speed >= slideCfg.EntrySpeed or (not hasInput and speed > 1)
		local direction = if keepMomentum
			then horizontal / speed
			elseif hasInput then wishDir
			else flatUnit(input.Forward)
		horizontal = direction * math.max(speed, slideCfg.EntrySpeed)
		state.Mode = "Sliding"
		emit("SlideStart")
	end

	-- Jumps
	local jumpedThisStep = false
	if state.JumpBuffer > 0 then
		local canGroundJump = grounded or (state.CoyoteAvailable and state.TimeSinceGrounded <= jumpCfg.CoyoteTime)
		if canGroundJump then
			if state.Mode == "Sliding" then
				endSlide("Airborne")
				if not slideCfg.JumpKeepsMomentum then
					horizontal = withMagnitude(horizontal, math.min(horizontal.Magnitude, groundCfg.MaxSpeed))
				end
			end
			endDash()
			vertical = jumpCfg.Velocity
			grounded = false
			state.Grounded = false
			state.Mode = "Airborne"
			state.SnapSuppress = JUMP_SNAP_SUPPRESS
			state.CoyoteAvailable = false
			state.JumpBuffer = 0
			state.JumpCutAvailable = input.JumpHeld
			jumpedThisStep = true
			emit("Jump")
		elseif input.JumpPressed then
			local wallNormal = environment.WallNormal
			local wallFlat = if wallNormal then flat(wallNormal) else Vector3.zero
			local validWall = wallFlat.Magnitude >= wallCfg.MinWallNormalDot

			if validWall and state.WallJumpsLeft > 0 then
				local normal = wallFlat.Unit
				endDash()
				local tangential = horizontal - normal * horizontal:Dot(normal)
				horizontal = tangential
					+ normal * wallCfg.AwayVelocity
					+ wishDir * wishAmount * wallCfg.AwayVelocity * wallCfg.InputInfluence
				vertical = wallCfg.UpVelocity
				state.WallJumpsLeft -= 1
				state.JumpBuffer = 0
				state.JumpCutAvailable = input.JumpHeld
				jumpedThisStep = true
				emit("WallJump")
			elseif state.AirJumpsLeft > 0 then
				endDash()
				vertical = jumpCfg.AirJumpVelocity
				state.AirJumpsLeft -= 1
				state.JumpBuffer = 0
				state.JumpCutAvailable = input.JumpHeld
				jumpedThisStep = true
				emit("AirJump")
			end
		end
	end

	-- Variable jump height (disabled when ReleaseCutMultiplier == 1)
	if state.JumpCutAvailable and not jumpedThisStep and not input.JumpHeld and vertical > 0 then
		vertical *= jumpCfg.ReleaseCutMultiplier
		state.JumpCutAvailable = false
	end
	if vertical <= 0 then
		state.JumpCutAvailable = false
	end

	-- Velocity right after impulses: start of the continuous integration.
	local startHorizontal = horizontal
	local startVertical = vertical
	local displacementOverride: Vector3? = nil

	-- Continuous movement -----------------------------------------------------
	if state.Mode == "Sliding" then
		if not grounded then
			endSlide("Airborne") -- slid off a ledge: keep the momentum
		elseif not input.SlideHeld then
			endSlide("Grounded")
		end
	end

	if state.Mode == "Dashing" then
		local remaining = state.DashTimeLeft
		local dashVelocity = state.DashDirection * dashCfg.Speed
		local exitVelocity = state.DashDirection * dashCfg.ExitSpeed
		if remaining > dt then
			state.DashTimeLeft = remaining - dt
			horizontal = dashVelocity
		else
			-- The dash ends inside this step: blend dash and exit speed by time.
			local fraction = math.clamp(remaining / dt, 0, 1)
			displacementOverride = dashVelocity * fraction + exitVelocity * (1 - fraction)
			horizontal = exitVelocity
			state.DashTimeLeft = 0
			state.Mode = if grounded then "Grounded" else "Airborne"
		end
		if not dashCfg.CancelsGravity and not grounded then
			vertical = math.max(vertical - airCfg.Gravity * dt, -airCfg.MaxFallSpeed)
		else
			vertical = 0
			startVertical = 0
		end
		if not displacementOverride then
			startHorizontal = horizontal
		end
	elseif state.Mode == "Sliding" then
		local speed = horizontal.Magnitude
		if hasInput and speed > EPSILON then
			horizontal = withMagnitude(horizontal + wishDir * slideCfg.SteerAcceleration * dt, speed)
		end
		-- Gravity along the slope accelerates downhill slides.
		local normal = state.GroundNormal
		if speed < slideCfg.MaxSlopeSpeed then
			horizontal += Vector3.new(normal.X, 0, normal.Z) * airCfg.Gravity * normal.Y * dt
		end
		local newSpeed = horizontal.Magnitude * math.exp(-slideCfg.Friction * dt)
		if newSpeed > slideCfg.MaxSlopeSpeed and newSpeed > speed then
			newSpeed = math.max(slideCfg.MaxSlopeSpeed, speed)
		end
		horizontal = withMagnitude(horizontal, newSpeed)
		if newSpeed < slideCfg.MinSustainSpeed then
			endSlide("Grounded")
		end
		vertical = 0
	elseif grounded then
		local maxSpeed = if state.Crouched then slideCfg.CrouchSpeed else groundCfg.MaxSpeed
		local speed = horizontal.Magnitude
		if speed > maxSpeed + EPSILON then
			-- Momentum above the run speed bleeds off exponentially.
			local allowed = maxSpeed + (speed - maxSpeed) * math.exp(-groundCfg.Friction * dt)
			-- Without input the player brakes toward zero; the exponential bleed only caps it.
			-- (Targeting `allowed` here would approach MaxSpeed asymptotically and glide at it.)
			local target = if hasInput then wishDir * allowed else Vector3.zero
			horizontal = moveTowards(horizontal, target, groundCfg.Acceleration * dt)
			if horizontal.Magnitude > allowed then
				horizontal = withMagnitude(horizontal, allowed)
			end
		else
			horizontal = moveTowards(horizontal, wishDir * maxSpeed * wishAmount, groundCfg.Acceleration * dt)
		end
		if not hasInput and horizontal.Magnitude < groundCfg.StopSpeed then
			horizontal = Vector3.zero
		end
		vertical = 0
	else
		-- Air control: input can only add speed along the wish direction up to the
		-- control cap; existing momentum above it is preserved and only bled by drag.
		if wishAmount > EPSILON then
			local along = horizontal:Dot(wishDir)
			local cap = airCfg.MaxControlSpeed * wishAmount
			if along < cap then
				horizontal += wishDir * math.min(airCfg.Acceleration * dt, cap - along)
			end
		end
		local speed = horizontal.Magnitude
		if speed > airCfg.MaxControlSpeed then
			local allowed = airCfg.MaxControlSpeed + (speed - airCfg.MaxControlSpeed) * math.exp(-airCfg.Drag * dt)
			horizontal = withMagnitude(horizontal, allowed)
		end
		local gravity = airCfg.Gravity * (if vertical < 0 then airCfg.FallGravityMultiplier else 1)
		vertical = math.max(vertical - gravity * dt, -airCfg.MaxFallSpeed)
	end

	-- Mode and crouch resolution ------------------------------------------------
	if state.Mode ~= "Dashing" and state.Mode ~= "Sliding" then
		state.Mode = if grounded then "Grounded" else "Airborne"
	end
	state.Crouched = state.Mode == "Sliding"
		or (grounded and input.SlideHeld and state.Mode ~= "Dashing")
		or (state.Crouched and not environment.CanStand)

	state.Velocity = horizontal + UP * vertical

	local displacementHorizontal = displacementOverride or (startHorizontal + horizontal) / 2
	local displacementVertical = (startVertical + vertical) / 2

	return {
		DisplacementVelocity = displacementHorizontal + UP * displacementVertical,
		Events = events,
	}
end

-- Clears velocity and refills resources (spawn, restart, server correction).
-- External velocity change (weapon recoil, explosions). An upward impulse lifts the
-- body off the ground the same way a jump does, so the hover cannot cancel it.
function MovementCore.applyImpulse(state: State, impulse: Vector3)
	state.Velocity += impulse
	if impulse.Y > LAND_MAX_UP_SPEED and state.Velocity.Y > LAND_MAX_UP_SPEED then
		state.Grounded = false
		state.SnapSuppress = JUMP_SNAP_SUPPRESS
		state.CoyoteAvailable = false
		if state.Mode == "Grounded" or state.Mode == "Sliding" then
			state.Mode = "Airborne"
			state.Crouched = false
		end
	end
end

function MovementCore.reset(state: State, config: Config?)
	local fresh = MovementCore.newState(config)
	for key, value in fresh :: any do
		(state :: any)[key] = value
	end
end

return MovementCore
