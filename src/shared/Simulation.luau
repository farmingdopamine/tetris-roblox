--!strict
-- Deterministic, presentation-free Tetris state machine.
local Simulation = {}
Simulation.__index = Simulation

local DEFAULT_WIDTH, DEFAULT_HEIGHT, PREVIEW_COUNT = 10, 20, 5
local LINE_SCORES = { 0, 100, 300, 500, 800 }
local MODULUS = 2147483647

local function copyCells(cells)
	local result = {}
	for index, cell in ipairs(cells) do
		result[index] = { cell[1], cell[2] }
	end
	return result
end

local function shapeFromCells(cells)
	local width, height = 1, 1
	for _, cell in ipairs(cells) do
		width = math.max(width, cell[1] + 1)
		height = math.max(height, cell[2] + 1)
	end
	local shape = table.create(height)
	for y = 1, height do
		shape[y] = table.create(width, 0)
	end
	for _, cell in ipairs(cells) do
		shape[cell[2] + 1][cell[1] + 1] = 1
	end
	return shape
end

local function cellsFromShape(shape)
	local cells = {}
	for y, row in ipairs(shape) do
		for x, value in ipairs(row) do
			if value ~= 0 then
				table.insert(cells, { x - 1, y - 1 })
			end
		end
	end
	return cells
end

local function makePhysicsBoard(state, width, height)
	local occupied = {}
	for y = 1, height do
		for x = 1, width do
			local value = state.board[y][x]
			if value ~= nil and value ~= false and value ~= 0 then
				occupied[tostring(x - 1) .. "," .. tostring(y - 1)] = true
			end
		end
	end
	return { Width = width, Height = height, Occupied = occupied }
end

local function canPlace(self, shape, x, y)
	return self.Physics.CanPlace(
		makePhysicsBoard(self.State, self.Width, self.Height),
		cellsFromShape(shape),
		x - 1,
		y - 1
	)
end

local function moveCandidate(self, shape, x, y, dx, dy)
	local result = self.Physics.TryMove(makePhysicsBoard(self.State, self.Width, self.Height), {
		X = x - 1,
		Y = y - 1,
		Cells = cellsFromShape(shape),
	}, dx, dy)
	if result then
		return result.X + 1, result.Y + 1, true
	end
	return x, y, false
end

local function dropDistance(self, shape, x, y)
	local distance = 0
	while canPlace(self, shape, x, y + distance + 1) do
		distance += 1
	end
	return distance
end

function Simulation.new(dependencies)
	dependencies = dependencies or {}
	local self = setmetatable({}, Simulation)
	self.LevelData = dependencies.levelData or require("./LevelData")
	self.Physics = dependencies.physics or require("./Physics")
	self.Width = dependencies.width or DEFAULT_WIDTH
	self.Height = dependencies.height or DEFAULT_HEIGHT
	self.Seed = dependencies.seed or 1
	self:restart(self.Seed)
	return self
end

function Simulation:_resetRandom(seed)
	self.RandomState = math.floor(math.abs(tonumber(seed) or 1)) % MODULUS
	if self.RandomState == 0 then
		self.RandomState = 1
	end
end

function Simulation:_drawType()
	if #self.Bag == 0 then
		self.Bag = {}
		for kind in pairs(self.LevelData.Pieces) do
			table.insert(self.Bag, kind)
		end
		table.sort(self.Bag)
		for i = #self.Bag, 2, -1 do
			self.RandomState = (self.RandomState * 48271) % MODULUS
			local j = (self.RandomState % i) + 1
			self.Bag[i], self.Bag[j] = self.Bag[j], self.Bag[i]
		end
	end
	return table.remove(self.Bag)
end

function Simulation:_refillQueue()
	while #self.State.nextQueue < PREVIEW_COUNT do
		table.insert(self.State.nextQueue, self:_drawType())
	end
end

function Simulation:_makePiece(kind)
	local data = self.LevelData.Pieces[kind]
	local cells = copyCells(data.Cells)
	local maxX = 0
	for _, cell in ipairs(cells) do
		maxX = math.max(maxX, cell[1] + 1)
	end
	return {
		type = kind,
		cells = cells,
		shape = shapeFromCells(cells),
		color = data.Color,
		x = math.floor((self.Width - maxX) / 2) + 1,
		y = 1,
	}
