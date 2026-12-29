--!strict

-- Presents the logical board and piece state as simple, reusable Roblox parts.
-- Coordinates in simulation state use the shared grid convention: x grows
-- right, rows grow down, and row 1 is the top of the board.

local EntityView = {}
EntityView.__index = EntityView

local DEFAULT_WIDTH = 10
local DEFAULT_HEIGHT = 20
local DEFAULT_CELL_SIZE = 2
local PIECE_COLORS = {
	I = Color3.fromRGB(0, 255, 255),
	O = Color3.fromRGB(255, 255, 0),
	T = Color3.fromRGB(160, 0, 240),
	S = Color3.fromRGB(0, 255, 0),
	Z = Color3.fromRGB(255, 0, 0),
	J = Color3.fromRGB(0, 0, 255),
	L = Color3.fromRGB(255, 165, 0),
}

local function toColor(value: any, fallback: Color3): Color3
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "table" then
		if value.r and value.g and value.b then
			local scale = if value.r > 1 or value.g > 1 or value.b > 1 then 255 else 1
			return Color3.new(value.r / scale, value.g / scale, value.b / scale)
		end
		if value[1] and value[2] and value[3] then
			if value[1] > 1 or value[2] > 1 or value[3] > 1 then
				return Color3.fromRGB(
					math.clamp(math.floor(value[1]), 0, 255),
					math.clamp(math.floor(value[2]), 0, 255),
					math.clamp(math.floor(value[3]), 0, 255)
				)
			end
			return Color3.new(value[1], value[2], value[3])
		end
	end
	return fallback
end

