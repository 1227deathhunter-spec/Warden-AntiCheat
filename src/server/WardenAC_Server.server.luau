local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WardenAnticheat = ReplicatedStorage:WaitForChild("WardenAnticheat")
local Config = require(WardenAnticheat:WaitForChild("Config"))

if not Config.Enabled or Config.TrainingMode then return end

local Matrix = require(WardenAnticheat.MetaMatrix.Matrix)
local NeuralNetwork = require(WardenAnticheat.NeuralNetwork)
local TelemetryTracker = require(WardenAnticheat.TelemetryTracker)
local Warden = require(WardenAnticheat.Warden)
local SavedWeights = require(WardenAnticheat.Weights)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local WardenRemotes = ReplicatedStorage:WaitForChild("WardenRemotes")
local TelemetryStream = WardenRemotes.TelemetryStream
local SandboxCommand = WardenRemotes.SandboxCommand

local stage1Net = NeuralNetwork.new({ Config.FeaturesPerFrame, Config.Stage1Hidden, Config.OutputClasses }, Config.UseParallelMultiply)
local stage2Net = NeuralNetwork.new({ Config.FeaturesPerFrame * Config.HistoryFrames, Config.Stage2Hidden1, Config.Stage2Hidden2, Config.OutputClasses }, Config.UseParallelMultiply)
stage1Net:ImportWeights(SavedWeights.Stage1)
stage2Net:ImportWeights(SavedWeights.Stage2)

local stage1InputMat = Matrix.new(Config.MaxEntitySlots, Config.FeaturesPerFrame, Config.UseParallelMultiply, false)
local stage2InputMat = Matrix.new(Config.MaxEntitySlots, Config.FeaturesPerFrame * Config.HistoryFrames, Config.UseParallelMultiply, false)
local stage1RowMap: { [number]: TelemetryTracker.EntityState } = {}
local stage2RowMap: { [number]: TelemetryTracker.EntityState } = {}

local function hookPlayer(player: Player)
	if player.Character then
		TelemetryTracker.RegisterEntity(player.Character, player)
	end

	player.CharacterAdded:Connect(function(character)
		TelemetryTracker.RegisterEntity(character, player)
	end)
end

for _, p in Players:GetPlayers() do
	hookPlayer(p)
end
Players.PlayerAdded:Connect(hookPlayer)

Players.PlayerRemoving:Connect(function(player)
	TelemetryTracker.UnregisterEntity(player)
end)

local accumRecord = 0
local accumStage1 = 0
local accumStage2 = 0
local stage1TickCount = 0

RunService.Heartbeat:Connect(function(step_dt)
	accumRecord += step_dt
	accumStage1 += step_dt
	accumStage2 += step_dt

	if accumRecord >= Config.RecordInterval then
		local dt = accumRecord
		accumRecord = 0
		TelemetryTracker.StepRecord(dt)
	end

	if accumStage1 >= Config.Stage1Interval then
		accumStage1 = 0
		stage1TickCount += 1
		local activeRows = 0
		local now = os.clock()

		for _, state in TelemetryTracker.TrackedEntities do
			if state.Model.Parent == nil or state.Humanoid.Health <= 0 or state.Model:GetAttribute(Config.BypassAttributeName) == true then
				continue
			end

			if state.ZoomUntil > now then
				continue
			end
            if state.Model.Parent == nil or state.Humanoid.Health <= 0 or state.GraceUntil > now or state.Model:GetAttribute(Config.BypassAttributeName) == true then
			    continue
		    end

			if state.SafetyScore >= Config.VeteranThreshold and (stage1TickCount % Config.VeteranSkipModulo) ~= 0 then
				Warden.RewardCleanPlay(state, Config.Stage1Interval)
				continue
			end

			if activeRows >= Config.MaxEntitySlots then
				break
			end

			activeRows += 1
			stage1RowMap[activeRows] = state
			TelemetryTracker.WriteLatestFrameToMatrix(state, stage1InputMat, activeRows)
		end

		if activeRows > 0 then
			local preds = stage1Net:Forward(stage1InputMat, activeRows)

			for r = 1, activeRows do
				local state = stage1RowMap[r]
				local passProb = preds:Get(r, 1) :: number
				local flagProb = preds:Get(r, 2) :: number

				local minPass
				if state.SafetyScore < 25 then
					minPass = Config.Stage1TriggerLowSafety
				elseif state.SafetyScore <= 75 then
					minPass = Config.Stage1TriggerMidSafety
				else
					minPass = Config.Stage1TriggerHighSafety
				end

				if passProb < minPass then
					state.ZoomUntil = now + Config.ZoomDuration
				else
					Warden.RewardCleanPlay(state, Config.Stage1Interval)
				end

				if Config.BroadcastTelemetryHUD then
					TelemetryStream:FireAllClients({
						Mode = "TELEM",
						Name = state.Model.Name,
						Stage = 1,
						Pass = passProb,
						Flag = flagProb,
						Safety = state.SafetyScore,
						Strikes = #state.ValidStrikes,
					})
				end
			end
		end
	end

	if accumStage2 >= Config.Stage2Interval then
		accumStage2 = 0
		local suspectRows = 0
		local now = os.clock()

		for _, state in TelemetryTracker.TrackedEntities do

            if state.Model.Parent == nil or state.Humanoid.Health <= 0 or state.GraceUntil > now or state.Model:GetAttribute(Config.BypassAttributeName) == true then
			    continue
		    end

			if state.ZoomUntil > now and state.Model.Parent ~= nil and state.Humanoid.Health > 0 and state.Model:GetAttribute(Config.BypassAttributeName) ~= true then
				if suspectRows >= Config.MaxEntitySlots then
					break
				end

				suspectRows += 1
				stage2RowMap[suspectRows] = state
				TelemetryTracker.WriteUnrolledHistoryToMatrix(state, stage2InputMat, suspectRows)
			end
		end

		if suspectRows > 0 then
			local preds = stage2Net:Forward(stage2InputMat, suspectRows)

			for r = 1, suspectRows do
				local state = stage2RowMap[r]
				local passProb = preds:Get(r, 1) :: number
				local flagProb = preds:Get(r, 2) :: number

				if flagProb >= Config.Stage2FlagThreshold then
					Warden.EvaluateFlag(state, flagProb, function(verdict, st, prob, pingMs)
						TelemetryStream:FireAllClients({
							Mode = "VERDICT",
							Verdict = verdict,
							Name = st.Model.Name,
							Flag = prob,
							PingMs = pingMs,
						})
					end)
				end

				if Config.BroadcastTelemetryHUD then
					TelemetryStream:FireAllClients({
						Mode = "TELEM",
						Name = state.Model.Name,
						Stage = 2,
						Pass = passProb,
						Flag = flagProb,
						Safety = state.SafetyScore,
						Strikes = #state.ValidStrikes,
					})
				end
			end
		end
	end
end)