end

function Simulation:_updateGhost()
	local piece = self.State.activePiece
	if not piece then
		self.State.ghostPiece = nil
		return
	end
	local ghost = table.clone(piece)
	ghost.y += dropDistance(self, piece.shape, piece.x, piece.y)
	self.State.ghostPiece = ghost
end

function Simulation:_spawn(kind)
	local piece = self:_makePiece(kind)
	self.State.activePiece = piece
	self.State.gravityAccumulator = 0
	self.State.canHold = true
	if not canPlace(self, piece.shape, piece.x, piece.y) then
		self.State.activePiece = nil
		self.State.dead = true
	end
	return piece
end

function Simulation:_spawnNext()
	self:_refillQueue()
	local kind = table.remove(self.State.nextQueue, 1)
	self:_refillQueue()
	self.State.canHold = true
	return self:_spawn(kind)
end

function Simulation:restart(seed)
	if seed ~= nil then
		self.Seed = seed
	end
	self:_resetRandom(self.Seed)
	self.Bag = {}
	local board = table.create(self.Height)
	for y = 1, self.Height do
		board[y] = table.create(self.Width, 0)
	end
	self.State = {
		board = board,
		activePiece = nil,
		ghostPiece = nil,
		nextQueue = {},
		holdPiece = nil,
		canHold = true,
		score = 0,
		lines = 0,
		level = 0,
		combo = -1,
		dead = false,
		paused = false,
		time = 0,
		gravityAccumulator = 0,
	}
	self:_spawnNext()
	self:_updateGhost()
	return self.State
end

function Simulation:getState()
	return self.State
end

function Simulation:move(direction)
	local piece = self.State.activePiece
	if self.State.dead or self.State.paused or not piece then
		return false
	end
	local x, y, moved = moveCandidate(self, piece.shape, piece.x, piece.y, direction, 0)
	if moved then
		piece.x, piece.y = x, y
		self:_updateGhost()
	end
	return moved
end
function Simulation:moveLeft()
	return self:move(-1)
end
function Simulation:moveRight()
	return self:move(1)
end

function Simulation:rotate(clockwise)
	local piece = self.State.activePiece
	if self.State.dead or self.State.paused or not piece then
		return false
	end
	if piece.type == "O" then
		return true
	end
	local rotated = self.Physics.TryRotate(makePhysicsBoard(self.State, self.Width, self.Height), {
		X = piece.x - 1,
		Y = piece.y - 1,
		Cells = cellsFromShape(piece.shape),
	}, clockwise ~= false)
	if not rotated then
		return false
	end
	piece.shape = shapeFromCells(rotated.Cells)
	piece.cells = copyCells(rotated.Cells)
	piece.x, piece.y = rotated.X + 1, rotated.Y + 1
	self:_updateGhost()
	return true
end

function Simulation:_clearLines()
	local kept, cleared = {}, 0
	for y = self.Height, 1, -1 do
		local full = true
		for x = 1, self.Width do
			if not self.State.board[y][x] or self.State.board[y][x] == 0 then
				full = false
				break
			end
		end
		if full then
			cleared += 1
		else
			table.insert(kept, 1, self.State.board[y])
		end
	end
	while #kept < self.Height do
		table.insert(kept, 1, table.create(self.Width, 0))
	end
	self.State.board = kept
	if cleared > 0 then
		self.State.lines += cleared
		self.State.level = self.LevelData.GetLevelForLines(self.State.lines)
		self.State.combo += 1
		self.State.score += (LINE_SCORES[math.min(cleared, 4) + 1] or 0) * (self.State.level + 1)
		if self.State.combo > 0 then
			self.State.score += 50 * self.State.combo * (self.State.level + 1)
		end
	else
		self.State.combo = -1
	end
	return cleared
end

function Simulation:_lock()
	local piece = self.State.activePiece
	if not piece then
		return
	end
	for _, cell in ipairs(cellsFromShape(piece.shape)) do
		local x, y = piece.x + cell[1], piece.y + cell[2]
		if y < 1 then
			self.State.dead = true
			self.State.activePiece = nil
			return
		end
		self.State.board[y][x] = piece.type
	end
	self:_clearLines()
	self:_spawnNext()
	self:_updateGhost()
