-- Cross-platform controls for the client-side Tetris simulation.
local Input = {}
Input.__index = Input

local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local REPEAT_DELAY = 0.16
local REPEAT_INTERVAL = 0.075

local function keyFor(inputObject)
	return inputObject.KeyCode
end

function Input.new(dependencies)
	local self = setmetatable({}, Input)
	self.player = dependencies.player
	self.actions = dependencies.actions or {}
	self.onAction = dependencies.onAction
	self.heldDirections = {}
	self.connections = {}
	self.touchButtons = {}
	self.started = false
	return self
end

function Input:_fire(action)
	local callback = self.actions[action]
	if type(callback) == "function" then
		callback()
	elseif type(self.onAction) == "function" then
		self.onAction(action)
	end
end

function Input:_pressDirection(action)
	local now = os.clock()
	local held = self.heldDirections[action]
	if held then
		held.heldAt = now
		return
	end
	self.heldDirections[action] = { heldAt = now, nextRepeat = now + REPEAT_DELAY }
	self:_fire(action)
end

function Input:_releaseDirection(action)
	self.heldDirections[action] = nil
end

function Input:_bindTouch()
	if not UserInputService.TouchEnabled or not self.player then
		return
	end

	local playerGui = self.player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "TetrisTouchControls"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Parent = playerGui
	self.touchGui = gui

	local function makeButton(name, label, position, size, action, heldAction)
		local button = Instance.new("TextButton")
		button.Name = name
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = position
		button.Size = size
		button.BackgroundColor3 = Color3.fromRGB(27, 34, 58)
		button.BackgroundTransparency = 0.12
		button.BorderSizePixel = 0
		button.AutoButtonColor = true
		button.Font = Enum.Font.GothamBold
		button.Text = label
		button.TextColor3 = Color3.fromRGB(245, 248, 255)
		button.TextScaled = true
		button.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = button
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(116, 174, 255)
		stroke.Transparency = 0.45
		stroke.Thickness = 1
		stroke.Parent = button

		if heldAction then
			button.InputBegan:Connect(function(inputObject)
				if
					inputObject.UserInputType == Enum.UserInputType.Touch
					or inputObject.UserInputType == Enum.UserInputType.MouseButton1
				then
					self:_pressDirection(heldAction)
				end
			end)
			button.InputEnded:Connect(function(inputObject)
				if
					inputObject.UserInputType == Enum.UserInputType.Touch
					or inputObject.UserInputType == Enum.UserInputType.MouseButton1
				then
					self:_releaseDirection(heldAction)
				end
			end)
		else
			button.Activated:Connect(function()
				self:_fire(action)
			end)
		end
		table.insert(self.touchButtons, button)
	end

	local bottom = UDim.new(1, -88)
	makeButton(
		"MoveLeft",
		"◀",
		UDim2.new(0, 72, bottom.Scale, bottom.Offset),
		UDim2.fromOffset(64, 64),
		nil,
		"moveLeft"
	)
	makeButton(
		"MoveRight",
		"▶",
		UDim2.new(0, 148, bottom.Scale, bottom.Offset),
		UDim2.fromOffset(64, 64),
		nil,
		"moveRight"
	)
	makeButton("Rotate", "↻", UDim2.new(1, -150, bottom.Scale, bottom.Offset), UDim2.fromOffset(64, 64), "rotate")
	makeButton("HardDrop", "DROP", UDim2.new(1, -74, bottom.Scale, bottom.Offset), UDim2.fromOffset(64, 64), "hardDrop")
	makeButton("SoftDrop", "▼", UDim2.new(1, -112, 1, -164), UDim2.fromOffset(64, 56), nil, "softDrop")
	makeButton("Hold", "HOLD", UDim2.new(1, -74, 0, 52), UDim2.fromOffset(64, 48), "hold")
	makeButton("Pause", "Ⅱ", UDim2.new(0, 42, 0, 52), UDim2.fromOffset(48, 48), "togglePause")
end

function Input:_onInputBegan(inputObject, gameProcessed)
	if gameProcessed then
		return
	end
	local key = keyFor(inputObject)
	local directions = {
		[Enum.KeyCode.A] = "moveLeft",
		[Enum.KeyCode.Left] = "moveLeft",
		[Enum.KeyCode.D] = "moveRight",
		[Enum.KeyCode.Right] = "moveRight",
		[Enum.KeyCode.S] = "softDrop",
		[Enum.KeyCode.Down] = "softDrop",
	}
	local direction = directions[key]
	if direction then
		self:_pressDirection(direction)
		return
	end

	local actions = {
		[Enum.KeyCode.W] = "rotate",
		[Enum.KeyCode.Up] = "rotate",
		[Enum.KeyCode.X] = "rotate",
		[Enum.KeyCode.Space] = "hardDrop",
		[Enum.KeyCode.LeftShift] = "hold",
		[Enum.KeyCode.RightShift] = "hold",
		[Enum.KeyCode.C] = "hold",
		[Enum.KeyCode.LeftControl] = "hold",
		[Enum.KeyCode.P] = "togglePause",
		[Enum.KeyCode.Escape] = "togglePause",
	}
	local action = actions[key]
	if action then
		self:_fire(action)
	end
