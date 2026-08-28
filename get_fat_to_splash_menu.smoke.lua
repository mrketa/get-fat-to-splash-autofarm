--!strict

local environment = getgenv()
local source = assert(readfile("get-fat-to-splash/get_fat_to_splash_entry.lua"))
local chunk = assert(loadstring(source, "@GetFatToSplash/entry"))
local app = chunk()

assert(type(app) == "table", "smoke: app missing")
assert(type(app.Destroy) == "function", "smoke: Destroy missing")
assert(type(app.Runtime) == "table" and type(app.Runtime.Snapshot) == "function", "smoke: runtime missing")
assert(type(app.Controls) == "table", "smoke: controls missing")
local expectedControls = {
	"AutoEat",
	"AutoJump",
	"AutoHatch",
	"HatchEgg",
	"AutoEventEgg",
	"AutoCraftPets",
	"AutoGoldPets",
	"AutoRainbowPets",
	"AutoDeletePets",
	"AutoRebirth",
	"AutoAchievements",
	"AutoBuyTrail",
	"AutoBuySplash",
	"AutoBuyFood",
	"AutoEquipBestPets",
	"AutoTimeRewards",
}
for _, name in ipairs(expectedControls) do
	assert(app.Controls[name] ~= nil, "smoke: missing toggle " .. name)
end
assert(app.Controls.EatInterval == nil and app.Controls.JumpInterval == nil, "smoke: interval controls must be removed")
assert(app.Controls.EatOnce == nil and app.Controls.JumpOnce == nil, "smoke: manual action controls must be removed")
assert(app.Runtime.GetLimits == nil, "smoke: obsolete limits API must be removed")
assert(
	app.Runtime.SetEatInterval == nil and app.Runtime.SetJumpInterval == nil,
	"smoke: interval setters must be removed"
)

local expectedSetters = {
	"SetAutoHatch",
	"SetAutoEventEgg",
	"SetAutoCraftPets",
	"SetAutoGoldPets",
	"SetAutoRainbowPets",
	"SetAutoDeletePets",
	"SetSelectedEgg",
	"GetEggCatalog",
	"SetAutoRebirth",
	"SetAutoAchievements",
	"SetAutoBuyTrail",
	"SetAutoBuySplash",
	"SetAutoBuyFood",
	"SetAutoEquipBestPets",
	"SetAutoTimeRewards",
}
for _, name in ipairs(expectedSetters) do
	assert(type(app.Runtime[name]) == "function", "smoke: missing runtime setter " .. name)
end

local snapshot = app.Runtime:Snapshot()
assert(snapshot.destroyed == false, "smoke: runtime unexpectedly destroyed")
assert(snapshot.autoEat == false and snapshot.autoJump == false, "smoke: farm automation must never auto-start")
assert(
	snapshot.autoHatch == false
		and snapshot.autoEventEgg == false
		and snapshot.autoCraftPets == false
		and snapshot.autoGoldPets == false
		and snapshot.autoRainbowPets == false
		and snapshot.autoDeletePets == false
		and snapshot.autoRebirth == false
		and snapshot.autoAchievements == false
		and snapshot.autoBuyTrail == false
		and snapshot.autoBuySplash == false
		and snapshot.autoBuyFood == false
		and snapshot.autoEquipBestPets == false
		and snapshot.autoTimeRewards == false,
	"smoke: added automation must never auto-start"
)
assert(snapshot.eatRequests == 0 and snapshot.jumpAttempts == 0, "smoke: farm counters must start at zero")
assert(
	snapshot.hatchRequests == 0
		and snapshot.eventHatchRequests == 0
		and snapshot.petCraftRequests == 0
		and snapshot.goldPetConversions == 0
		and snapshot.rainbowPetConversions == 0
		and snapshot.deletedPets == 0
		and snapshot.deletePetBatches == 0
		and snapshot.rebirthRequests == 0
		and snapshot.achievementClaims == 0
		and snapshot.trailPurchases == 0
		and snapshot.splashPurchases == 0
		and snapshot.foodPurchases == 0
		and snapshot.equipBestActions == 0
		and snapshot.timeRewardClaims == 0,
	"smoke: added automation counters must start at zero"
)
assert(
	type(snapshot.foodId) == "string" and type(snapshot.waterId) == "string" and type(snapshot.trailId) == "string",
	"smoke: active upgrades missing"
)
assert(type(snapshot.selectedEgg) == "string", "smoke: selected egg missing")
assert(
	type(snapshot.bestPetId) == "string"
		and type(snapshot.bestPetChance) == "number"
		and type(snapshot.pityProgress) == "number"
		and type(snapshot.pityTotal) == "number"
		and type(snapshot.pityRemaining) == "number"
		and type(snapshot.pityPetId) == "string"
		and type(snapshot.pityRewardsBest) == "boolean",
	"smoke: selected egg best-pet or pity data missing"
)
for _, nextUpgrade in ipairs({
	{ id = snapshot.nextFoodId, price = snapshot.nextFoodPrice },
	{ id = snapshot.nextSplashId, price = snapshot.nextSplashPrice },
	{ id = snapshot.nextTrailId, price = snapshot.nextTrailPrice },
}) do
	assert(
		(nextUpgrade.id == nil and nextUpgrade.price == nil)
			or (type(nextUpgrade.id) == "string" and type(nextUpgrade.price) == "number"),
		"smoke: next upgrade id/price pair invalid"
	)
end
local eggCatalog = app.Runtime:GetEggCatalog()
assert(#eggCatalog > 0, "smoke: coin egg catalog missing")
for _, egg in ipairs(eggCatalog) do
	assert(
		type(egg.id) == "string" and type(egg.name) == "string" and type(egg.price) == "number",
		"smoke: invalid egg catalog entry"
	)
end
assert(snapshot.eatInterval == 0.36 and snapshot.jumpInterval == 8, "smoke: fixed fastest cadences changed")
assert(snapshot.multiplierAvailable == true, "smoke: x1.4 multiplier hook unavailable")
assert(snapshot.mode == "Idle", "smoke: initial mode must be Idle")
assert(environment.GetFatToSplash == app, "smoke: exported app lease missing")

return {
	ok = true,
	mode = snapshot.mode,
	eatInterval = snapshot.eatInterval,
	jumpInterval = snapshot.jumpInterval,
	multiplierAvailable = snapshot.multiplierAvailable,
	foodId = snapshot.foodId,
	waterId = snapshot.waterId,
	trailId = snapshot.trailId,
	selectedEgg = snapshot.selectedEgg,
	eventSpins = snapshot.eventSpins,
	eggChoices = #eggCatalog,
	controls = #expectedControls,
	goldPetConversions = snapshot.goldPetConversions,
	rainbowPetConversions = snapshot.rainbowPetConversions,
	deletedPets = snapshot.deletedPets,
	deletePetBatches = snapshot.deletePetBatches,
	bestPet = snapshot.bestPetId,
	bestPetChance = snapshot.bestPetChance,
	pityProgress = snapshot.pityProgress,
	pityTotal = snapshot.pityTotal,
	pityRewardsBest = snapshot.pityRewardsBest,
	nextFood = snapshot.nextFoodId,
	nextFoodPrice = snapshot.nextFoodPrice,
	nextSplash = snapshot.nextSplashId,
	nextSplashPrice = snapshot.nextSplashPrice,
	nextTrail = snapshot.nextTrailId,
	nextTrailPrice = snapshot.nextTrailPrice,
	menuOpen = true,
}
