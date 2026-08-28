--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Runtime = {}
Runtime.__index = Runtime

local EAT_INTERVAL = 0.36
local EAT_MULTIPLIER = 0.4
local JUMP_INTERVAL = 8
local JUMP_TOTAL_TIME = 2.6
local REMOTE_SETTLE_TIME = 0.75
local AUTOMATION_TICK = 0.25
local PET_MACHINE_INPUTS = 5
local AUTO_DELETE_BATCH = 30
local AUTOMATION_INTERVALS = {
	hatch = 1.5,
	eventEgg = 1.5,
	rebirth = 1,
	achievements = 2,
	trail = 5,
	splash = 5,
	food = 5,
	equipBestPets = 3,
	craftPets = 2,
	goldPets = 2,
	rainbowPets = 2,
	timeRewards = 2,
	deletePets = 5,
}
local AUTOMATION_LABELS = {
	hatch = "Auto Hatch",
	eventEgg = "Auto Event Egg",
	rebirth = "Auto Rebirth",
	achievements = "Auto Achievements",
	trail = "Auto Trail",
	splash = "Auto Splash",
	food = "Auto Food",
	equipBestPets = "Equip Best Pets",
	craftPets = "Auto Craft Pets",
	goldPets = "Auto Gold Pets",
	rainbowPets = "Auto Rainbow Pets",
	timeRewards = "Time Rewards",
	deletePets = "Auto Delete",
}
local ONLINE_TIME_FALLBACK = { 60, 180, 300, 480, 600, 900, 1200, 1500, 1800, 2400, 3000, 5400 }
local HATCH_CLEANUP_LEASE = "GetFatToSplashHatchCleanupLease"

local function finite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function issue(code: string, message: string, retryAfter: number?): { [string]: any }
	return {
		code = code,
		message = message,
		retryAfter = retryAfter,
	}
end

local function requireChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	assert(child ~= nil, "Get Fat To Splash runtime: missing " .. parent:GetFullName() .. "." .. name)
	return child
end

local function requireRemote(parent: Instance, name: string, className: string): Instance
	local remote = requireChild(parent, name)
	assert(remote:IsA(className), "Get Fat To Splash runtime: " .. remote:GetFullName() .. " is not a " .. className)
	return remote
end

local function locateEatMultiplier(): (any, number?, any)
	if type(getgc) ~= "function" or type(debug) ~= "table" then
		return nil, nil, nil
	end
	local getUpvalues = debug.getupvalues
	local setUpvalue = debug.setupvalue
	if type(getUpvalues) ~= "function" or type(setUpvalue) ~= "function" then
		return nil, nil, nil
	end

	for _, object in ipairs(getgc(true)) do
		if
			type(object) == "table"
			and type(rawget(object, "EatOnce")) == "function"
			and type(rawget(object, "StartEat")) == "function"
		then
			local eatOnce = rawget(object, "EatOnce")
			local ok, upvalues = pcall(getUpvalues, eatOnce)
			if ok and type(upvalues) == "table" then
				for index, value in pairs(upvalues) do
					if
						type(index) == "number"
						and type(value) == "number"
						and value >= 0
						and value <= EAT_MULTIPLIER
					then
						return eatOnce, index, setUpvalue
					end
				end
			end
		end
	end
	return nil, nil, nil
end

local function locateHatchSelection(): (any, number?, any)
	if type(getgc) ~= "function" or type(debug) ~= "table" or type(debug.getupvalues) ~= "function" then
		return nil, nil, nil
	end

	for _, object in ipairs(getgc(true)) do
		if
			type(object) == "table"
			and type(rawget(object, "openPool")) == "function"
			and type(rawget(object, "checkEggs")) == "function"
		then
			local checkEggs = rawget(object, "checkEggs")
			local ok, upvalues = pcall(debug.getupvalues, checkEggs)
			if ok and type(upvalues) == "table" then
				for index, value in pairs(upvalues) do
					if type(index) == "number" and type(value) == "string" and string.match(value, "^Egg%d+$") then
						return checkEggs, index, debug.getupvalues
					end
				end
				return checkEggs, 1, debug.getupvalues
			end
		end
	end
	return nil, nil, nil
end

local function locatePetEventSpins(): (any, number?, any)
	if type(getgc) ~= "function" or type(debug) ~= "table" or type(debug.getupvalues) ~= "function" then
		return nil, nil, nil
	end
	for _, object in ipairs(getgc(true)) do
		if
			type(object) == "table"
			and type(rawget(object, "update")) == "function"
			and type(rawget(object, "open")) == "function"
			and type(rawget(object, "close")) == "function"
			and type(rawget(object, "start")) == "function"
		then
			local update = rawget(object, "update")
			local ok, upvalues = pcall(debug.getupvalues, update)
			local bar = if ok and type(upvalues) == "table" then upvalues[1] else nil
			if
				typeof(bar) == "Instance"
				and string.find(bar:GetFullName(), ".PetEvent.", 1, true)
				and type(upvalues[5]) == "number"
			then
				return update, 5, debug.getupvalues
			end
		end
	end
	return nil, nil, nil
end

local function locateEggOpener(): any
	if type(getgc) ~= "function" then
		return nil
	end
	for _, object in ipairs(getgc(true)) do
		if
			type(object) == "table"
			and type(rawget(object, "Click")) == "function"
			and type(rawget(object, "OpenEgg")) == "function"
			and type(rawget(object, "Reset")) == "function"
		then
			return object
		end
	end
	return nil
end

local function locateUpvalueTable(firstMethod: string, secondMethod: string?): any
	if type(getgc) ~= "function" or type(debug) ~= "table" or type(debug.getupvalues) ~= "function" then
		return nil
	end

	for _, object in ipairs(getgc(true)) do
		if
			type(object) == "table"
			and type(rawget(object, firstMethod)) == "function"
			and (secondMethod == nil or type(rawget(object, secondMethod)) == "function")
		then
			local ok, upvalues = pcall(debug.getupvalues, rawget(object, firstMethod))
			if ok and type(upvalues) == "table" then
				for _, value in pairs(upvalues) do
					if type(value) == "table" then
						return value
					end
				end
			end
		end
	end
	return nil
end

local function maxCatalogId(config: any): number?
	if type(config) ~= "table" then
		return nil
	end
	local maximum = 0
	for key in pairs(config) do
		local id = tonumber(key)
		if id and id % 1 == 0 and id > maximum and id < 1000 then
			maximum = id
		end
	end
	return if maximum > 0 then maximum else nil
end

local function nextMissingId(data: any, maximum: number?): string?
	if type(data) ~= "table" or type(data.have) ~= "table" then
		return nil
	end
	for index = 1, maximum or 999 do
		if data.have[index] ~= true and data.have[tostring(index)] ~= true then
			return tostring(index)
		end
	end
	return nil
end

local function ownsId(data: any, id: string): boolean
	return type(data) == "table"
		and type(data.have) == "table"
		and (data.have[id] == true or data.have[tonumber(id)] == true)
end

local function child(parent: Instance?, name: string): Instance?
	return if parent then parent:FindFirstChild(name) else nil
end

local function createHatchCleanupLease(): (any, any)
	if type(getgenv) ~= "function" then
		return nil, nil
	end
	local ok, environment = pcall(getgenv)
	if not ok or type(environment) ~= "table" then
		return nil, nil
	end
	local token = {}
	environment[HATCH_CLEANUP_LEASE] = token
	return environment, token
