--!strict
-- Shared client UI tokens + helpers (Art Bible §6): dark Arctic Slate panels at ~78% opacity,
-- frosted-ice strokes, 12px corners, GothamBold/BuilderSans type, 48px+ touch targets.

local TweenService = game:GetService("TweenService")

local UiKit = {}

UiKit.Theme = table.freeze({
	PanelBg = Color3.fromRGB(14, 24, 42),
	PanelStroke = Color3.fromRGB(162, 200, 236),
	TextMain = Color3.fromRGB(242, 248, 255),
	TextMuted = Color3.fromRGB(178, 198, 224),
	Gold = Color3.fromRGB(255, 214, 102),
	Amber = Color3.fromRGB(255, 159, 67),
	ButtonWarm = Color3.fromRGB(122, 78, 40),
	ButtonIdle = Color3.fromRGB(32, 48, 76),
	Night = Color3.fromRGB(10, 16, 30),
})

function UiKit.StyleCard(frame: GuiObject, cornerRadius: number?)
	frame.BackgroundColor3 = UiKit.Theme.PanelBg
	frame.BackgroundTransparency = 0.22
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, cornerRadius or 12)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiKit.Theme.PanelStroke
	stroke.Thickness = 1.4
	stroke.Transparency = 0.55
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

function UiKit.TextSize(parent: GuiObject, minSize: number, maxSize: number)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = minSize
	constraint.MaxTextSize = maxSize
	constraint.Parent = parent
end

function UiKit.Label(props: {
	Name: string,
	Parent: Instance,
	Position: UDim2,
	Size: UDim2,
	Text: string?,
	Font: Enum.Font?,
	Color: Color3?,
	MinSize: number?,
	MaxSize: number?,
	AlignX: Enum.TextXAlignment?,
}): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = props.Name
	label.Position = props.Position
	label.Size = props.Size
	label.BackgroundTransparency = 1
	label.Font = props.Font or Enum.Font.GothamBold
	label.TextColor3 = props.Color or UiKit.Theme.TextMain
	label.TextScaled = true
	label.TextXAlignment = props.AlignX or Enum.TextXAlignment.Center
	label.Text = props.Text or ""
	UiKit.TextSize(label, props.MinSize or 11, props.MaxSize or 18)
	label.Parent = props.Parent
	return label
end

function UiKit.Button(props: {
	Name: string,
	Parent: Instance,
	Position: UDim2,
	Size: UDim2,
	Text: string,
	OnActivated: () -> (),
}): TextButton
	local button = Instance.new("TextButton")
	button.Name = props.Name
	button.Position = props.Position
	button.Size = props.Size
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = UiKit.Theme.TextMain
	button.TextScaled = true
	button.Text = props.Text
	button.AutoButtonColor = true
	button.Selectable = true
	UiKit.StyleCard(button, 10)
	button.BackgroundColor3 = UiKit.Theme.ButtonWarm
	UiKit.TextSize(button, 11, 16)
	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.Activated:Connect(function()
		UiKit.Pop(scale, 0.9)
		props.OnActivated()
	end)
	button.Parent = props.Parent
	return button
end

-- Spring-ish press/bump: squash (or swell) then settle back to 1 with a soft overshoot.
function UiKit.Pop(scale: UIScale, peak: number)
	scale.Scale = peak
	TweenService:Create(
		scale,
		TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

function UiKit.FormatBells(amount: number): string
	local s = tostring(math.floor(amount))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

function UiKit.FormatClock(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", math.floor(clamped / 60), clamped % 60)
end

return UiKit
