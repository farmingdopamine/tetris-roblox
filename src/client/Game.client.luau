-- Client composition root for the deterministic shared simulation.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local LevelData = require(Shared:WaitForChild("LevelData"))
local Physics = require(Shared:WaitForChild("Physics"))
local Simulation = require(Shared:WaitForChild("Simulation"))
local Client = script.Parent
local WorldView = require(Client:WaitForChild("WorldView"))
local EntityView = require(Client:WaitForChild("EntityView"))
local HudView = require(Client:WaitForChild("HudView"))
local Input = require(Client:WaitForChild("Input"))
local Audio = require(Client:WaitForChild("Audio"))
local player = Players.LocalPlayer

-- Adapt simulation's one-based matrices to Physics' zero-based grid API.
local function physicsCells(shape)
	local cells = {}
	for y, row in ipairs(shape) do
		for x, filled in ipairs(row) do
			if filled ~= nil and filled ~= false and filled ~= 0 then
				table.insert(cells, { x - 1, y - 1 })
			end
		end
	end
	return cells
end

local function physicsBoard(board, width, height)
	local occupied = table.create(height)
	for y = 1, height do
		local source = board[y] or {}
		local row = table.create(width, false)
		for x = 1, width do
			row[x] = source[x] ~= nil and source[x] ~= false and source[x] ~= 0
		end
		occupied[y] = row
	end
	return { Width = width, Height = height, Occupied = occupied }
end

local simulationPhysics = {}
function simulationPhysics.CanPlace(board, shape, x, y, width, height)
	return Physics.CanPlace(physicsBoard(board, width, height), physicsCells(shape), x - 1, y - 1)
end
function simulationPhysics.Move(board, shape, x, y, dx, dy, width, height)
	local piece = { X = x - 1, Y = y - 1, Cells = physicsCells(shape) }
	local moved = Physics.TryMove(physicsBoard(board, width, height), piece, dx, dy)
	if moved then
		return moved.X + 1, moved.Y + 1, true
	end
	return x, y, false
end
function simulationPhysics.TryGravity(board, shape, x, y, width, height)
	local piece = { X = x - 1, Y = y - 1, Cells = physicsCells(shape) }
	local moved = Physics.TryGravityStep(physicsBoard(board, width, height), piece)
	if moved then
		return moved.X + 1, moved.Y + 1, true
	end
	return x, y, false
end
function simulationPhysics.TryRotate(board, shape, x, y, width, height)
	local piece = { X = x - 1, Y = y - 1, Cells = physicsCells(shape) }
	local rotated = Physics.TryRotate(physicsBoard(board, width, height), piece, true)
	if not rotated then
		return shape, x, y, false
	end
	local maxX, maxY = 0, 0
	for _, cell in ipairs(rotated.Cells) do
		maxX = math.max(maxX, cell[1])
		maxY = math.max(maxY, cell[2])
	end
	local matrix = table.create(maxY + 1)
	for row = 1, maxY + 1 do
		matrix[row] = table.create(maxX + 1, 0)
	end
	for _, cell in ipairs(rotated.Cells) do
		matrix[cell[2] + 1][cell[1] + 1] = 1
	end
	return matrix, rotated.X + 1, rotated.Y + 1, true
end
function simulationPhysics.DropDistance(board, shape, x, y, width, height)
	local wrapped = physicsBoard(board, width, height)
	local cells = physicsCells(shape)
	local distance = 0
	while Physics.CanPlace(wrapped, cells, x - 1, y + distance) do
		distance += 1
	end
	return math.max(distance - 1, 0)
end

local simulation = Simulation.new({
	config = Config,
	levelData = LevelData,
	physics = simulationPhysics,
	seed = math.floor(os.clock() * 100000) % 2147483647,
})
local state = simulation:getState()
local paused = false
local destroyed = false
local connections = {}

local world = WorldView.new()
local width, height = world:GetBoardSize()
local entities = EntityView.new({ world = world, config = Config, width = width, height = height })
local hud = HudView.new({ player = player, config = Config })
local audio = Audio.new({ config = Config })

local function setPaused(value)
	if state.dead then
		return
	end
	paused = if type(value) == "boolean" then value else not paused
	simulation:setPaused(paused)
end

hud:init({
	simulation = {
		isPaused = function()
			return paused
		end,
		setPaused = function(_, value)
			setPaused(value)
		end,
	},
})
audio:init()

local function colorFor(pieceType)
	local piece = LevelData.Pieces[pieceType]
	return piece and piece.Color or Config.Colors.Block
end

local function viewPiece(piece, color)
	if not piece then
		return nil
	end
	return { x = piece.x, y = piece.y, cells = piece.cells, color = color }
end

local function present()
	local board = table.create(simulation.Height)
	for y = 1, simulation.Height do
		local row = table.create(simulation.Width, false)
		for x = 1, simulation.Width do
			local pieceType = state.board[y][x]
			if pieceType ~= nil and pieceType ~= false and pieceType ~= 0 then
				row[x] = { color = colorFor(pieceType) }
			end
		end
		board[y] = row
	end
	local active = state.activePiece
	local activeColor = active and colorFor(active.type) or nil
	local viewState = {
		board = board,
		activePiece = viewPiece(active, activeColor),
		ghostPiece = viewPiece(state.ghostPiece, activeColor),
		score = state.score,
		level = state.level,
		lines = state.lines,
		hold = state.holdPiece,
		queue = state.nextQueue,
		paused = paused,
		gameOver = state.dead,
		time = os.clock(),
	}
	entities:Render(viewState)
	hud:Update(viewState)
	audio:update(viewState)
end

local function play(cue, result)
	audio:onAction(cue, result)
end
local function move(direction, cue)
	if paused or state.dead then
		return
	end
	local moved = simulation:move(direction)
	if moved then
		play(cue, moved)
		present()
	end
end
local function togglePause()
	if state.dead then
		return
	end
	setPaused(not paused)
	play("togglePause", true)
	present()
end

local input = Input.new({
	player = player,
	actions = {
		moveLeft = function()
			move(-1, "moveLeft")
		end,
		moveRight = function()
			move(1, "moveRight")
		end,
		softDrop = function()
			if not paused and not state.dead then
				local moved = simulation:softDrop()
				if moved then
					play("softDrop", moved)
					present()
				end
			end
		end,
		rotate = function()
			if not paused and not state.dead then
				local rotated = simulation:rotate()
				if rotated then
					play("rotate", rotated)
					present()
				end
			end
		end,
		hardDrop = function()
			if not paused and not state.dead then
				local distance = simulation:hardDrop()
				if distance > 0 then
					play("hardDrop", distance)
				end
				present()
			end
		end,
		hold = function()
			if not paused and not state.dead then
				local held = simulation:hold()
				if held then
					play("hold", held)
					present()
				end
			end
		end,
		togglePause = togglePause,
	},
})
input:init()
present()

connections[#connections + 1] = RunService.Heartbeat:Connect(function(deltaTime)
	if destroyed then
		return
	end
	world:Update(deltaTime)
	if not paused and not state.dead then
		local previousLines = state.lines
		simulation:update(math.min(deltaTime, Config.Physics.MaxDelta or deltaTime))
		if state.lines > previousLines then
			world:Shake(0.18, 0.22)
		end
		present()
	end
end)

script.Destroying:Connect(function()
	if destroyed then
		return
	end
	destroyed = true
	input:destroy()
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
	hud:Destroy()
	entities:Destroy()
	world:Destroy()
	audio:destroy()
end)