end

function Runtime.new(): any
	local player = Players.LocalPlayer
	assert(player ~= nil, "Get Fat To Splash runtime: LocalPlayer unavailable")

	local eco = requireChild(player, "Eco")
	local expValue = requireChild(eco, "exp")
	local coinValue = requireChild(eco, "coin")
	assert(
		expValue:IsA("ValueBase") and coinValue:IsA("ValueBase"),
		"Get Fat To Splash runtime: Eco values unavailable"
	)

	local endpoints = requireChild(ReplicatedStorage, "E&F")
	local food = requireChild(endpoints, "Food")
	local water = requireChild(endpoints, "Water")
	local race = requireChild(endpoints, "Race")
	local luck = requireChild(endpoints, "Luck")
	local rebirth = requireChild(endpoints, "Rebirth")
	local achieve = requireChild(endpoints, "Achieve")
	local trail = requireChild(endpoints, "Trail")
	local pet = requireChild(endpoints, "Pet")
	local onlineGift = requireChild(endpoints, "OnlineGift")
	local config = requireChild(ReplicatedStorage, "Config")
	local petHelperModule = requireChild(config, "PetHelper")
	assert(petHelperModule:IsA("ModuleScript"), "Get Fat To Splash runtime: PetHelper is not a ModuleScript")
	local petHelper = require(petHelperModule)
	assert(type(petHelper) == "table", "Get Fat To Splash runtime: PetHelper unavailable")
	local multiplierFunction, multiplierIndex, multiplierSetter = locateEatMultiplier()
	local hatchFunction, hatchIndex, hatchGetter = locateHatchSelection()
	local eventSpinFunction, eventSpinIndex, eventSpinGetter = locatePetEventSpins()
	local eggOpener = locateEggOpener()
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("Hud")
	local click = hud and hud:FindFirstChild("Click")
	local clickContainer = click and click:FindFirstChild("TextLabel")
	local multiplierLabel = clickContainer and clickContainer:FindFirstChild("TextLabel")
	local hatchCleanupEnvironment, hatchCleanupToken = createHatchCleanupLease()
	local foodConfig = locateUpvalueTable("GetExp", "CheckNeedWorld")
	local splashConfig = locateUpvalueTable("GetPrice", "CheckNeedWorld")
	local trailConfig = locateUpvalueTable("GetPrice", "GetShows")
	local luckConfig = locateUpvalueTable("getCostPrice", "getCostType")

	local self = setmetatable({
		_destroyed = false,
		_player = player,
		_expValue = expValue,
		_coinValue = coinValue,
		_eatRemote = requireRemote(food, "EatOnceRE", "RemoteEvent"),
		_foodDataRemote = requireRemote(food, "GetDataRF", "RemoteFunction"),
		_foodUpdateRemote = requireRemote(food, "UpdateDataRE", "RemoteEvent"),
		_buyFoodRemote = requireRemote(food, "BuyFoodRE", "RemoteEvent"),
		_equipFoodRemote = requireRemote(food, "EquipFoodRE", "RemoteEvent"),
		_waterDataRemote = requireRemote(water, "GetDataRF", "RemoteFunction"),
		_waterUpdateRemote = requireRemote(water, "UpdateDataRE", "RemoteEvent"),
		_buyWaterRemote = requireRemote(water, "BuyWaterRE", "RemoteEvent"),
		_equipWaterRemote = requireRemote(water, "EquipWaterRE", "RemoteEvent"),
		_trailDataRemote = requireRemote(trail, "GetDataRF", "RemoteFunction"),
		_trailUpdateRemote = requireRemote(trail, "UpdateDataRE", "RemoteEvent"),
		_buyTrailRemote = requireRemote(trail, "BuyTrailRE", "RemoteEvent"),
		_equipTrailRemote = requireRemote(trail, "EquipTrailRE", "RemoteEvent"),
		_jumpRemote = requireRemote(race, "IJumpRE", "RemoteEvent"),
		_coinsRemote = requireRemote(race, "GetCoinsRE", "RemoteEvent"),
		_hatchRemote = requireRemote(luck, "DoLuckRE", "RemoteEvent"),
		_luckDataRemote = requireRemote(luck, "GetDataRF", "RemoteFunction"),
		_luckUpdateRemote = requireRemote(luck, "UpdateDataRE", "RemoteEvent"),
		_craftPetsRemote = requireRemote(pet, "UpStarAllRE", "RemoteEvent"),
		_goldenPetRemote = requireRemote(pet, "GoldenPetRF", "RemoteFunction"),
		_rainbowPetRemote = requireRemote(pet, "RainbowPetRF", "RemoteFunction"),
		_petHelper = petHelper,
		_deletePetsRemote = requireRemote(pet, "DeletePetRE", "RemoteEvent"),
		_rebirthRemote = requireRemote(rebirth, "TryRebirthRE", "RemoteEvent"),
		_achievementDataRemote = requireRemote(achieve, "GetDataRF", "RemoteFunction"),
		_claimAchievementRemote = requireRemote(achieve, "ClaimAchieveRE", "RemoteEvent"),
		_petDataRemote = requireRemote(pet, "GetDataRF", "RemoteFunction"),
		_petInventoryRemote = requireRemote(pet, "GetInventoryDataRF", "RemoteFunction"),
		_equipBestRemote = requireRemote(pet, "EquipBestRE", "RemoteEvent"),
		_onlineDataRemote = requireRemote(onlineGift, "GetDataRF", "RemoteFunction"),
		_claimOnlineRemote = requireRemote(onlineGift, "TryClaimRE", "RemoteEvent"),
		_foodIdCache = "1",
		_waterIdCache = "1",
		_trailIdCache = "1",
		_selectedEgg = "Egg1",
		_autoEat = false,
		_autoJump = false,
		_automation = {
			hatch = false,
			eventEgg = false,
			rebirth = false,
			achievements = false,
			trail = false,
			splash = false,
			food = false,
			equipBestPets = false,
			craftPets = false,
			goldPets = false,
			rainbowPets = false,
			timeRewards = false,
			deletePets = false,
		},
		_automationGeneration = {},
		_nextAutomationAt = {},
		_eatGeneration = 0,
		_jumpGeneration = 0,
		_nextJumpAt = 0,
		_nextPetMutationAt = 0,
		_multiplierFunction = multiplierFunction,
		_multiplierIndex = multiplierIndex,
		_multiplierSetter = multiplierSetter,
		_multiplierLabel = multiplierLabel,
		_multiplierApplied = false,
		_hatchFunction = hatchFunction,
		_hatchIndex = hatchIndex,
		_hatchGetter = hatchGetter,
		_eventSpinFunction = eventSpinFunction,
		_eventSpinIndex = eventSpinIndex,
		_eventSpinGetter = eventSpinGetter,
		_luckConfig = luckConfig,
		_eggSelectionExplicit = false,
		_activeHatchMode = nil,
		_eggOpener = eggOpener,
		_hatchCleanupEnvironment = hatchCleanupEnvironment,
		_hatchCleanupToken = hatchCleanupToken,
		_hatchStopGeneration = 0,
		_achievementConfig = locateUpvalueTable("CheckCanClaim", "GetAchieveConfig"),
		_onlineTimeConfig = locateUpvalueTable("GetOnlineTimeConfig", nil) or ONLINE_TIME_FALLBACK,
		_purchaseConfigs = {
			food = foodConfig,
			splash = splashConfig,
			trail = trailConfig,
		},
		_purchaseLimits = {
			food = maxCatalogId(foodConfig),
			splash = maxCatalogId(splashConfig),
			trail = maxCatalogId(trailConfig),
		},
		_purchaseData = {},
		_luckData = {},
		_lastExp = expValue.Value,
		_lastEatGain = 0,
		_lastJumpReward = 0,
		_acceptedEats = 0,
		_eatRequests = 0,
		_jumpAttempts = 0,
		_jumpRewards = 0,
		_hatchRequests = 0,
		_eventHatchRequests = 0,
		_petCraftRequests = 0,
		_goldPetConversions = 0,
		_rainbowPetConversions = 0,
		_deletedPets = 0,
		_deletePetBatches = 0,
		_purchaseRequests = {
			food = 0,
			splash = 0,
			trail = 0,
		},
		_rebirthRequests = 0,
		_achievementClaims = 0,
		_trailPurchases = 0,
		_splashPurchases = 0,
		_foodPurchases = 0,
		_equipBestActions = 0,
		_timeRewardClaims = 0,
		_lastAction = "Ready",
		_lastError = nil,
		_connections = {},
	}, Runtime)

	table.insert(
		self._connections,
		expValue.Changed:Connect(function(value: any)
			if self._destroyed or not finite(value) then
				return
			end
			local delta = value - self._lastExp
			self._lastExp = value
			if delta > 0 then
				self._acceptedEats += 1
				self._lastEatGain = delta
			end
		end)
	)
	local purchaseUpdates = {
		{ remote = self._foodUpdateRemote, name = "food", cache = "_foodIdCache" },
		{ remote = self._waterUpdateRemote, name = "splash", cache = "_waterIdCache" },
		{ remote = self._trailUpdateRemote, name = "trail", cache = "_trailIdCache" },
	}
	for _, update in ipairs(purchaseUpdates) do
		local remote = update.remote
		local name = update.name
		local cache = update.cache
		table.insert(
			self._connections,
			remote.OnClientEvent:Connect(function(data: any)
				self:_cachePurchaseData(name, cache, data)
			end)
		)
	end
	table.insert(
		self._connections,
		self._luckUpdateRemote.OnClientEvent:Connect(function(data: any)
			if not self._destroyed and type(data) == "table" then
				self._luckData = data
			end
		end)
	)
	self:_resolveFoodId()
	self:_resolveWaterId()
	self:_resolveTrailId()
	local luckOk, luckData = pcall(self._luckDataRemote.InvokeServer, self._luckDataRemote)
	if luckOk and type(luckData) == "table" then
		self._luckData = luckData
	end
	task.spawn(function()
		self:_runAutomationLoop()
	end)

	return self
