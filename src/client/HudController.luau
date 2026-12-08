--!strict
-- Code-first, mobile-safe Expedition HUD for 12 Nights At The North Pole.
-- Unified on UiKit: 4-edge frost vignette, subtle hit/warmth flash, Night/Hearth top card,
-- diegetic Hearth compass when deep in the fog, tweened Warmth/Sack/Bells cluster with pop
-- juice, touch-friendly Lantern toggle, and Victory/Defeat card with a Regroup button.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local UiKit = require(script.Parent.UiKit)

local Theme = UiKit.Theme

local ACCENTS = table.freeze({
	FireAmber = Color3.fromRGB(255, 159, 67),
	FireCritical = Color3.fromRGB(238, 66, 82),
	WarmthGold = Color3.fromRGB(255, 204, 102),
	WarmthIce = Color3.fromRGB(96, 202, 255),
	FrostEdge = Color3.fromRGB(150, 215, 255),
	NightCrimson = Color3.fromRGB(255, 42, 85),
	HitCrimson = Color3.fromRGB(220, 42, 74),
})

local COMPASS_ARROWS = { "▲", "↗", "▶", "↘", "▼", "↙", "◀", "↖" }
local BAR_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local HudController = {}

local screenGui: ScreenGui? = nil
local phaseLabel: TextLabel? = nil
local hearthFill: Frame? = nil
local hearthText: TextLabel? = nil
local warmthFill: Frame? = nil
local warmthText: TextLabel? = nil
local sackLabel: TextLabel? = nil
local sackScale: UIScale? = nil
local bellsLabel: TextLabel? = nil
local bellsScale: UIScale? = nil
local lanternButton: TextButton? = nil
local toastLabel: TextLabel? = nil
local hitFlash: Frame? = nil
local compassBadge: Frame? = nil
local compassLabel: TextLabel? = nil
local alertBadge: Frame? = nil
local alertLabel: TextLabel? = nil
local endBanner: Frame? = nil
local endTitle: TextLabel? = nil
local endSubtitle: TextLabel? = nil
local frostEdges: { Frame } = {}

local toastToken = 0
local lastCarryFuel: number? = nil
local lastBells: number? = nil
local showCompass = false
local hearthCritical = false
local currentZoneName = "OUTPOST CABIN"
local compassConn: RBXScriptConnection? = nil

local function createBar(
	parent: Instance,
	fillColor: Color3,
	position: UDim2,
	size: UDim2
): (Frame, TextLabel)
	local track = Instance.new("Frame")
	track.Position = position
	track.Size = size
	track.BackgroundColor3 = Color3.fromRGB(24, 38, 62)
	track.BorderSizePixel = 0

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 8)
	trackCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 8)
	fillCorner.Parent = fill
	fill.Parent = track

	local label = Instance.new("TextLabel")
	label.Name = "ValueLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Theme.TextMain
	label.TextScaled = true
	label.Text = ""
	label.ZIndex = 2
	UiKit.TextSize(label, 11, 18)

	local labelStroke = Instance.new("UIStroke")
	labelStroke.Color = Color3.fromRGB(8, 14, 24)
	labelStroke.Thickness = 1.4
	labelStroke.Parent = label
	label.Parent = track

	track.Parent = parent
	return fill, label
end

