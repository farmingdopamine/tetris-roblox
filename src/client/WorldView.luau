-- World presentation for the Tetris playfield. The board lies in the XY
-- plane, with column 1 at the left and row 1 at the top.
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local WorldView = {}
WorldView.__index = WorldView

local COLUMNS = 10
local ROWS = 20
local CELL_SIZE = Config.Physics.GridSize
local BOARD_WIDTH = COLUMNS * CELL_SIZE
local BOARD_HEIGHT = ROWS * CELL_SIZE

local function colorFromRgb(rgb)
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function makePart(parent, name, size, cframe, color, material, transparency)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function WorldView.new()
	local self = setmetatable({}, WorldView)
	self._destroyed = false
	self._effects = {}
	self._shakeTime = 0
	self._shakeDuration = 0
	self._shakeStrength = 0
	self._clock = 0
	self._oldCamera = nil
	self._oldLighting = {}

	local old = Workspace:FindFirstChild("TetrisWorld")
	if old then
		old:Destroy()
	end
	local world = Instance.new("Folder")
	world.Name = "TetrisWorld"
	world.Parent = Workspace
	self.Model = world
	-- EntityView parents its reusable block models here and asks the world to
	-- translate simulation coordinates into the same centered playfield.
	self._container = world

	self:_buildBoard()
	self:_configureLighting()
	self:_configureCamera()
	return self
end

function WorldView:_buildBoard()
	local backgroundColor = colorFromRgb(Config.Colors.Background)
	local boardColor = colorFromRgb(Config.Colors.Board)
	local accentColor = colorFromRgb(Config.Colors.Block)
	local centerY = BOARD_HEIGHT / 2

	makePart(
		self.Model,
		"Backdrop",
		Vector3.new(BOARD_WIDTH + 13, BOARD_HEIGHT + 8, 0.5),
		CFrame.new(0, centerY, -1.15),
		backgroundColor,
		Enum.Material.SmoothPlastic
	)

	-- A softly lit panel and fine inset border frame the play area.
	local panel = makePart(
		self.Model,
		"BoardPanel",
		Vector3.new(BOARD_WIDTH + 0.38, BOARD_HEIGHT + 0.38, 0.42),
		CFrame.new(0, centerY, -0.58),
		boardColor,
		Enum.Material.SmoothPlastic
	)
	local panelLight = Instance.new("SurfaceLight")
	panelLight.Name = "BoardGlow"
	panelLight.Face = Enum.NormalId.Front
	panelLight.Color = accentColor
	panelLight.Brightness = 0.35
	panelLight.Range = 12
	panelLight.Angle = 120
	panelLight.Parent = panel

	local inset = makePart(
		self.Model,
		"Playfield",
		Vector3.new(BOARD_WIDTH, BOARD_HEIGHT, 0.12),
		CFrame.new(0, centerY, -0.28),
		Color3.fromRGB(8, 11, 25),
		Enum.Material.SmoothPlastic
	)
	inset.Reflectance = 0.04

	local gridFolder = Instance.new("Folder")
	gridFolder.Name = "Grid"
	gridFolder.Parent = self.Model
	for row = 1, ROWS do
		for column = 1, COLUMNS do
			local tile = makePart(
				gridFolder,
				string.format("Cell_%02d_%02d", row, column),
				Vector3.new(CELL_SIZE - 0.035, CELL_SIZE - 0.035, 0.035),
				CFrame.new(self:GetCellPosition(column, row) + Vector3.new(0, 0, -0.18)),
				(row + column) % 2 == 0 and Color3.fromRGB(13, 18, 37) or Color3.fromRGB(11, 15, 32),
				Enum.Material.SmoothPlastic
			)
			tile:SetAttribute("Column", column)
			tile:SetAttribute("Row", row)
		end
	end

	local railDepth = 0.12
	for _, side in ipairs({ -1, 1 }) do
		local rail = makePart(
			self.Model,
			side < 0 and "LeftRail" or "RightRail",
			Vector3.new(0.075, BOARD_HEIGHT + 0.2, railDepth),
			CFrame.new(side * (BOARD_WIDTH / 2 + 0.17), centerY, -0.05),
			accentColor,
			Enum.Material.Neon,
			0.35
		)
		local glow = Instance.new("PointLight")
		glow.Color = accentColor
		glow.Brightness = 0.45
		glow.Range = 8
		glow.Parent = rail
	end

	makePart(
		self.Model,
		"TopTrim",
		Vector3.new(BOARD_WIDTH + 0.44, 0.06, railDepth),
		CFrame.new(0, BOARD_HEIGHT + 0.22, -0.04),
		accentColor,
		Enum.Material.Neon,
		0.45
	)
	makePart(
		self.Model,
		"BottomTrim",
		Vector3.new(BOARD_WIDTH + 0.44, 0.06, railDepth),
		CFrame.new(0, -0.22, -0.04),
		accentColor,
		Enum.Material.Neon,
		0.45
	)
end

