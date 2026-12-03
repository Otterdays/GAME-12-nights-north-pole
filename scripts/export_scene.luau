--!strict
-- Headless Lune scene exporter: runs the REAL BuildKit, HubBuilder, WorldBuilder, and
-- StalkerService modules inside a @lune/roblox DataModel and dumps all rendered geometry,
-- lights, and lighting presets into preview/scene.json for Blender visual critique.
--
-- Usage: lune run scripts/export_scene

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

-- Deterministic Roblox-compatible Random.new(seed)
local function makeRandomClass()
	local RandomClass = {}
	function RandomClass.new(seed: number?)
		local state = math.floor(seed or 1234567) % 2147483647
		if state <= 0 then
			state = 1234567
		end
		local self = {}
		local function nextUnit(): number
			state = (state * 48271) % 2147483647
			return state / 2147483647
		end
		function self:NextNumber(minVal: number?, maxVal: number?): number
			local u = nextUnit()
			if minVal ~= nil and maxVal ~= nil then
				return minVal + u * (maxVal - minVal)
			end
			return u
		end
		function self:NextInteger(minVal: number, maxVal: number): number
			return math.floor(minVal + nextUnit() * (maxVal - minVal + 1))
		end
		return self
	end
	return RandomClass
end

-- Patch missing runtime helpers onto @lune/roblox Instance/Model
roblox.implementMethod("Instance", "WaitForChild", function(self: any, name: string)
	local child = self:FindFirstChild(name)
	if not child then
		error(`WaitForChild failed: '{name}' not found under {self:GetFullName()}`)
	end
	return child
end)

roblox.implementMethod("Model", "PivotTo", function(self: any, targetCf: any)
	local primary = self.PrimaryPart
	if not primary then
		return
	end
	local delta = targetCf * primary.CFrame:Inverse()
	for _, desc in self:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CFrame = delta * desc.CFrame
		end
	end
end)

-- Build headless DataModel mirroring default.project.json
local dm = roblox.Instance.new("DataModel")
local workspace = dm:GetService("Workspace")
local replicatedStorage = dm:GetService("ReplicatedStorage")
local serverScriptService = dm:GetService("ServerScriptService")

local sharedFolder = roblox.Instance.new("Folder")
sharedFolder.Name = "Shared"
sharedFolder.Parent = replicatedStorage

local serverFolder = roblox.Instance.new("Folder")
serverFolder.Name = "Server"
serverFolder.Parent = serverScriptService

local modulePaths: { [any]: string } = {}

local function registerDir(dirPath: string, parent: any)
	for _, entry in fs.readDir(dirPath) do
		if string.sub(entry, -5) == ".luau" and entry ~= "init.server.luau" then
			local mod = roblox.Instance.new("ModuleScript")
			mod.Name = string.sub(entry, 1, -6)
			mod.Parent = parent
			modulePaths[mod] = `{dirPath}/{entry}`
		end
	end
end

registerDir("src/shared", sharedFolder)
registerDir("src/server", serverFolder)

local moduleCache: { [any]: any } = {}
local customRequire: (target: any) -> any

local function buildEnv(scriptInstance: any): { [string]: any }
	local env: { [string]: any } = {
		game = dm,
		workspace = workspace,
		script = scriptInstance,
		require = customRequire,
		Instance = roblox.Instance,
		CFrame = roblox.CFrame,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		Color3 = roblox.Color3,
		BrickColor = roblox.BrickColor,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		Rect = roblox.Rect,
		Random = makeRandomClass(),
		-- Standard Luau globals
		assert = assert,
		error = error,
		ipairs = ipairs,
		math = math,
		next = next,
		os = os,
		pairs = pairs,
		pcall = pcall,
		print = print,
		select = select,
		string = string,
		table = table,
		tonumber = tonumber,
		tostring = tostring,
		type = type,
		typeof = typeof,
		unpack = unpack,
		warn = print,
	}
	return env
end

customRequire = function(target: any): any
	if moduleCache[target] ~= nil then
		return moduleCache[target]
	end
	local path = modulePaths[target]
	assert(path ~= nil, `Unknown module required: {tostring(target)}`)
	local source = fs.readFile(path)
	local fn = luau.load(source, { debugName = path, environment = buildEnv(target) })
	local result = fn()
	moduleCache[target] = result
	return result
end

-- Execute our REAL builders
local Config = customRequire(sharedFolder:FindFirstChild("Config"))
local HubBuilder = customRequire(serverFolder:FindFirstChild("HubBuilder"))
local WorldBuilder = customRequire(serverFolder:FindFirstChild("WorldBuilder"))
local StalkerService = customRequire(serverFolder:FindFirstChild("StalkerService"))

HubBuilder.Build()
local builtWorld = WorldBuilder.Build(false)

