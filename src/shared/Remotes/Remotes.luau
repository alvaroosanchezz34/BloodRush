--!strict
--[[
	Remotes
	Single source of truth for every network endpoint.

	* The server calls Remotes.createAll() once at startup; it builds
	  ReplicatedStorage.Remotes from DEFINITIONS.
	* Both sides fetch endpoints by name through the typed accessors. Unknown names or
	  kind mismatches error immediately, so typos never fail silently.
	* Remotes carry INTENT (e.g. "I pressed fire with this aim"), never results
	  ("I dealt 30 damage"). The server derives every result itself.

	New endpoints are added here in the milestone that implements them; the planned
	contract lives in docs/ARCHITECTURE.md ("Network contract").
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

export type RemoteKind = "RemoteEvent" | "UnreliableRemoteEvent" | "RemoteFunction"
export type Direction = "ClientToServer" | "ServerToClient" | "Both"

export type Definition = {
	Kind: RemoteKind,
	Direction: Direction,
	Description: string,
}

local FOLDER_NAME = "Remotes"

local DEFINITIONS: { [string]: Definition } = {
	ClientReady = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Client finished bootstrapping its controllers; server may spawn the character.",
	},
	ServerNotice = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "Server -> client diagnostic notice (build info, config warnings).",
	},
	RequestRestart = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Player asks to restart at the current spawn. Rate-limited by PlayerService.",
	},
	CharacterReset = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "Server moved the character (spawn, restart, fall, correction); client resets movement state. Arg: reason string.",
	},
	-- Milestone 3: weapons and damage.
	FireWeapon = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Fire pressed. Args: weaponId, origin, direction, shotTime, shotIndex. Server re-casts and derives spread.",
	},
	AltFire = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Alt fire released. Args: weaponId, origin, direction, shotTime, shotIndex. Charge is timed by the server.",
	},
	Parry = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Parry pressed. Args: facing (unit Vector3). Server checks timing, reach and cone.",
	},
	ParryResult = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "Outcome of a parry. Args: success boolean, heal number.",
	},
	EquipWeapon = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Player selected a weapon. Arg: weaponId.",
	},
	ReloadWeapon = {
		Kind = "RemoteEvent",
		Direction = "ClientToServer",
		Description = "Reload pressed for the equipped weapon. No args.",
	},
	HitConfirm = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "Server-confirmed result of a shot. Arg: { Hits, Weakpoints, Kills, Heal }.",
	},
	ProjectileEvent = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "Server projectile lifecycle for visuals. Args: 'Spawn', origin, velocity, ownerUserId | 'Detonate', position.",
	},
	EnemyFeedback = {
		Kind = "UnreliableRemoteEvent",
		Direction = "ServerToClient",
		Description = "Presentation-only enemy hit/death notice. Args: 'Hit' | 'Death', model, position, amount.",
	},
	StyleUpdate = {
		Kind = "UnreliableRemoteEvent",
		Direction = "ServerToClient",
		Description = "Style meter snapshot (<= 10 Hz, latest wins). Args: meter, rankIndex, score.",
	},
	StyleEvent = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "A style action was awarded. Args: label, points.",
	},
	PlayerState = {
		Kind = "RemoteEvent",
		Direction = "ServerToClient",
		Description = "Authoritative player combat state. Arg: { Health, MaxHealth, Equipped, Ammo = { [id] = { Magazine, Reserve } }, Seed, Dead }.",
	},
}

local Remotes = {}

function Remotes.definitions(): { [string]: Definition }
	return table.clone(DEFINITIONS)
end

-- Server only. Idempotent: existing endpoints are reused.
function Remotes.createAll(): Folder
	assert(RunService:IsServer(), "Remotes.createAll() is server-only")

	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if folder == nil then
		local newFolder = Instance.new("Folder")
		newFolder.Name = FOLDER_NAME
		folder = newFolder
	end
	assert(folder and folder:IsA("Folder"), `ReplicatedStorage.{FOLDER_NAME} must be a Folder`)

	for name, definition in DEFINITIONS do
		local existing = folder:FindFirstChild(name)
		if existing and not existing:IsA(definition.Kind) then
			existing:Destroy()
			existing = nil
		end
		if existing == nil then
			local remote = Instance.new(definition.Kind)
			remote.Name = name
			remote.Parent = folder
		end
	end

	-- Parent last so clients observe a fully populated folder.
	folder.Parent = ReplicatedStorage
	return folder
end

local function getFolder(): Instance
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		assert(folder, "Remotes.createAll() must run before remotes are accessed on the server")
		return folder
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, GameConfig.ClientReplicationTimeout)
	assert(folder, `ReplicatedStorage.{FOLDER_NAME} did not replicate in time`)
	return folder
end

local function getRemote(name: string, kind: RemoteKind): Instance
	local definition = DEFINITIONS[name]
	assert(definition, `Unknown remote '{name}'`)
	assert(definition.Kind == kind, `Remote '{name}' is a {definition.Kind}, not a {kind}`)

	local folder = getFolder()
	local remote = if RunService:IsServer()
		then folder:FindFirstChild(name)
		else folder:WaitForChild(name, GameConfig.ClientReplicationTimeout)
	assert(remote and remote:IsA(kind), `Remote '{name}' is missing or has the wrong class`)
	return remote
end

function Remotes.event(name: string): RemoteEvent
	return getRemote(name, "RemoteEvent") :: RemoteEvent
end

function Remotes.unreliableEvent(name: string): UnreliableRemoteEvent
	return getRemote(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

function Remotes.func(name: string): RemoteFunction
	return getRemote(name, "RemoteFunction") :: RemoteFunction
end

return Remotes
