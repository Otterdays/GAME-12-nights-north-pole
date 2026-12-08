--!strict
-- Client-side atmosphere & game feel: smooth Hub/Hearthside/Twilight/Blizzard lighting &
-- wind-slanted snowfall transitions, one-shot local VFX bursts (loot, hearth, repel),
-- organic client-side firelight flicker, trauma camera shake, and freezing shiver.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type AtmospherePreset = {
	ClockTime: number,
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	FogDensity: number,
	FogColor: Color3,
	FogDecay: Color3,
	SnowRate: number,
	SnowAccel: Vector3,
	SnowSpeedMin: number,
	SnowSpeedMax: number,
	BloomIntensity: number,
	Tint: Color3,
}

local AtmosphereController = {}

type AnimatedFlame = {
	Part: BasePart,
	BaseCF: CFrame,
	BaseSize: Vector3,
	Phase: number,
}

type AnimatedAurora = {
	Beam: Beam,
	BaseCurve0: number,
	BaseCurve1: number,
	BaseWidth0: number,
	BaseWidth1: number,
	Phase: number,
}

local snowAnchor: Part? = nil
local snowEmitter: ParticleEmitter? = nil
local trauma = 0
local bloomPulse = 0
local hitTintPulse = 0
local currentWarmthRatio = 1
local shakeSeed = 0
local flickerSeed = 0
local flickerLights: { PointLight } = {}
local animatedFlames: { AnimatedFlame } = {}
local trackedFlames: { [BasePart]: boolean } = {}
local animatedAuroras: { AnimatedAurora } = {}
local trackedAuroras: { [Beam]: boolean } = {}
local spinningGlobes: { { Part: BasePart, Speed: number } } = {}
local trackedGlobes: { [BasePart]: boolean } = {}
local beaconEmberLight: PointLight? = nil
local flickerScanAccum = 0

local DAY_PRESET: AtmospherePreset = {
	ClockTime = 16.4,
	Brightness = 1.6,
	Ambient = Color3.fromRGB(48, 66, 98),
	OutdoorAmbient = Color3.fromRGB(64, 88, 126),
	FogDensity = 0.34,
	FogColor = Color3.fromRGB(145, 178, 214),
	FogDecay = Color3.fromRGB(48, 76, 114),
	SnowRate = 45,
	SnowAccel = Vector3.new(8, -2, 4),
	SnowSpeedMin = 10,
	SnowSpeedMax = 18,
	BloomIntensity = 0.35,
	Tint = Color3.fromRGB(232, 242, 255),
}

-- Hearthside (Lobby): crisp Twilight while the storm holds its breath
local LOBBY_PRESET: AtmospherePreset = {
	ClockTime = 16.4,
	Brightness = 1.6,
	Ambient = Color3.fromRGB(48, 66, 98),
	OutdoorAmbient = Color3.fromRGB(64, 88, 126),
	FogDensity = 0.3,
	FogColor = Color3.fromRGB(145, 178, 214),
	FogDecay = Color3.fromRGB(48, 76, 114),
	SnowRate = 24,
	SnowAccel = Vector3.new(3, -2, 1),
	SnowSpeedMin = 8,
	SnowSpeedMax = 14,
	BloomIntensity = 0.34,
	Tint = Color3.fromRGB(236, 242, 255),
}

-- Workshop Square (hub): rich Arctic blue-hour twilight so warm lanterns, string lights,
-- and the central Warming Brazier glow dramatically against deep winter mist & silhouettes.
local HUB_PRESET: AtmospherePreset = {
	ClockTime = 17.75,
	Brightness = 0.95,
	Ambient = Color3.fromRGB(34, 48, 78),
	OutdoorAmbient = Color3.fromRGB(48, 68, 106),
	FogDensity = 0.36,
	FogColor = Color3.fromRGB(64, 92, 136),
	FogDecay = Color3.fromRGB(18, 30, 56),
	SnowRate = 48,
	SnowAccel = Vector3.new(5, -2, 2),
	SnowSpeedMin = 8,
	SnowSpeedMax = 14,
	BloomIntensity = 0.42,
	Tint = Color3.fromRGB(224, 236, 255),
}