end

function Input:_onInputEnded(inputObject)
	local directions = {
		[Enum.KeyCode.A] = "moveLeft",
		[Enum.KeyCode.Left] = "moveLeft",
		[Enum.KeyCode.D] = "moveRight",
		[Enum.KeyCode.Right] = "moveRight",
		[Enum.KeyCode.S] = "softDrop",
		[Enum.KeyCode.Down] = "softDrop",
	}
	local direction = directions[keyFor(inputObject)]
	if direction then
		self:_releaseDirection(direction)
	end
end

function Input:_bindGamepad()
	local bindings = {
		[Enum.KeyCode.ButtonA] = "rotate",
		[Enum.KeyCode.ButtonB] = "hold",
		[Enum.KeyCode.ButtonX] = "hold",
		[Enum.KeyCode.ButtonY] = "hardDrop",
		[Enum.KeyCode.ButtonR2] = "hardDrop",
		[Enum.KeyCode.ButtonL2] = "softDrop",
		[Enum.KeyCode.ButtonStart] = "togglePause",
		[Enum.KeyCode.DPadLeft] = "moveLeft",
		[Enum.KeyCode.DPadRight] = "moveRight",
		[Enum.KeyCode.DPadDown] = "softDrop",
		[Enum.KeyCode.DPadUp] = "rotate",
	}
	local function handle(_, inputState, inputObject)
		local action = bindings[inputObject.KeyCode]
		if action == nil then
			return Enum.ContextActionResult.Pass
		end
		local isHeldAction = action == "softDrop" or action == "moveLeft" or action == "moveRight"
		if inputState == Enum.UserInputState.Begin then
			if isHeldAction then
				self:_pressDirection(action)
			else
				self:_fire(action)
			end
		elseif (inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel) and isHeldAction then
			self:_releaseDirection(action)
		end
		return Enum.ContextActionResult.Sink
	end
	ContextActionService:BindAction(
		"TetrisGamepad",
		handle,
		false,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonB,
		Enum.KeyCode.ButtonX,
		Enum.KeyCode.ButtonY,
		Enum.KeyCode.ButtonR2,
		Enum.KeyCode.ButtonL2,
		Enum.KeyCode.ButtonStart,
		Enum.KeyCode.DPadLeft,
		Enum.KeyCode.DPadRight,
		Enum.KeyCode.DPadDown,
		Enum.KeyCode.DPadUp
	)
	self.gamepadBound = true
end

function Input:init()
	if self.started then
		return
	end
	self.started = true
	table.insert(
		self.connections,
		UserInputService.InputBegan:Connect(function(inputObject, gameProcessed)
			self:_onInputBegan(inputObject, gameProcessed)
		end)
	)
	table.insert(
		self.connections,
		UserInputService.InputEnded:Connect(function(inputObject)
			self:_onInputEnded(inputObject)
		end)
	)
	table.insert(
		self.connections,
		UserInputService.InputChanged:Connect(function(inputObject, gameProcessed)
			if gameProcessed or inputObject.KeyCode ~= Enum.KeyCode.Thumbstick1 then
				return
			end
			local x = inputObject.Position.X
			if x < -0.55 then
				self:_pressDirection("moveLeft")
				self:_releaseDirection("moveRight")
			elseif x > 0.55 then
				self:_pressDirection("moveRight")
				self:_releaseDirection("moveLeft")
			else
				self:_releaseDirection("moveLeft")
				self:_releaseDirection("moveRight")
			end
		end)
	)
	table.insert(
		self.connections,
		UserInputService.GamepadDisconnected:Connect(function()
			self:_releaseDirection("moveLeft")
			self:_releaseDirection("moveRight")
			self:_releaseDirection("softDrop")
		end)
	)
	table.insert(
		self.connections,
		game:GetService("RunService").Heartbeat:Connect(function()
			local now = os.clock()
			for action, held in pairs(self.heldDirections) do
				if now >= held.nextRepeat then
					self:_fire(action)
					held.nextRepeat = now + REPEAT_INTERVAL
				end
			end
		end)
	)
	self:_bindGamepad()
	self:_bindTouch()
end

function Input:destroy()
	for _, connection in ipairs(self.connections) do
		connection:Disconnect()
	end
	table.clear(self.connections)
	if self.gamepadBound then
		ContextActionService:UnbindAction("TetrisGamepad")
		self.gamepadBound = false
	end
	if self.touchGui then
		self.touchGui:Destroy()
		self.touchGui = nil
	end
	table.clear(self.heldDirections)
	self.started = false
end

Input.Start = Input.init
Input.Stop = Input.destroy

return Input