local function updateCompass()
	if not compassBadge or not compassLabel then
		return
	end
	if not showCompass or not screenGui or not screenGui.Enabled then
		compassBadge.Visible = false
		return
	end

	local character = Players.LocalPlayer.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local camera = workspace.CurrentCamera
	if not hrp or not hrp:IsA("BasePart") or not camera then
		compassBadge.Visible = false
		return
	end

	local toHearth = Vector3.new(
		Config.HearthPosition.X - hrp.Position.X,
		0,
		Config.HearthPosition.Z - hrp.Position.Z
	)
	local dist = toHearth.Magnitude
	if dist <= Config.SafeZoneRadius then
		compassBadge.Visible = false
		return
	end

	local dir = toHearth / dist
	local camLook = camera.CFrame.LookVector
	local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
	if flatLook.Magnitude < 0.001 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end
	local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)

	-- Clockwise angle from camera forward (0 = straight ahead, +pi/2 = right, pi = behind)
	local angle = math.atan2(dir:Dot(flatRight), dir:Dot(flatLook))
	local octant = (math.floor((angle / (math.pi * 2)) * 8 + 0.5) % 8) + 1
	local arrow = COMPASS_ARROWS[octant]
	local meters = math.max(1, math.floor(dist * 0.28 + 0.5))

	compassBadge.Visible = true
	compassLabel.Text = `{arrow}  HEARTH {meters}m  •  {currentZoneName}`
	compassLabel.TextColor3 = if hearthCritical then ACCENTS.FireCritical else Theme.Gold
end