end

function Runtime:_cachePurchaseData(name: string, cacheName: string, data: any)
	if self._destroyed or type(data) ~= "table" then
		return
	end
	self._purchaseData[name] = data
	local value = data.used or data.Used
	if type(value) == "string" or type(value) == "number" then
		self[cacheName] = tostring(value)
	end
end

function Runtime:_resolveOwnedId(dataRemote: any, cacheName: string, name: string): string
	local ok, data = pcall(dataRemote.InvokeServer, dataRemote)
	if ok then
		self:_cachePurchaseData(name, cacheName, data)
	end
	return self[cacheName]
end

function Runtime:_resolveFoodId(): string
	return self:_resolveOwnedId(self._foodDataRemote, "_foodIdCache", "food")
end

function Runtime:_resolveWaterId(): string
	return self:_resolveOwnedId(self._waterDataRemote, "_waterIdCache", "splash")
end

function Runtime:_resolveTrailId(): string
	return self:_resolveOwnedId(self._trailDataRemote, "_trailIdCache", "trail")
end

function Runtime:_jumpPayload(): { [string]: any }
	local exp = tonumber(self._expValue.Value) or 0
	return {
		TotalTime = JUMP_TOTAL_TIME,
		JumpTick = tick(),
		WaterID = self:_resolveWaterId(),
		Big = math.clamp(math.log(exp / 60 + 1, 10) + 1, 1, 12),
		RandomX = 0,
	}
end

function Runtime:_applyEatMultiplier(): boolean
	local multiplierFunction = self._multiplierFunction
	local multiplierIndex = self._multiplierIndex
	local multiplierSetter = self._multiplierSetter
	if
		type(multiplierFunction) ~= "function"
		or type(multiplierIndex) ~= "number"
		or type(multiplierSetter) ~= "function"
	then
		self._multiplierApplied = false
		return false
	end

	local ok = pcall(multiplierSetter, multiplierFunction, multiplierIndex, EAT_MULTIPLIER)
	self._multiplierApplied = ok
	return ok
end

function Runtime:EatOnce(): (boolean, { [string]: any }?)
	if self._destroyed then
		return false, issue("destroyed", "Runtime is already unloaded.")
	end

	self:_applyEatMultiplier()
	local ok, callError = pcall(self._eatRemote.FireServer, self._eatRemote)
	if not ok then
		self._lastError = "Eat remote failed: " .. tostring(callError)
		return false, issue("eat_remote_failed", self._lastError)
	end
	self._eatRequests += 1
	self._lastAction = if self._multiplierApplied then "Eating at x1.4" else "Eating at server cadence"
	self._lastError = nil
	return true, nil
end

function Runtime:_runEatLoop(generation: number)
	while not self._destroyed and self._autoEat and generation == self._eatGeneration do
		local ok, result = self:EatOnce()
		if not ok and result then
			self._lastError = result.message
		end
		task.wait(EAT_INTERVAL)
	end
end

function Runtime:SetAutoEat(enabled: any): boolean
	if self._destroyed then
		return false
	end
	local nextValue = enabled == true
	if self._autoEat == nextValue then
		return self._autoEat
	end
	self._autoEat = nextValue
	self._eatGeneration += 1
	self._lastAction = if nextValue then "Auto Eat started" else "Auto Eat stopped"
	if nextValue then
		local generation = self._eatGeneration
		task.spawn(function()
			self:_runEatLoop(generation)
		end)
	end
	return self._autoEat
end

function Runtime:_jumpCancelled(generation: number): boolean
	return self._destroyed or generation ~= self._jumpGeneration
end

function Runtime:JumpOnce(): (boolean, { [string]: any }?)
	if self._destroyed then
		return false, issue("destroyed", "Runtime is already unloaded.")
	end
	local now = os.clock()
	if now < self._nextJumpAt then
		return false, issue("jump_cooldown", "Jump reward is locally rate-limited.", self._nextJumpAt - now)
	end

	local generation = self._jumpGeneration
	self._nextJumpAt = now + JUMP_INTERVAL
	self._jumpAttempts += 1
	local before = tonumber(self._coinValue.Value) or 0
	local payload = self:_jumpPayload()
	if self:_jumpCancelled(generation) then
		return false, issue("jump_cancelled", "Jump stopped during unload.")
	end
	local jumpOk, jumpError = pcall(self._jumpRemote.FireServer, self._jumpRemote, payload)
	if not jumpOk then
		self._lastError = "Jump remote failed: " .. tostring(jumpError)
		return false, issue("jump_remote_failed", self._lastError)
	end

	task.wait(0.1)
	if self:_jumpCancelled(generation) then
		return false, issue("jump_cancelled", "Jump stopped during unload.")
	end
	local rewardOk, rewardError = pcall(self._coinsRemote.FireServer, self._coinsRemote, 0)
	if not rewardOk then
		self._lastError = "Reward remote failed: " .. tostring(rewardError)
		return false, issue("reward_remote_failed", self._lastError)
	end

	task.wait(REMOTE_SETTLE_TIME)
	if self:_jumpCancelled(generation) then
		return false, issue("jump_cancelled", "Jump stopped during unload.")
	end
	local reward = (tonumber(self._coinValue.Value) or before) - before
	if reward <= 0 then
		self._lastError = "Server rejected the jump reward during cooldown."
		return false, issue("jump_rejected", self._lastError, math.max(0, self._nextJumpAt - os.clock()))
	end
	self._lastJumpReward = reward
	self._jumpRewards += 1
	self._lastAction = "Jump reward received"
	self._lastError = nil
	return true, { reward = reward }
