-- Client audio feedback. Projects can provide their own Roblox audio asset IDs
-- through Config.Audio; the built-in short electronic ping is used for cues.
local Audio = {}
Audio.__index = Audio

local SoundService = game:GetService("SoundService")
local DEFAULT_CUE_ID = "rbxasset://sounds/electronicpingshort.wav"
local MUSIC_NOTES = { 1, 1.25, 1.5, 1.25, 0.9, 1.12, 1.34, 1.12 }

local ACTION_CUES = {
	moveLeft = { pitch = 0.82, volume = 0.18 },
	moveRight = { pitch = 0.9, volume = 0.18 },
	softDrop = { pitch = 0.68, volume = 0.12 },
	rotate = { pitch = 1.16, volume = 0.25 },
	hardDrop = { pitch = 0.52, volume = 0.32 },
	hold = { pitch = 1.32, volume = 0.22 },
	togglePause = { pitch = 0.98, volume = 0.2 },
}

function Audio.new(dependencies)
	local self = setmetatable({}, Audio)
	local config = dependencies.config or {}
	self.audioConfig = config.Audio or {}
	self.cueSounds = {}
	self.lastLines = nil
	self.lastGameOver = false
	self.started = false
	self.paused = false
	return self
end

function Audio:_sound(parent, name, soundId, volume, looped)
	if type(soundId) ~= "string" or soundId == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = soundId
	sound.Volume = volume
	sound.Looped = looped == true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.Parent = parent
	return sound
end

function Audio:init()
	if self.started then
		return
	end
	self.started = true
	local folder = Instance.new("Folder")
	folder.Name = "TetrisAudio"
	folder.Parent = SoundService
	self.folder = folder

	local cueIds = self.audioConfig.Cues or {}
	for action, cue in pairs(ACTION_CUES) do
		local sound = self:_sound(
			folder,
			"Cue_" .. action,
			cueIds[action] or self.audioConfig.DefaultCueId or DEFAULT_CUE_ID,
			cue.volume,
			false
		)
		if sound then
			sound.PlaybackSpeed = cue.pitch
			self.cueSounds[action] = sound
		end
	end

	local musicId = self.audioConfig.MusicSoundId
	if musicId then
		self.music = self:_sound(folder, "Music", musicId, self.audioConfig.MusicVolume or 0.22, true)
		if self.music then
			self.music:Play()
		end
	else
		-- A small original arpeggio gives the game a quiet musical bed without
		-- requiring an external asset. Projects can replace it with MusicSoundId.
		self.music = self:_sound(folder, "Music", self.audioConfig.DefaultCueId or DEFAULT_CUE_ID, 0.055, false)
		self.proceduralMusic = self.music ~= nil
		self.musicNote = 0
		self.nextMusicAt = os.clock() + 0.25
	end
end

function Audio:onAction(action, result)
	if not self.started or result == false then
		return
	end
	local sound = self.cueSounds[action]
	if sound then
		-- Restarting a cue makes quick repeated inputs respond immediately.
		sound:Stop()
		sound.TimePosition = 0
		sound:Play()
	end
	if action == "togglePause" and self.music then
		self.paused = not self.paused
		if self.paused then
			self.music:Pause()
		elseif not self.proceduralMusic then
			self.music:Resume()
		end
	end
end

local function readField(state, names)
	if type(state) ~= "table" then
		return nil
	end
	for _, name in ipairs(names) do
		if state[name] ~= nil then
			return state[name]
		end
	end
	return nil
end

function Audio:update(state)
	if not self.started then
		return
	end
	if self.proceduralMusic and not self.paused and self.music and os.clock() >= self.nextMusicAt then
		self.musicNote = (self.musicNote % #MUSIC_NOTES) + 1
		self.music.PlaybackSpeed = MUSIC_NOTES[self.musicNote]
		self.music.TimePosition = 0
		self.music:Play()
		self.nextMusicAt = os.clock() + 0.46
	end
	if type(state) ~= "table" then
		return
	end
	local lines = readField(state, { "lines", "Lines", "linesCleared", "LinesCleared" })
	if type(lines) == "number" then
		if self.lastLines ~= nil and lines > self.lastLines then
			local sound = self:_sound(
				self.folder,
				"Cue_LineClear",
				self.audioConfig.LineClearSoundId or self.audioConfig.DefaultCueId or DEFAULT_CUE_ID,
				0.42,
				false
			)
			if sound then
				sound.PlaybackSpeed = math.clamp(1.05 + (lines - self.lastLines - 1) * 0.12, 1.05, 1.5)
				sound:Play()
				task.delay(3, function()
					if sound.Parent then
						sound:Destroy()
					end
				end)
			end
		end
		self.lastLines = lines
	end

	local gameOver = readField(state, { "gameOver", "GameOver", "isGameOver", "IsGameOver" }) == true
	if gameOver and not self.lastGameOver then
		local sound = self.cueSounds.hardDrop
		if sound then
			sound.PlaybackSpeed = 0.42
			sound:Stop()
			sound:Play()
		end
	elseif not gameOver and self.lastGameOver then
		local sound = self.cueSounds.hardDrop
		if sound then
			sound.PlaybackSpeed = ACTION_CUES.hardDrop.pitch
		end
	end
	self.lastGameOver = gameOver

	local level = readField(state, { "level", "Level" })
	if type(level) == "number" then
		if self.lastLevel ~= nil and level > self.lastLevel then
			local sound = self:_sound(
				self.folder,
				"Cue_LevelUp",
				self.audioConfig.LevelUpSoundId or self.audioConfig.DefaultCueId or DEFAULT_CUE_ID,
				0.3,
				false
			)
			if sound then
				sound.PlaybackSpeed = 1.35
				sound:Play()
				task.delay(3, function()
					if sound.Parent then
						sound:Destroy()
					end
				end)
			end
		end
		self.lastLevel = level
	end
end

function Audio:destroy()
	if self.folder then
		self.folder:Destroy()
		self.folder = nil
	end
	table.clear(self.cueSounds)
	self.music = nil
	self.proceduralMusic = false
	self.paused = false
	self.started = false
end

Audio.Start = Audio.init
Audio.Stop = Audio.destroy

return Audio
