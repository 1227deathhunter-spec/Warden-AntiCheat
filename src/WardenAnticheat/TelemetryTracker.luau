--!strict
local Config = require(script.Parent.AntiCheatConfig)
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
	ValidStrikes: { number },
	RejectedFlags: number,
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
		ValidStrikes = {},
		RejectedFlags = 0,
	}

	TelemetryTracker.TrackedEntities[key] = state
	updateRaycastFilter()

	return state
end

function TelemetryTracker.UnregisterEntity(key: Player | Model)
	TelemetryTracker.TrackedEntities[key] = nil
	updateRaycastFilter()
end

return TelemetryTracker
