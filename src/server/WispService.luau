--!strict
-- Night 4+ escalating threat: Frost Wisps ("Candle Thieves") drift out of the Blizzard toward
-- the Outpost Hearth and siphon its fire unless scouts step up and banish them.
-- Visual law (Art Bible §1): icy cyan-blue (#5CE1FF) = exposure/frost, never mistaken for warm loot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SurvivalMath = require(Shared:WaitForChild("SurvivalMath"))

export type WispCallbacks = {
	CanBanish: (player: Player) -> boolean,
	OnBanished: (player: Player, position: Vector3) -> (),
}

type ActiveWisp = {
	Model: Model,
	Core: BasePart,
	Halo: BasePart,
	Prompt: ProximityPrompt,
	Conn: RBXScriptConnection,
	Position: Vector3,
	OrbitAngle: number,
	HoverPhase: number,
	IsDraining: boolean,
}

local WispService = {}

local wisps: { ActiveWisp } = {}
local worldParent: Folder? = nil
local callbacks: WispCallbacks? = nil
local lastBanishTime: { [Player]: number } = {}
local respawnCooldown = 0
local rng = Random.new(4012)

local WISP_CYAN = Color3.fromRGB(92, 225, 255)
local WISP_ICE = Color3.fromRGB(186, 240, 255)
local WISP_IRON = Color3.fromRGB(46, 62, 86)

local function destroyWisp(wisp: ActiveWisp)
	wisp.Conn:Disconnect()
	wisp.Model:Destroy()
end

local function makeWispPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function spawnWisp(parent: Folder, angle: number): ActiveWisp
	local model = Instance.new("Model")
	model.Name = "FrostWisp"

	local spawnPos = Vector3.new(
		math.cos(angle) * Config.WispSpawnRadius,
		5.2,
		math.sin(angle) * Config.WispSpawnRadius
	)
	local baseCF = CFrame.new(spawnPos)

	-- Glowing icy crystal core (rotates/bobs with PrimaryPart)
	local core = makeWispPart(
		model,
		"WispCore",
		Vector3.new(1.35, 1.85, 1.35),
		baseCF,
		WISP_CYAN,
		Enum.Material.Neon,
		0.1,
		Enum.PartType.Ball
	)
	-- Frosted iron lantern cage ribs echoing Story Bible "mimic trail lanterns"
	makeWispPart(
		model,
		"WispCap",
		Vector3.new(1.65, 0.35, 1.65),
		baseCF * CFrame.new(0, 1.25, 0),
		WISP_IRON,
		Enum.Material.Metal,
		0
	)
	makeWispPart(
		model,
		"WispBase",
		Vector3.new(1.4, 0.3, 1.4),
		baseCF * CFrame.new(0, -1.2, 0),
		WISP_IRON,
		Enum.Material.Metal,
		0
	)
	for _, xSign in { -0.62, 0.62 } do
		for _, zSign in { -0.62, 0.62 } do
			makeWispPart(
				model,
				"WispRib",
				Vector3.new(0.14, 2.35, 0.14),
				baseCF * CFrame.new(xSign, 0, zSign),
				WISP_IRON,
				Enum.Material.Metal,
				0
			)
		end
	end
	-- Swirling translucent frost aura shell
	local halo = makeWispPart(
		model,
		"WispHalo",
		Vector3.new(3.1, 3.1, 3.1),
		baseCF,
		WISP_ICE,
		Enum.Material.ForceField,
		0.62,
		Enum.PartType.Ball
	)

	local light = Instance.new("PointLight")
	light.Name = "WispGlow"
	light.Color = WISP_CYAN
	light.Brightness = 2.4
	light.Range = 20
	light.Shadows = false
	light.Parent = core

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "FrostSwirl"
	emitter.Color = ColorSequence.new(WISP_ICE, WISP_CYAN)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.25, 1)
	emitter.Lifetime = NumberRange.new(0.7, 1.3)
	emitter.Rate = 16
	emitter.Speed = NumberRange.new(1.5, 4)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.LightEmission = 0.9
	emitter.Parent = core

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BanishWispPrompt"
	prompt.ActionText = "Banish Wisp"
	prompt.ObjectText = "Frost Wisp"
	prompt.HoldDuration = Config.WispBanishHoldDuration
	prompt.MaxActivationDistance = Config.MaxInteractDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = core

	model.PrimaryPart = core
	model.Parent = parent

	local wisp: ActiveWisp
	local conn = prompt.Triggered:Connect(function(player: Player)
		if not callbacks or not callbacks.CanBanish(player) then
			return
		end
		local now = os.clock()
		if now - (lastBanishTime[player] or 0) < 0.45 then
			return
		end
		lastBanishTime[player] = now

		local character = player.Character
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not hrp or not hrp:IsA("BasePart") then
			return
		end
		-- Authoritative distance check (+4 stud latency tolerance)
		if (hrp.Position - wisp.Core.Position).Magnitude > Config.MaxInteractDistance + 4 then
			return
		end

		local banishedPos = wisp.Core.Position
		for i, entry in wisps do
			if entry == wisp then
				table.remove(wisps, i)
				break
			end
		end
		destroyWisp(wisp)
		respawnCooldown = math.max(respawnCooldown, Config.WispRespawnSeconds)
		callbacks.OnBanished(player, banishedPos)
	end)

	wisp = {
		Model = model,
		Core = core,
		Halo = halo,
		Prompt = prompt,
		Conn = conn,
		Position = spawnPos,
		OrbitAngle = angle,
		HoverPhase = rng:NextNumber(0, math.pi * 2),
		IsDraining = false,
	}
	return wisp