end

function Runtime:_runJumpLoop(generation: number)
	while not self._destroyed and self._autoJump and generation == self._jumpGeneration do
		local started = os.clock()
		local ok, result = self:JumpOnce()
		if not ok and result and result.code ~= "jump_cooldown" and result.code ~= "jump_cancelled" then
			self._lastError = result.message
		end
		task.wait(math.max(0.1, JUMP_INTERVAL - (os.clock() - started)))
	end
end

function Runtime:SetAutoJump(enabled: any): boolean
	if self._destroyed then
		return false
	end
	local nextValue = enabled == true
	if self._autoJump == nextValue then
		return self._autoJump
	end
	self._autoJump = nextValue
	self._jumpGeneration += 1
	self._lastAction = if nextValue then "Auto Jump started" else "Auto Jump stopped"
	if nextValue then
		local generation = self._jumpGeneration
		task.spawn(function()
			self:_runJumpLoop(generation)
		end)
	end
	return self._autoJump
end

function Runtime:_resetHatch()
	self._player:SetAttribute("AutoLuck", false)
	workspace:SetAttribute("OpenEgging", false)

	local eggOpener = self._eggOpener
	local reset = if type(eggOpener) == "table" then rawget(eggOpener, "Reset") else nil
	if type(reset) == "function" and type(debug) == "table" and type(debug.getupvalues) == "function" then
		local ok, upvalues = pcall(debug.getupvalues, reset)
		if ok and type(upvalues) == "table" then
			local eggEffect = upvalues[1]
			if typeof(eggEffect) == "Instance" then
				pcall(function()
					eggEffect.Enabled = false
				end)
			end
			local cameraDistance = upvalues[3]
			if type(cameraDistance) == "number" then
				self._player.CameraMinZoomDistance = cameraDistance
			end
			local depthOfField = upvalues[4]
			if typeof(depthOfField) == "Instance" then
				pcall(function()
					depthOfField.Enabled = false
				end)
			end
			local trove = upvalues[6]
			if type(trove) == "table" and type(trove.Clean) == "function" then
				pcall(trove.Clean, trove)
			end
			local lighting = upvalues[7]
			local brightness = upvalues[8]
			if typeof(lighting) == "Instance" and type(brightness) == "number" then
				pcall(function()
					lighting.Brightness = brightness
				end)
			end
			if type(debug.setupvalue) == "function" then
				pcall(debug.setupvalue, reset, 9, nil)
			end
		end
	end

	local playerGui = self._player:FindFirstChildOfClass("PlayerGui")
	local main = child(playerGui, "Main")
	local hud = child(playerGui, "Hud")
	local eggOpen = child(child(playerGui, "EggOpen"), "Main")
	if main and main:IsA("LayerCollector") then
		main.Enabled = true
	end
	if hud and hud:IsA("LayerCollector") then
		hud.Enabled = true
	end
	if eggOpen and eggOpen:IsA("GuiObject") then
		eggOpen.Visible = true
	end
	self._activeHatchMode = nil
end

function Runtime:_stopHatch()
	self._hatchStopGeneration += 1
	local generation = self._hatchStopGeneration
	self:_resetHatch()
	task.delay(0.5, function()
		local environment = self._hatchCleanupEnvironment
		local ownsLease = environment == nil or environment[HATCH_CLEANUP_LEASE] == self._hatchCleanupToken
		if
			generation == self._hatchStopGeneration
			and ownsLease
			and self._automation.hatch ~= true
			and self._automation.eventEgg ~= true
			and self._player:GetAttribute("AutoLuck") ~= true
		then
			self:_resetHatch()
		end
	end)
end

function Runtime:_setAutomation(name: string, enabled: any): boolean
	if self._destroyed then
		return false
	end
	local nextValue = enabled == true
	if self._automation[name] == nextValue then
		return nextValue
	end
	self._automation[name] = nextValue
	self._automationGeneration[name] = (self._automationGeneration[name] or 0) + 1
	self._nextAutomationAt[name] = 0
	if name == "hatch" or name == "eventEgg" then
		if nextValue then
			self._hatchStopGeneration += 1
			self._player:SetAttribute("AutoLuck", name == "hatch" or self._automation.hatch == true)
		else
			self:_stopHatch()
			local otherName = if name == "hatch" then "eventEgg" else "hatch"
			if self._automation[otherName] == true then
				self._hatchStopGeneration += 1
				self._player:SetAttribute("AutoLuck", otherName == "hatch")
				self._nextAutomationAt[otherName] = 0
			end
		end
	end
	self._lastAction = AUTOMATION_LABELS[name] .. (if nextValue then " started" else " stopped")
	return nextValue
end

function Runtime:SetAutoHatch(enabled: any): boolean
	return self:_setAutomation("hatch", enabled)
end

function Runtime:SetAutoEventEgg(enabled: any): boolean
	return self:_setAutomation("eventEgg", enabled)
end

function Runtime:SetAutoCraftPets(enabled: any): boolean
	return self:_setAutomation("craftPets", enabled)
end

function Runtime:SetAutoRebirth(enabled: any): boolean
	return self:_setAutomation("rebirth", enabled)
end

function Runtime:SetAutoGoldPets(enabled: any): boolean
	return self:_setAutomation("goldPets", enabled)
end

function Runtime:SetAutoRainbowPets(enabled: any): boolean
	return self:_setAutomation("rainbowPets", enabled)
end

function Runtime:SetAutoAchievements(enabled: any): boolean
	return self:_setAutomation("achievements", enabled)
end

function Runtime:SetAutoDeletePets(enabled: any): boolean
	return self:_setAutomation("deletePets", enabled)
end

function Runtime:SetAutoBuyTrail(enabled: any): boolean
	return self:_setAutomation("trail", enabled)
end

function Runtime:SetAutoBuySplash(enabled: any): boolean
	return self:_setAutomation("splash", enabled)
end

function Runtime:SetAutoBuyFood(enabled: any): boolean
	return self:_setAutomation("food", enabled)
end

function Runtime:SetAutoEquipBestPets(enabled: any): boolean
	return self:_setAutomation("equipBestPets", enabled)
end

function Runtime:SetAutoTimeRewards(enabled: any): boolean
	return self:_setAutomation("timeRewards", enabled)
end