local function makePart(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function asCells(piece: any): { any }
	if type(piece) ~= "table" then
		return {}
	end
	local matrixShape = piece.shape or piece.Shape or piece.matrix or piece.Matrix
	local cells = piece.absoluteCells
		or piece.AbsoluteCells
		or matrixShape
		or piece.cells
		or piece.Cells
		or piece.blocks
		or piece.offsets
	if type(cells) ~= "table" then
		return {}
	end
	local result = {}
	local first = cells[1]
	if matrixShape == cells and type(first) == "table" then
		-- Physics matrices use row-major truthy cells; LevelData cell lists use
		-- zero-based { x, y } offsets.
		for y, row in ipairs(cells) do
			if type(row) == "table" then
				for x, value in ipairs(row) do
					if value ~= nil and value ~= false and value ~= 0 then
						table.insert(result, {
							x = x - 1,
							y = y - 1,
							color = if type(value) == "table" then value.color or value.Color else nil,
						})
					end
				end
			end
		end
	else
		for _, cell in ipairs(cells) do
			if type(cell) == "table" then
				local x = cell.x or cell.X or cell[1]
				local y = cell.y or cell.Y or cell[2]
				if type(x) == "number" and type(y) == "number" then
					table.insert(result, { x = x, y = y, color = cell.color or cell.Color })
				end
			end
		end
	end
	return result
end

local function cellColor(cell: any, fallback: Color3): Color3
	if cell == nil or cell == false or cell == 0 then
		return fallback
	end
	if type(cell) == "table" then
		return toColor(cell.color or cell.colour or cell, fallback)
	end
	if typeof(cell) == "Color3" then
		return cell
	end
	if type(cell) == "string" then
		return PIECE_COLORS[cell] or fallback
	end
	return fallback
end

function EntityView.new(dependencies: any?, options: any?)
	local self = setmetatable({}, EntityView)
	local parent = dependencies
	if type(dependencies) == "table" and typeof(dependencies) ~= "Instance" then
		options = options or dependencies
		self.World = dependencies.world or dependencies.World
		local config = dependencies.config or dependencies.Config or {}
		local physics = config.Physics or {}
		self.Width = options.width or options.Width or config.BoardWidth or DEFAULT_WIDTH
		self.Height = options.height or options.Height or config.BoardHeight or DEFAULT_HEIGHT
		self.CellSize = options.cellSize or options.CellSize or physics.GridSize or DEFAULT_CELL_SIZE
		self.Origin = options.origin or options.Origin or Vector3.zero
		parent = options.parent or (self.World and self.World._container) or workspace
	else
		options = options or {}
		self.Width = options.width or DEFAULT_WIDTH
		self.Height = options.height or DEFAULT_HEIGHT
		self.CellSize = options.cellSize or DEFAULT_CELL_SIZE
		self.Origin = options.origin or Vector3.zero
	end
	local colors = (options.config and options.config.Colors) or {}
	self.BoardColor = toColor(options.boardColor or colors.Block, Color3.fromRGB(80, 220, 255))
	self.GhostColor = toColor(options.ghostColor or colors.Ghost, Color3.fromRGB(255, 92, 122))
	self.EffectColor = toColor(options.effectColor, Color3.fromRGB(255, 235, 120))
	self.Root = Instance.new("Folder")
	self.Root.Name = "TetrisEntities"
	self.Root.Parent = parent
	self.BlockFolder = Instance.new("Folder")
	self.BlockFolder.Name = "Blocks"
	self.BlockFolder.Parent = self.Root
	self.GhostFolder = Instance.new("Folder")
	self.GhostFolder.Name = "Ghost"
	self.GhostFolder.Parent = self.Root
	self.EffectFolder = Instance.new("Folder")
	self.EffectFolder.Name = "Effects"
	self.EffectFolder.Parent = self.Root
	self.BlockPool = {}
	self.GhostPool = {}
	self.EffectPool = {}
	self.EffectSlots = {}
	return self
end

function EntityView:_position(x: number, y: number, zOffset: number?): Vector3
	local world = self.World
	if world and type(world.GridToWorld) == "function" then
		local position = world:GridToWorld(x, self.Height - y + 1)
		return position + Vector3.new(0, 0, zOffset or 0)
	end
	local size = self.CellSize
	return self.Origin + Vector3.new((x - (self.Width + 1) / 2) * size, (self.Height - y + 0.5) * size, zOffset or 0)
end

function EntityView:_part(pool: { Part }, index: number, parent: Instance, name: string): Part
	local part = pool[index]
	if not part then
		part = makePart(name, parent)
		pool[index] = part
	end
	part.Size = Vector3.new(self.CellSize * 0.94, self.CellSize * 0.94, self.CellSize * 0.72)
	part.Transparency = 0
	part.LocalTransparencyModifier = 0
	return part
end

function EntityView:_renderCells(
	pool: { Part },
	parent: Instance,
	cells: { any },
	zOffset: number,
	fallback: Color3,
	name: string
)
	for i, cell in ipairs(cells) do
		local part = self:_part(pool, i, parent, name)
		part.Position = self:_position(cell.x, cell.y, zOffset)
		part.Color = if name == "GhostBlock"
			then fallback
			else cellColor(cell.color and { color = cell.color } or cell.value or cell.kind or cell, fallback)
		part.Transparency = name == "GhostBlock" and 0.58 or 0
		part.Material = name == "GhostBlock" and Enum.Material.ForceField or Enum.Material.SmoothPlastic
		part:SetAttribute("GridX", cell.x)
		part:SetAttribute("GridY", cell.y)
	end
	for i = #cells + 1, #pool do
		pool[i].Transparency = 1
	end
end

function EntityView:_pieceCells(piece: any): { any }
	local cells = asCells(piece)
	if type(piece) ~= "table" then
		return cells
	end
	local position = piece.position or piece.Position
	local px = piece.x or piece.X or position and (position.x or position.X or position[1]) or 0
	local py = piece.y or piece.Y or position and (position.y or position.Y or position[2]) or 0
	local absolute = piece.absoluteCells ~= nil or piece.AbsoluteCells ~= nil
	for _, cell in ipairs(cells) do
		if not absolute then
			cell.x += px + 1
			cell.y += py + 1
		end
		cell.color = cell.color or piece.color or piece.Color or PIECE_COLORS[piece.type or piece.Type]
	end
	return cells
end

function EntityView:_boardCells(board: any): { any }
	local cells = {}
	if type(board) ~= "table" then
		return cells
	end
	for y = 1, self.Height do
		local row = board[y]
		if type(row) == "table" then
			for x = 1, self.Width do
				local value = row[x]
				if value ~= nil and value ~= false and value ~= 0 then
					table.insert(cells, { x = x, y = y, value = value })
				end
			end
		end
	end
	return cells
end

function EntityView:_renderEffects(effects: any, now: number)
	if type(effects) ~= "table" then
		effects = {}
	end
	local activeCount = 0
	for _, effect in ipairs(effects) do
		if type(effect) == "table" then
			local expiresAt = effect.expiresAt or effect.endTime
			local remaining = expiresAt and (expiresAt - now) or effect.remaining
			if remaining == nil or remaining > 0 then
				activeCount += 1
				local part = self:_part(self.EffectPool, activeCount, self.EffectFolder, "TetrisEffect")
				local position = effect.position or effect.Position
				local x = effect.x or effect.X or position and (position.x or position.X or position[1]) or 1
				local y = effect.y or effect.Y or position and (position.y or position.Y or position[2]) or 1
				local duration = effect.duration or effect.Duration or 0.35
				local age = effect.age
					or (effect.startTime and math.max(0, now - effect.startTime))
					or (remaining and math.max(0, duration - remaining))
					or 0
				local fade = remaining and math.clamp(remaining / duration, 0, 1) or 1
				local velocity = effect.velocity or effect.Velocity
				if typeof(velocity) == "Vector3" then
					x += velocity.X * age
					y -= velocity.Y * age
				elseif type(velocity) == "table" then
					x += (velocity.x or velocity.X or velocity[1] or 0) * age
					y -= (velocity.y or velocity.Y or velocity[2] or 0) * age
				end
				part.Position = self:_position(x, y, effect.zOffset or -0.1)
				part.Size = Vector3.new(
					self.CellSize * (effect.size or 0.42) * fade,
					self.CellSize * (effect.size or 0.42) * fade,
					self.CellSize * 0.22
				)
				part.Color = toColor(effect.color or effect.Color, self.EffectColor)
				part.Transparency = 1 - fade
				part.Material = Enum.Material.Neon
				part:SetAttribute("EffectType", effect.kind or effect.type or "particle")
			end
		end
	end
	for i = activeCount + 1, #self.EffectPool do
		self.EffectPool[i].Transparency = 1
	end
end

-- State accepts board[y][x], activePiece/currentPiece, ghostPiece/ghost, and
-- effects/particles. Pieces contain absolute grid cells or a shape/cells list
-- plus x and y. Effect lifetimes may be expressed as remaining seconds or an
-- absolute expiresAt/endTime using state.time.
function EntityView:Render(state: any)
	if type(state) ~= "table" then
		return
	end
	local settled = self:_boardCells(state.board or state.Board)
	local active = self:_pieceCells(
		state.activePiece or state.ActivePiece or state.currentPiece or state.CurrentPiece or state.active
	)
	local ghostPiece = state.ghostPiece or state.GhostPiece or state.ghost or state.Ghost
	if ghostPiece == nil then
		local activePiece = state.activePiece
			or state.ActivePiece
			or state.currentPiece
			or state.CurrentPiece
			or state.active
		if type(activePiece) == "table" then
			local cells = asCells(activePiece)
			local x = activePiece.x or activePiece.X or 0
			local y = activePiece.y or activePiece.Y or 0
			local board = state.board or state.Board
			local function canPlace(nextY: number): boolean
				for _, cell in ipairs(cells) do
					local gridX = x + cell.x + 1
					local gridY = nextY + cell.y + 1
					if gridX < 1 or gridX > self.Width or gridY < 1 or gridY > self.Height then
						return false
					end
					local row = type(board) == "table" and board[gridY]
					local value = type(row) == "table" and row[gridX]
					if value ~= nil and value ~= false and value ~= 0 then
						return false
					end
				end
				return true
			end
			local ghostY = y
			while canPlace(ghostY + 1) do
				ghostY += 1
			end
			ghostPiece = table.clone(activePiece)
			ghostPiece.Y = ghostY
		end
	end
	local ghosts = self:_pieceCells(ghostPiece)
	local allBlocks = table.clone(settled)
	for _, cell in ipairs(active) do
		table.insert(allBlocks, cell)
	end
	self:_renderCells(self.BlockPool, self.BlockFolder, allBlocks, 0.5, self.BoardColor, "Block")
	self:_renderCells(self.GhostPool, self.GhostFolder, ghosts, 0.32, self.GhostColor, "GhostBlock")
	self:_renderEffects(
		state.effects or state.Effects or state.particles or state.Particles,
		state.time or state.Time or 0
	)
end

function EntityView:Destroy()
	if self.Root then
		self.Root:Destroy()
	end
end

return EntityView