function WorldView:_configureLighting()
	local properties =
		{ "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "ExposureCompensation", "GlobalShadows" }
	for _, property in ipairs(properties) do
		self._oldLighting[property] = Lighting[property]
	end
	Lighting.Ambient = Color3.fromRGB(100, 115, 170)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 82, 125)
	Lighting.Brightness = 2
	Lighting.ClockTime = 20
	Lighting.ExposureCompensation = 0.15
	Lighting.GlobalShadows = true

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "TetrisBloom"
	bloom.Intensity = 0.55
	bloom.Size = 24
	bloom.Threshold = 1.25
	bloom.Parent = Lighting
	self._bloom = bloom

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "TetrisColor"
	color.Brightness = 0.015
	color.Contrast = 0.12
	color.Saturation = 0.08
	color.TintColor = Color3.fromRGB(221, 231, 255)
	color.Parent = Lighting
	self._colorCorrection = color
end

function WorldView:_configureCamera()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	self._camera = camera
	self._oldCamera = {
		CameraType = camera.CameraType,
		CameraSubject = camera.CameraSubject,
		CFrame = camera.CFrame,
		FieldOfView = camera.FieldOfView,
	}
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = Config.Camera.FieldOfView
	local target = Vector3.new(0, BOARD_HEIGHT / 2, 0)
	local distance = Config.Camera.OffsetZ
	local height = math.min(Config.Camera.Height * 0.12, 4)
	self._baseCameraCFrame = CFrame.lookAt(target + Vector3.new(0, height, distance), target)
	camera.CFrame = self._baseCameraCFrame
end

-- Returns the center of a one-based cell in world coordinates.
function WorldView:GetCellPosition(column, row)
	return Vector3.new((column - (COLUMNS + 1) / 2) * CELL_SIZE, (ROWS - row + 0.5) * CELL_SIZE, 0)
end

-- GridToWorld accepts the visual top-down row after EntityView converts its
-- bottom-up simulation y coordinate.
function WorldView:GridToWorld(column, row)
	return self:GetCellPosition(column, row)
end

function WorldView:GetBoardSize()
	return COLUMNS, ROWS
end

function WorldView:GetBoardCenter()
	return Vector3.new(0, BOARD_HEIGHT / 2, 0)
end

-- Briefly flash the listed one-based rows after a line clear.
function WorldView:FlashRows(rows)
	for _, row in ipairs(rows) do
		if row >= 1 and row <= ROWS then
			local flash = makePart(
				self.Model,
				"LineClearFlash",
				Vector3.new(BOARD_WIDTH, CELL_SIZE * 0.8, 0.05),
				CFrame.new(0, self:GetCellPosition(1, row).Y, 0.12),
				Color3.fromRGB(225, 250, 255),
				Enum.Material.Neon,
				0.15
			)
			local tween =
				TweenService:Create(flash, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Transparency = 1,
					Size = Vector3.new(BOARD_WIDTH * 1.04, CELL_SIZE * 1.2, 0.05),
				})
			tween:Play()
			table.insert(self._effects, { Instance = flash, Tween = tween, Remaining = 0.24 })
		end
	end
	if #rows > 0 then
		self:Shake(0.12, 0.16)
	end
end

function WorldView:Shake(duration, strength)
	self._shakeDuration = math.max(duration or 0.1, 0.01)
	self._shakeTime = self._shakeDuration
	self._shakeStrength = math.max(strength or 0.12, 0)
end

function WorldView:Update(deltaTime)
	if self._destroyed then
		return
	end
	local dt = math.min(math.max(deltaTime or 0, 0), 0.1)
	self._clock += dt
	if self._camera and self._baseCameraCFrame then
		local offset = Vector3.zero
		if self._shakeTime > 0 then
			local envelope = self._shakeTime / self._shakeDuration
			local amount = self._shakeStrength * envelope
			offset = Vector3.new((math.random() - 0.5) * amount, (math.random() - 0.5) * amount, 0)
			self._shakeTime = math.max(self._shakeTime - dt, 0)
		end
		self._camera.CFrame = self._baseCameraCFrame * CFrame.new(offset)
	end
	for index = #self._effects, 1, -1 do
		local effect = self._effects[index]
		effect.Remaining -= dt
		if effect.Remaining <= 0 then
			if effect.Instance.Parent then
				effect.Instance:Destroy()
			end
			table.remove(self._effects, index)
		end
	end
end

function WorldView:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	for _, effect in ipairs(self._effects) do
		if effect.Tween then
			effect.Tween:Cancel()
		end
	end
	if self._camera and self._oldCamera then
		self._camera.CameraType = self._oldCamera.CameraType
		self._camera.CameraSubject = self._oldCamera.CameraSubject
		self._camera.CFrame = self._oldCamera.CFrame
		self._camera.FieldOfView = self._oldCamera.FieldOfView
	end
	for property, value in pairs(self._oldLighting) do
		Lighting[property] = value
	end
	if self._bloom then
		self._bloom:Destroy()
	end
	if self._colorCorrection then
		self._colorCorrection:Destroy()
	end
	if self.Model then
		self.Model:Destroy()
	end
end

return WorldView
