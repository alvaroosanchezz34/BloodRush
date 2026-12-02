--!strict
--[[
	MovementConfig
	Tuning values for the custom movement controller (Milestone 2).

	All speeds are studs/second, accelerations studs/second^2, times seconds.
	These are STARTING values derived from the design brief (base ~22, slide 30-38,
	short dash impulses). They will be tuned during the movement playtests described
	in docs/TESTING.md. Change values here only; never hard-code tuning in controllers.
]]

local Freeze = require(script.Parent.Parent.Util.Freeze)

local MovementConfig = {
	Ground = {
		MaxSpeed = 22, -- base run speed
		Acceleration = 160, -- reaches MaxSpeed in ~0.14s from standstill
		Friction = 11, -- exponential decay rate (1/s) applied above MaxSpeed and when there is no input
		StopSpeed = 4, -- below this speed with no input, velocity snaps to zero
		MaxSlopeDegrees = 50, -- steeper surfaces count as walls
		SnapDistance = 0.6, -- ground probe distance used to stick to slopes and stairs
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
		AirJumps = 1, -- double jump count
		AirJumpVelocity = 44,
		-- Releasing jump early while rising cuts upward speed by this factor.
		ReleaseCutMultiplier = 0.55,
	},

	Slide = {
		EntrySpeed = 34, -- minimum horizontal speed on slide start
		MaxSpeed = 38, -- slide cannot be boosted above this by input alone
		Friction = 1.2, -- low decay keeps momentum
		SteerAcceleration = 18, -- limited steering while sliding
		MinSustainSpeed = 12, -- slide ends below this speed
		HeightScale = 0.5, -- collision/camera height multiplier while sliding
		JumpKeepsMomentum = true, -- slide-jump preserves horizontal speed
		CameraOffsetY = -2.2,
	},

	Dash = {
		Speed = 62, -- burst velocity along input direction (or look direction with no input)
		Duration = 0.14,
		ExitSpeed = 26, -- horizontal speed kept when the dash ends
		Charges = 3,
		RechargeTime = 1.1, -- seconds per charge
		InvulnerabilityTime = 0.12, -- server-validated damage immunity window
		CancelsGravity = true, -- dash is horizontal; vertical velocity zeroed during it
	},

	WallJump = {
		DetectionDistance = 2.4, -- distance from capsule surface to search for walls
		MaxPerAirtime = 3, -- resets on landing
		AwayVelocity = 38, -- horizontal push away from the wall
		UpVelocity = 44,
		InputInfluence = 0.35, -- how much wish direction bends the jump-off vector
		MinWallNormalDot = 0.7, -- wall normal must be this horizontal (|normal.Y| <= 0.3)
	},

	Camera = {
		FieldOfView = 95,
		SpeedFovBonus = 10, -- extra FOV at SpeedFovMaxSpeed
		SpeedFovMinSpeed = 26,
		SpeedFovMaxSpeed = 60,
		SlideTiltDegrees = 4,
		WallTiltDegrees = 6,
		LandingDipMax = 0.6, -- studs of camera dip on hard landings
		LandingDipSpeedThreshold = 40, -- fall speed for maximum dip
		EyeHeight = 1.6, -- above root part center
		MaxPitchDegrees = 89,
	},

	Validation = {
		-- Server-side sanity bounds for client-owned movement. Generous by design:
		-- they reject teleports and speed hacks, not legitimate movement tech.
		MaxHorizontalSpeed = 140,
		MaxVerticalSpeed = 180,
		CheckInterval = 0.5,
		ToleranceStuds = 12,
	},
}

return Freeze.deep(MovementConfig)
