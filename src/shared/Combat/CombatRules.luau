--!strict
--[[
	CombatRules
	Pure combat maths and validation shared by CombatService (authority) and
	WeaponController (prediction / presentation). No instances, no globals: every
	input is a parameter, so the whole module is unit-tested offline.

	  CombatRules.isFiniteVector(v)                    -> boolean
	  CombatRules.parseFire(weaponId, origin, direction, shotTime, shotIndex)
	                                                   -> (FireRequest?, string?)
	  CombatRules.fireIntervalOk(lastShot, now, interval, tolerance) -> boolean
	  CombatRules.originOk(origin, head, maxDeviation)  -> boolean
	  CombatRules.spreadDirections(direction, spreadDegrees, pellets, seed, shotIndex) -> { Vector3 }
	  CombatRules.falloffMultiplier(distance, falloff?) -> number
	  CombatRules.splashMultiplier(distance, radius, minMultiplier) -> number
	  CombatRules.bloodHealFraction(distance, blood)    -> number
	  CombatRules.newHealBudget(perSecond)              -> HealBudget
	  CombatRules.takeHeal(budget, amount, now)         -> number (amount actually granted)
]]

local Types = require(script.Parent.Parent.Types.Types)

local CombatRules = {}

local MAX_COORDINATE = 1e6
local MAX_SHOT_INDEX = 2 ^ 31

export type FireRequest = {
	WeaponId: Types.WeaponId,
	Origin: Vector3,
	Direction: Vector3, -- normalised
	ShotTime: number,
	ShotIndex: number,
}

export type BloodConfig = {
	CloseRange: number,
	MidRange: number,
	CloseHealFraction: number,
	MidHealFraction: number,
	FarHealFraction: number,
	MaxHealPerSecond: number,
}

export type HealBudget = {
	PerSecond: number,
	Available: number,
	Last: number?,
}

local WEAPON_IDS: { [string]: boolean } = { Rift6 = true, Breach12 = true, Gravemaker = true }

local function finite(x: number): boolean
	return x == x and math.abs(x) < math.huge
end

function CombatRules.isFiniteVector(value: any): boolean
	return typeof(value) == "Vector3" and finite(value.X) and finite(value.Y) and finite(value.Z)
end

-- Type-checks untrusted remote arguments. Returns a normalised request or a reason.
function CombatRules.parseFire(
	weaponId: any,
	origin: any,
	direction: any,
	shotTime: any,
	shotIndex: any
): (FireRequest?, string?)
	if type(weaponId) ~= "string" or not WEAPON_IDS[weaponId] then
		return nil, "unknown weapon"
	end
	if not CombatRules.isFiniteVector(origin) or origin.Magnitude > MAX_COORDINATE then
		return nil, "bad origin"
	end
	if not CombatRules.isFiniteVector(direction) then
		return nil, "bad direction"
	end
	local length = direction.Magnitude
	if length < 0.9 or length > 1.1 then
		return nil, "direction not unit"
	end
	if type(shotTime) ~= "number" or not finite(shotTime) then
		return nil, "bad shot time"
	end
	if type(shotIndex) ~= "number" or shotIndex % 1 ~= 0 or shotIndex < 0 or shotIndex > MAX_SHOT_INDEX then
		return nil, "bad shot index"
	end
	return {
		WeaponId = weaponId :: Types.WeaponId,
		Origin = origin,
		Direction = direction / length,
		ShotTime = shotTime,
		ShotIndex = shotIndex,
	},
		nil
end

function CombatRules.fireIntervalOk(lastShot: number?, now: number, interval: number, tolerance: number): boolean
	return lastShot == nil or now - lastShot >= interval * tolerance
end

function CombatRules.originOk(origin: Vector3, head: Vector3, maxDeviation: number): boolean
	return (origin - head).Magnitude <= maxDeviation
end

-- Deterministic 32-bit hash -> [0, 1). Both sides derive identical spread from
-- (seed, shotIndex), so the client never sends pellet directions.
local function hash01(seed: number, shotIndex: number, salt: number): number
	local h = (seed * 73856093 + shotIndex * 19349663 + salt * 83492791) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = (h * 0x45d9f3b) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = (h * 0x45d9f3b) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end

