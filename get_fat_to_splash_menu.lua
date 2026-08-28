--!strict

local Menu = {}

local NUMBER_SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function formatNumber(value: any): string
	local number = tonumber(value) or 0
	local absolute = math.abs(number)
	if absolute < 1000 then
		return if number % 1 == 0 then tostring(math.floor(number)) else string.format("%.1f", number)
	end
	local group = 0
	while absolute >= 1000 and group < #NUMBER_SUFFIXES do
		number /= 1000
		absolute /= 1000
		group += 1
	end
	if absolute >= 1000 then
		return string.format("%.2e", tonumber(value) or 0)
	end
	return string.format("%.2f%s", number, NUMBER_SUFFIXES[group])
end

local function formatPrice(id: any, price: any): string
	if id == nil then
		return "Maxed"
	end
	if tonumber(price) == nil then
		return tostring(id) .. " · price unavailable"
	end
	return string.format("%s · %s Coins", tostring(id), formatNumber(price))
end

local function formatChance(chance: any): string
	local number = tonumber(chance)
	return if number == nil then "unknown" else string.format("%.2f%%", number)
end

function Menu.new(Library: any, runtime: any): (any?, any?)
	assert(type(Library) == "table" and type(Library.bootstrap) == "function", "Potassium UI 1.x is required")
	assert(type(runtime) == "table" and type(runtime.Snapshot) == "function", "Get Fat To Splash runtime is required")

	local ui, window, bootstrapError = Library.bootstrap({
		Library = {
			Name = "GetFatToSplashPotassium",
			Persistence = {
				folder = "GetFatToSplash",
			},
			configName = "default",
		},
		Window = {
			Id = "get-fat-to-splash",
			Title = "Get Fat To Splash",
			MenuKey = Enum.KeyCode.Delete,
			StartOpen = true,
			StatusBadge = { Text = "Idle", Tone = "neutral" },
		},
	})
	if ui == nil or window == nil then
		return nil, bootstrapError
	end

	local eggChoices = {}
	local eggByChoice = {}
	local defaultEggChoice = nil
	local initialSnapshot = runtime:Snapshot()
	for _, egg in ipairs(runtime:GetEggCatalog()) do
		local choice = string.format("%s · %s · %s Coins", egg.id, egg.name, formatNumber(egg.price))
		table.insert(eggChoices, choice)
		eggByChoice[choice] = egg.id
		if egg.id == initialSnapshot.selectedEgg then
			defaultEggChoice = choice
		end
	end
	defaultEggChoice = defaultEggChoice or eggChoices[1]

	local app: any = nil
	local farm = window:Tab({ Id = "farm", Title = "Farm", Icon = "zap" })
	local eating = farm:Section({ Id = "eating", Title = "Eating", Side = "Left" })
	local autoEat = eating:Toggle({
		Id = "auto-eat",
		Title = "Auto Eat · x1.4",
		Description = "Pins the click boost at x1.4 and eats at the fastest verified server cadence.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoEat(value)
		end,
	})

	local jumping = farm:Section({ Id = "jumping", Title = "Jump rewards", Side = "Right" })
	local autoJump = jumping:Toggle({
		Id = "auto-jump",
		Title = "Auto Jump · 8s",
		Description = "Claims at the fastest verified cooldown without early retries resetting it.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoJump(value)
		end,
	})

	local progress = window:Tab({ Id = "progress", Title = "Progress", Icon = "target" })
	local progression = progress:Section({ Id = "progression", Title = "Progression", Side = "Left" })
	local autoRebirth = progression:Toggle({
		Id = "auto-rebirth",
		Title = "Auto Rebirth",
		Description = "Rebirths as soon as the server accepts the current experience total.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoRebirth(value)
		end,
	})
	local autoAchievements = progression:Toggle({
		Id = "auto-achievements",
		Title = "Auto Claim Achievements",
		Description = "Claims every completed next achievement level without touching locked rewards.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoAchievements(value)
		end,
	})
	local autoTimeRewards = progression:Toggle({
		Id = "auto-time-rewards",
		Title = "Auto Claim Time Rewards",
		Description = "Claims ready rewards from the gift box in the top-left HUD.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoTimeRewards(value)
		end,
	})

	local upgrades = progress:Section({ Id = "upgrades", Title = "Auto buy", Side = "Right" })
	local autoBuyFood = upgrades:Toggle({
		Id = "auto-buy-food",
		Title = "Auto Buy Food",
		Description = "Buys and equips the next available food upgrade when affordable.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoBuyFood(value)
		end,
	})
	local nextFoodValue =
		upgrades:KeyValue({ Id = "next-food-price", Label = "Next food", Value = "Loading..." })
	local autoBuySplash = upgrades:Toggle({
		Id = "auto-buy-splash",
		Title = "Auto Buy Splash",
		Description = "Buys and equips the next splash upgrade when affordable.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoBuySplash(value)
		end,
	})
	local nextSplashValue =
		upgrades:KeyValue({ Id = "next-splash-price", Label = "Next splash", Value = "Loading..." })
	local autoBuyTrail = upgrades:Toggle({
		Id = "auto-buy-trail",
		Title = "Auto Buy Trail",
		Description = "Buys and equips the next trail upgrade when affordable.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoBuyTrail(value)
		end,
	})
	local nextTrailValue =
		upgrades:KeyValue({ Id = "next-trail-price", Label = "Next trail", Value = "Loading..." })

	local pets = window:Tab({ Id = "pets", Title = "Pets", Icon = "user" })
	local eggs = pets:Section({ Id = "eggs", Title = "Eggs", Side = "Left" })
	local hatchEgg = eggs:Dropdown({
		Id = "hatch-egg",
		Title = "Hatch Egg",
		Description = "Choose the exact coin egg. Every option shows its one-open price.",
		Choices = eggChoices,
		Default = defaultEggChoice,
		Persist = false,
		Callback = function(value: string)
			local id = eggByChoice[value]
			if id then
				runtime:SetSelectedEgg(id)
			end
		end,
	})
	local autoHatch = eggs:Toggle({
		Id = "auto-hatch",
		Title = "Auto Hatch",
		Description = "Continuously opens the selected egg whenever its coin price is available.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoHatch(value)
		end,
	})
	local autoEventEgg = eggs:Toggle({
		Id = "auto-event-egg",
		Title = "Auto Pet Event Egg",
		Description = "Uses each free Pet Event spin as soon as it becomes available.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoEventEgg(value)
		end,
	})

	local petManagement = pets:Section({ Id = "pet-management", Title = "Pet management", Side = "Right" })
	local autoCraftPets = petManagement:Toggle({
		Id = "auto-craft-pets",
		Title = "Auto Craft Stars",
		Description = "Combines every available group of three matching pets into the next star.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoCraftPets(value)
		end,
	})
	local autoGoldPets = petManagement:Toggle({
		Id = "auto-gold-pets",
		Title = "Auto Gold Pets · 100%",
		Description = "Uses exactly five matching normal non-exclusive pets, so the Gold machine is always at 100%.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoGoldPets(value)
		end,
	})
	local autoRainbowPets = petManagement:Toggle({
		Id = "auto-rainbow-pets",
		Title = "Auto Rainbow Pets · 100%",
		Description = "Uses exactly five matching Golden non-exclusive pets, so the Rainbow machine is always at 100%.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoRainbowPets(value)
		end,
	})
	local autoDeletePets = petManagement:Toggle({
		Id = "auto-delete-pets",
		Title = "Auto Delete 30 at Full",
		Description = "At full inventory, deletes up to 30 weakest unequipped, unlocked normal pets. Machine batches stay protected.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoDeletePets(value)
		end,
	})
	local autoEquipBestPets = petManagement:Toggle({
		Id = "auto-equip-best-pets",
		Title = "Auto Equip Best Pets",
		Description = "Keeps the strongest visible pets equipped for the current slot limit.",
		Default = false,
		Persist = false,
		Callback = function(value: boolean)
			runtime:SetAutoEquipBestPets(value)
		end,
	})

	local petState = pets:Section({ Id = "pet-state", Title = "Pet session", Side = "Full" })
	local selectedEggValue = petState:KeyValue({ Id = "selected-egg", Label = "Selected egg", Value = "Egg1" })
	local bestPetValue = petState:KeyValue({ Id = "best-pet", Label = "Best pet", Value = "Loading..." })
	local bestPetGuaranteeValue =
		petState:KeyValue({ Id = "best-pet-guarantee", Label = "Best guaranteed", Value = "Loading..." })
	local pityValue = petState:KeyValue({ Id = "egg-pity", Label = "Pity", Value = "Loading..." })
	local eventSpinValue = petState:KeyValue({ Id = "event-spins", Label = "Event spins", Value = "0" })
	local hatchRequestValue = petState:KeyValue({ Id = "hatch-requests", Label = "Hatch starts", Value = "0" })
	local eventHatchValue = petState:KeyValue({ Id = "event-hatches", Label = "Event eggs", Value = "0" })
	local petCraftValue = petState:KeyValue({ Id = "pet-crafts", Label = "Craft runs", Value = "0" })
	local goldPetValue = petState:KeyValue({ Id = "gold-pet-conversions", Label = "Gold crafts", Value = "0" })
	local rainbowPetValue =
		petState:KeyValue({ Id = "rainbow-pet-conversions", Label = "Rainbow crafts", Value = "0" })
	local deletedPetValue = petState:KeyValue({ Id = "deleted-pets", Label = "Pets deleted", Value = "0" })
	local deleteBatchValue = petState:KeyValue({ Id = "delete-batches", Label = "Delete batches", Value = "0" })
	local equipBestValue = petState:KeyValue({ Id = "equip-best-actions", Label = "Equip updates", Value = "0" })

	local statusTab = window:Tab({ Id = "status", Title = "Status", Icon = "activity" })
	local live = statusTab:Section({ Id = "live", Title = "Live", Side = "Left" })
	local modeValue = live:KeyValue({ Id = "mode", Label = "Mode", Value = "Idle" })
	local expValue = live:KeyValue({ Id = "experience", Label = "Experience", Value = "0" })
	local coinValue = live:KeyValue({ Id = "coins", Label = "Coins", Value = "0" })
	local foodValue = live:KeyValue({ Id = "food", Label = "Food", Value = "1" })
	local waterValue = live:KeyValue({ Id = "water", Label = "Splash", Value = "1" })
	local trailValue = live:KeyValue({ Id = "trail", Label = "Trail", Value = "1" })
	local multiplierValue = live:KeyValue({ Id = "eat-multiplier", Label = "Eat multiplier", Value = "x1" })
	local actionValue = live:KeyValue({ Id = "last-action", Label = "Last action", Value = "Ready" })
	local errorValue = live:KeyValue({ Id = "last-error", Label = "Last error", Value = "None" })

	local counters = statusTab:Section({ Id = "counters", Title = "Session", Side = "Right" })
	local eatRequestValue = counters:KeyValue({ Id = "eat-requests", Label = "Eat requests", Value = "0" })
	local eatCountValue = counters:KeyValue({ Id = "accepted-eats", Label = "Exp gain events", Value = "0" })
	local jumpAttemptValue = counters:KeyValue({ Id = "jump-attempts", Label = "Jump attempts", Value = "0" })
	local jumpRewardCountValue = counters:KeyValue({ Id = "jump-rewards", Label = "Jump rewards", Value = "0" })
	local rebirthValue = counters:KeyValue({ Id = "rebirth-checks", Label = "Rebirth checks", Value = "0" })
	local achievementValue = counters:KeyValue({ Id = "achievement-claims", Label = "Achievement claims", Value = "0" })
	local foodPurchaseValue = counters:KeyValue({ Id = "food-purchases", Label = "Food purchases", Value = "0" })
	local splashPurchaseValue = counters:KeyValue({ Id = "splash-purchases", Label = "Splash purchases", Value = "0" })
	local trailPurchaseValue = counters:KeyValue({ Id = "trail-purchases", Label = "Trail purchases", Value = "0" })
	local timeRewardValue = counters:KeyValue({ Id = "time-reward-claims", Label = "Time rewards", Value = "0" })

	local lifecycle = statusTab:Section({ Id = "lifecycle", Title = "Lifecycle", Side = "Full" })
	lifecycle:KeyValue({ Id = "fixed-cadence", Label = "Verified cadence", Value = "Eat 0.36s · Jump 8.0s" })
	lifecycle:KeyValue({ Id = "menu-key", Label = "Menu key", Value = "Delete" })

	app = {
		UI = ui,
		Window = window,
		Runtime = runtime,
		Controls = {
			AutoEat = autoEat,
			AutoJump = autoJump,
			AutoHatch = autoHatch,
			HatchEgg = hatchEgg,
			AutoEventEgg = autoEventEgg,
			AutoCraftPets = autoCraftPets,
			AutoGoldPets = autoGoldPets,
			AutoRainbowPets = autoRainbowPets,
			AutoDeletePets = autoDeletePets,
			AutoRebirth = autoRebirth,
			AutoAchievements = autoAchievements,
			AutoBuyTrail = autoBuyTrail,
			AutoBuySplash = autoBuySplash,
			AutoBuyFood = autoBuyFood,
			AutoEquipBestPets = autoEquipBestPets,
			AutoTimeRewards = autoTimeRewards,
		},
		_destroyed = false,
		_pollGeneration = 0,
	}

	lifecycle:Button({
		Id = "unload",
		Title = "Unload",
		Description = "Stop every automation and destroy the menu.",
		Callback = function()
			task.defer(function()
				app:Destroy()
			end)
		end,
	})

	function app:Destroy()
		if self._destroyed then
			return
		end
		self._destroyed = true
		self._pollGeneration += 1
		self.Runtime:Destroy()
		self.UI:Destroy()
	end

	local function updateStatus(snapshot: any)
		modeValue:SetValue(snapshot.mode)
		expValue:SetValue(formatNumber(snapshot.exp))
		coinValue:SetValue(formatNumber(snapshot.coins))
		foodValue:SetValue(tostring(snapshot.foodId))
		waterValue:SetValue(tostring(snapshot.waterId))
		trailValue:SetValue(tostring(snapshot.trailId))
		selectedEggValue:SetValue(snapshot.selectedEgg)
		nextFoodValue:SetValue(formatPrice(snapshot.nextFoodId, snapshot.nextFoodPrice))
		nextSplashValue:SetValue(formatPrice(snapshot.nextSplashId, snapshot.nextSplashPrice))
		nextTrailValue:SetValue(formatPrice(snapshot.nextTrailId, snapshot.nextTrailPrice))
		if snapshot.bestPetId then
			bestPetValue:SetValue(
				string.format("%s · %s / hatch", tostring(snapshot.bestPetId), formatChance(snapshot.bestPetChance))
			)
		else
			bestPetValue:SetValue("Unavailable")
		end
		if snapshot.pityTotal then
			local pityPet = tostring(snapshot.pityPetId or "unknown")
			pityValue:SetValue(
				string.format(
					"%d / %d · next: %s",
					tonumber(snapshot.pityProgress) or 0,
					tonumber(snapshot.pityTotal) or 0,
					pityPet
				)
			)
			if snapshot.pityRewardsBest then
				bestPetGuaranteeValue:SetValue(
					string.format("In %d hatch(es)", tonumber(snapshot.pityRemaining) or 0)
				)
			else
				bestPetGuaranteeValue:SetValue("Not guaranteed by pity")
			end
		else
			pityValue:SetValue("Unavailable")
			bestPetGuaranteeValue:SetValue("No guarantee data")
		end
		eventSpinValue:SetValue(tostring(snapshot.eventSpins))
		multiplierValue:SetValue(snapshot.eatMultiplier)
		actionValue:SetValue(snapshot.lastAction)
		errorValue:SetValue(snapshot.lastError or "None")
		eatRequestValue:SetValue(tostring(snapshot.eatRequests))
		eatCountValue:SetValue(tostring(snapshot.acceptedEats))
		jumpAttemptValue:SetValue(tostring(snapshot.jumpAttempts))
		jumpRewardCountValue:SetValue(tostring(snapshot.jumpRewards))
		hatchRequestValue:SetValue(tostring(snapshot.hatchRequests))
		eventHatchValue:SetValue(tostring(snapshot.eventHatchRequests))
		petCraftValue:SetValue(tostring(snapshot.petCraftRequests))
		goldPetValue:SetValue(tostring(snapshot.goldPetConversions))
		rainbowPetValue:SetValue(tostring(snapshot.rainbowPetConversions))
		deletedPetValue:SetValue(tostring(snapshot.deletedPets))
		deleteBatchValue:SetValue(tostring(snapshot.deletePetBatches))
		equipBestValue:SetValue(tostring(snapshot.equipBestActions))
		rebirthValue:SetValue(tostring(snapshot.rebirthRequests))
		achievementValue:SetValue(tostring(snapshot.achievementClaims))
		foodPurchaseValue:SetValue(tostring(snapshot.foodPurchases))
		splashPurchaseValue:SetValue(tostring(snapshot.splashPurchases))
		trailPurchaseValue:SetValue(tostring(snapshot.trailPurchases))
		timeRewardValue:SetValue(tostring(snapshot.timeRewardClaims))

		local active = snapshot.mode ~= "Idle"
		local tone = if snapshot.lastError then "warning" elseif active then "success" else "neutral"
		window:SetStatusBadge({ Text = snapshot.mode, Tone = tone })
	end

	app._pollGeneration += 1
	local pollGeneration = app._pollGeneration
	task.spawn(function()
		while not app._destroyed and pollGeneration == app._pollGeneration do
			updateStatus(runtime:Snapshot())
			task.wait(0.35)
		end
	end)

	return app, nil
end

return Menu
