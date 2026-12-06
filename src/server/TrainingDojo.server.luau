local WardenAnticheat = game.ReplicatedStorage:WaitForChild("WardenAnticheat")
local Config = require(WardenAnticheat.Config)

if not Config.Enabled or not Config.TrainingMode then return end

local Matrix = require(WardenAnticheat.MetaMatrix.Matrix)
local TelemetryTracker = require(WardenAnticheat.TelemetryTracker)
local NeuralNetwork = require(WardenAnticheat.NeuralNetwork)

local WardenRemotes = game:GetService("ReplicatedStorage").WardenRemotes
local RunService = game:GetService("RunService")
local TelemetryStream = WardenRemotes.TelemetryStream
local SandboxCommand = WardenRemotes.SandboxCommand
local DojoBots = workspace:WaitForChild("DojoBots")
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local random = Random.new()
local shadowHistory = {}
local runningBots = {}
local clipCollisionGroup = "WardenDojoClip"

local archetypes = {
    Pathfinder = "Pathfinders",
    Shadow = "Shadows",
    Laggy = "Laggy",
    Speeder = "Speeders",
    Flyer = "Flyers",
    WallClipper = "WallClippers",
}

local function getArchetype(bot)
    local name = bot:GetAttribute("Archetype") or bot.Name
    if type(name) ~= "string" then return nil end
    for singular, plural in archetypes do
        if name == plural or name == singular or name:match("^" .. plural .. "[%s_%-%d]") or name:match("^" .. singular .. "[%s_%-%d]") then
            return plural
        end
    end
    return nil
end

local function randomDestination(rootPart)
    return rootPart.Position + Vector3.new(random:NextNumber(-60, 60), 0, random:NextNumber(-60, 60))
end

local function createVelocity(rootPart, velocity)
    local attachment = Instance.new("Attachment")
    attachment.Name = "DojoMovementAttachment"
    attachment.Parent = rootPart

    local linearVelocity = Instance.new("LinearVelocity")
    linearVelocity.Name = "DojoMovement"
    linearVelocity.Attachment0 = attachment
    linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
    linearVelocity.ForceLimitsEnabled = false
    linearVelocity.VectorVelocity = velocity
    linearVelocity.Parent = rootPart

    local facing = Vector3.new(velocity.X, 0, velocity.Z)
    if facing.Magnitude > 0.01 then
        local orientation = Instance.new("AlignOrientation")
        orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
        orientation.Attachment0 = attachment
        orientation.CFrame = CFrame.lookAt(Vector3.zero, facing)
        orientation.MaxTorque = math.huge
        orientation.Responsiveness = 20
        orientation.Parent = attachment
    end
    return linearVelocity, attachment
end

task.spawn(function()
    local lastCharacter
    while true do
        local player = Players:GetPlayers()[1]
        local character = player and player.Character
        if character ~= lastCharacter then
            table.clear(shadowHistory)
            lastCharacter = character
        end
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if humanoid and rootPart then
            local _, yaw = rootPart.CFrame:ToEulerAnglesYXZ()
            table.insert(shadowHistory, {
                MoveDirection = humanoid.MoveDirection,
                Jump = humanoid.Jump,
                Yaw = yaw,
            })
            if #shadowHistory > 51 then
                table.remove(shadowHistory, 1)
            end
        else
            table.clear(shadowHistory)
        end
        task.wait(0.1)
    end
end)