function CombatRules.spreadDirections(
	direction: Vector3,
	spreadDegrees: number,
	pellets: number,
	seed: number,
	shotIndex: number
): { Vector3 }
	local forward = direction.Unit
	if pellets <= 1 and spreadDegrees <= 0 then
		return { forward }
	end
	-- Orthonormal basis around the aim direction.
	local helper = if math.abs(forward.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	local right = forward:Cross(helper).Unit
	local up = right:Cross(forward).Unit
	local maxAngle = math.rad(spreadDegrees)
	local result = table.create(pellets)
	for index = 1, pellets do
		-- Uniform over the cone's disc (sqrt keeps density even), golden-angle offset
		-- spreads pellets evenly while the hash keeps each shot different.
		local radius = math.sqrt(hash01(seed, shotIndex, index * 2)) * maxAngle
		local theta = index * 2.399963 + hash01(seed, shotIndex, index * 2 + 1) * 2 * math.pi
		local offset = right * math.cos(theta) + up * math.sin(theta)
		result[index] = (forward * math.cos(radius) + offset * math.sin(radius)).Unit
	end
	return result
end

function CombatRules.falloffMultiplier(distance: number, falloff: Types.DamageFalloff?): number
	if falloff == nil or distance <= falloff.StartDistance then
		return 1
	end
	if distance >= falloff.EndDistance then
		return falloff.MinMultiplier
	end
	local alpha = (distance - falloff.StartDistance) / (falloff.EndDistance - falloff.StartDistance)
	return 1 + (falloff.MinMultiplier - 1) * alpha
end

function CombatRules.splashMultiplier(distance: number, radius: number, minMultiplier: number): number
	if distance > radius then
		return 0
	end
	return 1 + (minMultiplier - 1) * (distance / radius)
end

function CombatRules.bloodHealFraction(distance: number, blood: BloodConfig): number
	if distance <= blood.CloseRange then
		return blood.CloseHealFraction
	elseif distance <= blood.MidRange then
		return blood.MidHealFraction
	end
	return blood.FarHealFraction
end

--[[
	Parry timing. An attack can be parried while it is still winding up but will become
	active within `window` (+ latency compensation), or while it is active.
	`elapsed` is time since the windup started.
]]
function CombatRules.parryTimingOk(
	elapsed: number,
	windup: number,
	activeTime: number,
	window: number,
	latencyCompensation: number
): boolean
	local untilActive = windup - elapsed
	return untilActive <= window + latencyCompensation and elapsed <= windup + activeTime
end

-- True when `target` is within `range` of `origin` and inside a cone of `coneDegrees`
-- (half-angle) around the horizontal `facing` direction.
function CombatRules.inFrontCone(
	origin: Vector3,
	facing: Vector3,
	target: Vector3,
	range: number,
	coneDegrees: number
): boolean
	local offset = Vector3.new(target.X - origin.X, 0, target.Z - origin.Z)
	if offset.Magnitude > range then
		return false
	end
	if offset.Magnitude < 1e-3 then
		return true
	end
	local flatFacing = Vector3.new(facing.X, 0, facing.Z)
	if flatFacing.Magnitude < 1e-3 then
		return true
	end
	return offset.Unit:Dot(flatFacing.Unit) >= math.cos(math.rad(coneDegrees))
end

-- Distance from `point` to the segment origin + direction * [0, length].
function CombatRules.distanceToRay(origin: Vector3, direction: Vector3, length: number, point: Vector3): number
	local along = math.clamp((point - origin):Dot(direction), 0, length)
	return (origin + direction * along - point).Magnitude
end

-- Token bucket that caps healing per second (burst = one second of healing).
function CombatRules.newHealBudget(perSecond: number): HealBudget
	return { PerSecond = perSecond, Available = perSecond, Last = nil }
end

function CombatRules.takeHeal(budget: HealBudget, amount: number, now: number): number
	local last = budget.Last
	if last then
		budget.Available = math.min(budget.PerSecond, budget.Available + (now - last) * budget.PerSecond)
	end
	budget.Last = now
	local granted = math.clamp(amount, 0, budget.Available)
	budget.Available -= granted
	return granted
end

return CombatRules