-- Blizzard (Night): biting arctic gale with wind-slanted snowfall and thick blue fog
local NIGHT_PRESET: AtmospherePreset = {
	ClockTime = 0.8,
	Brightness = 0.55,
	Ambient = Color3.fromRGB(16, 26, 48),
	OutdoorAmbient = Color3.fromRGB(20, 34, 62),
	FogDensity = 0.58,
	FogColor = Color3.fromRGB(28, 52, 88),
	FogDecay = Color3.fromRGB(10, 18, 36),
	SnowRate = 135,
	SnowAccel = Vector3.new(34, -4, 16),
	SnowSpeedMin = 18,
	SnowSpeedMax = 30,
	BloomIntensity = 0.42,
	Tint = Color3.fromRGB(184, 212, 255),
}

-- Night 12 Finale (Art Bible §2): super-blizzard whiteout framing the golden Sky-Beacon
local FINALE_PRESET: AtmospherePreset = {
	ClockTime = 0.2,
	Brightness = 0.35,
	Ambient = Color3.fromRGB(12, 18, 38),
	OutdoorAmbient = Color3.fromRGB(14, 24, 52),
	FogDensity = 0.66,
	FogColor = Color3.fromRGB(20, 36, 70),
	FogDecay = Color3.fromRGB(8, 12, 26),
	SnowRate = 210,
	SnowAccel = Vector3.new(46, -5, 22),
	SnowSpeedMin = 24,
	SnowSpeedMax = 38,
	BloomIntensity = 0.48,
	Tint = Color3.fromRGB(168, 198, 255),
}

local targetPreset: AtmospherePreset = HUB_PRESET
local inHub = true

local function lerpNumber(a: number, b: number, alpha: number): number
	return a + (b - a) * alpha
end

-- Spawns a short-lived local particle + light burst at a world position (zero server traffic).
local function spawnLocalBurst(
	position: Vector3,
	colorA: Color3,
	colorB: Color3,
	count: number,
	lightRange: number
)
	local anchor = Instance.new("Part")
	anchor.Name = "LocalVfxBurst"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.CFrame = CFrame.new(position)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.45, 0.95)
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(6, 14)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -10, 0)
	emitter.LightEmission = 1
	emitter.Parent = anchor

	local light = Instance.new("PointLight")
	light.Color = colorA
	light.Brightness = 3.2
	light.Range = lightRange
	light.Shadows = false
	light.Parent = anchor

	anchor.Parent = workspace
	emitter:Emit(count)

	TweenService:Create(
		light,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0 }
	):Play()

	task.delay(1.2, function()
		anchor:Destroy()
	end)
end

-- Attach non-replicated subtle flicker lights to Hearth & Square brazier cores so firelight breathes
-- without ever fighting server-driven HearthLight.Brightness updates, and register stylized FlameTongues.
local function ensureFireFlickerLights()
	local targets = {
		{ Folder = "NorthPoleWorld", PartName = "HearthEmberCore", Range = 32 },
		{ Folder = "WorkshopSquare", PartName = "FirePitEmbers", Range = 36 },
	}
	for _, spec in targets do
		local folder = workspace:FindFirstChild(spec.Folder)
		local core = if folder then folder:FindFirstChild(spec.PartName, true) else nil
		if core and core:IsA("BasePart") and not core:FindFirstChild("ClientFireFlicker") then
			local light = Instance.new("PointLight")
			light.Name = "ClientFireFlicker"
			light.Color = Color3.fromRGB(255, 168, 58)
			light.Brightness = 0.6
			light.Range = spec.Range
			light.Shadows = false
			light.Parent = core
			table.insert(flickerLights, light)
		end
	end

	local square = workspace:FindFirstChild("WorkshopSquare")
	local brazier = if square then square:FindFirstChild("WarmingBrazier") else nil
	if brazier then
		for _, child in brazier:GetChildren() do
			if child:IsA("BasePart") and not trackedFlames[child] then
				local phase = child:GetAttribute("FlamePhase")
				if typeof(phase) == "number" then
					trackedFlames[child] = true
					table.insert(animatedFlames, {
						Part = child,
						BaseCF = child.CFrame,
						BaseSize = child.Size,
						Phase = phase,
					})
				end
			end
		end
	end

	local auroraFolder = if square then square:FindFirstChild("AuroraBorealis") else nil
	if auroraFolder then
		for _, child in auroraFolder:GetChildren() do
			if child:IsA("Beam") and not trackedAuroras[child] then
				local c0 = child:GetAttribute("BaseCurve0")
				local c1 = child:GetAttribute("BaseCurve1")
				local w0 = child:GetAttribute("BaseWidth0")
				local w1 = child:GetAttribute("BaseWidth1")
				local phase = child:GetAttribute("AuroraPhase")
				if
					typeof(c0) == "number"
					and typeof(c1) == "number"
					and typeof(phase) == "number"
				then
					trackedAuroras[child] = true
					table.insert(animatedAuroras, {
						Beam = child,
						BaseCurve0 = c0,
						BaseCurve1 = c1,
						BaseWidth0 = if typeof(w0) == "number" then w0 else child.Width0,
						BaseWidth1 = if typeof(w1) == "number" then w1 else child.Width1,
						Phase = phase,
					})
				end
			end
		end
	end

	local marker = if square then square:FindFirstChild("NorthPoleMarker") else nil
	local globe = if marker then marker:FindFirstChild("NorthPoleGlobe") else nil
	if globe and globe:IsA("BasePart") and not trackedGlobes[globe] then
		local spd = globe:GetAttribute("SpinSpeed")
		if typeof(spd) == "number" then
			trackedGlobes[globe] = true
			table.insert(spinningGlobes, { Part = globe, Speed = spd })
		end
	end

	if not beaconEmberLight or beaconEmberLight.Parent == nil then
		local ember = if square then square:FindFirstChild("LastEmber", true) else nil
		if ember and ember:IsA("PointLight") then
			beaconEmberLight = ember
		end
	end
