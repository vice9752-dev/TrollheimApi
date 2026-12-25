local diag = require("TrollheimAPI.diagnostics")
local api = require("TrollheimAPI")
TrollheimCheckRequirementsV1 = api.checkRequirements
TrollheimHudNotifyV1 = api.hud.notify
local worldBridge = require("TrollheimAPI.world_data").bridge
TrollheimWorldDataV1 = worldBridge.call
local scope = api.scope()
if worldBridge.cleanup then
    ExecuteInGameThreadWithDelay(1000, function()
        local ok, err = pcall(worldBridge.cleanup)
        if not ok then print("[TrollheimRuntime] World data cleanup failed: " .. tostring(err) .. "\n") end
    end)
end
local source = debug.getinfo(1, "S").source:gsub("\\", "/")
local mods = assert(source:match("^@(.*/)TrollheimRuntime/Scripts/main%.lua$"))
local function address(obj) return obj and obj:GetAddress() or 0 end
local function flag(value)
    if value == nil then return -1 end
    return value and 1 or 0
end
local function appendMembers(args, members)
    for _, member in ipairs(members) do
        local i = #args
        args[i+1], args[i+2], args[i+3] = member.name, member.id or -1, flag(member.isLocal)
    end
end

local observers, closed = {}, false
local function attach(id, generation)
    assert(type(id) == "string" and #id <= 64 and id:match("^[A-Za-z][A-Za-z0-9_%-]*$"), "invalid native observer ID")
    assert(generation == true or (math.type(generation) == "integer" and generation > 0), "invalid native observer registration")
    local identity = id:lower()
    local previous = observers[identity]
    if previous and previous.generation == generation then return end
    local path = mods .. id .. "/dlls/main.dll"
    local options = assert(package.loadlib(path, "TrollheimObserveOptionsV1"))
    local deliver = assert(package.loadlib(path, "TrollheimObserveFrameV1"))
    local ms, pack, party, map, requested, alive, playerIdentity, timeOfDay, partyChanges, quests, partyDeltas = options(generation)
    if ms == false then return end
    assert(ms, pack)
    local names = {}
    for name in requested:gmatch("%S+") do names[#names+1] = name end
    local entry = {generation=generation}
    entry.stop = diag.call(id,"observe.attach","call",api.observe,{intervalMs=ms, inventory=pack, party=party, map=map, components=names,
                        alive=alive, timeOfDay=timeOfDay, partyChanges=partyChanges, quests=quests, partyDeltas=partyDeltas}, function(frame)
        if observers[identity] ~= entry then return end
        local s, inv = frame.session, frame.inventory
        local args = {s.phase, frame.worldChanged, frame.playerChanged, address(s.world),
            address(s.controller), address(s.pawn), frame.authority == nil and -1 or (frame.authority and 1 or 0),
            inv ~= nil, inv and inv.count or 0, inv and inv.weight or 0, inv and inv.full or false}
        if alive then args[#args+1] = frame.alive == nil and -1 or (frame.alive and 1 or 0) end
        if timeOfDay then
            local t = frame.timeOfDay
            args[#args+1] = t and t.fraction or -1
            args[#args+1] = t and t.daysPassed or 0
            args[#args+1] = t and t.dayLengthSeconds or 0
        end
        if partyChanges then
            args[#args+1] = frame.partyChanged == nil and -1 or (frame.partyChanged and 1 or 0)
        end
        if quests then
            local snapshot = frame.quests
            local tracked = snapshot and snapshot.tracked
            args[#args+1] = snapshot ~= nil
            args[#args+1] = tracked and tracked.tag or ""
            args[#args+1] = tracked and tracked.title or ""
            args[#args+1] = flag(tracked and tracked.active)
            args[#args+1] = flag(tracked and tracked.completed)
            args[#args+1] = flag(tracked and tracked.readyForTurnIn)
        end
        if partyDeltas then
            local delta = frame.partyDeltas
            args[#args+1] = delta and #delta.joined or -1
            args[#args+1] = delta and #delta.left or 0
            if delta then
                appendMembers(args, delta.joined)
                appendMembers(args, delta.left)
            end
        end
        for _, name in ipairs(names) do
            args[#args+1] = address(frame.components and frame.components[name])
        end
        for _, player in ipairs(frame.players or {}) do
            local p, uv = player.position, player.uv
            local i = #args
            args[i+1], args[i+2], args[i+3], args[i+4] = player.name, p and p.X or false, p and p.Y or false, p and p.Z or false
            args[i+5], args[i+6] = uv and uv.X or false, uv and uv.Y or false
            if playerIdentity then
                args[i+7] = player.id or -1
                args[i+8] = player.isLocal == nil and -1 or (player.isLocal and 1 or 0)
            end
        end
        local ok, reason
        if generation == true then
            ok, reason = deliver(table.unpack(args))
        else
            ok, reason = deliver(generation, table.unpack(args))
        end
        if not ok then
            if observers[identity] == entry then observers[identity] = nil end
            entry.stop()
            if ok ~= false then error(reason or "Native observer failed", 0) end
        end
    end)
    observers[identity] = entry
    if previous then previous.stop() end
end

local function registerObserver(id, generation)
    if closed then return end
    local ok, reason = pcall(attach, id, generation)
    if not ok then print("[TrollheimRuntime] " .. tostring(id) .. ": " .. tostring(reason) .. "\n") end
end
TrollheimRegisterObserverV1 = registerObserver
local eventRegistry
local function registerEvents(id, generation)
    if closed then return end
    if not eventRegistry then eventRegistry = require("TrollheimAPI.native_events")(api, scope, mods, {}) end
    eventRegistry(id, generation)
end
TrollheimRegisterEventsV1 = registerEvents
scope:defer(function()
    closed = true
    if TrollheimRegisterObserverV1 == registerObserver then TrollheimRegisterObserverV1 = nil end
    if TrollheimRegisterEventsV1 == registerEvents then TrollheimRegisterEventsV1 = nil end
    for _, entry in pairs(observers) do entry.stop() end
    observers = {}
end)
for id, generation in pairs(TrollheimNativeObservers or {}) do
    registerObserver(id, generation)
end
for id, generation in pairs(TrollheimNativeEvents or {}) do
    registerEvents(id, generation)
end
local worldDataRegistry
local function registerWorldData(id, generation)
    if closed then return end
    if not worldDataRegistry then worldDataRegistry = require("TrollheimAPI.native_world_data")(worldBridge, scope, mods) end
    worldDataRegistry(id, generation)
end
TrollheimRegisterWorldDataV1 = registerWorldData
scope:defer(function()
    if TrollheimRegisterWorldDataV1 == registerWorldData then TrollheimRegisterWorldDataV1 = nil end
end)
local pendingWorldData = TrollheimNativeWorldData
TrollheimNativeWorldData = nil
for id, generation in pairs(pendingWorldData or {}) do registerWorldData(id, generation) end
local function declareMod(id, version, label)
    if closed then return end
    local ok, result = pcall(api.multiplayer.declare, {id=id, version=version, label=label})
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] " .. tostring(id) .. ": " .. tostring(result) .. "\n") end
end
TrollheimDeclareModV1 = declareMod
scope:defer(function()
    if TrollheimDeclareModV1 == declareMod then TrollheimDeclareModV1 = nil end
end)
local pendingMods = TrollheimNativeMods
TrollheimNativeMods = nil
for id, mod in pairs(pendingMods or {}) do declareMod(id, mod.version, mod.label) end
do
    local ok, result = pcall(require("TrollheimAPI.multiplayer_session"), api)
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] Multiplayer mod checks unavailable: " .. tostring(result) .. "\n") end
end
local function addColor(mod, id, slot, color)
    if closed then return end
    local ok, result = pcall(api.cosmetics.addColor, {mod=mod, id=id, slot=slot, color=color})
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] " .. tostring(mod) .. ": " .. tostring(result) .. "\n") end
end
TrollheimAddColorV1 = addColor
scope:defer(function()
    if TrollheimAddColorV1 == addColor then TrollheimAddColorV1 = nil end
end)
local pendingColors = TrollheimNativeColors
TrollheimNativeColors = nil
for _, color in ipairs(pendingColors or {}) do addColor(table.unpack(color)) end
do
    local ok, result = pcall(require("TrollheimAPI.cosmetics_session"), api)
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] Custom colors unavailable: " .. tostring(result) .. "\n") end
end
local function addItem(item)
    if closed then return end
    local ok, result = pcall(api.items.add, item)
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] " .. tostring(item.mod) .. ": " .. tostring(result) .. "\n") end
end
TrollheimAddItemV1 = addItem
scope:defer(function()
    if TrollheimAddItemV1 == addItem then TrollheimAddItemV1 = nil end
end)
local pendingItems = TrollheimNativeItems
TrollheimNativeItems = nil
for _, item in ipairs(pendingItems or {}) do addItem(item) end
local function addBuilding(building)
    if closed then return end
    local ok, result = pcall(api.buildings.add, building)
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] " .. tostring(building.mod) .. ": " .. tostring(result) .. "\n") end
end
TrollheimAddBuildingV1 = addBuilding
scope:defer(function()
    if TrollheimAddBuildingV1 == addBuilding then TrollheimAddBuildingV1 = nil end
end)
local pendingBuildings = TrollheimNativeBuildings
TrollheimNativeBuildings = nil
for _, building in ipairs(pendingBuildings or {}) do addBuilding(building) end
local function addRecipe(recipe)
    if closed then return end
    local ok, result = pcall(api.recipes.add, recipe)
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] " .. tostring(recipe.mod) .. ": " .. tostring(result) .. "\n") end
end
TrollheimAddRecipeV1 = addRecipe
scope:defer(function()
    if TrollheimAddRecipeV1 == addRecipe then TrollheimAddRecipeV1 = nil end
end)
local pendingRecipes = TrollheimNativeRecipes
TrollheimNativeRecipes = nil
for _, recipe in ipairs(pendingRecipes or {}) do addRecipe(recipe) end
do
    local ok, result = pcall(require("TrollheimAPI.recipes_session"), api)
    if ok then scope:defer(result)
    else print("[TrollheimRuntime] Custom items, buildings and recipes unavailable: " .. tostring(result) .. "\n") end
end
ModRef.OnUnload = function()
    if worldBridge.stop then worldBridge.stop() end
    scope:close()
end