end

function Simulation:softDrop()
	local piece = self.State.activePiece
	if self.State.dead or self.State.paused or not piece then
		return false
	end
	local x, y, moved = moveCandidate(self, piece.shape, piece.x, piece.y, 0, 1)
	if moved then
		piece.x, piece.y, self.State.score = x, y, self.State.score + 1
		self:_updateGhost()
	else
		self:_lock()
	end
	return moved
end

function Simulation:hardDrop()
	local piece = self.State.activePiece
	if self.State.dead or self.State.paused or not piece then
		return 0
	end
	local distance = dropDistance(self, piece.shape, piece.x, piece.y)
	piece.y += distance
	self.State.score += distance * 2
	self:_lock()
	return distance
end

function Simulation:hold()
	local piece = self.State.activePiece
	if self.State.dead or self.State.paused or not piece or not self.State.canHold then
		return false
	end
	local current, held = piece.type, self.State.holdPiece
	self.State.holdPiece, self.State.canHold = current, false
	if held then
		self:_spawn(held)
	else
		self:_spawnNext()
	end
	self.State.canHold = false
	self:_updateGhost()
	return true
end

function Simulation:setPaused(value)
	self.State.paused = value == true
	return self.State.paused
end
function Simulation:togglePause()
	return self:setPaused(not self.State.paused)
end
function Simulation:isPaused()
	return self.State.paused
end

function Simulation:update(deltaTime)
	local state = self.State
	if state.dead or state.paused then
		return state
	end
	deltaTime = math.max(0, tonumber(deltaTime) or 0)
	state.time += deltaTime
	local rate = self.LevelData.GetLevel(state.level).GravityCellsPerSecond
	state.gravityAccumulator += deltaTime * rate
	while state.gravityAccumulator >= 1 and not state.dead do
		state.gravityAccumulator -= 1
		if not self:softDropGravity() then
			state.gravityAccumulator = 0
			self:_lock()
		end
	end
	self:_updateGhost()
	return state
end

function Simulation:softDropGravity()
	local piece = self.State.activePiece
	if not piece then
		return false
	end
	local x, y, moved = moveCandidate(self, piece.shape, piece.x, piece.y, 0, 1)
	if moved then
		piece.x, piece.y = x, y
		return true
	end
	return false
end

-- State-oriented aliases are kept for the pure-module callers and Lune tests.
local function fromInstance(instance)
	local source = instance.State
	local board = table.create(instance.Height)
	for y = 1, instance.Height do
		board[y] = table.create(instance.Width, false)
		for x = 1, instance.Width do
			local value = source.board[y][x]
			board[y][x] = if value == 0 then false else value
		end
	end
	local state = {
		InitialSeed = instance.Seed,
		RandomSeed = instance.RandomState,
		Board = board,
		Queue = table.clone(source.nextQueue),
		Bag = table.clone(instance.Bag),
		BagIndex = 1,
		Active = nil,
		Hold = source.holdPiece,
		CanHold = source.canHold,
		Score = source.score,
		Lines = source.lines,
		Level = source.level,
		Combo = source.combo,
		Alive = not source.dead,
		GameOver = source.dead,
		GravityAccumulator = source.gravityAccumulator,
	}
	if source.activePiece then
		local p = source.activePiece
		state.Active =
			{ Type = p.type, X = p.x - 1, Y = p.y - 1, Rotation = p.rotation or 0, Cells = cellsFromShape(p.shape) }
	end
	return state
end

