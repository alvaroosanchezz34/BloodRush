--!strict
--[[
	WorldController
	What this client knows about its arena and who is in it. It joins two streams sent by the
	server, announcements (who exists, reliable and in order) and snapshots (where their
	cells are, unreliable), and keeps one table per cell with values ready to be drawn.

	The player's own cells are predicted; all the others are interpolated, and therefore
	drawn slightly in the past: DrawTick.

	There is an arena for each mode. When the player goes to another one, the server says so
	with "Enter" and everything here starts again. Only the clock goes on: all the arenas
	share it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local Choices = require(Shared.Progress.Choices)
local Body = require(Shared.Simulation.Body)
local CellId = require(Shared.Simulation.CellId)
local CellMath = require(Shared.Simulation.CellMath)
local Ground = require(Shared.Simulation.Ground)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local CellTrack = require(script.Parent.Parent.Netcode.CellTrack)
local PredictedBody = require(script.Parent.Parent.Netcode.PredictedBody)
local SnapshotClock = require(script.Parent.Parent.Netcode.SnapshotClock)
local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local InputController = require(script.Parent.InputController)

export type Contender = Choices.Contender

export type Cell = {
	Id: number,
	Owner: number,
	Contender: Contender,
	IsOwn: boolean,
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Mass: number,
	Radius: number,
	Shielded: boolean,
	Track: CellTrack.CellTrack?, -- only for the cells of others
	GoneTick: number?, -- first complete snapshot in which it was missing
}

local REQUEST_TIMEOUT = 2 -- seconds after which a request to appear is considered lost
local MODE_TIMEOUT = 2.5 -- the same, for going to another arena; it is asked for again
local FORGET_TICKS = 60 -- for how long the disappearance of a cell is remembered

local localPlayer = Players.LocalPlayer

local contenders: { [number]: Contender } = {}
local cells: { [number]: Cell } = {}
local ownCells: { [number]: Cell } = {}
local arriving: { [number]: Cell } = {} -- known already, but not drawn until DrawTick gets there
local removed: { [number]: { Tick: number, Cell: Cell? } } = {} -- the ones that have just gone
local clock = SnapshotClock.new()

local newestTick = -1 -- of the snapshots
local ownTick = -1 -- of the last one with cells of this player
local receivedParts = 0 -- of that snapshot, one bit for each
local requestedAt: number? = nil -- when the pending request to appear was sent
local roundTrip = 0.1 -- seconds between that request and its answer
local movedAt = 0 -- when it was asked to go to another arena for the last time
local wantsToPlay = false -- as soon as it gets there

local OwnThrown, OwnJoined = Signal.new(), Signal.new()
local firstGround = Ground.new(1)
local prediction = PredictedBody.new(firstGround, {
	Thrown = function(piece: Body.Piece, fromX: number, fromZ: number, x: number, z: number)
		OwnThrown:Fire(piece.Slot, fromX, fromZ, x, z)
	end,
	Joined = function(piece: Body.Piece, into: Body.Piece)
		OwnJoined:Fire(piece.Slot, into.Slot)
	end,
	Drained = function() end,
})

local WorldController = {
	Priority = 20,
	Joined = false, -- the server has said in which arena the player is
	Playing = false, -- the player has cells
	Waiting = false, -- they will have them as soon as a round starts
	Life = 0, -- how many times they have appeared
	Crowds = {} :: { number }, -- players that play in each arena
	Arena = 0, -- position of its mode in Config.Modes
	WantedArena = 0, -- the one that the player has chosen; it takes a moment to get there
	Ground = firstGround, -- its rules and its border
	Me = nil :: Contender?,
	Contenders = contenders, -- by owner
	Cells = cells, -- by id; the ones that have to be drawn
	OwnCells = ownCells, -- by slot
	Prediction = prediction,
	Followed = 0, -- owner of the cells to watch
	DrawTick = 0, -- moment of the server's clock in which the other cells are drawn
	Entered = Signal.new(), -- the player is in another arena, about which nothing is known yet
	CellAdded = Signal.new(), -- (cell)
	CellRemoved = Signal.new(), -- (cell)
	ContenderChanged = Signal.new(), -- (contender) it looks different
	StateChanged = Signal.new(), -- Joined, Playing or Waiting has a new value
	CrowdsChanged = Signal.new(),
	OwnThrown = OwnThrown, -- (slot, fromX, fromZ, x, z) an own cell has thrown mass
	OwnJoined = OwnJoined, -- (slot, intoSlot) two own cells have become one
}

local function newCell(id: number, contender: Contender, isOwn: boolean): Cell
	return {
		Id = id,
		Owner = contender.Owner,
		Contender = contender,
		IsOwn = isOwn,
		X = 0,
		Z = 0,
		VX = 0,
		VZ = 0,
		Mass = 0,
		Radius = 0,
		Shielded = false,
		Track = nil,
		GoneTick = nil,
	}
end

-- Takes a cell out of the arena. It does nothing when it is not there.
function WorldController.Remove(_self: any, id: number, tick: number)
	arriving[id] = nil
	local cell = cells[id]
	if cell or removed[id] == nil then
		removed[id] = { Tick = tick, Cell = cell }
	end
	if cell then
		cells[id] = nil
		if cell.IsOwn then
			ownCells[id % CellId.SLOTS] = nil
		end
		WorldController.CellRemoved:Fire(cell)
	end
end

-- A cell that is in the arena, or that has just disappeared from it.
function WorldController.Find(_self: any, id: number): Cell?
	local gone = removed[id]
	return cells[id] or (if gone then gone.Cell else nil)
end

-- Whether somebody else is in the same group as the player (see PartyController).
function WorldController.IsCompanion(self: any, contender: Contender): boolean
	local me = self.Me
	return me ~= nil and contender ~= me and me.Party > 0 and contender.Party == me.Party
end

-- True for the ids of the player's own cells.
function WorldController.IsMine(self: any, id: number): boolean
	return self.Me ~= nil and CellId.owner(id) == self.Me.Owner
end

local function learn(contender: Contender)
	local known = contenders[contender.Owner]
	if known then
		-- The same table is kept: the cells already have it.
		for key, value in contender :: any do
			(known :: any)[key] = value
		end
		WorldController.ContenderChanged:Fire(known)
	else
		contenders[contender.Owner] = contender
		if contender.UserId == localPlayer.UserId then
			WorldController.Me = contender
			WorldController.ContenderChanged:Fire(contender)
		end
	end
end

local function setPlaying(playing: boolean)
	if playing ~= WorldController.Playing then
		WorldController.Playing = playing
		if playing then
			WorldController.Life += 1
			WorldController.Waiting = false
		else
			prediction:Stop()
		end
		InputController:SetEnabled(playing)
		WorldController.StateChanged:Fire()
	end
end

-- When somebody divides, the new cell has to come out of one that was there before. This
-- finds the closest one of the same owner.
local function parentOf(id: number, x: number, z: number, tick: number): CellTrack.CellTrack?
	local closest, best = nil :: CellTrack.CellTrack?, math.huge
	for otherId, cell in cells do
		if cell.Track and otherId ~= id and CellId.owner(otherId) == CellId.owner(id) then
			local otherX, otherZ = cell.Track:At(tick)
			local distance = (otherX - x) ^ 2 + (otherZ - z) ^ 2
			if distance < best then
				closest, best = cell.Track, distance
			end
		end
	end
	return closest
end

local function onOtherCell(tick: number, state: SnapshotCodec.VisibleCell)
	local id = state.Id
	local contender = contenders[CellId.owner(id)]
	local gone = removed[id]
	if contender == nil or (gone and tick < gone.Tick) then
		return -- not announced yet, or it has disappeared since then
	end
	local cell = cells[id] or arriving[id]
	if cell == nil then
		cell = newCell(id, contender, false)
		local track = CellTrack.new()
		cell.Track = track
		arriving[id] = cell
		local before = tick - Config.Net.SnapshotInterval
		local parent = parentOf(id, state.X, state.Z, before)
		if parent then
			track:Push(before, parent:At(before))
		end
	end
	cell.GoneTick = nil
	cell.Shielded = state.Shielded
	if cell.Track then
		cell.Track:Push(tick, state.X, state.Z, state.Radius)
	end
end

local function onSnapshot(packet: buffer)
	local snapshot = SnapshotCodec.decode(packet)
	if snapshot.Tick < newestTick or snapshot.Arena ~= WorldController.Arena then
		return -- it was overtaken by a newer one on the way, or it is about another arena
	elseif snapshot.Tick > newestTick then
		newestTick = snapshot.Tick
		receivedParts = 0
		clock:Observe(snapshot.Tick)
		WorldController.Followed = snapshot.Followed
	end
	receivedParts = bit32.bor(receivedParts, bit32.lshift(1, snapshot.Part - 1))

	if snapshot.Part == 1 then
		local own = snapshot.Own
		if own and WorldController.Me then
			if requestedAt then
				roundTrip = os.clock() - requestedAt
				requestedAt = nil
			end
			ownTick = snapshot.Tick
			prediction:OnSnapshot(snapshot.Tick, own, snapshot.InputLead, roundTrip)
		end
		setPlaying(own ~= nil and WorldController.Me ~= nil)
	end
	for _, state in snapshot.Others do
		onOtherCell(snapshot.Tick, state)
	end

	-- Whoever is not in a complete snapshot is out of sight or has been absorbed.
	if receivedParts == bit32.lshift(1, snapshot.Parts) - 1 then
		for _, group in { cells, arriving } do
			for _, cell in group do
				if cell.Track and cell.GoneTick == nil and cell.Track:LastTick() < newestTick then
					cell.GoneTick = newestTick
				end
			end
		end
	end
end

-- Copies the predicted cells to the table with all the cells.
local function updateOwnCells()
	local me = WorldController.Me
	if me == nil then
		return
	end
	for slot, piece in prediction.Pieces do
		local cell = ownCells[slot]
		local isNew = cell == nil
		if isNew then
			local id = CellId.of(me.Owner, slot)
			local gone = removed[id]
			if gone and gone.Tick > ownTick then
				continue -- absorbed; the snapshot that takes it out of the prediction is on its way
			end
			cell = newCell(id, me, true)
			cells[id] = cell
			ownCells[slot] = cell
		end
		cell.X, cell.Z = piece.X, piece.Z
		cell.VX, cell.VZ = piece.VX, piece.VZ
		cell.Mass, cell.Radius = piece.Mass, piece.Radius
		cell.Shielded = prediction:Tick() < prediction.ShieldTick
		if isNew then
			WorldController.CellAdded:Fire(cell)
		end
	end
	for slot, cell in ownCells do
		if prediction.Pieces[slot] == nil then
			WorldController:Remove(cell.Id, prediction:Tick())
		end
	end
end

local function updateOtherCells(now: number)
	for id, cell in arriving do
		if cell.Track and now >= cell.Track:FirstTick() then
			arriving[id] = nil
			cells[id] = cell
			cell.X, cell.Z, cell.Radius, cell.VX, cell.VZ = cell.Track:Sample(now)
			cell.Mass = CellMath.mass(cell.Radius)
			WorldController.CellAdded:Fire(cell)
		end
	end
	for id, cell in cells do
		if cell.GoneTick and now >= cell.GoneTick then
			WorldController:Remove(id, cell.GoneTick)
		elseif cell.Track then
			cell.X, cell.Z, cell.Radius, cell.VX, cell.VZ = cell.Track:Sample(now)
			cell.Mass = CellMath.mass(cell.Radius)
		end
	end
	for id, gone in removed do
		if gone.Tick < newestTick - FORGET_TICKS then
			removed[id] = nil
		end
	end
end

-- Asks for a new cell. The server decides whether, when and where.
function WorldController.RequestSpawn(self: any)
	if self.Arena ~= self.WantedArena then
		wantsToPlay = true
		return
	end
	local now = os.clock()
	if requestedAt == nil or now - requestedAt > REQUEST_TIMEOUT then
		requestedAt = now
	end
	Remotes.RequestSpawn:FireServer()
end

-- They do not want to wait for the round any more.
function WorldController.CancelSpawn(self: any)
	wantsToPlay = false
	if self.Waiting then
		self.Waiting = false
		Remotes.RequestSpawn:FireServer(false)
		self.StateChanged:Fire()
	end
end

-- Asks to go to the arena of another mode.
function WorldController.RequestArena(self: any, arena: number)
	if self.Joined and arena ~= self.WantedArena then
		self.WantedArena = arena
		movedAt = os.clock()
		Remotes.ChooseMode:FireServer(arena)
	end
end

local function onEnter(news: { Arena: number, Contenders: { Contender } })
	for id in cells do
		WorldController:Remove(id, newestTick)
	end
	for _, known in { contenders, arriving, removed } :: { any } do
		table.clear(known)
	end
	receivedParts, requestedAt = 0, nil
	WorldController.Arena = news.Arena
	if not WorldController.Joined then
		WorldController.WantedArena = news.Arena
	end
	WorldController.Ground = Ground.new(news.Arena)
	WorldController.Me, WorldController.Followed = nil, 0
	WorldController.Waiting = false
	prediction:Enter(WorldController.Ground)
	setPlaying(false)
	for _, contender in news.Contenders do
		learn(contender)
	end
	WorldController.Joined = true
	WorldController.Entered:Fire()
	WorldController.StateChanged:Fire()
	if wantsToPlay then
		wantsToPlay = false
		WorldController:RequestSpawn()
	end
end

function WorldController.Init(_self: any)
	onWorldEvent("Enter", onEnter)
	onWorldEvent("Contender", learn)
	onWorldEvent("Gone", function(owner: number)
		contenders[owner] = nil
	end)
	onWorldEvent("Crowds", function(crowds: { number })
		WorldController.Crowds = crowds
		WorldController.CrowdsChanged:Fire()
	end)
	onWorldEvent("Waiting", function()
		requestedAt = nil
		WorldController.Waiting = true
		WorldController.StateChanged:Fire()
	end)
	Remotes.Snapshot.OnClientEvent:Connect(onSnapshot)
end

function WorldController.Update(self: any, dt: number)
	if self.Arena ~= self.WantedArena and os.clock() - movedAt > MODE_TIMEOUT then
		-- Too many changes in a row, and the server has not listened to the last one.
		movedAt = os.clock()
		Remotes.ChooseMode:FireServer(self.WantedArena)
	end
	if self.Playing then
		local x, z = InputController:GetTarget(prediction:Newest())
		local packet = prediction:Update(dt, x, z, InputController:TakeActions())
		if packet then
			Remotes.PlayerInput:FireServer(packet)
		end
	end
	updateOwnCells()
	self.DrawTick = clock:Advance(dt)
	updateOtherCells(self.DrawTick)
end

return WorldController