local function flashScreen(color: Color3, peakTransparency: number, duration: number)
	if not hitFlash then
		return
	end
	hitFlash.BackgroundColor3 = color
	hitFlash.BackgroundTransparency = peakTransparency
	TweenService:Create(
		hitFlash,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

function HudController.Init(onLanternPressed: () -> (), onRestartPressed: (() -> ())?)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	if compassConn then
		compassConn:Disconnect()
		compassConn = nil
	end

	local existing = playerGui:FindFirstChild("NorthPoleHud")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "NorthPoleHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- 1. Subtle 4-edge frost vignette (pure frames + UIGradient, zero external image IDs required)
	local edgeSpecs = {
		{ Pos = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 0.14), Rot = 90 },
		{ Pos = UDim2.fromScale(0, 0.86), Size = UDim2.fromScale(1, 0.14), Rot = -90 },
		{ Pos = UDim2.fromScale(0, 0), Size = UDim2.fromScale(0.11, 1), Rot = 0 },
		{ Pos = UDim2.fromScale(0.89, 0), Size = UDim2.fromScale(0.11, 1), Rot = 180 },
	}
	table.clear(frostEdges)
	for i, spec in edgeSpecs do
		local edge = Instance.new("Frame")
		edge.Name = `FrostEdge_{i}`
		edge.Position = spec.Pos
		edge.Size = spec.Size
		edge.BackgroundColor3 = ACCENTS.FrostEdge
		edge.BackgroundTransparency = 1
		edge.BorderSizePixel = 0
		edge.ZIndex = 0

		local grad = Instance.new("UIGradient")
		grad.Rotation = spec.Rot
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		grad.Parent = edge
		edge.Parent = gui
		table.insert(frostEdges, edge)
	end

	-- 1b. Full-screen brief hit / warmth pulse (non-blocking)
	local flash = Instance.new("Frame")
	flash.Name = "HitFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = ACCENTS.HitCrimson
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 1
	flash.Parent = gui
	hitFlash = flash

	-- 2. Top-Center Phase & Hearth Card (clear of Roblox topbar)
	local topCard = Instance.new("Frame")
	topCard.Name = "TopCard"
	topCard.AnchorPoint = Vector2.new(0.5, 0)
	topCard.Position = UDim2.new(0.5, 0, 0, 14)
	topCard.Size = UDim2.fromScale(0.36, 0.11)
	UiKit.StyleCard(topCard, 12)

	local topSize = Instance.new("UISizeConstraint")
	topSize.MinSize = Vector2.new(250, 74)
	topSize.MaxSize = Vector2.new(440, 96)
	topSize.Parent = topCard

	local phaseLbl = UiKit.Label({
		Name = "PhaseLabel",
		Parent = topCard,
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 26),
		Text = "NIGHT 1 / 12  •  TWILIGHT 01:15",
		MinSize = 12,
		MaxSize = 20,
	})
	phaseLabel = phaseLbl

	local hFill, hText =
		createBar(topCard, ACCENTS.FireAmber, UDim2.fromOffset(12, 38), UDim2.new(1, -24, 0, 26))
	hearthFill = hFill
	hearthText = hText
	hText.Text = "HEARTH FIRE 85%"
	topCard.Parent = gui

	-- 2b. Compact Diegetic Hearth Compass + Zone Name tucked below TopCard (only shown outside Safe Zone)
	local compass = Instance.new("Frame")
	compass.Name = "HearthCompass"
	compass.AnchorPoint = Vector2.new(0.5, 0)
	compass.Position = UDim2.new(0.5, 0, 0, 114)
	compass.Size = UDim2.fromOffset(264, 28)
	compass.Visible = false
	UiKit.StyleCard(compass, 9)
	compass.BackgroundTransparency = 0.28
	local compassLbl = UiKit.Label({
		Name = "Direction",
		Parent = compass,
		Position = UDim2.fromOffset(8, 2),
		Size = UDim2.new(1, -16, 1, -4),
		Text = "▲  HEARTH",
		Color = Theme.Gold,
		MinSize = 10,
		MaxSize = 14,
	})
	compass.Parent = gui
	compassBadge = compass
	compassLabel = compassLbl

	-- 2c. Contextual Threat / Co-op / Sky-Beacon Alert Pill (only visible when urgent)
	local alert = Instance.new("Frame")
	alert.Name = "ThreatAlert"
	alert.AnchorPoint = Vector2.new(0.5, 0)
	alert.Position = UDim2.new(0.5, 0, 0, 146)
	alert.Size = UDim2.fromOffset(310, 26)
	alert.Visible = false
	UiKit.StyleCard(alert, 9)
	alert.BackgroundTransparency = 0.2
	local alertLbl = UiKit.Label({
		Name = "AlertText",
		Parent = alert,
		Position = UDim2.fromOffset(10, 2),
		Size = UDim2.new(1, -20, 1, -4),
		Text = "",
		Color = ACCENTS.NightCrimson,
		MinSize = 10,
		MaxSize = 14,
	})
	alert.Parent = gui
	alertBadge = alert
	alertLabel = alertLbl

	-- 3. Toast Banner below Alert Pill
	local toast = UiKit.Label({
		Name = "ToastBanner",
		Parent = gui,
		Position = UDim2.new(0.5, 0, 0, 178),
		Size = UDim2.new(0.62, 0, 0, 34),
		Font = Enum.Font.GothamMedium,
		Color = Theme.Gold,
		MinSize = 12,
		MaxSize = 19,
	})
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.BackgroundColor3 = Theme.PanelBg
	toast.BackgroundTransparency = 1
	toast.TextTransparency = 1

	local toastCorner = Instance.new("UICorner")
	toastCorner.CornerRadius = UDim.new(0, 10)
	toastCorner.Parent = toast
	toastLabel = toast

	-- 4. Bottom-Left Survival Cluster (Warmth, Fuel Sack, Bells)
	local bottomLeft = Instance.new("Frame")
	bottomLeft.Name = "SurvivalCard"
	bottomLeft.AnchorPoint = Vector2.new(0, 1)
	bottomLeft.Position = UDim2.new(0, 16, 1, -18)
	bottomLeft.Size = UDim2.fromScale(0.28, 0.14)
	UiKit.StyleCard(bottomLeft, 12)

	local blSize = Instance.new("UISizeConstraint")
	blSize.MinSize = Vector2.new(210, 96)
	blSize.MaxSize = Vector2.new(330, 122)
	blSize.Parent = bottomLeft

	local wFill, wText = createBar(
		bottomLeft,
		ACCENTS.WarmthGold,
		UDim2.fromOffset(12, 12),
		UDim2.new(1, -24, 0, 28)
	)
	warmthFill = wFill
	warmthText = wText
	wText.Text = "WARMTH 100%"

	local sack = UiKit.Label({
		Name = "SackLabel",
		Parent = bottomLeft,
		Position = UDim2.fromOffset(12, 48),
		Size = UDim2.new(0.54, -12, 0, 34),
		Text = "FUEL: 0 / 5",
		MinSize = 12,
		MaxSize = 18,
		AlignX = Enum.TextXAlignment.Left,
	})
	local sScale = Instance.new("UIScale")
	sScale.Parent = sack
	sackScale = sScale
	sackLabel = sack

	local bells = UiKit.Label({
		Name = "BellsLabel",
		Parent = bottomLeft,
		Position = UDim2.new(0.54, 4, 0, 48),
		Size = UDim2.new(0.46, -16, 0, 34),
		Text = "BELLS: 0",
		Color = Theme.Gold,
		MinSize = 12,
		MaxSize = 18,
		AlignX = Enum.TextXAlignment.Right,
	})
	local bScale = Instance.new("UIScale")
	bScale.Parent = bells
	bellsScale = bScale
	bellsLabel = bells

	bottomLeft.Parent = gui

	-- 5. Bottom-Right Touch-Friendly Lantern Button (54px tall, UiKit press pop)
	local lBtn = UiKit.Button({
		Name = "LanternButton",
		Parent = gui,
		Position = UDim2.new(1, -18, 1, -20),
		Size = UDim2.fromOffset(140, 54),
		Text = "LANTERN: ON [F]",
		OnActivated = onLanternPressed,
	})
	lBtn.AnchorPoint = Vector2.new(1, 1)
	lBtn.BackgroundColor3 = Theme.PanelBg
	lanternButton = lBtn

	-- 6. End-of-Run Banner (Victory / Defeat) with diegetic Regroup action
	local banner = Instance.new("Frame")
	banner.Name = "EndBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.46)
	banner.Size = UDim2.fromScale(0.48, 0.28)
	banner.Visible = false
	UiKit.StyleCard(banner, 16)
	banner.BackgroundTransparency = 0.12

	local bannerSize = Instance.new("UISizeConstraint")
	bannerSize.MinSize = Vector2.new(300, 174)
	bannerSize.MaxSize = Vector2.new(540, 224)
	bannerSize.Parent = banner

	endTitle = UiKit.Label({
		Name = "EndTitle",
		Parent = banner,
		Position = UDim2.fromOffset(16, 14),
		Size = UDim2.new(1, -32, 0.34, 0),
		Font = Enum.Font.GothamBlack,
		Color = Theme.Gold,
		MinSize = 18,
		MaxSize = 34,
	})
	endSubtitle = UiKit.Label({
		Name = "EndSubtitle",
		Parent = banner,
		Position = UDim2.new(0, 16, 0.4, 0),
		Size = UDim2.new(1, -32, 0.22, 0),
		Font = Enum.Font.GothamMedium,
		MinSize = 12,
		MaxSize = 19,
	})
	local regroupBtn = UiKit.Button({
		Name = "RegroupButton",
		Parent = banner,
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(220, 48),
		Text = "RETURN TO HEARTHSIDE",
		OnActivated = function()
			if onRestartPressed then
				onRestartPressed()
			end
		end,
	})
	regroupBtn.AnchorPoint = Vector2.new(0.5, 1)

	banner.Parent = gui
	endBanner = banner

	gui.Parent = playerGui
	screenGui = gui

	compassConn = RunService.RenderStepped:Connect(updateCompass)
