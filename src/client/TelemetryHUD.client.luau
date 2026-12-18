--!strict

--[[
	AI generated because I am NOT a UI designer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WardenAnticheat = ReplicatedStorage:WaitForChild("WardenAnticheat")
local Config = require(WardenAnticheat:WaitForChild("Config"))
local WardenRemotes = ReplicatedStorage:WaitForChild("WardenRemotes")
local TelemetryStream = WardenRemotes:WaitForChild("TelemetryStream") :: RemoteEvent
local SandboxCommand = WardenRemotes:WaitForChild("SandboxCommand") :: RemoteEvent

if not Config.Enabled or not Config.BroadcastTelemetryHUD then
	return
end

-- ==========================================
-- 1. BUILD SCREEN GUI & PANELS
-- ==========================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "WardenTelemetryHUD"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui
screenGui.IgnoreGuiInset = true

-- Top Safety Score & Stage Tracker Strip (Above MainPanel)
local topTracker = Instance.new("Frame")
topTracker.Name = "SafetyStageTracker"
topTracker.Size = UDim2.fromOffset(400, 48)
topTracker.Position = UDim2.new(1, -420, 0, 20)
topTracker.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
topTracker.BackgroundTransparency = 0.12
topTracker.BorderSizePixel = 0
topTracker.Parent = screenGui

local topTrackerCorner = Instance.new("UICorner")
topTrackerCorner.CornerRadius = UDim.new(0, 8)
topTrackerCorner.Parent = topTracker

local safetyHeaderLabel = Instance.new("TextLabel")
safetyHeaderLabel.Size = UDim2.new(0.55, -10, 0, 22)
safetyHeaderLabel.Position = UDim2.fromOffset(10, 4)
safetyHeaderLabel.BackgroundTransparency = 1
safetyHeaderLabel.Font = Enum.Font.Code
safetyHeaderLabel.TextSize = 13
safetyHeaderLabel.TextXAlignment = Enum.TextXAlignment.Left
safetyHeaderLabel.TextColor3 = Color3.fromRGB(120, 225, 160)
safetyHeaderLabel.Text = "SAFETY SCORE: -- / 100"
safetyHeaderLabel.Parent = topTracker

local stageBadgeLabel = Instance.new("TextLabel")
stageBadgeLabel.Size = UDim2.new(0.45, -10, 0, 22)
stageBadgeLabel.Position = UDim2.new(0.55, 0, 0, 4)
stageBadgeLabel.BackgroundTransparency = 1
stageBadgeLabel.Font = Enum.Font.Code
stageBadgeLabel.TextSize = 13
stageBadgeLabel.TextXAlignment = Enum.TextXAlignment.Right
stageBadgeLabel.TextColor3 = Color3.fromRGB(130, 195, 255)
stageBadgeLabel.Text = "STAGE: 1 (SCOUT)"
stageBadgeLabel.Parent = topTracker

-- Visual Safety Score Progress Bar
local safetyBarBg = Instance.new("Frame")
safetyBarBg.Size = UDim2.new(1, -20, 0, 10)
safetyBarBg.Position = UDim2.fromOffset(10, 30)
safetyBarBg.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
safetyBarBg.BorderSizePixel = 0
safetyBarBg.Parent = topTracker

local safetyBgCorner = Instance.new("UICorner")
safetyBgCorner.CornerRadius = UDim.new(0, 4)
safetyBgCorner.Parent = safetyBarBg

local safetyBarFill = Instance.new("Frame")
safetyBarFill.Size = UDim2.fromScale(0.15, 1)
safetyBarFill.BackgroundColor3 = Color3.fromRGB(65, 210, 115)
safetyBarFill.BorderSizePixel = 0
safetyBarFill.Parent = safetyBarBg

local safetyFillCorner = Instance.new("UICorner")
safetyFillCorner.CornerRadius = UDim.new(0, 4)
safetyFillCorner.Parent = safetyBarFill


-- Right Telemetry Panel
local mainPanel = Instance.new("Frame")
mainPanel.Name = "MainPanel"
mainPanel.Size = UDim2.fromOffset(400, 230)
mainPanel.Position = UDim2.new(1, -420, 0, 80)
mainPanel.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
mainPanel.BackgroundTransparency = 0.12
mainPanel.BorderSizePixel = 0
mainPanel.Parent = screenGui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = mainPanel

local headerLabel = Instance.new("TextLabel")
headerLabel.Size = UDim2.new(1, -20, 0, 26)
headerLabel.Position = UDim2.fromOffset(10, 6)
headerLabel.BackgroundTransparency = 1
headerLabel.Font = Enum.Font.Code
headerLabel.TextSize = 14
headerLabel.TextXAlignment = Enum.TextXAlignment.Left
headerLabel.TextColor3 = Color3.fromRGB(235, 240, 250)
headerLabel.Text = if Config.TrainingMode
	then "WARDEN DOJO // LIVE TRAINING LOSS"
	else "ADAPTIVE NEURAL WARDEN // LIVE TELEMETRY"
headerLabel.Parent = mainPanel

local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.new(1, -20, 0, 22)
statsLabel.Position = UDim2.fromOffset(10, 32)
statsLabel.BackgroundTransparency = 1
statsLabel.Font = Enum.Font.Code
statsLabel.TextSize = 12
statsLabel.TextXAlignment = Enum.TextXAlignment.Left
statsLabel.TextColor3 = Color3.fromRGB(155, 170, 195)
statsLabel.Text = "Waiting for telemetry stream..."
statsLabel.Parent = mainPanel

-- 60-Bar Graph Container
local graphFrame = Instance.new("Frame")
graphFrame.Name = "GraphContainer"
graphFrame.Size = UDim2.new(1, -20, 0, 120)
graphFrame.Position = UDim2.fromOffset(10, 60)
graphFrame.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
graphFrame.BorderSizePixel = 0
graphFrame.ClipsDescendants = true
graphFrame.Parent = mainPanel

local listLayout = Instance.new("UIListLayout")
listLayout.FillDirection = Enum.FillDirection.Horizontal
listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
listLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 1)
listLayout.Parent = graphFrame

-- Bottom Verdict Banner
local verdictLabel = Instance.new("TextLabel")
verdictLabel.Size = UDim2.new(1, -20, 0, 32)
verdictLabel.Position = UDim2.fromOffset(10, 188)
verdictLabel.BackgroundColor3 = Color3.fromRGB(26, 29, 38)
verdictLabel.BorderSizePixel = 0
verdictLabel.Font = Enum.Font.Code
verdictLabel.TextSize = 12
verdictLabel.TextColor3 = Color3.fromRGB(130, 220, 150)
verdictLabel.Text = "STATUS: MONITORING NORMAL"
verdictLabel.Parent = mainPanel

local verdictCorner = Instance.new("UICorner")
verdictCorner.CornerRadius = UDim.new(0, 6)
verdictCorner.Parent = verdictLabel

-- Pre-allocate 60 pooled bars
local BAR_COUNT = 60
local bars: { Frame } = table.create(BAR_COUNT)
for i = 1, BAR_COUNT do
	local bar = Instance.new("Frame")
	bar.Name = "Bar_" .. i
	bar.Size = UDim2.new(1 / BAR_COUNT, -1, 0.05, 0)
	bar.BackgroundColor3 = Color3.fromRGB(65, 210, 115)
	bar.BorderColor3 = Color3.fromRGB(255, 255, 255)
	bar.BorderSizePixel = 0
	bar.LayoutOrder = i
	bar.Parent = graphFrame
	bars[i] = bar
end

-- ==========================================
-- 1B. SCROLLING VERDICT & FLAG LOG PANEL
-- ==========================================
local logPanel = Instance.new("Frame")
logPanel.Name = "VerdictLogPanel"
logPanel.Size = UDim2.fromOffset(400, 175)
logPanel.Position = UDim2.new(1, -420, 0, 320)
logPanel.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
logPanel.BackgroundTransparency = 0.12
logPanel.BorderSizePixel = 0
logPanel.Parent = screenGui

local logCorner = Instance.new("UICorner")
logCorner.CornerRadius = UDim.new(0, 8)
logCorner.Parent = logPanel

local logHeader = Instance.new("TextLabel")
logHeader.Size = UDim2.new(1, -20, 0, 24)
logHeader.Position = UDim2.fromOffset(10, 6)
logHeader.BackgroundTransparency = 1
logHeader.Font = Enum.Font.Code
logHeader.TextSize = 13
logHeader.TextXAlignment = Enum.TextXAlignment.Left
logHeader.TextColor3 = Color3.fromRGB(235, 240, 250)
logHeader.Text = "WARDEN VERDICT & FLAG HISTORY"
logHeader.Parent = logPanel

local logScroll = Instance.new("ScrollingFrame")
logScroll.Name = "LogScroll"
logScroll.Size = UDim2.new(1, -20, 1, -38)
logScroll.Position = UDim2.fromOffset(10, 32)
logScroll.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
logScroll.BorderSizePixel = 0
logScroll.ScrollBarThickness = 5
logScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
logScroll.CanvasSize = UDim2.fromOffset(0, 0)
logScroll.Parent = logPanel

local logLayout = Instance.new("UIListLayout")
logLayout.SortOrder = Enum.SortOrder.LayoutOrder
logLayout.Padding = UDim.new(0, 3)
logLayout.Parent = logScroll

-- ==========================================
-- 1C. CENTER-SCREEN FAKE KICK POPUP
-- ==========================================
local kickPopup = Instance.new("Frame")
kickPopup.Name = "FakeKickPopup"
kickPopup.Size = UDim2.fromOffset(380, 145)
kickPopup.AnchorPoint = Vector2.new(0.5, 0.5)
kickPopup.Position = UDim2.fromScale(0.5, 0.45)
kickPopup.BackgroundColor3 = Color3.fromRGB(35, 16, 20)
kickPopup.BorderColor3 = Color3.fromRGB(255, 75, 75)
kickPopup.BorderSizePixel = 2
kickPopup.Visible = false
kickPopup.ZIndex = 20
kickPopup.Parent = screenGui

local popupCorner = Instance.new("UICorner")
popupCorner.CornerRadius = UDim.new(0, 10)
popupCorner.Parent = kickPopup

local popupTitle = Instance.new("TextLabel")
popupTitle.Size = UDim2.new(1, -20, 0, 42)
popupTitle.Position = UDim2.fromOffset(10, 14)
popupTitle.BackgroundTransparency = 1
popupTitle.Font = Enum.Font.Code
popupTitle.TextSize = 22
popupTitle.TextColor3 = Color3.fromRGB(255, 85, 85)
popupTitle.Text = "You should be kicked!"
popupTitle.ZIndex = 21
popupTitle.Parent = kickPopup

local popupSub = Instance.new("TextLabel")
popupSub.Size = UDim2.new(1, -20, 0, 36)
popupSub.Position = UDim2.fromOffset(10, 56)
popupSub.BackgroundTransparency = 1
popupSub.Font = Enum.Font.Code
popupSub.TextSize = 12
popupSub.TextWrapped = true
popupSub.TextColor3 = Color3.fromRGB(230, 210, 210)
popupSub.Text = "Warden strike threshold reached (DemoAlertOnly = true)."
popupSub.ZIndex = 21
popupSub.Parent = kickPopup

local dismissBtn = Instance.new("TextButton")
dismissBtn.Size = UDim2.fromOffset(130, 30)
dismissBtn.AnchorPoint = Vector2.new(0.5, 1)
dismissBtn.Position = UDim2.new(0.5, 0, 1, -12)
dismissBtn.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
dismissBtn.BorderSizePixel = 0
dismissBtn.Font = Enum.Font.Code
dismissBtn.TextSize = 13
dismissBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
dismissBtn.Text = "Dismiss"
dismissBtn.ZIndex = 21
dismissBtn.Parent = kickPopup

local dismissCorner = Instance.new("UICorner")
dismissCorner.CornerRadius = UDim.new(0, 6)
dismissCorner.Parent = dismissBtn

dismissBtn.MouseButton1Click:Connect(function()
	kickPopup.Visible = false
end)


-- ==========================================
-- 2. LEFT SANDBOX TOOLBAR (INTERACTIVE DEMO)
-- ==========================================
local toolbar = Instance.new("Frame")
toolbar.Name = "SandboxToolbar"
toolbar.Size = UDim2.fromOffset(210, 317)
toolbar.Position = UDim2.fromOffset(20, 20)
toolbar.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
toolbar.BackgroundTransparency = 0.12
toolbar.BorderSizePixel = 0
toolbar.Parent = screenGui

local toolCorner = Instance.new("UICorner")
toolCorner.CornerRadius = UDim.new(0, 8)
toolCorner.Parent = toolbar

local toolTitle = Instance.new("TextLabel")
toolTitle.Size = UDim2.new(1, -16, 0, 26)
toolTitle.Position = UDim2.fromOffset(8, 6)
toolTitle.BackgroundTransparency = 1
toolTitle.Font = Enum.Font.Code
toolTitle.TextSize = 13
toolTitle.TextXAlignment = Enum.TextXAlignment.Left
toolTitle.TextColor3 = Color3.fromRGB(235, 240, 250)
toolTitle.Text = "SANDBOX CONTROLS"
toolTitle.Parent = toolbar

local buttonDefs = {
	{ Label = "Toggle Speed Hack (21.5)", Cmd = "ToggleSpeed" },
	{ Label = "Toggle Air Hover", Cmd = "ToggleFly" },
	{ Label = "Simulate 350ms Lag Spike", Cmd = "SimLagSpike" },
	{ Label = "Toggle Immune / Bypass", Cmd = "ToggleBypass" },
	{ Label = "Safety: 0 (Fresh Alt)", Cmd = "SetSafety0" },
	{ Label = "Safety: 50 (Regular)", Cmd = "SetSafety50" },
	{ Label = "Safety: 90 (Veteran)", Cmd = "SetSafety90" },
	{ Label = "Export Weights (F9 to view)", Cmd = "ExportWeights" },
}

for idx, def in ipairs(buttonDefs) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -16, 0, 28)
	btn.Position = UDim2.fromOffset(8, 34 + (idx - 1) * 34)
	btn.BackgroundColor3 = Color3.fromRGB(36, 41, 54)
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.Code
	btn.TextSize = 12
	btn.TextColor3 = Color3.fromRGB(230, 235, 245)
	btn.Text = def.Label
	btn.Parent = toolbar

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = btn

	btn.MouseButton1Click:Connect(function()
		SandboxCommand:FireServer(def.Cmd)
	end)
