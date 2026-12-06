local Config = {
	Enabled = true,
	TrainingMode = false,         
	DemoAlertOnly = true,        
	BroadcastTelemetryHUD = true, 
	UseParallelMultiply = false,  

	FeaturesPerFrame = 12,       
	HistoryFrames = 10,          
	Stage1Hidden = 16,      
	Stage2Hidden1 = 48,         
	Stage2Hidden2 = 24,
	OutputClasses = 2,          

	RecordInterval = 0.10,      
	Stage1Interval = 0.10,        
	Stage2Interval = 0.05,
	ZoomDuration = 4.0,         
	SpawnGraceSeconds = 3.0,     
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
	StrikesNeededNew = 2,           
	StrikesNeededMid = 3,           
	StrikesNeededVet = 4,         

	LearningRate = 0.015,
	MiniBatchSize = 64,
	TrainInterval = 0.05,         
	ReplayBufferMax = 2000,         
	DojoBotCounts = {
		Pathfinders = 4,           
		Shadows = 4,           
		Laggy = 4,            
		Speeders = 4,           
		Flyers = 4,          
		WallClippers = 4,          
	},
}


return Config