end

local function createSnowRig()
	local part = Instance.new("Part")
	part.Name = "ClientSnowEmitter"
	part.Size = Vector3.new(68, 1, 68)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.CFrame = CFrame.new(0, 32, 0)

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Snowflakes"
	emitter.Color = ColorSequence.new(Color3.fromRGB(236, 246, 255))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.8, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.2, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(2.2, 3.6)
	emitter.Rate = HUB_PRESET.SnowRate
	emitter.Speed = NumberRange.new(HUB_PRESET.SnowSpeedMin, HUB_PRESET.SnowSpeedMax)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.SpreadAngle = Vector2.new(24, 24)
	emitter.Acceleration = HUB_PRESET.SnowAccel
	emitter.LightEmission = 0.2
	emitter.Parent = part

	part.Parent = workspace
	snowAnchor = part
	snowEmitter = emitter
end

function AtmosphereController.AddTrauma(amount: number)
	trauma = math.clamp(trauma + amount, 0, 1)
end

function AtmosphereController.SetContext(context: Types.PlayContext)
	inHub = context == "Hub"
	if inHub then
		targetPreset = HUB_PRESET
		currentWarmthRatio = 1 -- no freezing shiver in the Square
	else
		targetPreset = LOBBY_PRESET
	end
end

function AtmosphereController.ApplySync(payload: Types.SyncPayload)
	if inHub then
		return
	end
	local phase = payload.World.Phase
	if phase == "Night" then
		targetPreset = if payload.World.NightNumber >= payload.World.MaxNights
			then FINALE_PRESET
			else NIGHT_PRESET
	elseif phase == "Lobby" then
		targetPreset = LOBBY_PRESET
	else
		targetPreset = DAY_PRESET
	end
	currentWarmthRatio =
		math.clamp(payload.Player.Warmth / math.max(1, payload.Player.MaxWarmth), 0, 1)

	-- Gentle heartbeat dread shake when Stalker is stalking nearby
	local stalkerDist = payload.World.StalkerDistance
	if
		payload.World.StalkerActive
		and stalkerDist
		and stalkerDist < 34
		and not payload.Player.InSafeZone
	then
		local proximity = 1 - (stalkerDist / 34)
		AtmosphereController.AddTrauma(proximity * 0.22)
	end
end

