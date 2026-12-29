local Simulation = require("../src/shared/Simulation")
local LevelData = require("../src/shared/LevelData")
local Physics = require("../src/shared/Physics")

local function equal(actual, expected, label)
	assert(
		actual == expected,
		(label or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)
	)
end

local function make(seed, width, height)
	return Simulation.new({ seed = seed, width = width, height = height, levelData = LevelData, physics = Physics })
end

local function testSeededBag()
	local a, b = make(1234), make(1234)
	equal(a.State.activePiece.type, b.State.activePiece.type, "seeded active piece")
	equal(table.concat(a.State.nextQueue, ","), table.concat(b.State.nextQueue, ","), "seeded queue")
	local probe, seen = make(1234), {}
	for _ = 1, 7 do
		seen[probe.State.activePiece.type] = true
		probe:hardDrop()
	end
	local count = 0
	for _ in pairs(seen) do
		count += 1
	end
	equal(count, 7, "each complete bag contains all seven pieces")
end

local function testMovementRotationAndDrop()
	local simulation = make(9)
	local piece = simulation.State.activePiece
	local initialX = piece.x
	assert(simulation:moveLeft(), "piece should move left")
	equal(piece.x, initialX - 1)
	assert(simulation:moveRight(), "piece should move right")
	equal(piece.x, initialX)
	assert(simulation:rotate(), "piece should rotate")
	equal(#piece.cells, 4)
	local distance = simulation:hardDrop()
	assert(distance > 0, "hard drop should reach floor")
	equal(simulation.State.score, distance * 2, "hard drop should award two points per row")
	local occupied = 0
	for y = 1, simulation.Height do
		for x = 1, simulation.Width do
			if simulation.State.board[y][x] ~= 0 then
				occupied += 1
			end
		end
	end
	equal(occupied, 4, "locked piece has four cells")
end

local function testHoldAndGravity()
	local simulation = make(34)
	local held = simulation.State.activePiece.type
	local expectedNext = simulation.State.nextQueue[1]
	assert(simulation:hold(), "hold should store current piece")
	equal(simulation.State.holdPiece, held)
	equal(simulation.State.activePiece.type, expectedNext, "empty hold should draw from next queue")
	assert(not simulation:hold(), "hold is limited to once per piece")
	simulation:hardDrop()
	assert(simulation:hold(), "hold should return after locking")
	local softDrop = make(35)
	local softDropScore = softDrop.State.score
	assert(softDrop:softDrop(), "soft drop should move one cell")
	equal(softDrop.State.score, softDropScore + 1, "soft drop should award one point")
	local gravity = make(5)
	local startY = gravity.State.activePiece.y
	gravity:update(0.1)
	equal(gravity.State.activePiece.y, startY, "gravity retains fractional interval")
	gravity:update(0.8)
	assert(gravity.State.activePiece.y > startY, "gravity advances after interval")
	gravity:setPaused(true)
	local pausedY = gravity.State.activePiece.y
	gravity:update(5)
	equal(gravity.State.activePiece.y, pausedY, "paused game does not advance")
	gravity:togglePause()
	assert(not gravity:isPaused(), "toggle pause resumes simulation")
end

local function testLineClearAndRestart()
	local clearing = make(9, 4, 4)
	local function arrangePiece()
		clearing.State.activePiece = {
			type = "I",
			shape = { { 1 } },
			cells = { { 0, 0 } },
			color = LevelData.Pieces.I.Color,
			x = 4,
			y = 4,
		}
		clearing.State.board[4] = { "I", "I", "I", 0 }
	end
	arrangePiece()
	clearing:_lock()
	equal(clearing.State.lines, 1)
	equal(clearing.State.score, 100)
	equal(clearing.State.combo, 0)
	equal(clearing.State.board[4][1], 0, "cleared row is empty")
	arrangePiece()
	clearing:_lock()
	equal(clearing.State.combo, 1)
	equal(clearing.State.score, 250, "second line clear includes combo points")
	clearing:_lock()
	equal(clearing.State.combo, -1, "a lock without a clear should reset combo")

	local state = make(44, 4, 4)
	for x = 1, 3 do
		state.State.board[1][x] = "T"
	end
	state.State.activePiece = { type = "I", shape = { { 1, 1, 1, 1 } }, cells = {}, color = {}, x = 1, y = 3 }
	state:_lock()
	assert(state.State.dead, "blocked spawn should end the game")
	state:restart(44)
	assert(not state.State.dead, "restart should clear death")
	equal(state.State.score, 0)
	equal(state.State.lines, 0)
	equal(state.State.combo, -1, "restart should reset combo")
	for y = 1, state.Height do
		for x = 1, state.Width do
			equal(state.State.board[y][x], 0, "restart should clear the board")
		end
	end
	equal(state.State.activePiece.type, make(44, 4, 4).State.activePiece.type, "restart restores seed")
end

testSeededBag()
testMovementRotationAndDrop()
testHoldAndGravity()
testLineClearAndRestart()
print("simulation tests passed")
