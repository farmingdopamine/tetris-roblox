-- Shared, deterministic data for the seven tetrominoes and level speed.
-- Cell coordinates are zero-based and use the top-left of each listed shape
-- as its origin. Rotation and wall-kick behavior belong to the physics layer.
local LevelData = {}

LevelData.Pieces = {
	I = {
		Color = { 0, 255, 255 },
		Cells = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 0 } },
	},
	O = {
		Color = { 255, 255, 0 },
		Cells = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } },
	},
	T = {
		Color = { 160, 0, 240 },
		Cells = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } },
	},
	S = {
		Color = { 0, 255, 0 },
		Cells = { { 1, 0 }, { 2, 0 }, { 0, 1 }, { 1, 1 } },
	},
	Z = {
		Color = { 255, 0, 0 },
		Cells = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 2, 1 } },
	},
	J = {
		Color = { 0, 0, 255 },
		Cells = { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } },
	},
	L = {
		Color = { 255, 165, 0 },
		Cells = { { 2, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } },
	},
}

-- Frames per automatic downward cell at 60 simulation frames per second.
-- Speed follows the classic guideline progression and remains at 1G after
-- level 20. LinesRequired is the cumulative number of lines needed to reach
-- the listed level; level 0 is the starting level and requires no lines.
local gravityFrames = {
	48,
	43,
	38,
	33,
	28,
	23,
	18,
	13,
	8,
	6,
	5,
	5,
	5,
	4,
	4,
	4,
	3,
	3,
	3,
	2,
	1,
}

LevelData.Levels = {}
for level = 0, 20 do
	LevelData.Levels[level] = {
		Level = level,
		LinesRequired = level * 10,
		GravityFrames = gravityFrames[level + 1],
		GravityCellsPerSecond = 60 / gravityFrames[level + 1],
	}
end

function LevelData.GetLevel(level)
	local clampedLevel = math.clamp(math.floor(level), 0, 20)
	return LevelData.Levels[clampedLevel]
end

function LevelData.GetLevelForLines(lines)
	return math.clamp(math.floor(math.max(lines, 0) / 10), 0, 20)
end

return LevelData