function Runtime:_resolveSelectedEgg(): string
	if self._eggSelectionExplicit then
		return self._selectedEgg
	end
	local hatchFunction = self._hatchFunction
	local hatchIndex = self._hatchIndex
	local hatchGetter = self._hatchGetter
	if type(hatchFunction) == "function" and type(hatchIndex) == "number" and type(hatchGetter) == "function" then
		local ok, upvalues = pcall(hatchGetter, hatchFunction)
		local value = if ok and type(upvalues) == "table" then upvalues[hatchIndex] else nil
		local config = if type(self._luckConfig) == "table" then self._luckConfig[value] else nil
		if type(value) == "string" and string.match(value, "^Egg%d+$") and type(config) == "table" then
			self._selectedEgg = value
		end
	end
	return self._selectedEgg
end

function Runtime:GetEggCatalog(): { any }
	local catalog = {}
	if type(self._luckConfig) ~= "table" then
		return catalog
	end
	for id, config in pairs(self._luckConfig) do
		if
			type(id) == "string"
			and string.match(id, "^Egg%d+$")
			and type(config) == "table"
			and string.lower(tostring(config.CostType)) == "coin"
		then
			table.insert(catalog, {
				id = id,
				name = tostring(config.DisPlayEggName or id),
				price = tonumber(config.CostPrice) or 0,
			})
		end
	end
	table.sort(catalog, function(left, right)
		return (tonumber(string.match(left.id, "%d+")) or 0) < (tonumber(string.match(right.id, "%d+")) or 0)
	end)
	return catalog
end

function Runtime:SetSelectedEgg(id: any): boolean
	if self._destroyed or type(id) ~= "string" or type(self._luckConfig) ~= "table" then
		return false
	end
	local config = self._luckConfig[id]
	if
		type(config) ~= "table"
		or not string.match(id, "^Egg%d+$")
		or string.lower(tostring(config.CostType)) ~= "coin"
	then
		return false
	end
	self._selectedEgg = id
	self._eggSelectionExplicit = true
	self._nextAutomationAt.hatch = 0
	if self._automation.hatch == true then
		self._hatchStopGeneration += 1
		self:_resetHatch()
		self._player:SetAttribute("AutoLuck", true)
	end
	self._lastAction = "Selected " .. tostring(config.DisPlayEggName or id)
	return true
end

function Runtime:_eventLuckButton(): GuiButton?
	local playerGui = self._player:FindFirstChildOfClass("PlayerGui")
	local main = child(playerGui, "Main")
	local petEvent = child(main, "PetEvent")
	local eventMain = child(petEvent, "Main")
	local info = child(eventMain, "Info")
	local button = child(info, "Button")
	local luck = child(button, "Luck")
	local luckButton = child(luck, "Button")
	return if luckButton and luckButton:IsA("GuiButton") then luckButton else nil
end

function Runtime:_eventSpinCount(): number
	local eventSpinFunction = self._eventSpinFunction
	local eventSpinIndex = self._eventSpinIndex
	local eventSpinGetter = self._eventSpinGetter
	if
		type(eventSpinFunction) == "function"
		and type(eventSpinIndex) == "number"
		and type(eventSpinGetter) == "function"
	then
		local ok, upvalues = pcall(eventSpinGetter, eventSpinFunction)
		local value = if ok and type(upvalues) == "table" then tonumber(upvalues[eventSpinIndex]) else nil
		if value then
			return math.max(0, math.floor(value))
		end
	end
	return 0
end

function Runtime:_hatchOnce()
	if self._activeHatchMode == "eventEgg" or (self._automation.eventEgg == true and self:_eventSpinCount() > 0) then
		return
	end
	if workspace:GetAttribute("OpenEgging") == true then
		return
	end
	local egg = self:_resolveSelectedEgg()
	local config = if type(self._luckConfig) == "table" then self._luckConfig[egg] else nil
	local price = if type(config) == "table" then tonumber(config.CostPrice) else nil
	if price and (tonumber(self._coinValue.Value) or 0) < price then
		self._lastAction = "Waiting for " .. egg .. " coins"
		return
	end
	self._activeHatchMode = "hatch"
	self._player:SetAttribute("AutoLuck", true)
	self._hatchRemote:FireServer(egg, 1)
	self._hatchRequests += 1
	self._lastAction = "Hatching " .. egg
end

function Runtime:_eventEggOnce(generation: number)
	local luckButton = self:_eventLuckButton()
	if
		luckButton == nil
		or self:_eventSpinCount() <= 0
		or workspace:GetAttribute("OpenEgging") == true
		or type(firesignal) ~= "function"
	then
		return
	end
	self._activeHatchMode = "eventEgg"
	self._player:SetAttribute("AutoLuck", false)
	firesignal(luckButton.MouseButton1Click)
	self._eventHatchRequests += 1
	self._lastAction = "Opening Pet Event egg"
	task.delay(0.6, function()
		if self:_automationCurrent("eventEgg", generation) and self._activeHatchMode == "eventEgg" then
			self:_resetHatch()
			if self._automation.hatch == true then
				self._player:SetAttribute("AutoLuck", true)
				self._nextAutomationAt.hatch = 0
			end
		end
	end)
end

function Runtime:_rebirthOnce()
	self._rebirthRemote:FireServer()
	self._rebirthRequests += 1
	self._lastAction = "Checking rebirth"
end

function Runtime:_automationCurrent(name: string, generation: number): boolean
	return not self._destroyed and self._automation[name] == true and self._automationGeneration[name] == generation
end

function Runtime:_machineBatch(data: any, kind: string): ({ [string]: boolean }?, string?)
	if type(data) ~= "table" then
		return nil, nil
	end
	local groups: { [string]: { string } } = {}
	for _, poolName in ipairs({ "freepool", "racepool" }) do
		local pool = data[poolName]
		if type(pool) == "table" then
			for uuid, petInfo in pairs(pool) do
				if type(uuid) == "string" and type(petInfo) == "table" and type(petInfo.id) == "string" then
					local isGolden = petInfo.golden == true
					local isRainbow = petInfo.rainbow == true
					local correctKind = if kind == "gold"
						then not isGolden and not isRainbow
						else isGolden and not isRainbow
					local rarityOk, rarity = pcall(self._petHelper.getPetRarity, petInfo.id)
					if correctKind and rarityOk and rarity ~= "Exclusive" then
						local signature = table.concat({ petInfo.id, tostring(tonumber(petInfo.star) or 0) }, "|")
						local group = groups[signature]
						if group == nil then
							group = {}
							groups[signature] = group
						end
						table.insert(group, uuid)
					end
				end
			end
		end
	end

	local signatures = {}
	for signature, group in pairs(groups) do
		if #group >= PET_MACHINE_INPUTS then
			table.insert(signatures, signature)
		end
	end
	table.sort(signatures)
	local signature = signatures[1]
	if signature == nil then
		return nil, nil
	end
	local group = groups[signature]
	table.sort(group)
	local selection = {}
	for index = 1, PET_MACHINE_INPUTS do
		selection[group[index]] = true
	end
	return selection, signature
end

function Runtime:_convertPetMachine(
	name: string,
	generation: number,
	kind: string,
	remote: any,
	counterName: string,
	label: string
)
	local now = os.clock()
	if now < self._nextPetMutationAt then
		self._nextAutomationAt[name] = self._nextPetMutationAt
		return
	end
	local data = self._petDataRemote:InvokeServer()
	if not self:_automationCurrent(name, generation) then
		return
	end
	local selection = self:_machineBatch(data, kind)
	if selection == nil then
		return
	end

	self._nextPetMutationAt = os.clock() + REMOTE_SETTLE_TIME
	local invokeOk, converted = pcall(remote.InvokeServer, remote, selection)
	if not invokeOk then
		error(converted, 0)
	end
	if converted ~= true then
		self._nextAutomationAt[name] = os.clock() + 10
		self._lastAction = label .. " machine rejected batch"
		return
	end
	self._nextAutomationAt[name] = os.clock() + AUTOMATION_INTERVALS[name]
	self[counterName] += 1
	self._lastAction = label .. " pet crafted at 100%"
