local Config = {
	Enabled = true,
	TrainingMode = false,         -- spawns Dojo NPCs & runs live backpropagation
	DemoAlertOnly = true,         -- fires visual banner instead of Player:Kick()
	BroadcastTelemetryHUD = true, -- streams Pass/Flag bars & Zoom states to client HUD
	UseParallelMultiply = false,  -- Keep FALSE for small batches  to avoid actor dispatch overhead

	FeaturesPerFrame = 12,        -- 12 normalized physics/network features per snapshot
	HistoryFrames = 10,          
	Stage1Hidden = 16,      
	Stage2Hidden1 = 48,         
	Stage2Hidden2 = 24,
	OutputClasses = 2,            -- Index 1 = Pass, Index 2 = Flag

	RecordInterval = 0.10,        -- 10 Hz ring-buffer recording 
	Stage1Interval = 0.25,        -- 4 Hz full-batch sweep
	Stage2Interval = 0.10,
	ZoomDuration = 4.0,           -- Seconds a suspect stays locked in Stage 2 after a trigger
	MaxEntitySlots = 125,         

	DefaultNewPlayerSafety = 15,  
	YoungAccountDays = 7,
	YoungAccountSafety = 0,     
	VeteranThreshold = 80,   
	VeteranSkipModulo = 4,       
	CleanMinuteReward = 1,      
	RejectedFlagPenalty = 12,  

	BypassAttributeName = "BypassAntiCheat", 

	Stage1TriggerLowSafety = 0.70,  
	Stage1TriggerMidSafety = 0.60,
	Stage1TriggerHighSafety = 0.45, 

	Stage2FlagThreshold = 0.75,    

	HighPingThresholdMs = 220,      
	PingJitterThreshold = 0.40,     
	StrikeWindowSeconds = 30.0,  
	StrikesNeededNew = 2,           -- Strikes needed to kick Safety < 25
	StrikesNeededMid = 3,           -- Strikes needed to kick Safety 25-75
	StrikesNeededVet = 4,           -- Strikes needed to kick Safety > 75

	LearningRate = 0.015,
	MiniBatchSize = 64,
	TrainInterval = 0.50,         
	ReplayBufferMax = 2000,         
	DojoBotCounts = {
		Pathfinders = 6,           
		Shadows = 6,           
		Laggy = 3,            
		Speeders = 3,           
		Flyers = 3,          
		WallClippers = 3,          
	},
}


return Config