local function toInstance(self, state)
	local board = table.create(self.Height)
	for y = 1, self.Height do
		board[y] = table.create(self.Width, 0)
		for x = 1, self.Width do
			board[y][x] = if state.Board[y][x] == false then 0 else state.Board[y][x]
		end
	end
	local active
	if state.Active then
		local p = state.Active
		local cells = copyCells(p.Cells)
		active = {
			type = p.Type,
			x = p.X + 1,
			y = p.Y + 1,
			rotation = p.Rotation,
			cells = cells,
			shape = shapeFromCells(cells),
			color = self.LevelData.Pieces[p.Type].Color,
		}
	end
	self.State = {
		board = board,
		activePiece = active,
		ghostPiece = nil,
		nextQueue = table.clone(state.Queue),
		holdPiece = state.Hold,
		canHold = state.CanHold,
		score = state.Score,
		lines = state.Lines,
		level = state.Level,
		combo = state.Combo,
		dead = state.GameOver,
		paused = false,
		time = 0,
		gravityAccumulator = state.GravityAccumulator,
	}
	self.RandomState, self.Bag = state.RandomSeed, table.clone(state.Bag)
	self:_updateGhost()
	return state
end

local function asObject(state)
	local object = setmetatable({
		LevelData = require("./LevelData"),
		Physics = require("./Physics"),
		Width = Simulation.Width,
		Height = Simulation.Height,
	}, Simulation)
	local board = table.create(Simulation.Height)
	for y = 1, Simulation.Height do
		board[y] = table.create(Simulation.Width, 0)
		for x = 1, Simulation.Width do
			board[y][x] = if state.Board[y][x] == false then 0 else state.Board[y][x]
		end
	end
	local active
	if state.Active then
		local p = state.Active
		local cells = copyCells(p.Cells)
		active = {
			type = p.Type,
			x = p.X + 1,
			y = p.Y + 1,
			rotation = p.Rotation,
			cells = cells,
			shape = shapeFromCells(cells),
			color = object.LevelData.Pieces[p.Type].Color,
		}
	end
	object.State = {
		board = board,
		activePiece = active,
		ghostPiece = nil,
		nextQueue = table.clone(state.Queue),
		holdPiece = state.Hold,
		canHold = state.CanHold,
		score = state.Score,
		lines = state.Lines,
		level = state.Level,
		combo = state.Combo,
		dead = state.GameOver,
		paused = false,
		time = 0,
		gravityAccumulator = state.GravityAccumulator,
	}
	object.Seed, object.RandomState, object.Bag = state.InitialSeed, state.RandomSeed, table.clone(state.Bag)
	return object
end

function Simulation.New(seed)
	local object = Simulation.new({ seed = seed })
	return fromInstance(object)
end
function Simulation.Restart(state, seed)
	local fresh = Simulation.New(seed or state.InitialSeed)
	for key in pairs(state) do
		state[key] = nil
	end
	for key, value in pairs(fresh) do
		state[key] = value
	end
	return state
end
function Simulation.Move(state, dx, dy)
	local object = asObject(state)
	local moved = object:move(dx or 0)
	if moved and dy and dy ~= 0 then
		for _ = 1, math.abs(dy) do
			local x, y, ok = moveCandidate(
				object,
				object.State.activePiece.shape,
				object.State.activePiece.x,
				object.State.activePiece.y,
				0,
				dy > 0 and 1 or -1
			)
			if not ok then
				break
			end
			object.State.activePiece.x, object.State.activePiece.y = x, y
		end
	end
	toInstance(object, state)
	return moved
end
function Simulation.Rotate(state, direction)
	local object = asObject(state)
	local result = object:rotate((direction or 1) >= 0)
	toInstance(object, state)
	return result
end
function Simulation.HardDrop(state)
	local object = asObject(state)
	local result = object:hardDrop()
	toInstance(object, state)
	return result
end
function Simulation.HoldPiece(state)
	local object = asObject(state)
	local result = object:hold()
	toInstance(object, state)
	return result
end
function Simulation.Step(state, deltaTime, softDrop)
	local object = asObject(state)
	local moved = 0
	if softDrop then
		local steps = math.floor(math.max(0, deltaTime or 0) * 20)
		for _ = 1, math.max(steps, 1) do
			if object:softDrop() then
				moved += 1
			else
				break
			end
		end
	else
		local oldY = object.State.activePiece and object.State.activePiece.y or 0
		object:update(deltaTime)
		if object.State.activePiece then
			moved = math.max(0, object.State.activePiece.y - oldY)
		end
	end
	toInstance(object, state)
	return moved
end
function Simulation.GetGhostY(state)
	local object = asObject(state)
	return object.State.ghostPiece and object.State.ghostPiece.y - 1 or nil
end

return Simulation
