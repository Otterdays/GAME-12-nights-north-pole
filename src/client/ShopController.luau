--!strict
-- Modal shop panel for the Workshop Square stalls (opened only after the server validates the
-- stall prompt). Lists Tinker's Workbench upgrades or Lantern Maker styles from Config, shows
-- live tiers/ownership from the player's ProfileSnapshot, and sends item ids as intent only.
-- Mobile: scales to 390-wide phones, 48px+ buttons. Gamepad: auto-selects, B closes.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local UiKit = require(script.Parent.UiKit)

local Theme = UiKit.Theme
local CLOSE_ACTION = "CloseShop"
local WALK_AWAY_DISTANCE = 20

export type ShopActions = {
	BuyUpgrade: (kind: string) -> (),
	BuyLantern: (styleId: string) -> (),
	EquipLantern: (styleId: string) -> (),
}

local ShopController = {}

local actions: ShopActions? = nil
local screenGui: ScreenGui? = nil
local titleLabel: TextLabel? = nil
local subtitleLabel: TextLabel? = nil
local bellsLabel: TextLabel? = nil
local list: ScrollingFrame? = nil
local closeButton: TextButton? = nil
local openShop: Types.ShopId? = nil
local openedAt: Vector3? = nil
local profile: Types.ProfileSnapshot? = nil
local walkConn: RBXScriptConnection? = nil

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if hrp and hrp:IsA("BasePart") then hrp.Position else nil
end

local function clearRows()
	if not list then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function makeRow(
	order: number,
	name: string,
	detail: string,
	swatch: Color3?
): (Frame, TextLabel)
	local row = Instance.new("Frame")
	row.Name = `Row_{order}`
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 64)
	row.BackgroundColor3 = Color3.fromRGB(24, 38, 62)
	row.BackgroundTransparency = 0.2
	row.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = row

	local textLeft = 12
	if swatch then
		local chip = Instance.new("Frame")
		chip.Name = "Swatch"
		chip.AnchorPoint = Vector2.new(0, 0.5)
		chip.Position = UDim2.new(0, 12, 0.5, 0)
		chip.Size = UDim2.fromOffset(26, 26)
		chip.BackgroundColor3 = swatch
		chip.BorderSizePixel = 0
		local chipCorner = Instance.new("UICorner")
		chipCorner.CornerRadius = UDim.new(1, 0)
		chipCorner.Parent = chip
		chip.Parent = row
		textLeft = 48
	end

	UiKit.Label({
		Name = "Name",
		Parent = row,
		Position = UDim2.fromOffset(textLeft, 8),
		Size = UDim2.new(0.62, -textLeft, 0, 24),
		Text = name,
		MinSize = 12,
		MaxSize = 18,
		AlignX = Enum.TextXAlignment.Left,
	})
	local detailLabel = UiKit.Label({
		Name = "Detail",
		Parent = row,
		Position = UDim2.fromOffset(textLeft, 34),
		Size = UDim2.new(0.62, -textLeft, 0, 20),
		Text = detail,
		Font = Enum.Font.GothamMedium,
		Color = Theme.TextMuted,
		MinSize = 10,
		MaxSize = 14,
		AlignX = Enum.TextXAlignment.Left,
	})
	if list then
		row.Parent = list
	end
	return row, detailLabel
end

local function rowButton(
	row: Frame,
	text: string,
	enabled: boolean,
	onActivated: () -> ()
): TextButton
	local button = UiKit.Button({
		Name = "Action",
		Parent = row,
		Position = UDim2.new(0.64, 0, 0.5, -24),
		Size = UDim2.new(0.36, -10, 0, 48),
		Text = text,
		OnActivated = function()
			if enabled then
				onActivated()
			end
		end,
	})
	button.AnchorPoint = Vector2.new(0, 0)
	if not enabled then
		button.BackgroundColor3 = Theme.ButtonIdle
		button.TextColor3 = Theme.TextMuted
		button.AutoButtonColor = false
	end
	return button
end

local function tierPips(tier: number, maxTier: number): string
	return string.rep("●", tier) .. string.rep("○", maxTier - tier)
end

