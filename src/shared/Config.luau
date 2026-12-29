local Config = {
	Physics = {
		Gravity = 1,
		MoveSpeed = 8,
		GridSize = 1,
		PlayerRadius = 0.5,
		MaxDelta = 0.05,
	},
	Camera = { Height = 34, OffsetZ = 26, FieldOfView = 55 },
	Colors = {
		Background = { 12, 14, 28 },
		Board = { 40, 48, 82 },
		Block = { 80, 220, 255 },
		Ghost = { 255, 92, 122 },
	},
}

return Config