-- Spawn the Corrupted Nutcracker right in front of the Outpost Cabin for closeup critique
StalkerService.SetActive(true, builtWorld.WorldFolder)
local stalkerModel = builtWorld.WorldFolder:FindFirstChild("CorruptedNutcracker")
if stalkerModel and stalkerModel:IsA("Model") then
	stalkerModel:PivotTo(
		roblox.CFrame.lookAt(roblox.Vector3.new(26, 4.5, -24), roblox.Vector3.new(0, 4.5, 0))
	)
end

-- Serialize all BaseParts + Lights + Fires into preview/scene.json
local parts: { any } = {}
local lights: { any } = {}

local function colorToArray(c: any): { number }
	return { c.R, c.G, c.B }
end

local function shapeName(part: any): string
	if part.ClassName == "WedgePart" then
		return "Wedge"
	elseif part.ClassName == "CornerWedgePart" then
		return "CornerWedge"
	end
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if mesh and mesh.MeshType == roblox.Enum.MeshType.Sphere then
		return "Ellipsoid"
	end
	local ok, shape = pcall(function()
		return part.Shape
	end)
	if ok and shape then
		if shape == roblox.Enum.PartType.Cylinder then
			return "Cylinder"
		elseif shape == roblox.Enum.PartType.Ball then
			return "Ball"
		end
	end
	return "Block"
end

local function materialName(part: any): string
	local ok, mat = pcall(function()
		return part.Material
	end)
	if ok and mat then
		return mat.Name
	end
	return "Plastic"
end

local function collectFolder(root: any, zoneName: string)
	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") then
			local transparency = desc.Transparency or 0
			if transparency < 0.99 then
				local px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 =
					desc.CFrame:GetComponents()
				local sz = desc.Size
				table.insert(parts, {
					zone = zoneName,
					name = desc.Name,
					shape = shapeName(desc),
					material = materialName(desc),
					color = colorToArray(desc.Color),
					transparency = transparency,
					size = { sz.X, sz.Y, sz.Z },
					cf = { px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 },
				})
			end
			for _, child in desc:GetChildren() do
				if child.ClassName == "PointLight" then
					local p = desc.CFrame.Position
					table.insert(lights, {
						zone = zoneName,
						name = child.Name,
						pos = { p.X, p.Y, p.Z },
						color = colorToArray(child.Color),
						brightness = child.Brightness or 1,
						range = child.Range or 16,
					})
				elseif child.ClassName == "Fire" then
					local p = desc.CFrame.Position
					-- Tapered angled cone flame tongues standing in for Roblox's Fire particle
					local tongues = {
						{ 0, 1.55, 0, 0, 0, 1.35, 3.25, 1.35, 1.0, 0.78, 0.22 },
						{ -0.75, 1.05, 0.45, 0.24, 0.22, 0.98, 2.25, 0.98, 1.0, 0.56, 0.1 },
						{ 0.78, 1.0, -0.38, -0.22, -0.24, 0.94, 2.15, 0.94, 1.0, 0.62, 0.12 },
						{ 0.18, 0.92, 0.78, 0.26, -0.1, 0.88, 1.9, 0.88, 1.0, 0.5, 0.08 },
						{ -0.32, 0.9, -0.76, -0.26, 0.12, 0.84, 1.8, 0.84, 1.0, 0.54, 0.09 },
					}
					for idx, t in tongues do
						local flameCF = roblox.CFrame.new(p.X + t[1], p.Y + t[2], p.Z + t[3])
							* roblox.CFrame.Angles(t[4], 0, t[5])
						local fpx, fpy, fpz, fr00, fr01, fr02, fr10, fr11, fr12, fr20, fr21, fr22 =
							flameCF:GetComponents()
						table.insert(parts, {
							zone = zoneName,
							name = `FireVisual_{idx}`,
							shape = "Cone",
							material = "Neon",
							color = { t[9], t[10], t[11] },
							transparency = 0.34,
							size = { t[6], t[7], t[8] },
							cf = {
								fpx,
								fpy,
								fpz,
								fr00,
								fr01,
								fr02,
								fr10,
								fr11,
								fr12,
								fr20,
								fr21,
								fr22,
							},
						})
					end
				end
			end
		end
	end
end

local hubFolder = workspace:FindFirstChild("WorkshopSquare")
if hubFolder then
	collectFolder(hubFolder, "Hub")
end
collectFolder(builtWorld.WorldFolder, "Outpost")

if not fs.isDir("preview") then
	fs.writeDir("preview")
end

local hubOrigin = Config.HubOrigin
local payload = {
	hubOrigin = { hubOrigin.X, hubOrigin.Y, hubOrigin.Z },
	partCount = #parts,
	lightCount = #lights,
	parts = parts,
	lights = lights,
}

fs.writeFile("preview/scene.json", serde.encode("json", payload))
print(`Exported {#parts} parts and {#lights} lights to preview/scene.json`)
