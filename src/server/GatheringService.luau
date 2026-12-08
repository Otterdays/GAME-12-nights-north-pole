--!strict
-- Spawns scavengeable Frozen Pine Logs, Enchanted Coal, and Fallen Presents across risk rings
-- with server-authoritative distance, carry-capacity, and atomic harvest locking.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type HarvestHandler = (
	player: Player,
	definition: Types.ResourceDefinition,
	nodePosition: Vector3
) -> boolean

type ManagedNode = {
	Model: Model,
	Primary: BasePart,
	Prompt: ProximityPrompt,
	Definition: Types.ResourceDefinition,
	Available: boolean,
}

local GatheringService = {}

local nodes: { ManagedNode } = {}
local connections: { RBXScriptConnection } = {}
local rng = Random.new(2512)
local harvestEnabled = true

local function chooseResourceDef(index: number): Types.ResourceDefinition
	local mod = index % 10
	if mod <= 4 then
		return Config.Resources.PineLog
	elseif mod <= 7 then
		return Config.Resources.CoalBundle
	end
	return Config.Resources.FallenPresent
end

local function setNodeVisible(node: ManagedNode, visible: boolean)
	node.Available = visible
	node.Prompt.Enabled = visible and harvestEnabled
	for _, descendant in node.Model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Transparency = if visible then 0 else 1
			descendant.CanCollide = visible and descendant == node.Primary
		elseif descendant:IsA("PointLight") then
			descendant.Enabled = visible
		end
		if descendant:IsA("ParticleEmitter") then
			descendant.Enabled = visible
		end
	end
end

local LANDMARK_AVOID = {
	{ Pos = Vector3.new(84, 0, -82), Radius = 14 },
	{ Pos = Vector3.new(76, 0, 78), Radius = 13 },
	{ Pos = Vector3.new(-74, 0, -58), Radius = 13 },
	{ Pos = Vector3.new(-66, 0, 68), Radius = 13 },
}

