--!strict

local BASE_URL = "https://raw.githubusercontent.com/mrketa/get-fat-to-splash-autofarm/main/"
local EXPORT_NAME = "GetFatToSplash"
local INITIALIZATION_NAME = EXPORT_NAME .. "Initialization"
local initializationEnvironment: any = nil
local initializationToken: any = nil

local function entryError(code: string, detail: any?): never
	if
		initializationEnvironment ~= nil
		and initializationToken ~= nil
		and initializationEnvironment[INITIALIZATION_NAME] == initializationToken
	then
		initializationEnvironment[INITIALIZATION_NAME] = nil
	end
	local suffix = if detail == nil then "" else ":" .. tostring(detail)
	error("Get Fat To Splash loader: " .. code .. suffix, 0)
end

local function loadRemote(fileName: string, chunkName: string): any
	local requestOk, source = pcall(game.HttpGet, game, BASE_URL .. fileName)
	if not requestOk or type(source) ~= "string" then
		entryError("request_failed", fileName)
	end

	local compileOk, chunkOrError, syntaxError = pcall(loadstring, source, chunkName)
	if not compileOk or type(chunkOrError) ~= "function" then
		entryError("compile_failed", syntaxError or chunkOrError or fileName)
	end

	local executeOk, value = pcall(chunkOrError)
	if not executeOk then
		entryError("execute_failed", value)
	end
	return value
end

local environmentOk, environment = pcall(getgenv)
if not environmentOk or type(environment) ~= "table" then
	entryError("environment_unavailable")
end

initializationEnvironment = environment
initializationToken = {}
environment[INITIALIZATION_NAME] = initializationToken

local function ownsInitialization(): boolean
	return environment[INITIALIZATION_NAME] == initializationToken
end

local predecessor = environment[EXPORT_NAME]
if predecessor ~= nil then
	if type(predecessor) ~= "table" or type(predecessor.Destroy) ~= "function" then
		entryError("predecessor_invalid")
	end
	local destroyOk = pcall(predecessor.Destroy, predecessor)
	if not destroyOk then
		entryError("predecessor_destroy_failed")
	end
	if environment[EXPORT_NAME] ~= nil then
		entryError("predecessor_lease_retained")
	end
end

local Library = loadRemote("potassium-ui.lua", "@PotassiumUI")
local Runtime = loadRemote("get_fat_to_splash_runtime.lua", "@GetFatToSplash/runtime")
local Menu = loadRemote("get_fat_to_splash_menu.lua", "@GetFatToSplash/menu")
if type(Library) ~= "table" or type(Library.bootstrap) ~= "function" then
	entryError("ui_bundle_invalid")
end
if type(Runtime) ~= "table" or type(Runtime.new) ~= "function" then
	entryError("runtime_module_invalid")
end
if type(Menu) ~= "table" or type(Menu.new) ~= "function" then
	entryError("menu_module_invalid")
end

local runtimeOk, runtimeOrError = pcall(Runtime.new)
if not runtimeOk or type(runtimeOrError) ~= "table" then
	entryError("runtime_initialization_failed", runtimeOrError)
end
local runtime = runtimeOrError

if not ownsInitialization() then
	pcall(runtime.Destroy, runtime)
	entryError("initialization_superseded")
end

local menuOk, appOrError, menuError = pcall(Menu.new, Library, runtime)
if not menuOk or type(appOrError) ~= "table" then
	pcall(runtime.Destroy, runtime)
	entryError("menu_initialization_failed", menuOk and menuError or appOrError)
end
local app = appOrError

if not ownsInitialization() then
	pcall(app.Destroy, app)
	entryError("initialization_superseded")
end

local menuDestroy = app.Destroy
if type(menuDestroy) ~= "function" then
	pcall(runtime.Destroy, runtime)
	entryError("menu_destroy_contract_missing")
end

function app:Destroy()
	if self._entryDestroying then
		return
	end
	self._entryDestroying = true
	local destroyOk, destroyError = pcall(menuDestroy, self)
	if environment[EXPORT_NAME] == self then
		environment[EXPORT_NAME] = nil
	end
	if not destroyOk then
		error(destroyError, 0)
	end
end

if not ownsInitialization() or environment[EXPORT_NAME] ~= nil then
	pcall(app.Destroy, app)
	entryError("initialization_superseded")
end
environment[EXPORT_NAME] = app
environment[INITIALIZATION_NAME] = nil
return app
