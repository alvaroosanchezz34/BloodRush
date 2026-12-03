--!strict
--[[
	FeedbackController
	Presentation of enemy hits and deaths (EnemyFeedback): blood spray scaled by damage,
	a brief white flash on the hit enemy, chunky graybox gibs and a short camera FOV
	punch on kills. Particles are plain anchored parts simulated here and recycled
	through a small pool, so no physics or replication cost.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"):WaitForChild("Remotes") :: ModuleScript)

local GRAVITY = Vector3.new(0, -110, 0)
local MAX_PARTICLES = 220
local BLOOD_COLORS = { Color3.fromRGB(150, 8, 12), Color3.fromRGB(110, 4, 8), Color3.fromRGB(190, 20, 24) }
local GIB_COLOR = Color3.fromRGB(70, 58, 54)
local FLASH_TIME = 0.06

local FeedbackController = {
	Priority = 80,
}

type Particle = {
	Part: BasePart,
	Velocity: Vector3,
	Life: number,
	MaxLife: number,
	Spin: Vector3,
}

local live: { Particle } = {}
local pool: { BasePart } = {}
local folder: Folder? = nil
local flashes: { [BasePart]: { Color: Color3, Time: number } } = {}
local fovPunch = 0
local random = Random.new()

local function getFolder(): Folder
	local current = folder
	if current == nil or current.Parent == nil then
		local newFolder = Instance.new("Folder")
		newFolder.Name = "Feedback"
		newFolder.Parent = workspace
		folder = newFolder
		return newFolder
	end
	return current
end

local function acquire(): BasePart
	local part = table.remove(pool)
	if part == nil then
		local newPart = Instance.new("Part")
		newPart.Anchored = true
		newPart.CanCollide = false
		newPart.CanQuery = false
		newPart.CanTouch = false
		newPart.CastShadow = false
		newPart.Parent = getFolder()
		return newPart
	end
	part.Transparency = 0
	return part
end

local function release(part: BasePart)
	part.Transparency = 1
	part.CFrame = CFrame.new(0, -10000, 0)
	table.insert(pool, part)
end

local function emit(
	origin: Vector3,
	count: number,
	speed: number,
	size: number,
	color: Color3?,
	material: Enum.Material
)
	for _ = 1, count do
		if #live >= MAX_PARTICLES then
			local oldest = table.remove(live, 1) :: Particle
			release(oldest.Part)
		end
		local part = acquire()
		local scale = size * random:NextNumber(0.6, 1.4)
		part.Size = Vector3.one * scale
		part.Material = material
		part.Color = color or BLOOD_COLORS[random:NextInteger(1, #BLOOD_COLORS)]
		part.CFrame = CFrame.new(origin)
		local direction = random:NextUnitVector()
		local velocity = direction * speed * random:NextNumber(0.4, 1) + Vector3.new(0, speed * 0.5, 0)
		local life = random:NextNumber(0.6, 1.2)
		table.insert(live, {
			Part = part,
			Velocity = velocity,
			Life = life,
			MaxLife = life,
			Spin = random:NextUnitVector() * 10,
		})
	end
end

local function flash(model: Instance?)
	if model == nil or not model:IsA("Model") then
		return
	end
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Transparency < 1 then
			if flashes[child] == nil then
				flashes[child] = { Color = child.Color, Time = FLASH_TIME }
			else
				flashes[child].Time = FLASH_TIME
			end
			child.Color = Color3.new(1, 1, 1)
		end
	end
end

local function onFeedback(kind: any, model: any, position: any, amount: any)
	if typeof(position) ~= "Vector3" or type(amount) ~= "number" then
		return
	end
	local origin = position + Vector3.new(0, 1.5, 0)
	if kind == "Hit" then
		emit(origin, math.clamp(math.floor(amount / 6), 3, 16), 30, 0.35, nil, Enum.Material.SmoothPlastic)
		flash(model)
	elseif kind == "Death" then
		emit(origin, 40, 45, 0.45, nil, Enum.Material.SmoothPlastic)
		emit(origin, 10, 35, 0.9, GIB_COLOR, Enum.Material.Metal)
		emit(origin, 4, 25, 0.7, Color3.fromRGB(196, 32, 36), Enum.Material.Neon)
		fovPunch = 1
	end
end

local function step(dt: number)
	for index = #live, 1, -1 do
		local particle = live[index]
		particle.Life -= dt
		if particle.Life <= 0 then
			release(particle.Part)
			table.remove(live, index)
		else
			particle.Velocity += GRAVITY * dt
			local cframe = particle.Part.CFrame
			local nextPosition = cframe.Position + particle.Velocity * dt
			-- Settle on the floor (y = 0 in the graybox) instead of falling through.
			if nextPosition.Y < 0.1 then
				nextPosition = Vector3.new(nextPosition.X, 0.1, nextPosition.Z)
				particle.Velocity *= Vector3.new(0.3, 0, 0.3)
			end
			local spin = particle.Spin * dt
			particle.Part.CFrame = CFrame.new(nextPosition) * cframe.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z)
			particle.Part.Transparency = math.clamp(1 - particle.Life / 0.3, 0, 1)
		end
	end
	for part, entry in flashes do
		entry.Time -= dt
		if entry.Time <= 0 or part.Parent == nil then
			part.Color = entry.Color
			flashes[part] = nil
		end
	end
	-- Kill punch: a brief FOV pop layered after the camera controller.
	if fovPunch > 0.01 then
		local camera = workspace.CurrentCamera
		camera.FieldOfView += 4 * fovPunch
		fovPunch *= math.exp(-14 * dt)
	end
end

function FeedbackController.Init(_self)
	Remotes.unreliableEvent("EnemyFeedback").OnClientEvent:Connect(onFeedback)
end

function FeedbackController.Start(_self)
	RunService:BindToRenderStep("BloodRushFeedback", Enum.RenderPriority.Camera.Value + 2, step)
end

return FeedbackController
