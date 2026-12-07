--!strict
local Config = require(script.Parent.Config)
local Matrix = require(script.Parent.MetaMatrix.Matrix)

export type EntityState = {
	Key: Player | Model,
	Player: Player?,
	Model: Model,
	RootPart: BasePart,
	Humanoid: Humanoid,

	RingBuffer: buffer,
	WriteSlot: number, 

	PrevPos: Vector3,
	PrevVel: Vector3,
	PrevSpeed: number,
	PrevYaw: number,
	PrevPing: number,
	AirTime: number,

	SafetyScore: number,
	ZoomUntil: number,
	GraceUntil: number,
	ValidStrikes: { number },
	RejectedFlags: number,
	LastLagForgiven: number,
}

local TelemetryTracker = {}
TelemetryTracker.TrackedEntities = {} :: { [Player | Model]: EntityState }

local BYTES_PER_FRAME = Config.FeaturesPerFrame * 4 
local TOTAL_RING_BYTES = Config.HistoryFrames * BYTES_PER_FRAME 

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude


local function updateRaycastFilter()
	local models: { Instance } = {}
	for _, state in TelemetryTracker.TrackedEntities do
		table.insert(models, state.Model)
	end
	rayParams.FilterDescendantsInstances = models
end

function TelemetryTracker.RegisterEntity(model: Model, player: Player?): EntityState?
	local rootPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not rootPart or not humanoid then
		return nil
	end

	local startSafety = 50 
	if player ~= nil then
		if player.AccountAge < Config.YoungAccountDays then
			startSafety = Config.YoungAccountSafety
		else
			startSafety = Config.DefaultNewPlayerSafety
		end
	end

	local _, initYaw, _ = rootPart.CFrame:ToEulerAnglesYXZ()
	local initPing = if player then player:GetNetworkPing() else (model:GetAttribute("SimPing") :: number? or 0)
	local key: Player | Model = player or model

	local state: EntityState = {
		Key = key,
		Player = player,
		Model = model,
		RootPart = rootPart,
		Humanoid = humanoid,

		RingBuffer = buffer.create(TOTAL_RING_BYTES),
		WriteSlot = 1,

		PrevPos = rootPart.Position,
		PrevVel = Vector3.zero,
		PrevSpeed = 0,
		PrevYaw = initYaw,
		PrevPing = initPing,
		AirTime = 0,

		SafetyScore = startSafety,
		ZoomUntil = 0,
		GraceUntil = os.clock() + (if player then Config.SpawnGraceSeconds else 0),
		ValidStrikes = {},
		RejectedFlags = 0,
	LastLagForgiven = 0,
	}

	TelemetryTracker.TrackedEntities[key] = state
	updateRaycastFilter()

	return state
end

function TelemetryTracker.UnregisterEntity(key: Player | Model)
	TelemetryTracker.TrackedEntities[key] = nil
	updateRaycastFilter()
end

