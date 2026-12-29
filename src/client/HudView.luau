-- Screen-space score and queue display for the Tetris playfield.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local HudView = {}
HudView.__index = HudView

local PIECE_COLORS = {
	I = Color3.fromRGB(0, 235, 255),
	O = Color3.fromRGB(255, 222, 45),
	T = Color3.fromRGB(179, 91, 255),
	S = Color3.fromRGB(89, 231, 111),
	Z = Color3.fromRGB(255, 91, 104),
	J = Color3.fromRGB(92, 137, 255),
	L = Color3.fromRGB(255, 170, 74),
}

local PIECE_SHAPES = {
	I = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 } },
	O = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } },
	T = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } },
	S = { { 1, 0 }, { 2, 0 }, { 0, 1 }, { 1, 1 } },
	Z = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 2, 1 } },
	J = { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } },
	L = { { 2, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } },
}

local function rounded(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = instance
	return corner
end

local function label(parent, name, text, size, position, font, color)
	local item = Instance.new("TextLabel")
	item.Name = name
	item.BackgroundTransparency = 1
	item.Size = size
	item.Position = position
	item.Font = font or Enum.Font.GothamMedium
	item.Text = text
	item.TextColor3 = color or Color3.fromRGB(238, 243, 255)
	item.TextScaled = true
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = parent
	return item
end

local function card(parent, name, title, position, size)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = Color3.fromRGB(20, 25, 46)
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.Parent = parent
	rounded(frame, 12)
	local heading = label(
		frame,
		"Heading",
		title,
		UDim2.new(1, -22, 0, 22),
		UDim2.fromOffset(11, 9),
		Enum.Font.GothamBold,
		Color3.fromRGB(148, 168, 210)
	)
	heading.TextSize = 13
	heading.TextScaled = false
	return frame
end

local function displayName(piece)
	if type(piece) == "string" then
		return string.upper(piece)
	elseif type(piece) == "table" then
		return string.upper(
			tostring(piece.kind or piece.type or piece.Type or piece.name or piece.id or piece.pieceType or "")
		)
	end
	return ""
end

local function numberText(value)
	local number = tonumber(value) or 0
	return tostring(math.max(0, math.floor(number)))
end

function HudView.new(options)
	options = options or {}
	local player = options.player or Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui and player then
		playerGui = player:WaitForChild("PlayerGui", 10)
	end

	local self = setmetatable({ _destroyed = false }, HudView)
	if not playerGui then
		return self
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "TetrisHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	self._gui = gui

	local backgroundRgb = Config.Colors and Config.Colors.Background or { 12, 14, 28 }
	local blockRgb = Config.Colors and Config.Colors.Block or { 80, 220, 255 }
	local background = Color3.fromRGB(backgroundRgb[1] or 12, backgroundRgb[2] or 14, backgroundRgb[3] or 28)
	local accent = Color3.fromRGB(blockRgb[1] or 80, blockRgb[2] or 220, blockRgb[3] or 255)

	local title = label(
		gui,
		"Title",
		"TETRIS",
		UDim2.fromOffset(190, 42),
		UDim2.new(0.5, -95, 0, 26),
		Enum.Font.GothamBlack,
		Color3.fromRGB(242, 247, 255)
	)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextSize = 30
	title.TextScaled = false

	local stats = card(gui, "Stats", "RUN", UDim2.new(0, 26, 0.5, -154), UDim2.fromOffset(184, 308))
	local function statRow(name, caption, y)
		local captionLabel = label(
			stats,
			name .. "Caption",
			caption,
			UDim2.new(1, -24, 0, 18),
			UDim2.fromOffset(12, y),
			Enum.Font.GothamBold,
			Color3.fromRGB(136, 157, 202)
		)
		captionLabel.TextSize = 12
		captionLabel.TextScaled = false
		local value = label(
			stats,
			name,
			"0",
			UDim2.new(1, -24, 0, 42),
			UDim2.fromOffset(12, y + 18),
			Enum.Font.GothamBold,
			Color3.fromRGB(247, 249, 255)
		)
		value.TextSize = 28
		value.TextScaled = false
		return value
	end
	self._score = statRow("Score", "SCORE", 42)
	self._level = statRow("Level", "LEVEL", 116)
	self._lines = statRow("Lines", "LINES", 190)

	local holdCard = card(gui, "HoldCard", "HOLD", UDim2.new(1, -210, 0.5, -154), UDim2.fromOffset(184, 112))
	local nextCard = card(gui, "NextCard", "NEXT", UDim2.new(1, -210, 0.5, -30), UDim2.fromOffset(184, 330))
	self._holdSlot = Instance.new("Frame")
	self._holdSlot.Name = "Piece"
	self._holdSlot.BackgroundTransparency = 1
	self._holdSlot.Position = UDim2.new(0, 10, 0, 31)
	self._holdSlot.Size = UDim2.new(1, -20, 1, -39)
	self._holdSlot.Parent = holdCard
	self._nextSlots = {}
	for index = 1, 5 do
		local slot = Instance.new("Frame")
		slot.Name = "Piece" .. index
		slot.BackgroundTransparency = 1
		slot.Position = UDim2.new(0, 10, 0, 27 + (index - 1) * 58)
		slot.Size = UDim2.new(1, -20, 0, 54)
		slot.Parent = nextCard
		self._nextSlots[index] = slot
	end

	local pauseButton = Instance.new("TextButton")
	pauseButton.Name = "PauseHint"
	pauseButton.AnchorPoint = Vector2.new(0.5, 1)
	pauseButton.Position = UDim2.new(0.5, 0, 1, -22)
	pauseButton.Size = UDim2.fromOffset(190, 34)
	pauseButton.BackgroundColor3 = background
	pauseButton.BackgroundTransparency = 0.18
	pauseButton.BorderSizePixel = 0
	pauseButton.Font = Enum.Font.GothamMedium
	pauseButton.Text = "P  ·  PAUSE"
	pauseButton.TextColor3 = Color3.fromRGB(168, 183, 217)
	pauseButton.TextSize = 13
	pauseButton.Parent = gui
	rounded(pauseButton, 10)
	self._pauseButton = pauseButton

	local overlay = Instance.new("Frame")
	overlay.Name = "PauseOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = background
	overlay.BackgroundTransparency = 0.23
	overlay.Visible = false
	overlay.ZIndex = 5
	overlay.Parent = gui
	local pauseText = label(
		overlay,
		"Paused",
		"PAUSED",
		UDim2.fromOffset(360, 72),
		UDim2.new(0.5, -180, 0.5, -36),
		Enum.Font.GothamBlack,
		Color3.fromRGB(247, 249, 255)
	)
	pauseText.TextXAlignment = Enum.TextXAlignment.Center
	pauseText.TextSize = 48
	pauseText.TextScaled = false
	pauseText.ZIndex = 6
	local pauseSub = label(
		overlay,
		"ResumeHint",
		"Press P or Esc to resume",
		UDim2.fromOffset(300, 26),
		UDim2.new(0.5, -150, 0.5, 38),
		Enum.Font.GothamMedium,
		accent
	)
	pauseSub.TextXAlignment = Enum.TextXAlignment.Center
	pauseSub.TextSize = 15
	pauseSub.TextScaled = false
	pauseSub.ZIndex = 6
	self._overlay = overlay

	return self
end

function HudView:Init(gameState)
	self._simulation = gameState and gameState.simulation
	if self._pauseButton then
		self._pauseConnection = self._pauseButton.Activated:Connect(function()
			local simulation = self._simulation
			if not simulation then
				return
			end
			local paused = simulation.isPaused or simulation.IsPaused
			if type(paused) == "function" then
				paused = paused(simulation)
			end
			local setter = simulation.setPaused or simulation.SetPaused
			if type(setter) == "function" then
				setter(simulation, not paused)
				return
			end
			local toggle = simulation.togglePause or simulation.TogglePause or simulation.pause or simulation.Pause
			if type(toggle) == "function" then
				toggle(simulation)
			end
		end)
	end
end

function HudView:_renderPiece(slot, piece)
	for _, child in ipairs(slot:GetChildren()) do
		if child:IsA("Frame") and child.Name == "PreviewCell" then
			child:Destroy()
		end
	end
	local key = displayName(piece)
	local shape = PIECE_SHAPES[key]
	if not shape and type(piece) == "table" then
		shape = piece.cells or piece.blocks or piece.shape
	end
	if not shape then
		return
	end
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	local cells = {}
	for _, cell in ipairs(shape) do
		local x = cell.x or cell[1]
		local y = cell.y or cell[2]
		if type(x) == "number" and type(y) == "number" then
			table.insert(cells, { x, y })
			minX, minY = math.min(minX, x), math.min(minY, y)
			maxX, maxY = math.max(maxX, x), math.max(maxY, y)
		end
	end
	if #cells == 0 then
		return
	end
	local cellSize =
		math.min(18, (slot.AbsoluteSize.X - 8) / (maxX - minX + 1), (slot.AbsoluteSize.Y - 4) / (maxY - minY + 1))
	local width, height = (maxX - minX + 1) * cellSize, (maxY - minY + 1) * cellSize
	local offsetX = (slot.AbsoluteSize.X - width) / 2
	local offsetY = (slot.AbsoluteSize.Y - height) / 2
	local color = PIECE_COLORS[key] or Color3.fromRGB(80, 220, 255)
	for _, cell in ipairs(cells) do
		local block = Instance.new("Frame")
		block.Name = "PreviewCell"
		block.Size = UDim2.fromOffset(cellSize - 2, cellSize - 2)
		block.Position = UDim2.fromOffset(offsetX + (cell[1] - minX) * cellSize, offsetY + (cell[2] - minY) * cellSize)
		block.BackgroundColor3 = color
		block.BorderSizePixel = 0
		block.Parent = slot
		rounded(block, 3)
	end
end

function HudView:Update(state)
	if self._destroyed or not self._gui or type(state) ~= "table" then
		return
	end
	local score = state.score or state.Score or state.points or 0
	local lines = state.lines or state.Lines or state.linesCleared or state.totalLines or 0
	local level = state.level or state.Level
	if level == nil then
		level = math.clamp(math.floor((tonumber(lines) or 0) / 10), 0, 20)
	end
	self._score.Text = numberText(score)
	self._lines.Text = numberText(lines)
	self._level.Text = numberText(level)

	local hold = state.hold or state.Hold or state.heldPiece or state.holdPiece
	if state.holdUsed == true or state.canHold == false or state.CanHold == false then
		self._holdSlot.BackgroundTransparency = 0.9
	else
		self._holdSlot.BackgroundTransparency = 1
	end
	self:_renderPiece(self._holdSlot, hold)

	local queue = state.nextQueue
		or state.NextQueue
		or state.nextPieces
		or state.queue
		or state.Queue
		or state.next
		or state.Next
	for i, slot in ipairs(self._nextSlots) do
		local piece = type(queue) == "table" and queue[i] or nil
		self:_renderPiece(slot, piece)
	end

	local paused = state.paused == true
		or state.Paused == true
		or state.isPaused == true
		or state.status == "paused"
		or state.phase == "paused"
	local gameOver = state.gameOver == true or state.GameOver == true or state.Alive == false
	self._overlay.Visible = paused
	if gameOver then
		self._overlay.Visible = true
		self._overlay.Paused.Text = "GAME OVER"
	elseif paused then
		self._overlay.Paused.Text = "PAUSED"
	end
end

function HudView:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	if self._pauseConnection then
		self._pauseConnection:Disconnect()
		self._pauseConnection = nil
	end
	if self._gui then
		self._gui:Destroy()
		self._gui = nil
	end
end

HudView.init = HudView.Init
HudView.render = HudView.Update
HudView.update = HudView.Update
HudView.destroy = HudView.Destroy

return HudView
