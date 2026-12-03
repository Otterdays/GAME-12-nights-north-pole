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
			descendant.CanCollide = visible
		elseif descendant:IsA("PointLight") then
			descendant.Enabled = visible
		end
		if descendant:IsA("ParticleEmitter") then
			descendant.Enabled = visible
		end
	end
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

	if def.Kind == "PineLog" then
		primary.Size = Vector3.new(1.5, 1.5, 4.4)
		primary.Material = Enum.Material.Wood
		primary.CFrame = CFrame.new(position + Vector3.new(0, 0.75, 0))
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	elseif def.Kind == "CoalBundle" then
		primary.Size = Vector3.new(2.4, 1.8, 2.4)
		primary.Material = Enum.Material.Slate
		primary.CFrame = CFrame.new(position + Vector3.new(0, 0.9, 0))
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)

		local emberLight = Instance.new("PointLight")
		emberLight.Color = Color3.fromRGB(255, 112, 42)
		emberLight.Brightness = 1.4
		emberLight.Range = 11
		emberLight.Parent = primary
	else
		-- Fallen Present: festive crimson wrapped box + glowing gold ribbon + top bow + beacon sparkle
		primary.Size = Vector3.new(2.8, 2.6, 2.8)
		primary.Material = Enum.Material.Fabric
		primary.CFrame = CFrame.new(position + Vector3.new(0, 1.3, 0))
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)

		local ribbonA = Instance.new("Part")
		ribbonA.Name = "RibbonA"
		ribbonA.Size = Vector3.new(2.92, 2.72, 0.48)
		ribbonA.CFrame = primary.CFrame
		ribbonA.Anchored = true
		ribbonA.CanCollide = false
		ribbonA.Color = Color3.fromRGB(255, 209, 102)
		ribbonA.Material = Enum.Material.Neon
		ribbonA.Parent = model

		local ribbonB = Instance.new("Part")
		ribbonB.Name = "RibbonB"
		ribbonB.Size = Vector3.new(0.48, 2.72, 2.92)
		ribbonB.CFrame = primary.CFrame
		ribbonB.Anchored = true
		ribbonB.CanCollide = false
		ribbonB.Color = Color3.fromRGB(255, 209, 102)
		ribbonB.Material = Enum.Material.Neon
		ribbonB.Parent = model

		for _, side in { -1, 1 } do
			local bow = Instance.new("Part")
			bow.Name = if side < 0 then "BowLeft" else "BowRight"
			bow.Size = Vector3.new(0.95, 0.55, 0.55)
			bow.CFrame = primary.CFrame
				* CFrame.new(side * 0.48, 1.55, 0)
				* CFrame.Angles(0, 0, math.rad(side * -24))
			bow.Anchored = true
			bow.CanCollide = false
			bow.Color = Color3.fromRGB(255, 209, 102)
			bow.Material = Enum.Material.Neon
			bow.Parent = model
		end

		local beacon = Instance.new("PointLight")
		beacon.Color = Color3.fromRGB(255, 210, 96)
		beacon.Brightness = 2.0
		beacon.Range = 16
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

function GatheringService.Start(nodesFolder: Folder, onHarvestAttempt: HarvestHandler)
	GatheringService.Cleanup()

	for i = 1, Config.ResourceNodeCount do
		local def = chooseResourceDef(i)
		local angle = (i / Config.ResourceNodeCount) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local radius = rng:NextNumber(def.MinRadius, def.MaxRadius)
		local position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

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