end

function HudController.SetVisible(visible: boolean)
	if screenGui then
		screenGui.Enabled = visible
	end
	if not visible then
		showCompass = false
		if compassBadge then
			compassBadge.Visible = false
		end
		if alertBadge then
			alertBadge.Visible = false
		end
	end
end

function HudController.HandleVfxCue(cue: Types.VfxCueKind)
	if cue == "PlayerDowned" or cue == "Defeat" then
		flashScreen(ACCENTS.HitCrimson, 0.58, 0.48)
	elseif cue == "HearthFed" or cue == "StalkerRepel" or cue == "PlayerRevived" then
		flashScreen(ACCENTS.FireAmber, 0.82, 0.44)
	elseif cue == "WispBanished" then
		flashScreen(ACCENTS.WarmthIce, 0.82, 0.36)
	elseif cue == "Victory" then
		flashScreen(Theme.Gold, 0.72, 0.9)
	end
end

function HudController.ShowToast(message: string)
	if not toastLabel then
		return
	end
	toastToken += 1
	local myToken = toastToken
	local label = toastLabel

	label.Text = `  {message}  `
	label.BackgroundTransparency = 0.22
	label.TextTransparency = 0

	task.delay(4.2, function()
		if myToken ~= toastToken then
			return
		end
		TweenService:Create(
			label,
			TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1, TextTransparency = 1 }
		):Play()
	end)
