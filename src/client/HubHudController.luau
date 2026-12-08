--!strict
-- Workshop Square HUD. Deliberately sparse (Art Bible: no 14-button clutter, centre sacred):
--   * a fading "WORKSHOP SQUARE" title card on arrival,
--   * a bottom-left Bells + best-Night card,
--   * a top-centre Sled Dock card that only appears while you stand on a dock,
--   * a toast line, and a deep-blue "setting out" fade when your sled leaves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local UiKit = require(script.Parent.UiKit)

local Theme = UiKit.Theme

local HubHudController = {}

local screenGui: ScreenGui? = nil
local titleGroup: CanvasGroup? = nil
local titleScale: UIScale? = nil
local bellsLabel: TextLabel? = nil
local bellsScale: UIScale? = nil
local bestLabel: TextLabel? = nil
local dockCard: Frame? = nil
local dockTitle: TextLabel? = nil
local dockStatus: TextLabel? = nil
local toastLabel: TextLabel? = nil
local departFade: Frame? = nil
local toastToken = 0
local titleToken = 0
local lastBells: number? = nil

local function fade(target: Instance, props: { [string]: any }, seconds: number)
	TweenService
		:Create(
			target,
			TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			props
		)
		:Play()
end

function HubHudController.Init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("WorkshopSquareHud")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "WorkshopSquareHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	-- Arrival title card (temporary, fades out so the centre stays clear)
	local group = Instance.new("CanvasGroup")
	group.Name = "TitleCard"
	group.AnchorPoint = Vector2.new(0.5, 0)
	group.Position = UDim2.fromScale(0.5, 0.16)
	group.Size = UDim2.fromScale(0.6, 0.13)
	group.BackgroundTransparency = 1
	group.GroupTransparency = 1
	local groupSize = Instance.new("UISizeConstraint")
	groupSize.MinSize = Vector2.new(260, 70)
	groupSize.MaxSize = Vector2.new(620, 120)
	groupSize.Parent = group
	local title = UiKit.Label({
		Name = "Title",
		Parent = group,
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 0.54),
		Text = "WORKSHOP SQUARE",
		Font = Enum.Font.GothamBlack,
		Color = Theme.Gold,
		MinSize = 22,
		MaxSize = 46,
	})
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Theme.Night
	titleStroke.Thickness = 2.2
	titleStroke.Parent = title
	-- Subtle golden folklore divider rule between title and subtitle
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.AnchorPoint = Vector2.new(0.5, 0.5)
	divider.Position = UDim2.fromScale(0.5, 0.58)
	divider.Size = UDim2.new(0.42, 0, 0, 2)
	divider.BackgroundColor3 = Theme.Gold
	divider.BackgroundTransparency = 0.25
	divider.BorderSizePixel = 0
	divider.Parent = group
	local subtitle = UiKit.Label({
		Name = "Subtitle",
		Parent = group,
		Position = UDim2.fromScale(0, 0.65),
		Size = UDim2.fromScale(1, 0.32),
		Text = "THE LAST FIRE AT THE NORTH POLE  •  BOARD A SLED DOCK TO SET OUT",
		Font = Enum.Font.GothamMedium,
		MinSize = 11,
		MaxSize = 18,
	})
	local subStroke = Instance.new("UIStroke")
	subStroke.Color = Theme.Night
	subStroke.Thickness = 1.4
	subStroke.Parent = subtitle
	local tScale = Instance.new("UIScale")
	tScale.Scale = 1
	tScale.Parent = group
	titleScale = tScale
	group.Parent = gui
	titleGroup = group

	-- Bottom-left Bells / Best Night card
	local card = Instance.new("Frame")
	card.Name = "ScoutCard"
	card.AnchorPoint = Vector2.new(0, 1)
	card.Position = UDim2.new(0, 16, 1, -18)
	card.Size = UDim2.fromScale(0.24, 0.11)
	UiKit.StyleCard(card)
	local cardSize = Instance.new("UISizeConstraint")
	cardSize.MinSize = Vector2.new(190, 72)
	cardSize.MaxSize = Vector2.new(300, 96)
	cardSize.Parent = card
	local bells = UiKit.Label({
		Name = "Bells",
		Parent = card,
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 0.5, -6),
		Text = "BELLS  0",
		Color = Theme.Gold,
		MinSize = 14,
		MaxSize = 24,
		AlignX = Enum.TextXAlignment.Left,
	})
	local scale = Instance.new("UIScale")
	scale.Parent = bells
	bellsScale = scale
	bellsLabel = bells
	bestLabel = UiKit.Label({
		Name = "Best",
		Parent = card,
		Position = UDim2.new(0, 14, 0.5, 2),
		Size = UDim2.new(1, -28, 0.5, -10),
		Text = "BEST: —",
		Font = Enum.Font.GothamMedium,
		Color = Theme.TextMuted,
		MinSize = 11,
		MaxSize = 16,
		AlignX = Enum.TextXAlignment.Left,
	})
	card.Parent = gui

	-- Sled Dock card (only while boarding)
	local dock = Instance.new("Frame")
	dock.Name = "DockCard"
	dock.AnchorPoint = Vector2.new(0.5, 0)
	dock.Position = UDim2.new(0.5, 0, 0, 14)
	dock.Size = UDim2.fromScale(0.34, 0.1)
	dock.Visible = false
	UiKit.StyleCard(dock)
	local dockSize = Instance.new("UISizeConstraint")
	dockSize.MinSize = Vector2.new(240, 64)
	dockSize.MaxSize = Vector2.new(420, 88)
	dockSize.Parent = dock
	dockTitle = UiKit.Label({
		Name = "DockTitle",
		Parent = dock,
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0.45, -4),
		Font = Enum.Font.GothamBlack,
		Color = Theme.Gold,
		MinSize = 13,
		MaxSize = 22,
	})
	dockStatus = UiKit.Label({
		Name = "DockStatus",
		Parent = dock,
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.new(1, -24, 0.42, -4),
		MinSize = 11,
		MaxSize = 18,
	})
	dock.Parent = gui
	dockCard = dock

	local toast = UiKit.Label({
		Name = "Toast",
		Parent = gui,
		Position = UDim2.new(0.19, 0, 0, 112),
		Size = UDim2.new(0.62, 0, 0, 34),
		Font = Enum.Font.GothamMedium,
		Color = Theme.Gold,
		MinSize = 12,
		MaxSize = 19,
	})
	toast.BackgroundColor3 = Theme.PanelBg
	toast.BackgroundTransparency = 1
	toast.TextTransparency = 1
	local toastCorner = Instance.new("UICorner")
	toastCorner.CornerRadius = UDim.new(0, 10)
	toastCorner.Parent = toast
	toastLabel = toast

	local fadeFrame = Instance.new("Frame")
	fadeFrame.Name = "DepartFade"
	fadeFrame.Size = UDim2.fromScale(1, 1)
	fadeFrame.BackgroundColor3 = Theme.Night
	fadeFrame.BackgroundTransparency = 1
	fadeFrame.BorderSizePixel = 0
	fadeFrame.ZIndex = 20
	fadeFrame.Parent = gui
	departFade = fadeFrame

	gui.Parent = playerGui
	screenGui = gui
