--!strict
-- Spatial audio manager routed through 4 SoundGroups (Ambience, SFX, Music, UI) per Art Bible §5.
-- Asset IDs live in Config.Audio.Ids: empty ID slots remain silently disabled so Studio never
-- emits missing-asset errors before final Roblox Creator Store audio IDs are pasted in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local AudioController = {}

local ambienceGroup: SoundGroup? = nil
local sfxGroup: SoundGroup? = nil
local musicGroup: SoundGroup? = nil
local uiGroup: SoundGroup? = nil

local windSound: Sound? = nil
local twilightMusic: Sound? = nil
local blizzardMusic: Sound? = nil
local rng = Random.new()

local function ensureGroup(name: string, volume: number): SoundGroup
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = volume
	group.Parent = SoundService
	return group
end

local function isValidId(id: string): boolean
	return id ~= ""
end

local function tweenSound(sound: Sound, volume: number, speed: number?, duration: number)
	local props: { [string]: any } = { Volume = volume }
	if speed ~= nil then
		props.PlaybackSpeed = speed
	end
	TweenService
		:Create(
			sound,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			props
		)
		:Play()
end

local function playOneShot(
	soundId: string,
	group: SoundGroup?,
	volume: number,
	pitchJitter: number,
	position: Vector3?
)
	if not isValidId(soundId) or not group then
		return
	end

	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.SoundGroup = group
	sound.Volume = volume
	sound.PlaybackSpeed = 1 + rng:NextNumber(-pitchJitter, pitchJitter)

	if position then
		local anchor = Instance.new("Part")
		anchor.Name = "SpatialSfxAnchor"
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.CFrame = CFrame.new(position)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Parent = workspace

		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = 68
		sound.Parent = anchor
		sound:Play()

		local cleaned = false
		local function cleanup()
			if cleaned then
				return
			end
			cleaned = true
			anchor:Destroy()
		end
		sound.Ended:Once(cleanup)
		task.delay(6, cleanup)
	else
		sound.Parent = SoundService
		sound:Play()
		local cleaned = false
		local function cleanup()
			if cleaned then
				return
			end
			cleaned = true
			sound:Destroy()
		end
		sound.Ended:Once(cleanup)
		task.delay(6, cleanup)
	end
end

local function attachFireLoop(folderName: string, partName: string)
	local fireId = Config.Audio.Ids.HearthCrackleLoop
	if not isValidId(fireId) or not ambienceGroup then
		return
	end
	local folder = workspace:FindFirstChild(folderName)
	local core = if folder then folder:FindFirstChild(partName, true) else nil
	if not core or not core:IsA("BasePart") or core:FindFirstChild("HearthCrackle") then
		return
	end

	local fire = Instance.new("Sound")
	fire.Name = "HearthCrackle"
	fire.SoundId = fireId
	fire.SoundGroup = ambienceGroup
	fire.Looped = true
	fire.Volume = 0.55
	fire.RollOffMode = Enum.RollOffMode.InverseTapered
	fire.RollOffMinDistance = Config.Audio.FireRollOffMin
	fire.RollOffMaxDistance = Config.Audio.FireRollOffMax
	fire.Parent = core
	fire:Play()
end

local function setMood(windVolume: number, windPitch: number, nightMusic: boolean)
	if windSound then
		tweenSound(windSound, windVolume, windPitch, 1.4)
	end
	if twilightMusic then
		tweenSound(twilightMusic, if nightMusic then 0 else 0.35, nil, 1.8)
	end
	if blizzardMusic then
		tweenSound(blizzardMusic, if nightMusic then 0.42 else 0, nil, 1.8)
	end
end

