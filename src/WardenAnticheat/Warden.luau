--!strict
local Config = require(script.Parent.Config)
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

	local maxPingMs = 0
	local maxJitter = 0
	for slot = 0, Config.HistoryFrames - 1 do
		local slotByte = slot * BYTES_PER_FRAME
		local pMs = buffer.readf32(state.RingBuffer, slotByte + 40) * 500
		local jit = buffer.readf32(state.RingBuffer, slotByte + 44)
		if pMs > maxPingMs then
			maxPingMs = pMs
		end
		if jit > maxJitter then
			maxJitter = jit
		end
	end

	local now = os.clock()

	if maxPingMs > Config.HighPingThresholdMs or maxJitter > Config.PingJitterThreshold then
		state.ZoomUntil = math.max(state.ZoomUntil, now + Config.ZoomDuration)

		if (now - (state.LastLagForgiven or 0)) >= 2.0 then
			state.LastLagForgiven = now
			state.RejectedFlags += 1
			state.SafetyScore = math.max(0, state.SafetyScore - Config.RejectedFlagPenalty)

			if onVerdict then
				onVerdict("LAG_FORGIVEN", state, flagProb, maxPingMs)
			end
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
            onVerdict("KICK_TRIGGERED", state, flagProb, maxPingMs)
        end

    else 
        state.ZoomUntil = math.max(state.ZoomUntil, now + Config.ZoomDuration)

        if onVerdict then 
            onVerdict("STRIKE_LOGGED", state, flagProb, maxPingMs)
        end 
    end 
end

function Warden.RewardCleanPlay(state: EntityState, deltaSeconds: number) 
    if #state.ValidStrikes == 0 and state.ZoomUntil < os.clock() then 
        state.SafetyScore = math.min(100, state.SafetyScore + (deltaSeconds / 60) * Config.CleanMinuteReward)
    end 
end

return Warden