end

function HubHudController.SetVisible(visible: boolean)
	if not screenGui then
		return
	end
	local wasVisible = screenGui.Enabled
	screenGui.Enabled = visible
	if departFade then
		departFade.BackgroundTransparency = 1
	end
	if visible and not wasVisible and titleGroup then
		-- Cinematic arrival title: gentle scale-in + fade, hold, fade out
		titleToken += 1
		local token = titleToken
		local group = titleGroup
		group.GroupTransparency = 1
		if titleScale then
			titleScale.Scale = 0.94
			fade(titleScale, { Scale = 1 }, 1.1)
		end
		fade(group, { GroupTransparency = 0 }, 0.9)
		task.delay(5.2, function()
			if token == titleToken then
				fade(group, { GroupTransparency = 1 }, 1.2)
			end
		end)
	end
end

function HubHudController.ApplyProfile(profile: Types.ProfileSnapshot)
	if bellsLabel then
		bellsLabel.Text = if profile.Loaded
			then `BELLS  {UiKit.FormatBells(profile.Bells)}`
			else "BELLS  …"
		if bellsScale and lastBells ~= nil and profile.Bells ~= lastBells then
			UiKit.Pop(bellsScale, 1.14)
		end
		lastBells = profile.Bells
	end
	if bestLabel then
		bestLabel.Text = if profile.BestNight > 0
			then `BEST: NIGHT {profile.BestNight} / {Config.MaxNights}  •  {profile.Expeditions} RUNS`
			else "BEST: no expeditions yet"
	end
end

function HubHudController.ApplyHub(snapshot: Types.HubSnapshot)
	if not dockCard or not dockTitle or not dockStatus then
		return
	end
	local onDock = snapshot.DockName ~= nil
	dockCard.Visible = onDock
	if not snapshot.Departing and departFade and departFade.BackgroundTransparency < 1 then
		HubHudController.ClearFade()
	end
	if not onDock then
		return
	end
	dockTitle.Text = snapshot.DockName or ""
	if snapshot.DockFull then
		dockStatus.Text = "SLED FULL — try another dock"
		dockStatus.TextColor3 = Theme.TextMuted
	elseif snapshot.OutpostBusy then
		dockStatus.Text = "OUTPOST BUSY — wait for the current expedition"
		dockStatus.TextColor3 = Theme.TextMuted
	elseif snapshot.Departing then
		dockStatus.Text = "SETTING OUT INTO THE STORM..."
		dockStatus.TextColor3 = Theme.Gold
		if departFade then
			fade(departFade, { BackgroundTransparency = 0 }, 0.9)
		end
	else
		local party = if snapshot.Capacity == 1
			then "SOLO"
			else `{snapshot.Occupants} / {snapshot.Capacity} SCOUTS`
		dockStatus.Text = `{party}  •  SETS OUT {UiKit.FormatClock(snapshot.TimeLeft)}`
		dockStatus.TextColor3 = Theme.TextMain
	end
end

-- A departure that failed (or a cancelled teleport) must never leave the screen black.
function HubHudController.ClearFade()
	if departFade then
		fade(departFade, { BackgroundTransparency = 1 }, 0.6)
	end
end

function HubHudController.ShowToast(message: string)
	if not toastLabel then
		return
	end
	toastToken += 1
	local token = toastToken
	local label = toastLabel
	label.Text = `  {message}  `
	label.BackgroundTransparency = 0.22
	label.TextTransparency = 0
	task.delay(4.2, function()
		if token == toastToken then
			fade(label, { BackgroundTransparency = 1, TextTransparency = 1 }, 0.6)
		end
	end)
end

return HubHudController