function AudioController.Start()
	ambienceGroup = ensureGroup("Ambience", 0.85)
	sfxGroup = ensureGroup("SFX", 0.9)
	musicGroup = ensureGroup("Music", 0.65)
	uiGroup = ensureGroup("UI", 0.75)

	local ids = Config.Audio.Ids
	if isValidId(ids.WindLoop) and ambienceGroup then
		local wind = Instance.new("Sound")
		wind.Name = "ArcticWindLoop"
		wind.SoundId = ids.WindLoop
		wind.SoundGroup = ambienceGroup
		wind.Looped = true
		wind.Volume = 0.2
		wind.PlaybackSpeed = 0.92
		wind.Parent = SoundService
		wind:Play()
		windSound = wind
	end

	if isValidId(ids.TwilightMusic) and musicGroup then
		local track = Instance.new("Sound")
		track.Name = "TwilightMusic"
		track.SoundId = ids.TwilightMusic
		track.SoundGroup = musicGroup
		track.Looped = true
		track.Volume = 0.32
		track.Parent = SoundService
		track:Play()
		twilightMusic = track
	end

	if isValidId(ids.BlizzardMusic) and musicGroup then
		local track = Instance.new("Sound")
		track.Name = "BlizzardMusic"
		track.SoundId = ids.BlizzardMusic
		track.SoundGroup = musicGroup
		track.Looped = true
		track.Volume = 0
		track.Parent = SoundService
		track:Play()
		blizzardMusic = track
	end

	attachFireLoop("NorthPoleWorld", "HearthEmberCore")
	attachFireLoop("WorkshopSquare", "FirePitEmbers")
end

function AudioController.SetContext(context: Types.PlayContext)
	attachFireLoop("NorthPoleWorld", "HearthEmberCore")
	attachFireLoop("WorkshopSquare", "FirePitEmbers")
	if context == "Hub" then
		setMood(0.18, 0.9, false)
	else
		setMood(0.22, 0.94, false)
	end
end

function AudioController.ApplySync(payload: Types.SyncPayload)
	local phase = payload.World.Phase
	if phase == "Night" then
		if payload.World.NightNumber >= payload.World.MaxNights then
			setMood(0.78, 1.22, true)
		else
			setMood(0.62, 1.12, true)
		end
	elseif phase == "Day" then
		setMood(0.32, 0.98, false)
	else
		setMood(0.2, 0.92, false)
	end
end

function AudioController.HandleVfxCue(cue: Types.VfxCueKind, position: Vector3?)
	local ids = Config.Audio.Ids
	if cue == "LootCollected" then
		playOneShot(ids.LootChime, sfxGroup, 0.72, 0.06, position)
	elseif cue == "HearthFed" or cue == "PlayerRevived" then
		playOneShot(ids.HearthWhoosh, sfxGroup, 0.8, 0.05, position)
	elseif cue == "ScoutReady" then
		playOneShot(ids.BellToll, sfxGroup, 0.85, 0.03, position)
	elseif cue == "StalkerWarn" then
		playOneShot(ids.StalkerChime, sfxGroup, 0.75, 0.04, nil)
	elseif cue == "StalkerRepel" or cue == "WispBanished" then
		playOneShot(ids.StalkerRepelHiss, sfxGroup, 0.78, 0.05, position)
	elseif cue == "PlayerDowned" or cue == "Defeat" then
		playOneShot(ids.FrostShatter, sfxGroup, 0.85, 0.05, nil)
	elseif cue == "Victory" then
		playOneShot(ids.VictorySwell, musicGroup, 0.9, 0, nil)
	end
end

function AudioController.PlayLanternToggle()
	playOneShot(Config.Audio.Ids.LanternClick, sfxGroup, 0.65, 0.05, nil)
end

function AudioController.PlayUiClick()
	playOneShot(Config.Audio.Ids.UiClick, uiGroup, 0.55, 0.04, nil)
end

function AudioController.PlayStalkerStep(position: Vector3, heavy: boolean)
	playOneShot(
		Config.Audio.Ids.StalkerChime,
		sfxGroup,
		if heavy then 0.42 else 0.24,
		0.08,
		position
	)
end

return AudioController
