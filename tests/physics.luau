local Physics = require("../src/shared/Physics")

local function expect(condition, message)
	if not condition then
		error(message, 2)
	end
end

local function sameCells(actual, expected)
	expect(#actual == #expected, "cell count differs")
	for index, cell in ipairs(expected) do
		expect(actual[index][1] == cell[1] and actual[index][2] == cell[2], "cell coordinate differs")
	end
end

local board = { Width = 10, Height = 20, Occupied = {} }
local piece = { X = 3, Y = 2, Cells = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } }

expect(Physics.CanPlace(board, piece.Cells, piece.X, piece.Y), "open cells should be placeable")
expect(not Physics.CanPlace(board, piece.Cells, -1, piece.Y), "left wall should collide")
expect(not Physics.CanPlace(board, piece.Cells, piece.X, 19), "floor should collide")

board.Occupied["4,3"] = true
expect(not Physics.CanPlace(board, piece.Cells, piece.X, piece.Y), "occupied cell should collide")
board.Occupied["4,3"] = nil
local matrixBoard = { Width = 10, Height = 20, Occupied = { [4] = { [5] = "T" } } }
expect(not Physics.CanPlace(matrixBoard, { { 0, 0 } }, 4, 3), "row-major board values should collide")

local shifted = Physics.TryMove(board, piece, -1, 1)
expect(shifted ~= nil and shifted.X == 2 and shifted.Y == 3, "valid movement should return a shifted piece")
expect(Physics.TryMove(board, piece, -4, 0) == nil, "invalid movement should fail")

local rotated = Physics.RotateCells({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }, true)
sameCells(rotated, { { 1, 0 }, { 1, 1 }, { 0, 0 }, { 0, 1 } })
local lineRotated = Physics.RotateCells({ { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 } }, true)
sameCells(lineRotated, { { 0, 0 }, { 0, 1 }, { 0, 2 }, { 0, 3 } })

local wallPiece = { X = 8, Y = 4, Cells = { { 0, 0 }, { 0, 1 }, { 0, 2 }, { 0, 3 } } }
local kicked = Physics.TryRotate(board, wallPiece, true)
expect(kicked ~= nil and kicked.X == 6, "rotation should kick a line piece away from the right wall")
expect(Physics.TryGravityStep(board, piece).Y == 3, "gravity step should move down one row")

local falling = { X = 0, Y = 0, Cells = { { 0, 0 } } }
local advanced, remainder, moved, blocked = Physics.AdvanceGravity(board, falling, 0.25, 4, 0)
expect(
	advanced.Y == 1 and moved == 1 and math.abs(remainder) < 1e-9 and not blocked,
	"gravity should consume whole cells"
)
board.Occupied["0,2"] = true
advanced, remainder, moved, blocked = Physics.AdvanceGravity(board, advanced, 0.5, 4, 0)
expect(
	advanced.Y == 1 and moved == 0 and remainder == 0 and blocked,
	"blocked gravity should stop and clear accumulated time"
)

print("physics tests passed")