end

function WispService.Start(worldFolder: Folder, wispCallbacks: WispCallbacks)
	WispService.Reset()
	worldParent = worldFolder
	callbacks = wispCallbacks
end

function WispService.Reset()
	for _, wisp in wisps do
		destroyWisp(wisp)
	end
	table.clear(wisps)
	respawnCooldown = 0
end

function WispService.ClearPlayer(player: Player)
	lastBanishTime[player] = nil
end

function WispService.GetCounts(): (number, number)
	local active = #wisps
	local draining = 0
	for _, wisp in wisps do
		if wisp.IsDraining then
			draining += 1
		end
	end
	return active, draining
end

-- Advances active Frost Wisps during Blizzard Nights (Night 4+) and returns extra Hearth fire drain/sec.
function WispService.Step(dt: number, nightNumber: number, isNight: boolean): number
	if not isNight or not worldParent then
		if #wisps > 0 then
			WispService.Reset()
		end
		return 0
	end

	local cap = SurvivalMath.ComputeWispCap(nightNumber, Config.WispStartNight)
	if cap <= 0 then
		if #wisps > 0 then
			WispService.Reset()
		end
		return 0
	end

	-- Spawn up to cap with staggered respawn delay
	if #wisps < cap then
		respawnCooldown -= dt
		if respawnCooldown <= 0 then
			local angle = rng:NextNumber(0, math.pi * 2)
			table.insert(wisps, spawnWisp(worldParent, angle))
			respawnCooldown = 6
		end
	end

	local drainingCount = 0
	local orbitRadius = Config.WispDrainRadius - 3.5

	for _, wisp in wisps do
		wisp.HoverPhase += dt * 3.1
		local flatFromHearth = Vector3.new(
			wisp.Position.X - Config.HearthPosition.X,
			0,
			wisp.Position.Z - Config.HearthPosition.Z
		)
		local dist = flatFromHearth.Magnitude

		if dist > orbitRadius + 1.0 then
			-- Drift inexorably inward toward the Hearth firelight rim
			local inward = -flatFromHearth.Unit
			local tangent = Vector3.new(-inward.Z, 0, inward.X)
			local steer = (inward + tangent * 0.35).Unit
			wisp.Position += steer * (Config.WispMoveSpeed * dt)
			wisp.OrbitAngle = math.atan2(wisp.Position.Z, wisp.Position.X)
		else
			-- Circle slowly just outside the cabin deck, siphoning warmth from the Hearth
			wisp.OrbitAngle += dt * 0.36
			local target = Vector3.new(
				Config.HearthPosition.X + math.cos(wisp.OrbitAngle) * orbitRadius,
				5.0,
				Config.HearthPosition.Z + math.sin(wisp.OrbitAngle) * orbitRadius
			)
			wisp.Position = wisp.Position:Lerp(target, math.min(1, dt * 3.0))
		end

		local bobY = 4.9 + math.sin(wisp.HoverPhase) * 0.65
		local spinY = wisp.HoverPhase * 0.45
		local cf = CFrame.new(wisp.Position.X, bobY, wisp.Position.Z) * CFrame.Angles(0, spinY, 0)
		wisp.Model:PivotTo(cf)

		local nowDist = (Vector3.new(wisp.Position.X, 0, wisp.Position.Z) - Vector3.new(
			Config.HearthPosition.X,
			0,
			Config.HearthPosition.Z
		)).Magnitude
		wisp.IsDraining = nowDist <= Config.WispDrainRadius
		if wisp.IsDraining then
			drainingCount += 1
			wisp.Halo.Transparency = 0.45 + math.sin(wisp.HoverPhase * 2) * 0.12
		else
			wisp.Halo.Transparency = 0.68
		end
	end

	return SurvivalMath.ComputeWispDrain(drainingCount, Config.WispDrainPerSec)
end

return WispService
