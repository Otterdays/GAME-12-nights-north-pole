--!strict
-- Hearthside muster (Lobby) between expeditions. Scouts warm up at the Outpost Hearth and ring
-- the Departure Bell to say they're ready; once the bell's fuse burns down the run begins.
-- Owns ready state, the departure countdown, the Departure Bell juice, the Night Tally board,
-- the hearthside bench seats, and the Return Sled. All intents arrive via server-owned prompts.
-- Only enrolled expedition scouts count (a Studio hub server also hosts Workshop Square players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local LobbyMath = require(Shared:WaitForChild("LobbyMath"))

local WorldBuilder = require(script.Parent.WorldBuilder)

export type LobbyCallbacks = {
	GetScouts: () -> { Player },
	CanRingIn: (player: Player) -> boolean,
	OnReturnRequested: (player: Player) -> (),
	OnReadyChanged: (
		player: Player,
		isReady: boolean,
		readyCount: number,
		scoutCount: number
	) -> (),
	OnCountdownStarted: (seconds: number, allReady: boolean) -> (),
	OnCountdownCancelled: () -> (),
	OnDepart: () -> (),
}

local NOTCH_UNLIT = Color3.fromRGB(40, 28, 22)
local NOTCH_LIT = Color3.fromRGB(255, 209, 102)
local SWING_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1, true)

local LobbyService = {}

local refs: WorldBuilder.HearthsideRefs? = nil
local callbacks: LobbyCallbacks? = nil
local isOpen = false
local readyPlayers: { [Player]: boolean } = {}
local lastRingTime: { [Player]: number } = {}
local countdown: number? = nil
local countdownTarget: number? = nil
local expectedScouts = 0 -- party size still loading in from Workshop Square
local swingTween: Tween? = nil
local connections: { RBXScriptConnection } = {}

local lastTallyLit = -1
local lastRecordText = ""
local lastStatusText = ""

local function countMuster(): (number, number)
	local ready, scouts = 0, 0
	if not callbacks then
		return 0, 0
	end
	for _, player in callbacks.GetScouts() do
		scouts += 1
		if readyPlayers[player] then
			ready += 1
		end
	end
	-- Scouts still loading in count as "not ready yet" so the sled party isn't left behind
	return ready, math.max(scouts, expectedScouts)
end

local function unseat(humanoid: Humanoid)
	local seat = humanoid.SeatPart
	if seat then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
	humanoid.Sit = false
end

local function unseatEveryone()
	if not refs then
		return
	end
	for _, seat in refs.Seats do
		local occupant = seat.Occupant
		if occupant then
			unseat(occupant)
		end
	end
end

local function ringBell()
	if not refs then
		return
	end
	refs.BellSparks:Emit(18)
	if swingTween then
		swingTween:Cancel()
	end
	refs.BellPivot.CFrame = refs.BellRestCFrame
	local tween = TweenService:Create(
		refs.BellPivot,
		SWING_INFO,
		{ CFrame = refs.BellRestCFrame * CFrame.Angles(0, 0, math.rad(24)) }
	)
	swingTween = tween
	tween.Completed:Once(function()
		if swingTween == tween and refs then
			refs.BellPivot.CFrame = refs.BellRestCFrame
			swingTween = nil
		end
	end)
	tween:Play()
end

local function updateBellGlow(readyCount: number, scoutCount: number)
	if not refs then
		return
	end
	-- The bell warms brighter as more scouts ring in: a readable "how close are we" cue.
	local ratio = if scoutCount > 0 then readyCount / scoutCount else 0
	refs.BellLight.Brightness = 0.9 + ratio * 2.2
	refs.BellLight.Range = 10 + ratio * 8
end

-- Shared validation for Hearthside prompts: open, eligible, rate-limited, and in range.
local function validatePrompt(player: Player, prompt: ProximityPrompt): boolean
	if not isOpen or not callbacks or not callbacks.CanRingIn(player) then
		return false
	end
	local now = os.clock()
	if now - (lastRingTime[player] or 0) < Config.LobbyReadyCooldown then
		return false
	end
	lastRingTime[player] = now

	-- Authoritative distance check (+4 stud latency tolerance)
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local promptPart = prompt.Parent
	if not hrp or not hrp:IsA("BasePart") or not promptPart or not promptPart:IsA("BasePart") then
		return false
	end
	return (hrp.Position - promptPart.Position).Magnitude <= Config.MaxInteractDistance + 4
end

local function handleRing(player: Player)
	if not refs or not callbacks or not validatePrompt(player, refs.BellPrompt) then
		return
	end

	local nowReady = not readyPlayers[player]
	if nowReady then
		readyPlayers[player] = true
		ringBell()
	else
		readyPlayers[player] = nil
	end

	local readyCount, scoutCount = countMuster()
	updateBellGlow(readyCount, scoutCount)
	callbacks.OnReadyChanged(player, nowReady, readyCount, scoutCount)