function AtmosphereController.HandleVfxCue(cue: Types.VfxCueKind, position: Vector3?)
	if cue == "LootCollected" then
		AtmosphereController.AddTrauma(0.08)
		if position then
			spawnLocalBurst(
				position + Vector3.new(0, 1.2, 0),
				Color3.fromRGB(255, 224, 118),
				Color3.fromRGB(255, 159, 67),
				22,
				18
			)
		end
	elseif cue == "HearthFed" then
		AtmosphereController.AddTrauma(0.18)
		bloomPulse = math.max(bloomPulse, 0.24)
		if position then
			spawnLocalBurst(
				position + Vector3.new(0, 1.8, 0),
				Color3.fromRGB(255, 224, 118),
				Color3.fromRGB(255, 132, 28),
				30,
				26
			)
		end
	elseif cue == "PlayerDowned" then
		AtmosphereController.AddTrauma(0.85)
		hitTintPulse = 1
	elseif cue == "PlayerRevived" then
		AtmosphereController.AddTrauma(0.16)
		bloomPulse = math.max(bloomPulse, 0.24)
		if position then
			spawnLocalBurst(
				position + Vector3.new(0, 1.5, 0),
				Color3.fromRGB(255, 224, 118),
				Color3.fromRGB(255, 164, 64),
				26,
				22
			)
		end
	elseif cue == "WispBanished" then
		AtmosphereController.AddTrauma(0.2)
		bloomPulse = math.max(bloomPulse, 0.2)
		if position then
			spawnLocalBurst(
				position,
				Color3.fromRGB(140, 232, 255),
				Color3.fromRGB(255, 212, 108),
				30,
				26
			)
		end
	elseif cue == "StalkerWarn" then
		AtmosphereController.AddTrauma(0.45)
	elseif cue == "NightStarted" then
		AtmosphereController.AddTrauma(0.35)
	elseif cue == "StalkerRepel" then
		AtmosphereController.AddTrauma(0.28)
		bloomPulse = math.max(bloomPulse, 0.22)
		spawnLocalBurst(
			(position or Config.HearthPosition) + Vector3.new(0, 2, 0),
			Color3.fromRGB(255, 209, 102),
			Color3.fromRGB(255, 118, 42),
			28,
			28
		)
	elseif cue == "ScoutReady" then
		AtmosphereController.AddTrauma(0.12)
	elseif cue == "DayStarted" then
		bloomPulse = math.max(bloomPulse, 0.16)
	elseif cue == "Victory" then
		AtmosphereController.AddTrauma(0.22)
		bloomPulse = math.max(bloomPulse, 0.55)
		spawnLocalBurst(
			Config.HearthPosition + Vector3.new(0, 3, 0),
			Color3.fromRGB(255, 232, 138),
			Color3.fromRGB(255, 159, 67),
			48,
			40
		)
	elseif cue == "Defeat" then
		AtmosphereController.AddTrauma(0.35)
		hitTintPulse = 0.75
	end
end