SandboxCommand.OnServerEvent:Connect(function(player, cmd)
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?

	if cmd == "ToggleSpeed" and hum then
		hum.WalkSpeed = if hum.WalkSpeed > 16 then 16 else 21.5

	elseif cmd == "ToggleFly" and root and hum then
		local existing = root:FindFirstChild("WardenSandboxFly")
		if existing then
			existing:Destroy()
			local att = root:FindFirstChild("WardenSandboxAtt")
			if att then
				att:Destroy()
			end
			hum.PlatformStand = false
		else
			root.CFrame += Vector3.new(0, 8, 0)
			hum.PlatformStand = true

			local att = Instance.new("Attachment")
			att.Name = "WardenSandboxAtt"
			att.Parent = root

			local lv = Instance.new("LinearVelocity")
			lv.Name = "WardenSandboxFly"
			lv.Attachment0 = att
			lv.RelativeTo = Enum.ActuatorRelativeTo.World
			lv.MaxForce = 1e5
			lv.VectorVelocity = Vector3.zero
			lv.Parent = root

			task.spawn(function()
				while lv.Parent and hum.Parent do
					local dir = hum.MoveDirection
					lv.VectorVelocity = Vector3.new(dir.X * 22, 0, dir.Z * 22)
					task.wait(0.05)
				end
			end)
		end

	elseif cmd == "SimLagSpike" and root then
		local token = (char:GetAttribute("LagToken") :: number? or 0) + 1
		char:SetAttribute("LagToken", token)

		task.spawn(function()
			char:SetAttribute("SimPing", 0.36)
			root.Anchored = true
			task.wait(0.35)
			if root.Parent and char:GetAttribute("LagToken") == token then
				root.Anchored = false
			end
			task.wait(1.2)
			if char.Parent and char:GetAttribute("LagToken") == token then
				char:SetAttribute("SimPing", nil)
			end
		end)

	elseif cmd == "ToggleBypass" then
		local isBypassed = (char:GetAttribute(Config.BypassAttributeName) == true)
		char:SetAttribute(Config.BypassAttributeName, not isBypassed)
        
	elseif cmd == "ExportWeights" then
		print("STAGE 1 NET WEIGHTS:")
		print(stage1Net:ExportWeights())
		print("\n--------------------------------------------\n")
		print("STAGE 2 NET WEIGHTS:")
		print(stage2Net:ExportWeights())

	elseif cmd == "SetSafety0" or cmd == "SetSafety50" or cmd == "SetSafety90" then
		local state = TelemetryTracker.TrackedEntities[player]
		if state then
			table.clear(state.ValidStrikes)
			state.ZoomUntil = 0
			if cmd == "SetSafety0" then
				state.SafetyScore = 0
			elseif cmd == "SetSafety50" then
				state.SafetyScore = 50
			else
				state.SafetyScore = 90
			end
		end
	end
end)
