--!strict
--[[
	MovementConfig
	Tuning values for the custom movement controller (Milestone 2).

	All speeds are studs/second, accelerations studs/second^2, times seconds.
	These are STARTING values derived from the design brief (base ~22, slide 30-38,
	short dash impulses). They are tuned during the movement playtests described
	in docs/TESTING.md. Change values here only; never hard-code tuning in controllers.
]]

local Freeze = require(script.Parent.Parent.Util.Freeze)

local MovementConfig = {
	-- Physical body. The server builds StarterCharacter from these values.
	-- Layout (bottom to top): hover gap (StepHeight) | root collider | upper collider.
	Character = {
		RootSize = 2, -- HumanoidRootPart is a RootSize cube (lower collider)
		UpperColliderHeight = 2.3, -- disabled while crouched/sliding
		StepHeight = 1.2, -- hover gap under the root while standing: steps up to this height never snag
		CrouchStepHeight = 0.3, -- hover gap while crouched/sliding (total height 2.3)
		Density = 0.7,
		GroundProbeRadius = 0.9, -- sphere used to find the ground (must be < RootSize / 2)
		HoverMaxSpeed = 60, -- max vertical speed used to keep the hover height (stairs, slopes)
	},

	Ground = {
		MaxSpeed = 22, -- base run speed
		Acceleration = 160, -- velocity change per second toward the input target (0 -> 22 in ~0.14s)
		Friction = 11, -- exponential decay rate (1/s) of speed ABOVE MaxSpeed (momentum bleed on the ground)
		StopSpeed = 4, -- below this speed with no input, velocity snaps to zero
		MaxSlopeDegrees = 50, -- steeper surfaces count as walls
		SnapDistance = 0.6, -- extra ground probe distance used to stick to slopes and stairs
	},

	Air = {
		Acceleration = 55, -- strong air control, but bounded
		MaxControlSpeed = 22, -- input cannot accelerate past this along the wish direction
		-- Speed above MaxControlSpeed is preserved (momentum), only drag reduces it.
		Drag = 0.15, -- exponential decay (1/s) on horizontal speed above MaxControlSpeed
		Gravity = 135,
		FallGravityMultiplier = 1.25, -- heavier when descending for snappier arcs
		MaxFallSpeed = 160,
	},

	Jump = {
		Velocity = 48, -- apex ~8.5 studs with Air.Gravity
		CoyoteTime = 0.12, -- jump still allowed this long after leaving a ledge
		BufferTime = 0.12, -- jump pressed this long before landing still fires
		AirJumps = 1, -- double jump count; refilled on landing only
		AirJumpVelocity = 44,
		-- Releasing jump early while rising multiplies upward speed by this factor.
		-- 1 = disabled (fixed jump height, most readable arcs). Try 0.55 for variable height.
		ReleaseCutMultiplier = 1,
	},

	Slide = {
		EntrySpeed = 34, -- minimum horizontal speed on slide start
		MaxSpeed = 38, -- slide cannot be boosted above this by input alone
		Friction = 1.2, -- low decay keeps momentum
		SteerAcceleration = 18, -- limited steering while sliding (does not add speed)
		MinSustainSpeed = 12, -- slide ends below this speed
		MaxSlopeSpeed = 55, -- downhill sliding accelerates up to this speed
		CrouchSpeed = 10, -- ground speed while crouched (slide held after the slide ended, low ceiling)
		JumpKeepsMomentum = true, -- slide-jump preserves horizontal speed
		CameraOffsetY = -2.2, -- added to Camera.EyeHeight while crouched/sliding
	},

	Dash = {
		Speed = 62, -- burst velocity along input direction (or look direction with no input)
		Duration = 0.14,
		ExitSpeed = 26, -- horizontal speed kept when the dash ends
		Charges = 3,
		RechargeTime = 1.1, -- seconds per charge
		InvulnerabilityTime = 0.12, -- server-validated damage immunity window (Milestone 3)
		CancelsGravity = true, -- dash is horizontal; vertical velocity zeroed during it
	},

	WallJump = {
		DetectionDistance = 2.4, -- distance from the collider surface to search for walls
		MaxPerAirtime = 3, -- resets on landing
		AwayVelocity = 38, -- horizontal push away from the wall
		UpVelocity = 44,
		InputInfluence = 0.35, -- how much wish direction bends the jump-off vector
		MinWallNormalDot = 0.7, -- horizontal component of the wall normal must be at least this
	},

	Camera = {
		-- Roblox FieldOfView is VERTICAL. 80 vertical is ~111 horizontal at 16:9.
		FieldOfView = 80,
		SpeedFovBonus = 8, -- extra FOV at SpeedFovMaxSpeed
		SpeedFovMinSpeed = 26,
		SpeedFovMaxSpeed = 60,
		FovSmoothing = 8, -- 1/s
		SlideTiltDegrees = 4,
		WallTiltDegrees = 6,
		TiltSmoothing = 10, -- 1/s
		LandingDipMax = 0.6, -- studs of camera dip on hard landings
		LandingDipSpeedThreshold = 40, -- fall speed for maximum dip (and the LandHard event)
		LandingDipRecovery = 8, -- 1/s
		EyeHeight = 2.8, -- above the root centre while standing (eye ~5 studs above the ground)
		EyeSmoothing = 18, -- 1/s, smooths crouch transitions and step-up pops
		MaxPitchDegrees = 89,
	},

	Validation = {
		-- Server-side sanity bounds for client-owned movement. Generous by design:
		-- they reject teleports and speed hacks, not legitimate movement tech.
		MaxHorizontalSpeed = 140,
		MaxVerticalSpeed = 180,
		CheckInterval = 0.5,
		ToleranceStuds = 12,
		GraceAfterTeleport = 1, -- seconds without checks after a server teleport (spawn, correction)
	},
}

return Freeze.deep(MovementConfig)
