local WardenAnticheat = game.ReplicatedStorage:WaitForChild("WardenAnticheat")
local Config = require(WardenAnticheat.Config)

if not Config.Enabled or not Config.TrainingMode then return end

local Matrix = require(WardenAnticheat.MetaMatrix.Matrix)
local TelemetryTracker = require(WardenAnticheat.TelemetryTracker)
local NeuralNetwork = require(WardenAnticheat.NeuralNetwork)

local RunService = game:GetService("RunService")

local DojoBots = workspace.DojoBots
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local random = Random.new()
local shadowHistory = {}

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

    bot:SetAttribute("IsExploiter", archetype == "Speeders" or archetype == "Flyers" or archetype == "WallClippers")
    if archetype == "Laggy" then
        bot:SetAttribute("SimPing", 0.05)
    end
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
            while alive() do
                local destination = randomDestination(rootPart)
                local direction = (destination - rootPart.Position).Unit
                local wall = workspace:Raycast(rootPart.Position, direction * 60, rayParams)
                humanoid:MoveTo(if wall then wall.Position + direction * 5 else destination)
                local deadline = os.clock() + 3
                while alive() and os.clock() < deadline do
                    local hit = workspace:Raycast(rootPart.Position, rootPart.CFrame.LookVector * 1.5, rayParams)
                    if hit and hit.Instance.CanCollide then
                        rootPart.CFrame += rootPart.CFrame.LookVector * 4.5
                        break
                    end
                    task.wait(0.1)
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
                        bot:SetAttribute("SimPing", 0.05)
                        nextAction = now + 5
                    elseif archetype == "Speeders" then
                        boosted = not boosted
                        humanoid.WalkSpeed = if boosted then 20.5 else 16
                        nextAction = now + 2
                    elseif archetype == "Flyers" then
                        humanoid.Jump = true
                        rootPart.CFrame += Vector3.new(0, 8, 0)
                        local flightEnd = now + 1.8
                        while alive() and os.clock() < flightEnd do
                            local moveDir = humanoid.MoveDirection
                            rootPart.AssemblyLinearVelocity = Vector3.new(moveDir.X * 16, 0, moveDir.Z * 16)
                            task.wait()
                        end
                        nextAction = now + 3
                    end
                end
                task.wait(0.1)
            end
        end
        TelemetryTracker.UnregisterEntity(bot)
    end)
end

local stage1BatchX = Matrix.new(Config.MiniBatchSize, Config.FeaturesPerFrame, false, false) -- 64 x 12
local stage2BatchX = Matrix.new(Config.MiniBatchSize, Config.FeaturesPerFrame * Config.HistoryFrames, false, false) -- 64 x 120
local batchTargetY = Matrix.new(Config.MiniBatchSize, Config.OutputClasses, false, false) -- 64 x 2

for _, npc in DojoBots:GetChildren() do
    startBot(npc)
end
DojoBots.ChildAdded:Connect(startBot)

local stage1Net = NeuralNetwork.new({ Config.FeaturesPerFrame, Config.Stage1Hidden, Config.OutputClasses }, false)
local stage2Net = NeuralNetwork.new({ Config.FeaturesPerFrame * Config.HistoryFrames, Config.Stage2Hidden1, Config.Stage2Hidden2, Config.OutputClasses }, false)
local replayBuffer = {}

RunService.Heartbeat:Connect(function(step_dt)
    local accumRecord, accumTrain, ticksRecorded = 0

    
end)