end

function LobbyService.Start(hearthside: WorldBuilder.HearthsideRefs, lobbyCallbacks: LobbyCallbacks)
	LobbyService.Cleanup()
	refs = hearthside
	callbacks = lobbyCallbacks
	hearthside.BellPrompt.Enabled = false
	hearthside.ReturnPrompt.Enabled = false
	table.insert(connections, hearthside.BellPrompt.Triggered:Connect(handleRing))
	table.insert(
		connections,
		hearthside.ReturnPrompt.Triggered:Connect(function(player: Player)
			if callbacks and validatePrompt(player, hearthside.ReturnPrompt) then
				readyPlayers[player] = nil
				callbacks.OnReturnRequested(player)
			end
		end)
	)
end

function LobbyService.Open()
	isOpen = true
	table.clear(readyPlayers)
	countdown = nil
	countdownTarget = nil
	expectedScouts = 0
	if refs then
		refs.BellPrompt.Enabled = true
		refs.ReturnPrompt.Enabled = true
		for _, seat in refs.Seats do
			seat.Disabled = false
		end
	end
	updateBellGlow(0, 1)
end

function LobbyService.Close()
	isOpen = false
	table.clear(readyPlayers)
	countdown = nil
	countdownTarget = nil
	expectedScouts = 0
	unseatEveryone()
	if refs then
		refs.BellPrompt.Enabled = false
		refs.ReturnPrompt.Enabled = false
		for _, seat in refs.Seats do
			seat.Disabled = true
		end
	end
	updateBellGlow(0, 1)
end

function LobbyService.IsOpen(): boolean
	return isOpen
end

function LobbyService.IsReady(player: Player): boolean
	return readyPlayers[player] == true
end

function LobbyService.GetMuster(): (number, number)
	if not isOpen then
		return 0, 0
	end
	return countMuster()
end

-- Seconds left on the departure fuse, or nil if no countdown is running.
function LobbyService.GetCountdown(): number?
	return countdown
end

-- Arriving sled parties are already committed: mark them rung in without the bell juice.
function LobbyService.SetReady(player: Player)
	if isOpen then
		readyPlayers[player] = true
		local readyCount, scoutCount = countMuster()
		updateBellGlow(readyCount, scoutCount)
	end
end

-- How many scouts the departing sled carried (they may still be loading in).
function LobbyService.SetExpectedScouts(count: number)
	expectedScouts = math.clamp(math.floor(count), 0, Config.MaxPartySize)
end

function LobbyService.ClearPlayer(player: Player)
	readyPlayers[player] = nil
	lastRingTime[player] = nil
end

-- Detach a seated character so it can be teleported cleanly.
LobbyService.Unseat = unseat

function LobbyService.Step(dt: number)
	if not isOpen or not callbacks then
		return
	end

	local readyCount, scoutCount = countMuster()
	local target = LobbyMath.ComputeDepartureTarget(
		readyCount,
		scoutCount,
		Config.LobbyAllReadyCountdown,
		Config.LobbySomeReadyCountdown
	)

	local wasCounting = countdown ~= nil
	local previousTarget = countdownTarget
	countdown = LobbyMath.StepCountdown(countdown, target, dt)
	countdownTarget = target

	if countdown == nil then
		if wasCounting then
			callbacks.OnCountdownCancelled()
		end
		return
	end

	-- Announce a fresh fuse, or a shortened one once every scout has rung in
	if
		target and (not wasCounting or (previousTarget ~= target and countdown >= target - 0.01))
	then
		callbacks.OnCountdownStarted(target, readyCount >= scoutCount)
	end

	if countdown <= 0 then
		callbacks.OnDepart()
	end
end

-- Update the diegetic Night Tally board (only touches instances when something changed).
function LobbyService.SetTally(nightsLit: number, recordText: string, statusText: string)
	if not refs then
		return
	end
	if nightsLit ~= lastTallyLit then
		lastTallyLit = nightsLit
		for i, notch in refs.TallyNotches do
			notch.BackgroundColor3 = if i <= nightsLit then NOTCH_LIT else NOTCH_UNLIT
		end
	end
	if recordText ~= lastRecordText then
		lastRecordText = recordText
		refs.TallyRecord.Text = recordText
	end
	if statusText ~= lastStatusText then
		lastStatusText = statusText
		refs.TallyStatus.Text = statusText
	end
end

function LobbyService.Cleanup()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	table.clear(readyPlayers)
	table.clear(lastRingTime)
	if swingTween then
		swingTween:Cancel()
		swingTween = nil
	end
	isOpen = false
	countdown = nil
	countdownTarget = nil
end

return LobbyService