end

function Runtime:_goldReserve(data: any): { [string]: boolean }
	local groups: { [string]: { string } } = {}
	for _, poolName in ipairs({ "freepool", "racepool" }) do
		local pool = if type(data) == "table" then data[poolName] else nil
		if type(pool) == "table" then
			for uuid, petInfo in pairs(pool) do
				if
					type(uuid) == "string"
					and type(petInfo) == "table"
					and type(petInfo.id) == "string"
					and petInfo.golden ~= true
					and petInfo.rainbow ~= true
				then
					local rarityOk, rarity = pcall(self._petHelper.getPetRarity, petInfo.id)
					if rarityOk and rarity ~= "Exclusive" then
						local signature = table.concat({ petInfo.id, tostring(tonumber(petInfo.star) or 0) }, "|")
						local group = groups[signature]
						if group == nil then
							group = {}
							groups[signature] = group
						end
						table.insert(group, uuid)
					end
				end
			end
		end
	end

	local selectedGroup = nil
	local selectedSignature = nil
	for signature, group in pairs(groups) do
		if
			#group < PET_MACHINE_INPUTS
			and (selectedGroup == nil or #group > #selectedGroup or (#group == #selectedGroup and signature < selectedSignature))
		then
			selectedGroup = group
			selectedSignature = signature
		end
	end
	local reserve = {}
	for _, uuid in ipairs(selectedGroup or {}) do
		reserve[uuid] = true
	end
	return reserve
end

function Runtime:_autoDeletePets(generation: number)
	local now = os.clock()
	if now < self._nextPetMutationAt then
		self._nextAutomationAt.deletePets = self._nextPetMutationAt
		return
	end
	local inventory = self._petInventoryRemote:InvokeServer()
	if not self:_automationCurrent("deletePets", generation) then
		return
	end
	local capacity = if type(inventory) == "table" then tonumber(inventory.total) else nil
	if capacity == nil or capacity <= 0 then
		return
	end
	local data = self._petDataRemote:InvokeServer()
	if not self:_automationCurrent("deletePets", generation) or type(data) ~= "table" then
		return
	end
	local petCount = 0
	for _, poolName in ipairs({ "freepool", "racepool" }) do
		local pool = data[poolName]
		if type(pool) == "table" then
			for _ in pairs(pool) do
				petCount += 1
			end
		end
	end
	if petCount < capacity then
		return
	end

	if self._automation.goldPets and self:_machineBatch(data, "gold") ~= nil then
		return
	end
	if self._automation.rainbowPets and self:_machineBatch(data, "rainbow") ~= nil then
		return
	end
	local reserve = if self._automation.goldPets then self:_goldReserve(data) else {}
	local candidates = {}
	for uuid, petInfo in pairs(data.freepool or {}) do
		if
			type(uuid) == "string"
			and type(petInfo) == "table"
			and reserve[uuid] ~= true
			and petInfo.isLock ~= true
			and petInfo.golden ~= true
			and petInfo.rainbow ~= true
			and type(petInfo.id) == "string"
		then
			local rarityOk, rarity = pcall(self._petHelper.getPetRarity, petInfo.id)
			local addOk, add = pcall(self._petHelper.getPetRealAdd, petInfo)
			if rarityOk and rarity ~= "Exclusive" and addOk and finite(add) then
				table.insert(candidates, { uuid = uuid, add = add })
			end
		end
	end
	table.sort(candidates, function(left, right)
		return if left.add == right.add then left.uuid < right.uuid else left.add < right.add
	end)
	local deleteCount = math.min(AUTO_DELETE_BATCH, #candidates)
	if deleteCount == 0 then
		return
	end
	local selection = {}
	for index = 1, deleteCount do
		selection[candidates[index].uuid] = true
	end

	self._nextPetMutationAt = os.clock() + REMOTE_SETTLE_TIME
	self._deletePetsRemote:FireServer(selection)
	task.wait(REMOTE_SETTLE_TIME)
	local refreshed = self._petDataRemote:InvokeServer()
	if
		type(refreshed) ~= "table"
		or type(refreshed.freepool) ~= "table"
		or type(refreshed.racepool) ~= "table"
	then
		self._nextAutomationAt.deletePets = os.clock() + 10
		self._lastAction = "Auto Delete result unavailable"
		return
	end
	local remaining = {}
	for _, poolName in ipairs({ "freepool", "racepool" }) do
		for uuid in pairs(refreshed[poolName]) do
			remaining[uuid] = true
		end
	end
	local removed = 0
	for uuid in pairs(selection) do
		if remaining[uuid] ~= true then
			removed += 1
		end
	end
	if removed == 0 then
		self._nextAutomationAt.deletePets = os.clock() + 10
		self._lastAction = "Auto Delete batch rejected"
		return
	end
	self._nextAutomationAt.deletePets = os.clock() + AUTOMATION_INTERVALS.deletePets
	self._deletedPets += removed
	self._deletePetBatches += 1
	self._lastAction = "Deleted " .. tostring(removed) .. " weakest pets at full inventory"
end

function Runtime:_craftPets(generation: number)
	if os.clock() < self._nextPetMutationAt then
		return
	end
	local data = self._petDataRemote:InvokeServer()
	if not self:_automationCurrent("craftPets", generation) or type(data) ~= "table" then
		return
	end
	local groups = {}
	for _, poolName in ipairs({ "freepool", "racepool" }) do
		local pool = data[poolName]
		if type(pool) == "table" then
			for _, petInfo in pairs(pool) do
				if type(petInfo) == "table" then
					local star = tonumber(petInfo.star) or 0
					if type(petInfo.id) == "string" and star < 3 then
						local isGolden = petInfo.golden == true
						local isRainbow = petInfo.rainbow == true
						local signature = table.concat({
							petInfo.id,
							tostring(star),
							tostring(isGolden),
							tostring(isRainbow),
						}, "|")
						local group = groups[signature]
						if group == nil then
							local rarityOk, rarity = pcall(self._petHelper.getPetRarity, petInfo.id)
							group = {
								count = 0,
								golden = isGolden,
								rainbow = isRainbow,
								machineEligible = rarityOk and rarity ~= "Exclusive",
							}
							groups[signature] = group
						end
						group.count += 1
					end
				end
			end
		end
	end
	for _, group in pairs(groups) do
		if group.count >= 3 and group.machineEligible then
			local reservedForGold = self._automation.goldPets and not group.golden and not group.rainbow
			local reservedForRainbow = self._automation.rainbowPets and group.golden and not group.rainbow
			if reservedForGold or reservedForRainbow then
				return
			end
		end
	end
	for _, group in pairs(groups) do
		if group.count >= 3 then
			self._nextPetMutationAt = os.clock() + REMOTE_SETTLE_TIME
			self._craftPetsRemote:FireServer()
			self._petCraftRequests += 1
			self._lastAction = "Crafting pet stars"
			return
		end
	end
end

function Runtime:_claimAchievements(generation: number)
	local data = self._achievementDataRemote:InvokeServer()
	if not self:_automationCurrent("achievements", generation) then
		return
	end
	if type(data) ~= "table" or type(self._achievementConfig) ~= "table" then
		return
	end
	for category, progress in pairs(data) do
		if type(category) == "string" and type(progress) == "table" then
			local nextLevel = (tonumber(progress.Level) or 0) + 1
			local categoryConfig = self._achievementConfig[category]
			local nextConfig = if type(categoryConfig) == "table" then categoryConfig[nextLevel] else nil
			local record = tonumber(progress.Record) or 0
			local needed = if type(nextConfig) == "table" then tonumber(nextConfig.NeedNumber) else nil
			if needed ~= nil and record >= needed then
				self._claimAchievementRemote:FireServer(category, nextLevel)
				self._achievementClaims += 1
				self._lastAction = "Claiming " .. category .. " achievement"
			end
		end
	end
end

function Runtime:_buyNext(
	name: string,
	generation: number,
	dataRemote: any,
	buyRemote: any,
	equipRemote: any,
	cacheName: string,
	counterName: string
)
	local data = dataRemote:InvokeServer()
	if not self:_automationCurrent(name, generation) then
		return
	end
	if type(data) == "table" then
		self:_cachePurchaseData(name, cacheName, data)
	end
	local id = nextMissingId(data, self._purchaseLimits[name])
	if id == nil then
		return
	end
	local purchaseConfig = self._purchaseConfigs[name]
	local itemConfig = if type(purchaseConfig) == "table"
		then purchaseConfig[id] or purchaseConfig[tonumber(id)]
		else nil
	local price = if type(itemConfig) == "table" then tonumber(itemConfig.Price) else nil
	if price and (tonumber(self._coinValue.Value) or 0) < price then
		self._lastAction = "Waiting for " .. AUTOMATION_LABELS[name] .. " coins"
		return
	end
	self._purchaseRequests[name] += 1
	buyRemote:FireServer(id)
	task.wait(0.3)
	if not self:_automationCurrent(name, generation) then
		return
	end
	local refreshed = dataRemote:InvokeServer()
	if not self:_automationCurrent(name, generation) then
		return
	end
	self:_cachePurchaseData(name, cacheName, refreshed)
	if not ownsId(refreshed, id) then
		return
	end
	equipRemote:FireServer(id)
	self[cacheName] = id
	self[counterName] += 1
	self._lastAction = "Bought and equipped " .. AUTOMATION_LABELS[name]
end

function Runtime:_collectPetEntries(): { any }
	local playerGui = self._player:FindFirstChildOfClass("PlayerGui")
	local main = child(playerGui, "Main")
	local petScreen = child(main, "Pet")
	local petMain = child(petScreen, "Main")
	local info = child(petMain, "Info")
	local rightInfo = child(info, "RightInfo")
	local inventory = child(rightInfo, "ScrollingFrame")
	local equipList = child(child(rightInfo, "PetEquipList"), "Pet")
	local entries = {}
	for _, container in ipairs({ inventory, equipList }) do
		if container then
			for _, item in ipairs(container:GetChildren()) do
				local add = item:IsA("Frame") and item:FindFirstChild("Add") or nil
				if add and add:IsA("ValueBase") and finite(add.Value) then
					table.insert(entries, { id = item.Name, add = add.Value })
				end
			end
		end
	end
	table.sort(entries, function(left, right)
		return if left.add == right.add then left.id < right.id else left.add > right.add
	end)
	return entries
end

function Runtime:_equipBestPets(generation: number)
	local inventoryData = self._petInventoryRemote:InvokeServer()
	if not self:_automationCurrent("equipBestPets", generation) then
		return
	end
	local space = if type(inventoryData) == "table" then tonumber(inventoryData.space) else nil
	if space == nil or space <= 0 then
		return
	end
	local entries = self:_collectPetEntries()
	local selection = {}
	for index = 1, math.min(space, #entries) do
		selection[entries[index].id] = true
	end
	if next(selection) == nil then
		return
	end

	local petData = self._petDataRemote:InvokeServer()
	if not self:_automationCurrent("equipBestPets", generation) then
		return
	end
	local equipped = if type(petData) == "table" then petData.racepool else nil
	local matches = type(equipped) == "table"
	if matches then
		for id in pairs(selection) do
			if equipped[id] == nil then
				matches = false
				break
			end
		end
		if matches then
			for id in pairs(equipped) do
				if selection[id] == nil then
					matches = false
					break
				end
			end
		end
	end
	if matches then
		return
	end
	self._equipBestRemote:FireServer(selection)
	self._equipBestActions += 1
	self._lastAction = "Equipped best pets"
end

function Runtime:_claimTimeRewards(generation: number)
	local data = self._onlineDataRemote:InvokeServer()
	if not self:_automationCurrent("timeRewards", generation) then
		return
	end
	if type(data) ~= "table" or type(data.Reward) ~= "table" or type(self._onlineTimeConfig) ~= "table" then
		return
	end
	local onlineTime = (tonumber(data.PassTime) or 0) + os.time() - (tonumber(data.StartTick) or os.time())
	for index, requiredTime in ipairs(self._onlineTimeConfig) do
		local claimed = data.Reward[index] == true or data.Reward[tostring(index)] == true
		if not claimed and onlineTime >= (tonumber(requiredTime) or math.huge) then
			self._claimOnlineRemote:FireServer(index)
			self._timeRewardClaims += 1
			self._lastAction = "Claiming time reward " .. tostring(index)
		end
	end
end

function Runtime:_runAutomation(name: string, generation: number)
	if name == "hatch" then
		self:_hatchOnce()
	elseif name == "eventEgg" then
		self:_eventEggOnce(generation)
	elseif name == "rebirth" then
		self:_rebirthOnce()
	elseif name == "achievements" then
		self:_claimAchievements(generation)
	elseif name == "trail" then
		self:_buyNext(
			"trail",
			generation,
			self._trailDataRemote,
			self._buyTrailRemote,
			self._equipTrailRemote,
			"_trailIdCache",
			"_trailPurchases"
		)
	elseif name == "splash" then
		self:_buyNext(
			"splash",
			generation,
			self._waterDataRemote,
			self._buyWaterRemote,
			self._equipWaterRemote,
			"_waterIdCache",
			"_splashPurchases"
		)
	elseif name == "food" then
		self:_buyNext(
			"food",
			generation,
			self._foodDataRemote,
			self._buyFoodRemote,
			self._equipFoodRemote,
			"_foodIdCache",
			"_foodPurchases"
		)
	elseif name == "equipBestPets" then
		self:_equipBestPets(generation)
	elseif name == "craftPets" then
		self:_craftPets(generation)
	elseif name == "goldPets" then
		self:_convertPetMachine(
			"goldPets",
			generation,
			"gold",
			self._goldenPetRemote,
			"_goldPetConversions",
			"Golden"
		)
	elseif name == "rainbowPets" then
		self:_convertPetMachine(
			"rainbowPets",
			generation,
			"rainbow",
			self._rainbowPetRemote,
			"_rainbowPetConversions",
			"Rainbow"
		)
	elseif name == "deletePets" then
		self:_autoDeletePets(generation)
	elseif name == "timeRewards" then
		self:_claimTimeRewards(generation)
	end
end

function Runtime:_runAutomationLoop()
	while not self._destroyed do
		local now = os.clock()
		for name, enabled in pairs(self._automation) do
			if enabled and now >= (self._nextAutomationAt[name] or 0) then
				self._nextAutomationAt[name] = now + AUTOMATION_INTERVALS[name]
				local generation = self._automationGeneration[name] or 0
				local ok, automationError = pcall(self._runAutomation, self, name, generation)
				if not ok and not self._destroyed then
					self._lastError = AUTOMATION_LABELS[name] .. " failed: " .. tostring(automationError)
				end
			end
		end
		task.wait(AUTOMATION_TICK)
	end
end

function Runtime:_nextPurchaseInfo(name: string): (string?, number?)
	local id = nextMissingId(self._purchaseData[name], self._purchaseLimits[name])
	if id == nil then
		return nil, nil
	end
	local config = self._purchaseConfigs[name]
	local item = if type(config) == "table" then config[id] or config[tonumber(id)] else nil
	return id, if type(item) == "table" then tonumber(item.Price) else nil
end

function Runtime:_selectedEggStatus(): { [string]: any }
	local eggId = self:_resolveSelectedEgg()
	local config = if type(self._luckConfig) == "table" then self._luckConfig[eggId] else nil
	local rewards = if type(config) == "table" then config.RewardInfo else nil
	local bestPetId = nil
	local bestPetChance = nil
	if type(rewards) == "table" then
		for _, reward in pairs(rewards) do
			if type(reward) == "table" then
				local chance = tonumber(reward.FontChance)
				local petId = reward.PetID
				if
					type(petId) == "string"
					and chance ~= nil
					and chance > 0
					and (bestPetChance == nil or chance < bestPetChance)
				then
					bestPetId = petId
					bestPetChance = chance
				end
			end
		end
	end

	local pityTotal = if type(config) == "table" then tonumber(config.Pity) else nil
	local progressData = if type(self._luckData) == "table" then self._luckData[eggId] else nil
	local pityProgress = if type(progressData) == "table"
		then tonumber(progressData.pity or progressData.Pity) or 0
		else 0
	local pityKey = if type(config) == "table" then config.PityReward else nil
	local pityReward = if type(rewards) == "table" and pityKey ~= nil then rewards[pityKey] else nil
	local pityPetId = if type(pityReward) == "table" then pityReward.PetID else nil
	local pityPetChance = if type(pityReward) == "table" then tonumber(pityReward.FontChance) else nil
	local pityRemaining = if pityTotal ~= nil and pityTotal > 0
		then math.max(0, pityTotal - math.min(pityProgress, pityTotal))
		else nil

	return {
		eggId = eggId,
		bestPetId = bestPetId,
		bestPetChance = bestPetChance,
		pityProgress = pityProgress,
		pityTotal = pityTotal,
		pityRemaining = pityRemaining,
		pityPetId = pityPetId,
		pityPetChance = pityPetChance,
		pityRewardsBest = pityPetId ~= nil and pityPetId == bestPetId,
	}
end


function Runtime:Snapshot(): { [string]: any }
	local activeCount = if self._autoEat then 1 else 0
	activeCount += if self._autoJump then 1 else 0
	for _, enabled in pairs(self._automation) do
		if enabled then
			activeCount += 1
		end
	end
	local mode = if activeCount == 0 then "Idle" else tostring(activeCount) .. " active"
	local multiplierText = if self._multiplierApplied then "x1.4" else "Unavailable"
	local multiplierLabel = self._multiplierLabel
	if multiplierLabel and multiplierLabel:IsA("TextLabel") then
		local ok, text = pcall(function()
			return multiplierLabel.Text
		end)
		if ok and type(text) == "string" then
			multiplierText = text
		end
	end
	local eggStatus = self:_selectedEggStatus()
	local nextFoodId, nextFoodPrice = self:_nextPurchaseInfo("food")
	local nextSplashId, nextSplashPrice = self:_nextPurchaseInfo("splash")
	local nextTrailId, nextTrailPrice = self:_nextPurchaseInfo("trail")

	return {
		destroyed = self._destroyed,
		mode = mode,
		autoEat = self._autoEat,
		autoJump = self._autoJump,
		autoHatch = self._automation.hatch,
		autoEventEgg = self._automation.eventEgg,
		autoRebirth = self._automation.rebirth,
		autoAchievements = self._automation.achievements,
		autoBuyTrail = self._automation.trail,
		autoBuySplash = self._automation.splash,
		autoBuyFood = self._automation.food,
		autoEquipBestPets = self._automation.equipBestPets,
		autoCraftPets = self._automation.craftPets,
		autoGoldPets = self._automation.goldPets,
		autoRainbowPets = self._automation.rainbowPets,
		autoDeletePets = self._automation.deletePets,
		autoTimeRewards = self._automation.timeRewards,
		eatInterval = EAT_INTERVAL,
		jumpInterval = JUMP_INTERVAL,
		eatMultiplier = multiplierText,
		multiplierAvailable = self._multiplierFunction ~= nil,
		exp = tonumber(self._expValue.Value) or 0,
		coins = tonumber(self._coinValue.Value) or 0,
		foodId = self._foodIdCache,
		waterId = self._waterIdCache,
		trailId = self._trailIdCache,
		selectedEgg = eggStatus.eggId,
		bestPetId = eggStatus.bestPetId,
		bestPetChance = eggStatus.bestPetChance,
		pityProgress = eggStatus.pityProgress,
		pityTotal = eggStatus.pityTotal,
		pityRemaining = eggStatus.pityRemaining,
		pityPetId = eggStatus.pityPetId,
		pityPetChance = eggStatus.pityPetChance,
		pityRewardsBest = eggStatus.pityRewardsBest,
		nextFoodId = nextFoodId,
		nextFoodPrice = nextFoodPrice,
		nextSplashId = nextSplashId,
		nextSplashPrice = nextSplashPrice,
		nextTrailId = nextTrailId,
		nextTrailPrice = nextTrailPrice,
		eventSpins = self:_eventSpinCount(),
		acceptedEats = self._acceptedEats,
		eatRequests = self._eatRequests,
		jumpAttempts = self._jumpAttempts,
		jumpRewards = self._jumpRewards,
		hatchRequests = self._hatchRequests,
		eventHatchRequests = self._eventHatchRequests,
		petCraftRequests = self._petCraftRequests,
		goldPetConversions = self._goldPetConversions,
		rainbowPetConversions = self._rainbowPetConversions,
		deletedPets = self._deletedPets,
		deletePetBatches = self._deletePetBatches,
		rebirthRequests = self._rebirthRequests,
		achievementClaims = self._achievementClaims,
		trailPurchases = self._trailPurchases,
		splashPurchases = self._splashPurchases,
		foodPurchases = self._foodPurchases,
		trailBuyRequests = self._purchaseRequests.trail,
		equipBestActions = self._equipBestActions,
		timeRewardClaims = self._timeRewardClaims,
		lastEatGain = self._lastEatGain,
		lastJumpReward = self._lastJumpReward,
		lastAction = self._lastAction,
		lastError = self._lastError,
		jumpRetryAfter = math.max(0, self._nextJumpAt - os.clock()),
	}
end

function Runtime:Destroy()
	if self._destroyed then
		return
	end
	local hatchWasEnabled = self._automation.hatch == true or self._automation.eventEgg == true
	self._destroyed = true
	self._autoEat = false
	self._autoJump = false
	for name in pairs(self._automation) do
		self._automation[name] = false
	end
	if hatchWasEnabled then
		self:_stopHatch()
	end
	self._eatGeneration += 1
	self._jumpGeneration += 1
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	self._lastAction = "Unloaded"
end

return Runtime