end

-- ==========================================
-- 3. STREAM HANDLER (GRAPH & VERDICTS)
-- ==========================================
local cursor = 1
local tickOrder = BAR_COUNT

local function pushBar(value0to1: number, isZoomed: boolean)
	tickOrder += 1
	local bar = bars[cursor]
	local heightScale = math.clamp(value0to1, 0.05, 1.0)
	bar.Size = UDim2.new(1 / BAR_COUNT, -1, heightScale, 0)
	bar.LayoutOrder = tickOrder
	bar.BorderSizePixel = if isZoomed then 1 else 0

	if value0to1 >= 0.75 then
		bar.BackgroundColor3 = Color3.fromRGB(240, 65, 65) -- Red: Flagged
	elseif value0to1 >= 0.40 then
		bar.BackgroundColor3 = Color3.fromRGB(245, 195, 65) -- Yellow: Suspicious
	else
		bar.BackgroundColor3 = Color3.fromRGB(65, 210, 115) -- Green: Pass
	end

	cursor = (cursor % BAR_COUNT) + 1
end

TelemetryStream.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" then
		return
	end

	if packet.Mode == "TRAINING" then
		statsLabel.Text = string.format(
			"Stage1 Loss: %.4f | Stage2 Loss: %.4f | Buffer: %d",
			packet.Loss1 or 0,
			packet.Loss2 or 0,
			packet.BufferCount or 0
		)
		-- Plot normalized Stage 2 loss dropping over time
		pushBar(math.clamp(packet.Loss2 or 0, 0.05, 1.0), false)

	elseif packet.Mode == "TELEM" then
		-- Filter to local player so your graph tracks your own character cleanly
		if packet.Name ~= player.Name then
			return
		end

		local safetyVal = math.clamp(packet.Safety or 0, 0, 100)
		safetyHeaderLabel.Text = string.format("SAFETY SCORE: %.1f / 100", safetyVal)
		safetyBarFill.Size = UDim2.fromScale(safetyVal / 100, 1)

		if safetyVal < 25 then
			safetyHeaderLabel.TextColor3 = Color3.fromRGB(255, 95, 95)
			safetyBarFill.BackgroundColor3 = Color3.fromRGB(240, 65, 65)
		elseif safetyVal < 75 then
			safetyHeaderLabel.TextColor3 = Color3.fromRGB(245, 200, 75)
			safetyBarFill.BackgroundColor3 = Color3.fromRGB(245, 195, 65)
		else
			safetyHeaderLabel.TextColor3 = Color3.fromRGB(120, 225, 160)
			safetyBarFill.BackgroundColor3 = Color3.fromRGB(65, 210, 115)
		end

		if packet.Stage == 2 then
			stageBadgeLabel.TextColor3 = Color3.fromRGB(255, 130, 90)
			stageBadgeLabel.Text = "STAGE: 2 (ZOOM)"
		else
			stageBadgeLabel.TextColor3 = Color3.fromRGB(130, 195, 255)
			stageBadgeLabel.Text = "STAGE: 1 (NORM)"
		end

		local stageTag = if packet.Stage == 2 then "STAGE 2 (20Hz ZOOM)" else "STAGE 1 (10Hz)"
		statsLabel.Text = string.format(
			"Safety: %.1f | %s | Flag: %.0f%% | Strikes: %d",
			safetyVal,
			stageTag,
			(packet.Flag or 0) * 100,
			packet.Strikes or 0
		)
		pushBar(packet.Flag or 0, packet.Stage == 2)

	elseif packet.Mode == "VERDICT" then
		local flagPct = math.round((packet.Flag or 0) * 100)
		local ping = math.round(packet.PingMs or 0)
		local timestamp = os.date("%H:%M:%S")

		local msg = ""
		local color = Color3.fromRGB(230, 235, 245)

		if packet.Verdict == "LAG_FORGIVEN" then
			color = Color3.fromRGB(245, 200, 75)
			msg = string.format("[%s] LAG FORGIVEN | %s | %dms | %d%%", timestamp, packet.Name, ping, flagPct)
			verdictLabel.TextColor3 = color
			verdictLabel.Text = string.format("WARDEN: LAG FORGIVEN (%s | %dms | %d%%)", packet.Name, ping, flagPct)

		elseif packet.Verdict == "STRIKE_LOGGED" then
			color = Color3.fromRGB(255, 145, 60)
			msg = string.format("[%s] STRIKE LOGGED | %s | %d%% Flag", timestamp, packet.Name, flagPct)
			verdictLabel.TextColor3 = color
			verdictLabel.Text = string.format("WARDEN: STRIKE LOGGED (%s | %d%% Flag)", packet.Name, flagPct)

		elseif packet.Verdict == "KICK_TRIGGERED" then
			color = Color3.fromRGB(255, 75, 75)
			msg = string.format("[%s] KICK TRIGGERED | %s | %d%% Flag", timestamp, packet.Name, flagPct)
			verdictLabel.TextColor3 = color
			verdictLabel.Text = string.format("WARDEN: KICK TRIGGERED (%s | %d%% Flag)", packet.Name, flagPct)

			if packet.Name == player.Name then
				popupSub.Text = string.format("You shouldn't have done that. (%d%% Flag | %dms Ping).", flagPct, ping)
				kickPopup.Visible = true
			end
		end

		if msg ~= "" then
			local entry = Instance.new("TextLabel")
			entry.Size = UDim2.new(1, -8, 0, 18)
			entry.BackgroundTransparency = 1
			entry.Font = Enum.Font.Code
			entry.TextSize = 11
			entry.TextXAlignment = Enum.TextXAlignment.Left
			entry.TextColor3 = color
			entry.Text = msg
			entry.LayoutOrder = -os.clock() * 1000 -- Newest logs always appear at the top
			entry.Parent = logScroll
		end
	end
end)