local function render()
	if not openShop or not titleLabel or not subtitleLabel or not bellsLabel then
		return
	end
	local snap = profile
	local bells = if snap then snap.Bells else 0
	bellsLabel.Text = `BELLS  {UiKit.FormatBells(bells)}`
	local wasUsingGamepad = UserInputService:GetLastInputType().Name:sub(1, 7) == "Gamepad"
	local hadModalFocus = screenGui ~= nil
		and GuiService.SelectedObject ~= nil
		and GuiService.SelectedObject:IsDescendantOf(screenGui)
	clearRows()
	local firstButton: TextButton? = nil

	if openShop == "Workbench" then
		titleLabel.Text = "TINKER'S WORKBENCH"
		subtitleLabel.Text = "Permanent gear for every expedition"
		local defs = { Config.Upgrades.Sack, Config.Upgrades.Coat, Config.Upgrades.Lantern }
		for _, def in defs do
			local tier = if snap then snap.Upgrades[def.Kind] else 0
			local cost = def.Costs[tier + 1]
			local row = makeRow(
				def.Order,
				def.DisplayName,
				`{tierPips(tier, Config.UpgradeMaxTier)}   {def.Description}`
			)
			local button = if cost
				then rowButton(row, `{UiKit.FormatBells(cost)} BELLS`, bells >= cost, function()
					if actions then
						actions.BuyUpgrade(def.Kind)
					end
				end)
				else rowButton(row, "MAXED", false, function() end)
			firstButton = firstButton or button
		end
	else
		titleLabel.Text = "LANTERN MAKER"
		subtitleLabel.Text = "Warm glows to carry into the storm"
		local styles: { Types.LanternStyleDefinition } = {}
		for _, style in Config.LanternStyles do
			table.insert(styles, style)
		end
		table.sort(styles, function(a, b)
			return a.Order < b.Order
		end)
		for _, style in styles do
			local owned = snap ~= nil and snap.OwnedLanterns[style.Id] == true
			local equipped = snap ~= nil and snap.EquippedLantern == style.Id
			local detail = if equipped
				then "Carrying now"
				elseif owned then "Owned"
				else "Cosmetic glow"
			local row = makeRow(style.Order, style.DisplayName, detail, style.Color)
			local button = if equipped
				then rowButton(row, "CARRYING", false, function() end)
				elseif owned then rowButton(row, "CARRY", true, function()
					if actions then
						actions.EquipLantern(style.Id)
					end
				end)
				else rowButton(
					row,
					`{UiKit.FormatBells(style.Cost)} BELLS`,
					bells >= style.Cost,
					function()
						if actions then
							actions.BuyLantern(style.Id)
						end
					end
				)
			firstButton = firstButton or button
		end
	end

	-- Keep gamepad focus inside the modal without forcing a selection ring on mouse/touch players
	if screenGui and (wasUsingGamepad or hadModalFocus) then
		local selected = GuiService.SelectedObject
		if selected == nil or not selected:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = firstButton or closeButton
		end
	end
end

function ShopController.Close()
	openShop = nil
	openedAt = nil
	if screenGui then
		screenGui.Enabled = false
	end
	if walkConn then
		walkConn:Disconnect()
		walkConn = nil
	end
	ContextActionService:UnbindAction(CLOSE_ACTION)
	if
		GuiService.SelectedObject
		and screenGui
		and GuiService.SelectedObject:IsDescendantOf(screenGui)
	then
		GuiService.SelectedObject = nil
	end
end

function ShopController.Open(shopId: Types.ShopId)
	if not screenGui then
		return
	end
	openShop = shopId
	openedAt = rootPosition()
	screenGui.Enabled = true
	render()

	ContextActionService:BindAction(CLOSE_ACTION, function(_name, state)
		if state == Enum.UserInputState.Begin then
			ShopController.Close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonB, Enum.KeyCode.Escape)

	if walkConn then
		walkConn:Disconnect()
	end
	walkConn = RunService.Heartbeat:Connect(function()
		local pos = rootPosition()
		if openedAt and pos and (pos - openedAt).Magnitude > WALK_AWAY_DISTANCE then
			ShopController.Close()
		end
	end)
end

function ShopController.ApplyProfile(snapshot: Types.ProfileSnapshot)
	profile = snapshot
	if openShop then
		render()
	end
end

function ShopController.Init(shopActions: ShopActions)
	actions = shopActions
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("ShopGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ShopGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Enabled = false

	local dim = Instance.new("TextButton") -- tap outside the panel to close
	dim.Name = "Dim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Theme.Night
	dim.BackgroundTransparency = 0.55
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.Selectable = false
	dim.Activated:Connect(ShopController.Close)
	dim.Parent = gui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.52)
	panel.Size = UDim2.fromScale(0.5, 0.66)
	UiKit.StyleCard(panel, 14)
	panel.BackgroundTransparency = 0.08
	local panelSize = Instance.new("UISizeConstraint")
	panelSize.MinSize = Vector2.new(330, 320)
	panelSize.MaxSize = Vector2.new(540, 470)
	panelSize.Parent = panel
	panel.Parent = gui

	titleLabel = UiKit.Label({
		Name = "Title",
		Parent = panel,
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -84, 0, 28),
		Font = Enum.Font.GothamBlack,
		Color = Theme.Gold,
		MinSize = 16,
		MaxSize = 24,
		AlignX = Enum.TextXAlignment.Left,
	})
	subtitleLabel = UiKit.Label({
		Name = "Subtitle",
		Parent = panel,
		Position = UDim2.fromOffset(16, 42),
		Size = UDim2.new(0.6, -16, 0, 18),
		Font = Enum.Font.GothamMedium,
		Color = Theme.TextMuted,
		MinSize = 10,
		MaxSize = 14,
		AlignX = Enum.TextXAlignment.Left,
	})
	bellsLabel = UiKit.Label({
		Name = "Bells",
		Parent = panel,
		Position = UDim2.new(0.6, 0, 0, 42),
		Size = UDim2.new(0.4, -16, 0, 18),
		Color = Theme.Gold,
		MinSize = 11,
		MaxSize = 16,
		AlignX = Enum.TextXAlignment.Right,
	})
	local close = UiKit.Button({
		Name = "Close",
		Parent = panel,
		Position = UDim2.new(1, -60, 0, 8),
		Size = UDim2.fromOffset(48, 48),
		Text = "X",
		OnActivated = ShopController.Close,
	})
	close.BackgroundColor3 = Theme.ButtonIdle
	closeButton = close

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "Items"
	scroller.Position = UDim2.fromOffset(12, 70)
	scroller.Size = UDim2.new(1, -24, 1, -82)
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.ScrollBarThickness = 4
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.CanvasSize = UDim2.new()
	scroller.Selectable = false
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroller
	scroller.Parent = panel
	list = scroller

	gui.Parent = playerGui
	screenGui = gui
end

return ShopController