function AtmosphereController.Start()
	createSnowRig()
	ensureFireFlickerLights()

	RunService.RenderStepped:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.1)
		local target = targetPreset
		local alpha = 1 - math.exp(-clampedDt * 1.4)

		-- Smoothly blend Lighting & Atmosphere
		Lighting.Brightness = lerpNumber(Lighting.Brightness, target.Brightness, alpha)
		Lighting.Ambient = Lighting.Ambient:Lerp(target.Ambient, alpha)
		Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(target.OutdoorAmbient, alpha)

		-- Shortest-path ClockTime transition across midnight
		local clockDiff = ((target.ClockTime - Lighting.ClockTime + 12) % 24) - 12
		Lighting.ClockTime = (Lighting.ClockTime + clockDiff * alpha) % 24

		local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
		if atmo then
			atmo.Density = lerpNumber(atmo.Density, target.FogDensity, alpha)
			atmo.Color = atmo.Color:Lerp(target.FogColor, alpha)
			atmo.Decay = atmo.Decay:Lerp(target.FogDecay, alpha)
		end

		local cc = Lighting:FindFirstChild("NorthPoleColor")
		if cc and cc:IsA("ColorCorrectionEffect") then
			local desiredTint = if hitTintPulse > 0.01
				then target.Tint:Lerp(Color3.fromRGB(255, 138, 162), hitTintPulse * 0.55)
				else target.Tint
			cc.TintColor = cc.TintColor:Lerp(desiredTint, math.max(alpha, 0.25))
		end

		local bloom = Lighting:FindFirstChild("NorthPoleBloom")
		if bloom and bloom:IsA("BloomEffect") then
			local desiredBloom = target.BloomIntensity + bloomPulse
			bloom.Intensity = lerpNumber(bloom.Intensity, desiredBloom, math.max(alpha, 0.2))
		end

		bloomPulse = math.max(0, bloomPulse - clampedDt * 0.75)
		hitTintPulse = math.max(0, hitTintPulse - clampedDt * 2.2)

		if snowEmitter then
			snowEmitter.Rate = lerpNumber(snowEmitter.Rate, target.SnowRate, alpha)
			snowEmitter.Acceleration = snowEmitter.Acceleration:Lerp(target.SnowAccel, alpha)
			local curSpeed = snowEmitter.Speed
			snowEmitter.Speed = NumberRange.new(
				lerpNumber(curSpeed.Min, target.SnowSpeedMin, alpha),
				lerpNumber(curSpeed.Max, target.SnowSpeedMax, alpha)
			)
		end

		-- Organic dual-frequency firelight flicker + live stylized FlameTongue animation
		flickerScanAccum += clampedDt
		if flickerScanAccum >= 2 then
			flickerScanAccum = 0
			ensureFireFlickerLights()
		end
		flickerSeed += clampedDt * 6.5
		local slowBreath = 0.5 + 0.5 * math.noise(flickerSeed * 0.45, 1.9)
		local crackle = 0.5 + 0.5 * math.noise(flickerSeed * 1.9, 7.3)
		local flickerWave = slowBreath * 0.62 + crackle * 0.38
		for i = #flickerLights, 1, -1 do
			local light = flickerLights[i]
			if light.Parent == nil then
				table.remove(flickerLights, i)
			else
				light.Brightness = 0.3 + flickerWave * 0.95
			end
		end
		for i = #animatedFlames, 1, -1 do
			local entry = animatedFlames[i]
			if entry.Part.Parent == nil then
				trackedFlames[entry.Part] = nil
				table.remove(animatedFlames, i)
			else
				local nH = math.noise(flickerSeed * 1.15, entry.Phase)
				local nSwayX = math.noise(flickerSeed * 0.9, entry.Phase + 11.4)
				local nSwayZ = math.noise(flickerSeed * 0.9, entry.Phase + 23.7)
				local hScale = 1.0 + nH * 0.28
				local wScale = 1.0 - nH * 0.1
				local newSize = Vector3.new(
					entry.BaseSize.X * wScale,
					entry.BaseSize.Y * hScale,
					entry.BaseSize.Z * wScale
				)
				local yLift = (newSize.Y - entry.BaseSize.Y) * 0.42
				entry.Part.Size = newSize
				entry.Part.CFrame = entry.BaseCF
					* CFrame.new(nSwayX * 0.14, yLift, nSwayZ * 0.14)
					* CFrame.Angles(nSwayZ * 0.14, 0, -nSwayX * 0.14)
			end
		end
		-- Gentle spin on the North Pole brass globe & slow heartbeat breath on the Beacon's Last Ember
		for i = #spinningGlobes, 1, -1 do
			local entry = spinningGlobes[i]
			if entry.Part.Parent == nil then
				trackedGlobes[entry.Part] = nil
				table.remove(spinningGlobes, i)
			else
				entry.Part.CFrame = entry.Part.CFrame * CFrame.Angles(0, clampedDt * entry.Speed, 0)
			end
		end
		if beaconEmberLight and beaconEmberLight.Parent then
			beaconEmberLight.Brightness = 3.3 + math.sin(flickerSeed * 0.32) * 0.75
		end
		for i = #animatedAuroras, 1, -1 do
			local ribbon = animatedAuroras[i]
			if ribbon.Beam.Parent == nil then
				trackedAuroras[ribbon.Beam] = nil
				table.remove(animatedAuroras, i)
			else
				local wave = math.sin(flickerSeed * 0.14 + ribbon.Phase) * 16
				local breath = 1 + math.sin(flickerSeed * 0.11 + ribbon.Phase * 1.4) * 0.14
				ribbon.Beam.CurveSize0 = ribbon.BaseCurve0 + wave
				ribbon.Beam.CurveSize1 = ribbon.BaseCurve1 - wave * 0.85
				ribbon.Beam.Width0 = ribbon.BaseWidth0 * breath
				ribbon.Beam.Width1 = ribbon.BaseWidth1 * breath
			end
		end

		local camera = workspace.CurrentCamera
		if camera then
			if snowAnchor then
				local camPos = camera.CFrame.Position
				snowAnchor.CFrame = CFrame.new(camPos.X, camPos.Y + 26, camPos.Z)
			end

			-- Trauma camera shake + subtle freezing shiver
			local totalShake = trauma * trauma
			if currentWarmthRatio < 0.25 then
				totalShake = math.max(totalShake, (0.25 - currentWarmthRatio) * 0.28)
			end
			if totalShake > 0.001 then
				shakeSeed += clampedDt * 28
				local rx = (math.noise(shakeSeed, 1.3) * 0.022) * totalShake
				local ry = (math.noise(shakeSeed, 7.9) * 0.022) * totalShake
				camera.CFrame = camera.CFrame * CFrame.Angles(rx, ry, 0)
			end
			trauma = math.max(0, trauma - clampedDt * 1.65)
		end
	end)
end

return AtmosphereController