local function addDetailPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function createNodeModel(
	parent: Folder,
	def: Types.ResourceDefinition,
	position: Vector3
): ManagedNode
	local model = Instance.new("Model")
	model.Name = def.Kind

	local primary = Instance.new("Part")
	primary.Name = "Body"
	primary.Anchored = true
	primary.Color = def.Color
	primary.TopSurface = Enum.SurfaceType.Smooth
	primary.BottomSurface = Enum.SurfaceType.Smooth

	local yaw = rng:NextNumber(0, math.pi * 2)

	if def.Kind == "PineLog" then
		-- Bundled trio of snow-dusted cylindrical pine logs bound with iron straps
		primary.Size = Vector3.new(4.2, 1.1, 1.1)
		primary.Shape = Enum.PartType.Cylinder
		primary.Material = Enum.Material.Wood
		primary.CFrame = CFrame.new(position + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, yaw, 0)

		local baseCF = primary.CFrame
		addDetailPart(
			model,
			"LogRight",
			Vector3.new(4.0, 1.05, 1.05),
			baseCF * CFrame.new(0, 0, 0.98),
			Color3.fromRGB(94, 62, 46),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		addDetailPart(
			model,
			"LogTop",
			Vector3.new(3.9, 1.02, 1.02),
			baseCF * CFrame.new(0, 0.84, 0.48),
			Color3.fromRGB(116, 78, 56),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		addDetailPart(
			model,
			"LogSnowDust",
			Vector3.new(3.2, 0.24, 0.92),
			baseCF * CFrame.new(0, 1.38, 0.48),
			Color3.fromRGB(232, 242, 252),
			Enum.Material.Snow
		)
		for _, xStrap in { -1.15, 1.15 } do
			addDetailPart(
				model,
				"LogStrap",
				Vector3.new(0.24, 1.95, 2.2),
				baseCF * CFrame.new(xStrap, 0.44, 0.48),
				Color3.fromRGB(42, 46, 56),
				Enum.Material.Metal
			)
		end
	elseif def.Kind == "CoalBundle" then
		-- Frost-rimed wooden coal crate brimming with jagged dark coal & warm ember cracks
		primary.Size = Vector3.new(2.5, 1.55, 2.5)
		primary.Material = Enum.Material.WoodPlanks
		primary.Color = Color3.fromRGB(78, 52, 36)
		primary.CFrame = CFrame.new(position + Vector3.new(0, 0.78, 0)) * CFrame.Angles(0, yaw, 0)

		local baseCF = primary.CFrame
		addDetailPart(
			model,
			"CoalMound",
			Vector3.new(2.15, 0.9, 2.15),
			baseCF * CFrame.new(0, 0.82, 0),
			def.Color,
			Enum.Material.Slate
		)
		for idx, chunkOff in
			{
				Vector3.new(-0.52, 1.24, -0.35),
				Vector3.new(0.48, 1.32, 0.25),
				Vector3.new(-0.1, 1.4, 0.42),
			}
		do
			addDetailPart(
				model,
				`CoalChunk_{idx}`,
				Vector3.new(0.85, 0.72, 0.85),
				baseCF * CFrame.new(chunkOff) * CFrame.Angles(0.3 * idx, idx, 0.2),
				if idx == 2 then Color3.fromRGB(255, 134, 38) else def.Color,
				if idx == 2 then Enum.Material.Neon else Enum.Material.Slate
			)
		end
		addDetailPart(
			model,
			"CrateTrim",
			Vector3.new(2.68, 0.22, 2.68),
			baseCF * CFrame.new(0, 0.68, 0),
			Color3.fromRGB(42, 46, 56),
			Enum.Material.Metal
		)

		local emberLight = Instance.new("PointLight")
		emberLight.Color = Color3.fromRGB(255, 138, 48)
		emberLight.Brightness = 1.65
		emberLight.Range = 14
		emberLight.Shadows = false
		emberLight.Parent = primary
	else
		-- Fallen Present: festive crimson wrapped box + lid trim + glowing gold ribbon & bow
		primary.Size = Vector3.new(2.8, 2.5, 2.8)
		primary.Material = Enum.Material.Fabric
		primary.CFrame = CFrame.new(position + Vector3.new(0, 1.25, 0)) * CFrame.Angles(0, yaw, 0)

		local baseCF = primary.CFrame
		addDetailPart(
			model,
			"PresentLid",
			Vector3.new(3.02, 0.42, 3.02),
			baseCF * CFrame.new(0, 1.12, 0),
			Color3.fromRGB(196, 38, 52),
			Enum.Material.Fabric
		)
		addDetailPart(
			model,
			"RibbonA",
			Vector3.new(3.08, 2.62, 0.48),
			baseCF,
			Color3.fromRGB(255, 209, 102),
			Enum.Material.Neon
		)
		addDetailPart(
			model,
			"RibbonB",
			Vector3.new(0.48, 2.62, 3.08),
			baseCF,
			Color3.fromRGB(255, 209, 102),
			Enum.Material.Neon
		)
		addDetailPart(
			model,
			"BowKnot",
			Vector3.new(0.55, 0.55, 0.55),
			baseCF * CFrame.new(0, 1.5, 0),
			Color3.fromRGB(255, 220, 122),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		for _, side in { -1, 1 } do
			addDetailPart(
				model,
				if side < 0 then "BowLeft" else "BowRight",
				Vector3.new(0.98, 0.56, 0.56),
				baseCF
					* CFrame.new(side * 0.52, 1.62, 0)
					* CFrame.Angles(0, 0, math.rad(side * -24)),
				Color3.fromRGB(255, 209, 102),
				Enum.Material.Neon
			)
		end

		local beacon = Instance.new("PointLight")
		beacon.Color = Color3.fromRGB(255, 210, 96)
		beacon.Brightness = 2.1
		beacon.Range = 18
		beacon.Shadows = false
		beacon.Parent = primary

		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 232, 138))
		sparkle.Size = NumberSequence.new(0.28, 0)
		sparkle.Rate = 6
		sparkle.Lifetime = NumberRange.new(0.8, 1.5)
		sparkle.Speed = NumberRange.new(1.5, 3.5)
		sparkle.LightEmission = 1
		sparkle.Parent = primary
	end

	primary.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HarvestPrompt"
	prompt.ActionText = `Grab (+{def.FuelValue} Fuel)`
	prompt.ObjectText = def.DisplayName
	prompt.HoldDuration = def.HoldDuration
	prompt.MaxActivationDistance = Config.MaxInteractDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = primary

	model.PrimaryPart = primary
	model.Parent = parent

	return {
		Model = model,
		Primary = primary,
		Prompt = prompt,
		Definition = def,
		Available = true,
	}
end

local function pickClearPosition(index: number, def: Types.ResourceDefinition): Vector3
	for attempt = 0, 5 do
		local angle = (index / Config.ResourceNodeCount) * math.pi * 2
			+ rng:NextNumber(-0.18, 0.18)
			+ attempt * 0.42
		local radius = rng:NextNumber(def.MinRadius, def.MaxRadius)
		local pos = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local blocked = false
		for _, zone in LANDMARK_AVOID do
			if (pos - zone.Pos).Magnitude < zone.Radius then
				blocked = true
				break
			end
		end
		if not blocked then
			return pos
		end
	end
	local fallbackAngle = (index / Config.ResourceNodeCount) * math.pi * 2
	local fallbackR = (def.MinRadius + def.MaxRadius) * 0.5
	return Vector3.new(math.cos(fallbackAngle) * fallbackR, 0, math.sin(fallbackAngle) * fallbackR)
end

function GatheringService.Start(nodesFolder: Folder, onHarvestAttempt: HarvestHandler)
	GatheringService.Cleanup()

	for i = 1, Config.ResourceNodeCount do
		local def = chooseResourceDef(i)
		local position = pickClearPosition(i, def)

		local node = createNodeModel(nodesFolder, def, position)
		table.insert(nodes, node)

		local conn = node.Prompt.Triggered:Connect(function(player: Player)
			if not node.Available or not harvestEnabled then
				return
			end

			local character = player.Character
			local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if not rootPart or not rootPart:IsA("BasePart") then
				return
			end

			-- Authoritative distance check (+4 stud latency tolerance)
			local dist = (rootPart.Position - node.Primary.Position).Magnitude
			if dist > Config.MaxInteractDistance + 4 then
				return
			end

			local accepted = onHarvestAttempt(player, node.Definition, node.Primary.Position)
			if not accepted then
				return
			end

			setNodeVisible(node, false)
			task.delay(node.Definition.RespawnSeconds, function()
				if node.Model.Parent ~= nil then
					setNodeVisible(node, true)
				end
			end)
		end)
		table.insert(connections, conn)
	end
end

function GatheringService.ResetAll()
	for _, node in nodes do
		if node.Model.Parent ~= nil then
			setNodeVisible(node, true)
		end
	end
end

-- Hearthside (Lobby) keeps every node visible as a lure beyond the lanterns, but unharvestable.
function GatheringService.SetEnabled(enabled: boolean)
	harvestEnabled = enabled
	for _, node in nodes do
		node.Prompt.Enabled = enabled and node.Available
	end
end

function GatheringService.Cleanup()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for _, node in nodes do
		node.Model:Destroy()
	end
	table.clear(nodes)
end

return GatheringService
