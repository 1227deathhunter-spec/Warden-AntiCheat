--!strict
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

-- Right Telemetry Panel
local mainPanel = Instance.new("Frame")
mainPanel.Name = "MainPanel"
mainPanel.Size = UDim2.fromOffset(400, 230)
mainPanel.Position = UDim2.new(1, -420, 0, 20)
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
-- 2. LEFT SANDBOX TOOLBAR (INTERACTIVE DEMO)
-- ==========================================
local toolbar = Instance.new("Frame")
toolbar.Name = "SandboxToolbar"
toolbar.Size = UDim2.fromOffset(210, 215)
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
	{ Label = "Export Trained Weights", Cmd = "ExportWeights" },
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

		local stageTag = if packet.Stage == 2 then "STAGE 2 (10Hz ZOOM)" else "STAGE 1 (4Hz)"
		statsLabel.Text = string.format(
			"Safety: %.1f | %s | Flag: %.0f%% | Strikes: %d",
			packet.Safety or 0,
			stageTag,
			(packet.Flag or 0) * 100,
			packet.Strikes or 0
		)
		pushBar(packet.Flag or 0, packet.Stage == 2)

	elseif packet.Mode == "VERDICT" then
		local flagPct = math.round((packet.Flag or 0) * 100)
		local ping = math.round(packet.PingMs or 0)

		if packet.Verdict == "LAG_FORGIVEN" then
			verdictLabel.TextColor3 = Color3.fromRGB(245, 200, 75)
			verdictLabel.Text = string.format("WARDEN: LAG FORGIVEN (%s | %dms | %d%%)", packet.Name, ping, flagPct)
		elseif packet.Verdict == "STRIKE_LOGGED" then
			verdictLabel.TextColor3 = Color3.fromRGB(255, 145, 60)
			verdictLabel.Text = string.format("WARDEN: STRIKE LOGGED (%s | %d%% Flag)", packet.Name, flagPct)
		elseif packet.Verdict == "KICK_TRIGGERED" then
			verdictLabel.TextColor3 = Color3.fromRGB(255, 75, 75)
			verdictLabel.Text = string.format("WARDEN: KICK TRIGGERED (%s | %d%% Flag)", packet.Name, flagPct)
		end
	end
end)
