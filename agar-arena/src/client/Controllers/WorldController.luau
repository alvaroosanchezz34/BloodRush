--!strict
--[[
	WorldController
	What this client knows about the arena. It joins the two streams sent by the server,
	announcements (who exists, reliable and in order) and snapshots (where they are,
	unreliable), and keeps one table per cell with values ready to be drawn on this frame.

	The player's own cell is predicted; every other cell is interpolated.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local CellMath = require(Shared.Simulation.CellMath)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local CellTrack = require(script.Parent.Parent.Netcode.CellTrack)
local PredictedCell = require(script.Parent.Parent.Netcode.PredictedCell)
local SnapshotClock = require(script.Parent.Parent.Netcode.SnapshotClock)
local InputController = require(script.Parent.InputController)

-- Sent by SpawnService.
type CellInfo = {
	Id: number,
	UserId: number,
	Name: string,
	ColorIndex: number,
}

export type Cell = {
	Id: number,
	Name: string,
	Color: Color3,
	IsOwn: boolean,
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Radius: number,
	Track: CellTrack.CellTrack?, -- only for the cells of other players
}

local REQUEST_TIMEOUT = 2 -- seconds after which a request to appear is considered lost

local localPlayer = Players.LocalPlayer

local announced: { [number]: CellInfo } = {}
local cells: { [number]: Cell } = {}
local prediction = PredictedCell.new()
local clock = SnapshotClock.new()
local newestSnapshot = -1
local requestedAt: number? = nil -- when the pending request to appear was sent
local roundTrip = 0.1 -- seconds between that request and its answer

local WorldController = {
	Priority = 20,
	Joined = false, -- the server has sent the list of cells
	Cells = cells, -- by id; only cells whose position is known
	Own = nil :: Cell?,
	Prediction = prediction,
	DrawTick = 0, -- moment of the server's clock in which the other cells are drawn
	CellAdded = Signal.new(), -- (cell)
	CellRemoved = Signal.new(), -- (cell)
	StateChanged = Signal.new(), -- Joined or Own has a new value
}

local function addCell(info: CellInfo, x: number, z: number, radius: number): Cell
	local isOwn = info.UserId == localPlayer.UserId
	local cell: Cell = {
		Id = info.Id,
		Name = info.Name,
		Color = Config.Theme.Cells[info.ColorIndex],
		IsOwn = isOwn,
		X = x,
		Z = z,
		VX = 0,
		VZ = 0,
		Radius = radius,
		Track = if isOwn then nil else CellTrack.new(),
	}
	cells[info.Id] = cell
	WorldController.CellAdded:Fire(cell)
	if isOwn then
		WorldController.Own = cell
		InputController:SetEnabled(true)
		WorldController.StateChanged:Fire()
	end
	return cell
end

local function removeCell(id: number)
	announced[id] = nil
	local cell = cells[id]
	if cell == nil then
		return
	end
	cells[id] = nil
	WorldController.CellRemoved:Fire(cell)
	if cell == WorldController.Own then
		WorldController.Own = nil
		prediction:Stop()
		InputController:SetEnabled(false)
		WorldController.StateChanged:Fire()
	end
end

local function onWorldEvent(kind: string, payload: any)
	if kind == "Added" then
		announced[payload.Id] = payload
		if payload.UserId == localPlayer.UserId and requestedAt then
			roundTrip = os.clock() - requestedAt
			requestedAt = nil
		end
	elseif kind == "Removed" then
		removeCell(payload)
	elseif kind == "State" then
		for _, info in payload do
			announced[info.Id] = info
		end
		WorldController.Joined = true
		WorldController.StateChanged:Fire()
	end
end

local function onSnapshot(packet: buffer)
	local snapshot = SnapshotCodec.decode(packet)
	if snapshot.Tick <= newestSnapshot then
		return -- it was overtaken by a newer one on the way
	end
	newestSnapshot = snapshot.Tick
	clock:Observe(snapshot.Tick)

	-- A snapshot can arrive before the announcement of a new cell; the next one, a few
	-- milliseconds later, will find it.
	local own = snapshot.Own
	local ownInfo = if own then announced[own.Id] else nil
	if own and ownInfo then
		if cells[own.Id] == nil then
			addCell(ownInfo, own.X, own.Z, CellMath.radius(own.Mass))
		end
		prediction:OnSnapshot(snapshot.Tick, own, snapshot.InputLead, roundTrip)
	end
	for _, state in snapshot.Others do
		local info = announced[state.Id]
		if info then
			local cell = cells[state.Id] or addCell(info, state.X, state.Z, state.Radius)
			if cell.Track then
				cell.Track:Push(snapshot.Tick, state.X, state.Z, state.Radius)
			end
		end
	end
end

-- Asks for a new cell. The server decides whether and where.
function WorldController.RequestSpawn(_self: any)
	local now = os.clock()
	if requestedAt == nil or now - requestedAt > REQUEST_TIMEOUT then
		requestedAt = now
	end
	Remotes.RequestSpawn:FireServer()
end

function WorldController.Init(_self: any)
	Remotes.WorldEvent.OnClientEvent:Connect(onWorldEvent)
	Remotes.Snapshot.OnClientEvent:Connect(onSnapshot)
end

function WorldController.Update(self: any, dt: number)
	local own: Cell? = self.Own
	if own then
		local packet = prediction:Update(dt, InputController:GetDirection(own.X, own.Z, own.Radius))
		if packet then
			Remotes.PlayerInput:FireServer(packet)
		end
		own.X, own.Z = prediction.X, prediction.Z
		own.VX, own.VZ = prediction.VX, prediction.VZ
		own.Radius = CellMath.radius(prediction.Mass)
	end

	self.DrawTick = clock:Advance(dt)
	for _, cell in cells do
		if cell.Track then
			cell.X, cell.Z, cell.Radius, cell.VX, cell.VZ = cell.Track:Sample(self.DrawTick)
		end
	end
end

return WorldController