end

function HudController.ApplySync(payload: Types.SyncPayload)
	local worldState = payload.World
	local playerState = payload.Player

	if phaseLabel then
		if worldState.Phase == "Lobby" then
			-- Hearthside muster: point at the diegetic Departure Bell, never a big READY button
			if worldState.DepartureCountdownActive then
				phaseLabel.Text =
					`SETTING OUT {UiKit.FormatClock(worldState.PhaseTimeLeft)}  •  {worldState.ReadyCount}/{worldState.ScoutCount} READY`
				phaseLabel.TextColor3 = Theme.Gold
			else
				phaseLabel.Text = if playerState.IsReady
					then `HEARTHSIDE  •  {worldState.ReadyCount}/{worldState.ScoutCount} RUNG IN`
					else "HEARTHSIDE  •  RING THE DEPARTURE BELL"
				phaseLabel.TextColor3 = Theme.TextMain
			end
		else
			local phaseName = if worldState.Phase == "Night"
				then "BLIZZARD"
				elseif worldState.Phase == "Day" then "TWILIGHT"
				elseif worldState.Phase == "Victory" then "SANTA RESCUED"
				else "FROZEN OUT"
			phaseLabel.Text =
				`NIGHT {worldState.NightNumber} / {worldState.MaxNights}  •  {phaseName} {UiKit.FormatClock(
					worldState.PhaseTimeLeft
				)}`
			phaseLabel.TextColor3 = if worldState.Phase == "Night"
				then ACCENTS.NightCrimson
				else Theme.TextMain
		end
	end

	local fireRatio =
		math.clamp(worldState.HearthFire / math.max(1, worldState.MaxHearthFire), 0, 1)
	hearthCritical = fireRatio < 0.25
	currentZoneName = playerState.ZoneName
	showCompass = (worldState.Phase == "Day" or worldState.Phase == "Night")
		and not playerState.InSafeZone

	if alertBadge and alertLabel then
		local stalkerDist = worldState.StalkerDistance
		local stalkerNear = worldState.StalkerActive
			and stalkerDist ~= nil
			and stalkerDist < 34
			and not playerState.InSafeZone
		if worldState.Phase == "Day" or worldState.Phase == "Night" then
			if playerState.IsDowned then
				alertBadge.Visible = true
				alertLabel.Text = "FROZEN — CRAWL TO HEARTH OR WAIT FOR A FRIEND"
				alertLabel.TextColor3 = ACCENTS.WarmthIce
			elseif stalkerNear then
				alertBadge.Visible = true
				alertLabel.Text = "NUTCRACKER STALKING NEARBY — GET TO FIRELIGHT!"
				alertLabel.TextColor3 = ACCENTS.NightCrimson
			elseif worldState.WispsDraining > 0 then
				alertBadge.Visible = true
				alertLabel.Text =
					`FROST WISP DRAINING HEARTH ({worldState.WispsDraining}) — BANISH IT!`
				alertLabel.TextColor3 = ACCENTS.WarmthIce
			elseif worldState.DownedCount > 0 then
				alertBadge.Visible = true
				alertLabel.Text =
					`{worldState.DownedCount} SCOUT FROZEN IN THE SNOW — WARM THEM UP!`
				alertLabel.TextColor3 = Theme.Gold
			elseif
				worldState.Phase == "Night" and worldState.NightNumber >= worldState.MaxNights
			then
				local pct = math.floor(worldState.BeaconCharge * 100 + 0.5)
				alertBadge.Visible = true
				if worldState.HearthFire < Config.BeaconMinHearthFire then
					alertLabel.Text = `KEEP HEARTH ABOVE 50% — SKY-BEACON {pct}%`
					alertLabel.TextColor3 = ACCENTS.FireCritical
				else
					alertLabel.Text = `SKY-BEACON IGNITING — {pct}% CHARGED`
					alertLabel.TextColor3 = Theme.Gold
				end
			else
				alertBadge.Visible = false
			end
		else
			alertBadge.Visible = false
		end
	end

	if hearthFill and hearthText then
		TweenService:Create(hearthFill, BAR_TWEEN, { Size = UDim2.fromScale(fireRatio, 1) }):Play()
		hearthFill.BackgroundColor3 = if hearthCritical
			then ACCENTS.FireCritical
			else ACCENTS.FireAmber
		hearthText.Text = `HEARTH FIRE {worldState.HearthFire}%`
	end

	local warmthRatio = math.clamp(playerState.Warmth / math.max(1, playerState.MaxWarmth), 0, 1)
	if warmthFill and warmthText then
		TweenService:Create(warmthFill, BAR_TWEEN, { Size = UDim2.fromScale(warmthRatio, 1) })
			:Play()
		warmthFill.BackgroundColor3 = if playerState.InSafeZone
			then ACCENTS.WarmthGold
			else ACCENTS.WarmthIce
		local status = if playerState.IsDowned
			then "FROZEN"
			elseif playerState.InSafeZone then "WARMING"
			else "CHILLING"
		warmthText.Text = `WARMTH {playerState.Warmth}% ({status})`
	end

	-- Update frost vignette opacity as Warmth drops below 55%
	local frostIntensity = math.clamp((0.55 - warmthRatio) / 0.55, 0, 1)
	local targetTransparency = 1 - frostIntensity * 0.72
	for _, edge in frostEdges do
		edge.BackgroundTransparency = targetTransparency
	end

	if sackLabel then
		sackLabel.Text = `FUEL: {playerState.CarryFuel} / {playerState.MaxCarryFuel}`
		if sackScale and lastCarryFuel ~= nil and playerState.CarryFuel ~= lastCarryFuel then
			UiKit.Pop(sackScale, 1.15)
		end
		lastCarryFuel = playerState.CarryFuel
	end
	if bellsLabel then
		bellsLabel.Text = `BELLS: {UiKit.FormatBells(playerState.Bells)}`
		if bellsScale and lastBells ~= nil and playerState.Bells > lastBells then
			UiKit.Pop(bellsScale, 1.16)
		end
		lastBells = playerState.Bells
	end
	if lanternButton then
		lanternButton.Text = if playerState.LanternOn then "LANTERN: ON [F]" else "LANTERN: OFF [F]"
		lanternButton.TextColor3 = if playerState.LanternOn then Theme.Gold else Theme.TextMuted
	end

	if endBanner and endTitle and endSubtitle then
		local isEnded = worldState.Phase == "Victory" or worldState.Phase == "Defeat"
		endBanner.Visible = isEnded
		if isEnded then
			if worldState.Phase == "Victory" then
				endTitle.Text = "SANTA RESCUED!"
				endTitle.TextColor3 = Theme.Gold
				endSubtitle.Text =
					`You survived all 12 Nights! Back to the Hearthside in {worldState.PhaseTimeLeft}s...`
			else
				endTitle.Text = "THE OUTPOST FROZE"
				endTitle.TextColor3 = ACCENTS.FireCritical
				endSubtitle.Text =
					`Reached Night {worldState.NightNumber} / {worldState.MaxNights}. Regrouping at the Hearthside in {worldState.PhaseTimeLeft}s...`
			end
		end
	end
end

return HudController