local function startBot(bot)
    if runningBots[bot] then return end
    if not bot:IsA("Model") then
        warn("Dojo bot must be a Model:", bot:GetFullName())
        return
    end
    local archetype = getArchetype(bot)
    local humanoid = bot:FindFirstChildOfClass("Humanoid")
    local rootPart = bot:FindFirstChild("HumanoidRootPart")
    if not archetype or not humanoid or not rootPart or not rootPart:IsA("BasePart") then
        warn("Dojo bot needs a recognized archetype, Humanoid, and HumanoidRootPart:", bot:GetFullName())
        return
    end

    local canSetOwnership, ownershipError = rootPart:CanSetNetworkOwnership()
    if not canSetOwnership then
        warn("Dojo bot requires an unanchored assembly:", bot:GetFullName(), ownershipError)
        return
    end
    rootPart:SetNetworkOwner(nil)
    runningBots[bot] = true
    bot:SetAttribute("IsExploiter", archetype == "Speeders" or archetype == "Flyers" or archetype == "WallClippers")
    bot:SetAttribute("SimPing", random:NextNumber(0.0, 0.11))

    TelemetryTracker.RegisterEntity(bot, nil)

    task.spawn(function()
        local function alive()
            return bot:IsDescendantOf(DojoBots) and humanoid.Health > 0
        end

        if archetype == "Pathfinders" then
            while alive() do
                local nextPath = os.clock() + random:NextNumber(2, 3)
                local path = PathfindingService:CreatePath()
                local ok, err = pcall(function()
                    path:ComputeAsync(rootPart.Position, randomDestination(rootPart))
                end)
                if not ok then
                    warn("Dojo path computation failed:", err)
                elseif path.Status == Enum.PathStatus.Success then
                    for _, waypoint in path:GetWaypoints() do
                        if not alive() or os.clock() >= nextPath then break end
                        if waypoint.Action == Enum.PathWaypointAction.Jump then
                            humanoid.Jump = true
                        end
                        humanoid:MoveTo(waypoint.Position)
                        while alive() and os.clock() < nextPath and (rootPart.Position - waypoint.Position).Magnitude > 3 do
                            task.wait(0.1)
                        end
                    end
                end
                while alive() and os.clock() < nextPath do task.wait(0.1) end
            end
        elseif archetype == "Shadows" then
            local delaySteps = random:NextInteger(20, 50)
            humanoid.AutoRotate = false
            while alive() do
                local past = shadowHistory[#shadowHistory - delaySteps]
                if past then
                    rootPart.CFrame = CFrame.new(rootPart.Position) * CFrame.Angles(0, past.Yaw, 0)
                    humanoid:Move(past.MoveDirection, false)
                    humanoid.Jump = past.Jump
                else
                    humanoid:Move(Vector3.zero, false)
                end
                task.wait(0.1)
            end
        elseif archetype == "WallClippers" then
            local rayParams = RaycastParams.new()
            rayParams.FilterType = Enum.RaycastFilterType.Exclude
            rayParams.FilterDescendantsInstances = { DojoBots }
            rayParams.RespectCanCollide = true
            local reverseParams = RaycastParams.new()
            reverseParams.FilterType = Enum.RaycastFilterType.Include
            reverseParams.RespectCanCollide = true
            while alive() do
                local destination = randomDestination(rootPart)
                local offset = destination - rootPart.Position
                local direction = if offset.Magnitude > 0.01 then offset.Unit else rootPart.CFrame.LookVector
                local wall = workspace:Raycast(rootPart.Position, direction * 60, rayParams)
                local exit
                if wall and wall.Instance:IsA("BasePart") and math.abs(wall.Normal.Y) < 0.7 then
                    reverseParams.FilterDescendantsInstances = { wall.Instance }
                    exit = workspace:Raycast(wall.Position + direction * 60, -direction * 60, reverseParams)
                end

                if wall and exit then
                    local approach = wall.Position - direction * 3
                    humanoid:MoveTo(approach)
                    local deadline = os.clock() + 6
                    while alive() and os.clock() < deadline and (rootPart.Position - approach).Magnitude > 3 do
                        task.wait(0.1)
                    end

                    if alive() and wall.Instance.Parent and (rootPart.Position - approach).Magnitude <= 3 then
                        if not PhysicsService:IsCollisionGroupRegistered(clipCollisionGroup) then
                            PhysicsService:RegisterCollisionGroup(clipCollisionGroup)
                        end
                        PhysicsService:CollisionGroupSetCollidable(clipCollisionGroup, wall.Instance.CollisionGroup, false)
                        local originalGroups = {}
                        for _, part in bot:GetDescendants() do
                            if part:IsA("BasePart") then
                                originalGroups[part] = part.CollisionGroup
                                part.CollisionGroup = clipCollisionGroup
                            end
                        end

                        humanoid:Move(Vector3.zero, false)
                        humanoid.PlatformStand = true
                        local velocity, attachment = createVelocity(rootPart, direction * 12)
                        local start = rootPart.Position
                        local distance = math.max(0, (exit.Position - start):Dot(direction)) + 4
                        local clipDeadline = os.clock() + distance / 12 + 2
                        while alive() and os.clock() < clipDeadline and (rootPart.Position - start):Dot(direction) < distance do
                            task.wait(0.05)
                        end
                        velocity:Destroy()
                        attachment:Destroy()
                        for part, group in originalGroups do
                            if part.Parent then part.CollisionGroup = group end
                        end
                        humanoid.PlatformStand = false
                    end
                else
                    humanoid:MoveTo(destination)
                    task.wait(2)
                end
            end
        else
            humanoid.WalkSpeed = 16
            local nextWaypoint = 0
            local nextAction = os.clock() + (if archetype == "Laggy" then 5 elseif archetype == "Speeders" then 2 else 3)
            local boosted = false
            while alive() do
                local now = os.clock()
                if now >= nextWaypoint then
                    humanoid:MoveTo(randomDestination(rootPart))
                    nextWaypoint = now + random:NextNumber(2, 3)
                end
                if now >= nextAction then
                    if archetype == "Laggy" then
                        bot:SetAttribute("SimPing", 0.36)
                        rootPart.Anchored = true
                        task.wait(0.3)
                        rootPart.Anchored = false
                        if alive() then rootPart:SetNetworkOwner(nil) end
                        bot:SetAttribute("SimPing", 0.05)
                        nextAction = now + 5
                    elseif archetype == "Speeders" then
                        boosted = not boosted
                        humanoid.WalkSpeed = if boosted then 20.5 else 16
                        nextAction = now + 2
                    elseif archetype == "Flyers" then
                        local target = randomDestination(rootPart) - rootPart.Position
                        local direction = if target.Magnitude > 0.01 then target.Unit else Vector3.new(0, 0, -1)
                        humanoid:Move(Vector3.zero, false)
                        humanoid.PlatformStand = true
                        local velocity, attachment = createVelocity(rootPart, direction * 14 + Vector3.new(0, 9, 0))
                        local flightStart = os.clock()
                        while alive() and os.clock() - flightStart < 6 do
                            local elapsed = os.clock() - flightStart
                            local verticalSpeed = if elapsed < 1.5 then 9 elseif elapsed < 4.5 then 0 else -5
                            velocity.VectorVelocity = direction * 14 + Vector3.new(0, verticalSpeed, 0)
                            task.wait(0.1)
                        end
                        velocity:Destroy()
                        attachment:Destroy()
                        humanoid.PlatformStand = false
                        nextWaypoint = 0
                        nextAction = os.clock() + 3
                    end
                end
                task.wait(0.1)
            end
        end
        TelemetryTracker.UnregisterEntity(bot)
        runningBots[bot] = nil
    end)
end

local stage1BatchX = Matrix.new(Config.MiniBatchSize, Config.FeaturesPerFrame, false, false) -- 64 x 12
local stage2BatchX = Matrix.new(Config.MiniBatchSize, Config.FeaturesPerFrame * Config.HistoryFrames, false, false) -- 64 x 120
local batchTargetY = Matrix.new(Config.MiniBatchSize, Config.OutputClasses, false, false) -- 64 x 2

local function registerPlayerForTraining(player: Player)
	local function onChar(char: Model)
		char:SetAttribute("IsExploiter", false)
		TelemetryTracker.RegisterEntity(char, player)
	end
	if player.Character then
		onChar(player.Character)
	end
	player.CharacterAdded:Connect(onChar)
end

for _, p in Players:GetPlayers() do
	registerPlayerForTraining(p)
end
Players.PlayerAdded:Connect(registerPlayerForTraining)


for _, npc in DojoBots:GetChildren() do
    startBot(npc)
end
DojoBots.ChildAdded:Connect(startBot)

local stage1Net = NeuralNetwork.new({ Config.FeaturesPerFrame, Config.Stage1Hidden, Config.OutputClasses }, false)
local stage2Net = NeuralNetwork.new({ Config.FeaturesPerFrame * Config.HistoryFrames, Config.Stage2Hidden1, Config.Stage2Hidden2, Config.OutputClasses }, false)
local replayBuffer = {}

local accumRecord = 0
local accumTrain = 0
local ticksRecorded = 0

local BYTES_PER_FRAME = Config.FeaturesPerFrame * 4 
local TOTAL_RING_BYTES = Config.HistoryFrames * BYTES_PER_FRAME

RunService.Heartbeat:Connect(function(step_dt)
	accumRecord += step_dt
	accumTrain += step_dt

	if accumRecord >= Config.RecordInterval then
		local dt = accumRecord
		accumRecord = 0

		TelemetryTracker.StepRecord(dt)
		ticksRecorded += 1

		if ticksRecorded >= Config.HistoryFrames then
			for _, state in TelemetryTracker.TrackedEntities do
				if state.Model.Parent == nil or state.Humanoid.Health <= 0 then
					continue
				end

				local f12 = buffer.create(BYTES_PER_FRAME)
				local newestSlot = if state.WriteSlot == 1 then Config.HistoryFrames else state.WriteSlot - 1
				buffer.copy(f12, 0, state.RingBuffer, (newestSlot - 1) * BYTES_PER_FRAME, BYTES_PER_FRAME)

				local w120 = buffer.create(TOTAL_RING_BYTES)
				local readSlot = state.WriteSlot
				for step = 0, Config.HistoryFrames - 1 do
					buffer.copy(w120, step * BYTES_PER_FRAME, state.RingBuffer, (readSlot - 1) * BYTES_PER_FRAME, BYTES_PER_FRAME)
					readSlot = (readSlot % Config.HistoryFrames) + 1
				end

				table.insert(replayBuffer, {
					Frame12 = f12,
					Window120 = w120,
					IsExploiter = (state.Model:GetAttribute("IsExploiter") == true),
				})

				if #replayBuffer > Config.ReplayBufferMax then
					table.remove(replayBuffer, 1)
				end
			end
		end
	end

	if accumTrain >= Config.TrainInterval then
		accumTrain = 0

		if #replayBuffer >= Config.MiniBatchSize then
			for row = 1, Config.MiniBatchSize do
				local randEntry = replayBuffer[math.random(1, #replayBuffer)]

				buffer.copy(stage1BatchX.Data, (row - 1) * BYTES_PER_FRAME, randEntry.Frame12, 0, BYTES_PER_FRAME)
				buffer.copy(stage2BatchX.Data, (row - 1) * TOTAL_RING_BYTES, randEntry.Window120, 0, TOTAL_RING_BYTES)

				if randEntry.IsExploiter then
					batchTargetY:Set(row, 1, 0) -- Pass = 0
					batchTargetY:Set(row, 2, 1) -- Flag = 1
				else
					batchTargetY:Set(row, 1, 1) -- Pass = 1
					batchTargetY:Set(row, 2, 0) -- Flag = 0
				end
			end

			local loss1 = stage1Net:TrainBatch(stage1BatchX, batchTargetY, Config.LearningRate)
			local loss2 = stage2Net:TrainBatch(stage2BatchX, batchTargetY, Config.LearningRate)

			if Config.BroadcastTelemetryHUD then
				TelemetryStream:FireAllClients({
					Mode = "TRAINING",
					Loss1 = loss1,
					Loss2 = loss2,
					BufferCount = #replayBuffer,
				})
			end
		end
	end
end)

SandboxCommand.OnServerEvent:Connect(function(_player, cmd)
	if cmd == "ExportWeights" then
		print("STAGE 1 NET WEIGHTS:")
		print(stage1Net:ExportWeights())
		print("\n--------------------------------------------\n")
		print("STAGE 2 NET WEIGHTS:")
		print(stage2Net:ExportWeights())
	end
end)
