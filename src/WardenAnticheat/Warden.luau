--!strict
local Config = require(script.Parent.AntiCheatConfig)
local TelemetryTracker = require(script.Parent.TelemetryTracker)

export type EntityState = TelemetryTracker.EntityState
export type VerdictType = "LAG_FORGIVEN" | "STRIKE_LOGGED" | "KICK_TRIGGERED"

local Warden = {}

local BYTES_PER_FRAME = Config.FeaturesPerFrame * 4

function Warden.EvaluateFlag(
    state: EntityState,
    flagProb: number, 
    onVerdict: ((verdict: VerdictType, state: EntityState, flagProb: number, pingMs: number) -> ())?
)
    local newestSlot = if state.WriteSlot == 1 then Config.HistoryFrames else state.WriteSlot - 1 
    local baseByte = (newestSlot - 1) * BYTES_PER_FRAME
    local pingMs = buffer.readf32(state.RingBuffer, baseByte + 40) * 500
    local pingJitter = buffer.readf32(state.RingBuffer, baseByte + 44)
    local now = os.clock()

    if pingMs > Config.HighPingThresholdMs or pingJitter > Config.PingJitterThreshold then 
        state.RejectedFlags += 1 
        state.SafetyScore = math.max(0, state.SafetyScore - Config.RejectedFlagPenalty)
        state.ZoomUntil = math.max(state.ZoomUntil, now + Config.ZoomDuration)

        if onVerdict then 
            onVerdict("LAG_FORGIVEN", state, flagProb, pingMs)
        end 
        return 
    end 

    table.insert(state.ValidStrikes, now)
    for i = #state.ValidStrikes, 1, -1 do 
        if (now - state.ValidStrikes[i]) > Config.StrikeWindowSeconds then 
            table.remove(state.ValidStrikes, i)
        end 
    end 

    local requiredStrikes = Config.StrikesNeededMid
    if state.SafetyScore < 25 then
		requiredStrikes = Config.StrikesNeededNew
	elseif state.SafetyScore > 75 then
		requiredStrikes = Config.StrikesNeededVet
	end

    if # state.ValidStrikes >= requiredStrikes then 
        table.clear(state.ValidStrikes)
        state.SafetyScore = 0
        if onVerdict then 
            onVerdict("KICK_TRIGGERED", state, flagProb, pingMs)
        end

    else 
        state.ZoomUntil = math.max(state.ZoomUntil, now + Config.ZoomDuration)

        if onVerdict then 
            onVerdict("STRIKE_LOGGED", state, flagProb, pingMs)
        end 
    end 
end

function Warden.RewardCleanPlay(state: EntityState, deltaSeconds: number) 
    if #state.ValidStrikes == 0 and state.ZoomUntil < os.clock() then 
        state.SafetyScore = math.min(100, state.SafetyScore + (deltaSeconds / 60) * Config.CleanMinuteReward)
    end 
end

return Warden