function TelemetryTracker.StepRecord(dt: number)
	if dt <= 0.001 then
		return
	end

	for _, state in TelemetryTracker.TrackedEntities do
		if state.Model.Parent == nil or state.Humanoid.Health <= 0 then
			continue
		end

		local currPos = state.RootPart.Position
		local currVel = state.RootPart.AssemblyLinearVelocity
		local _, currYaw, _ = state.RootPart.CFrame:ToEulerAnglesYXZ()
		local simPing = state.Model:GetAttribute("SimPing") :: number?
		local currPing = if simPing ~= nil then simPing elseif state.Player then state.Player:GetNetworkPing() else 0

		if state.Humanoid.FloorMaterial == Enum.Material.Air then
			state.AirTime += dt
		else
			state.AirTime = 0
		end

		local flatDelta = Vector3.new(currPos.X - state.PrevPos.X, 0, currPos.Z - state.PrevPos.Z)
		local horizDist = flatDelta.Magnitude
		local actualSpeed = horizDist / dt
		local f1 = math.clamp(actualSpeed / 32.0, 0, 2)

		local allowedSpeed = math.max(state.Humanoid.WalkSpeed, 1)
		local f2 = math.clamp((actualSpeed - allowedSpeed) / 16.0, -1, 1)

		local f3 = math.clamp(currVel.Y / 100.0, -1, 1)

		local f4 = 0.0
		if state.Humanoid.FloorMaterial == Enum.Material.Air and state.AirTime > 0.15 then
			local expectedAccel = -workspace.Gravity
			local actualAccel = (currVel.Y - state.PrevVel.Y) / dt
			f4 = math.clamp((actualAccel - expectedAccel) / workspace.Gravity, -1, 1)
		end

		local f5 = math.clamp(state.AirTime / 3.0, 0, 1)

		local f6 = 1.0
		if state.Humanoid.MoveDirection.Magnitude > 0.05 and horizDist > 0.05 then
			f6 = flatDelta.Unit:Dot(state.Humanoid.MoveDirection.Unit)
		end

		local f7 = math.clamp((actualSpeed - state.PrevSpeed) / (dt * 150.0), -1, 1)

		local moveVec = currPos - state.PrevPos
		local f8 = 0.0
		if moveVec.Magnitude > 0.05 then
			local wallHit = workspace:Raycast(state.PrevPos, moveVec, rayParams)
			if wallHit and wallHit.Instance.CanCollide then
				f8 = 1.0
			end
		end

		local floorHit = workspace:Raycast(currPos, Vector3.new(0, -25, 0), rayParams)
		local f9 = if floorHit then math.clamp(floorHit.Distance / 25.0, 0, 1) else 1.0

		local dYaw = math.abs(math.atan2(math.sin(currYaw - state.PrevYaw), math.cos(currYaw - state.PrevYaw)))
		local f10 = math.clamp(dYaw / (dt * 15.0), 0, 1)

		local f11 = math.clamp(currPing / 0.50, 0, 1)

		local f12 = math.clamp(math.abs(currPing - state.PrevPing) / 0.20, 0, 1)

		local baseByte = (state.WriteSlot - 1) * BYTES_PER_FRAME
		buffer.writef32(state.RingBuffer, baseByte + 0, f1)
		buffer.writef32(state.RingBuffer, baseByte + 4, f2)
		buffer.writef32(state.RingBuffer, baseByte + 8, f3)
		buffer.writef32(state.RingBuffer, baseByte + 12, f4)
		buffer.writef32(state.RingBuffer, baseByte + 16, f5)
		buffer.writef32(state.RingBuffer, baseByte + 20, f6)
		buffer.writef32(state.RingBuffer, baseByte + 24, f7)
		buffer.writef32(state.RingBuffer, baseByte + 28, f8)
		buffer.writef32(state.RingBuffer, baseByte + 32, f9)
		buffer.writef32(state.RingBuffer, baseByte + 36, f10)
		buffer.writef32(state.RingBuffer, baseByte + 40, f11)
		buffer.writef32(state.RingBuffer, baseByte + 44, f12)

		state.WriteSlot = (state.WriteSlot % Config.HistoryFrames) + 1
		state.PrevPos = currPos
		state.PrevVel = currVel
		state.PrevSpeed = actualSpeed
		state.PrevYaw = currYaw
		state.PrevPing = currPing
	end
end

function TelemetryTracker.WriteLatestFrameToMatrix(state: EntityState, targetMatrix: Matrix.Matrix, targetRow: number)
	local newestSlot = if state.WriteSlot == 1 then Config.HistoryFrames else state.WriteSlot - 1
	local srcOffset = (newestSlot - 1) * BYTES_PER_FRAME
	local dstOffset = (targetRow - 1) * BYTES_PER_FRAME
	buffer.copy(targetMatrix.Data, dstOffset, state.RingBuffer, srcOffset, BYTES_PER_FRAME)
end

function TelemetryTracker.WriteUnrolledHistoryToMatrix(state: EntityState, targetMatrix: Matrix.Matrix, targetRow: number)
	local readSlot = state.WriteSlot
	local dstBaseOffset = (targetRow - 1) * TOTAL_RING_BYTES
	for step = 0, Config.HistoryFrames - 1 do
		local srcOffset = (readSlot - 1) * BYTES_PER_FRAME
		buffer.copy(targetMatrix.Data, dstBaseOffset + (step * BYTES_PER_FRAME), state.RingBuffer, srcOffset, BYTES_PER_FRAME)
		readSlot = (readSlot % Config.HistoryFrames) + 1
	end
end


return TelemetryTracker
