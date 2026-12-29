-- Pure grid operations for the deterministic Tetris simulation.
-- Board cells and piece-local cells use zero-based { x, y } coordinates.
local Physics = {}

local function cellKey(x, y)
	return tostring(x) .. "," .. tostring(y)
end

local function isOccupied(board, x, y)
	local occupied = board.Occupied or board.Cells
	if occupied == nil then
		return false
	end

	if occupied[cellKey(x, y)] == true then
		return true
	end

	-- Also accept a row-major matrix for callers that already store the board
	-- as rows. The public coordinate convention remains zero-based.
	local row = occupied[y + 1]
	if type(row) == "table" then
		local value = row[x + 1]
		return value ~= nil and value ~= false
	end
	return false
end

function Physics.CanPlace(board, cells, originX, originY)
	if not board or type(board.Width) ~= "number" or type(board.Height) ~= "number" then
		return false
	end

	for _, cell in ipairs(cells) do
		local x = originX + cell[1]
		local y = originY + cell[2]
		if x < 0 or x >= board.Width or y >= board.Height or isOccupied(board, x, y) then
			return false
		end
	end
	return true
end

function Physics.TryMove(board, piece, dx, dy)
	local x = piece.X + dx
	local y = piece.Y + dy
	if not Physics.CanPlace(board, piece.Cells, x, y) then
		return nil
	end

	return { X = x, Y = y, Cells = piece.Cells }
end

function Physics.RotateCells(cells, clockwise)
	local maxX, maxY = 0, 0
	for _, cell in ipairs(cells) do
		maxX = math.max(maxX, cell[1])
		maxY = math.max(maxY, cell[2])
	end

	local rotated = {}
	for index, cell in ipairs(cells) do
		if clockwise == false then
			rotated[index] = { cell[2], maxX - cell[1] }
		else
			rotated[index] = { maxY - cell[2], cell[1] }
		end
	end
	return rotated
end

function Physics.TryRotate(board, piece, clockwise)
	local cells = Physics.RotateCells(piece.Cells, clockwise)
	-- Basic horizontal wall kicks let pieces rotate beside either wall and
	-- resolve small overlaps without coupling this module to piece types.
	local kicks = { 0, -1, 1, -2, 2 }
	for _, offsetX in ipairs(kicks) do
		local x = piece.X + offsetX
		if Physics.CanPlace(board, cells, x, piece.Y) then
			return { X = x, Y = piece.Y, Cells = cells }
		end
	end
	return nil
end

function Physics.TryGravityStep(board, piece)
	return Physics.TryMove(board, piece, 0, 1)
end

-- Returns the moved piece, remaining fractional cell time, and number of
-- cells moved. If blocked, the remainder is zero so blocked gravity does not
-- accumulate into a sudden drop after the obstruction is removed.
function Physics.AdvanceGravity(board, piece, deltaTime, cellsPerSecond, remainder)
	local elapsed = math.max(0, deltaTime) + math.max(0, remainder or 0)
	local distance = elapsed * math.max(0, cellsPerSecond)
	local steps = math.floor(distance)
	local nextPiece = piece
	local moved = 0

	for _ = 1, steps do
		local candidate = Physics.TryGravityStep(board, nextPiece)
		if candidate == nil then
			return nextPiece, 0, moved, true
		end
		nextPiece = candidate
		moved += 1
	end

	return nextPiece, distance - steps, moved, false
end

return Physics
