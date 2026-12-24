-- One instance runs in TrollheimRuntime. The game crafts by asset ID and Lua cannot add IDs, so each
-- custom recipe takes over a game recipe that the developers marked as deprecated and disabled.
local core = require("TrollheimAPI.core")
local diag = require("TrollheimAPI.diagnostics")
local placeItems = require("TrollheimAPI.items_session")
local live = core.live
local unlocks = {start=0, ingredients=1}

local function log(message) print("[TrollheimRuntime] Custom recipes: " .. tostring(message) .. "\n") end
local function short(object) return live(object) and object:GetFName():ToString() or "" end
local function itemName(class) return (short(class):gsub("_C$", "")) end

local function gameRecipes()
    local library = live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary"))
    if not library then return {} end
    local result, list = {}, {}
    library:GetPrimaryAssetObjectList({Name=FName("CraftingRecipe")}, result)
    for _, entry in ipairs(result) do
        local recipe = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(recipe) then list[#list+1] = recipe end
    end
    return list
end

local function read(list, claimed)
    local game = {recipes={}, items={}, pool={}, bySize={}}
    for _, recipe in ipairs(list) do
        local name = short(recipe)
        game.recipes[name] = recipe
        local deprecated = name:lower():find("^deprecated_recipe_") ~= nil
        if deprecated and (claimed[name] or not recipe.Enabled) then game.pool[#game.pool+1] = name end
        -- A rewritten recipe no longer describes the game's own data.
        if not deprecated then
            local output = live(recipe.OutPutItem)
            if output then game.items[itemName(output)] = output end
            recipe.InputItems:ForEach(function(_, value)
                local class = live(value:get().ItemId)
                if class then game.items[itemName(class)] = class end
            end)
            local size = #recipe.InputItems
            if not game.bySize[size] or name < short(game.bySize[size]) then game.bySize[size] = recipe end
            if #recipe.OtionalAdditionalOutputItems == 0 then game.plain = game.plain or recipe end
            if #recipe.SpecialItems == 0 then game.common = game.common or recipe end
        end
    end
    table.sort(game.pool)
    return game
end

-- Saves and other players refer to the slot. The same set of mods must always get the same slots.
local function assign(list, pool)
    local sorted, result, used = {}, {}, {}
    for _, recipe in ipairs(list) do
        sorted[#sorted+1] = {key=(recipe.mod .. "/" .. recipe.id):lower(), recipe=recipe}
    end
    table.sort(sorted, function(a, b) return a.key < b.key end)
    for index, entry in ipairs(sorted) do
        if index <= #pool then
            local hash = 0
            for i = 1, #entry.key do hash = (hash * 31 + entry.key:byte(i)) % 2147483647 end
            local at = hash % #pool + 1
            while used[at] do at = at % #pool + 1 end
            used[at] = true
            entry.slot = pool[at]
        end
        result[#result+1] = entry
    end
    return result
end

local function resolve(game, custom, recipe)
    local function item(name)
        if name:find("/", 1, true) then return assert(custom[name:lower()], "no mod added the item " .. name) end
        return assert(game.items[name], "no game recipe uses the item " .. name)
    end
    local plan = {output=item(recipe.output), inputs={}}
    plan.like = assert(game.recipes[recipe.like], "the game has no recipe " .. recipe.like)
    assert(itemName(plan.like.OutPutItem):find("^Item_"), recipe.like .. " makes a building, not an item")
    for name, amount in pairs(recipe.inputs) do plan.inputs[#plan.inputs+1] = {name=name, class=item(name), amount=amount} end
    table.sort(plan.inputs, function(a, b) return a.name < b.name end)
    plan.shape = assert(game.bySize[#plan.inputs], "no game recipe has " .. #plan.inputs .. " inputs")
    assert(game.plain and game.common, "the game's recipes have an unexpected layout")
    return plan
end

local function write(slot, recipe, plan)
    -- Copy a list of the right length, then change its entries in place.
    slot.InputItems = plan.shape.InputItems
    local count = 0
    slot.InputItems:ForEach(function(index, value)
        local entry, input = value:get(), plan.inputs[index]
        entry.ItemId = input.class
        entry.Amount = input.amount
        count = count + 1
    end)
    assert(count == #plan.inputs, "the ingredient list was not copied")
    slot.SourceTags = plan.like.SourceTags
    slot.CraftingCue = plan.like.CraftingCue
    slot.HasCraftTime = plan.like.HasCraftTime
    slot.CraftingTime = plan.like.CraftingTime
    slot.SpecialItems = plan.common
    slot.OtionalAdditionalOutputItems = plan.plain
    slot.DiscoveryCondition = unlocks[recipe.unlock]
    slot.OutPutItem = plan.output
    slot.OutputAmount = recipe.amount
    slot.InputItems:ForEach(function(index, value)
        local entry, input = value:get(), plan.inputs[index]
        assert(entry.ItemId:GetAddress() == input.class:GetAddress() and entry.Amount == input.amount, "an ingredient was not saved")
    end)
    assert(slot.OutPutItem:GetAddress() == plan.output:GetAddress(), "the output was not saved")
end

return function(api)
    local recipes = api.recipes
    local schedule, cancel = diag.timers("recipes")
    local revision, sample, samplePath, loaded, stopped = nil, nil, nil, 0, false
    local reported = {}

    local function report(name, reason)
        if reported[name] == reason then return end
        reported[name] = reason
        if reason then log(name .. ": " .. tostring(reason)) end
    end

    local function refresh(list, current)
        local claimed = recipes._claimed()
        local game = read(list, claimed)
        local manager = assert(live(FindFirstOf("VallhundAssetManager")), "the asset manager is unavailable")
        -- Recipes for existing items still work if custom items cannot be placed.
        local ok, custom = pcall(placeItems, api, game, manager, function(key, reason) report("item " .. key, reason) end)
        report("items", not ok and custom or nil)
        custom = ok and custom or {}
        local entries, ready = assign(recipes.list(), game.pool), 0
        for name in pairs(claimed) do
            if game.recipes[name] then game.recipes[name].Enabled = false end
        end
        for _, entry in ipairs(entries) do
            local ok, reason = pcall(function()
                local slot = assert(entry.slot and game.recipes[entry.slot], "the game has no unused recipe left")
                local plan = resolve(game, custom, entry.recipe)
                plan.common, plan.plain = game.common.SpecialItems, game.plain.OtionalAdditionalOutputItems
                claimed[entry.slot] = true
                recipes._claim(claimed)
                write(slot, entry.recipe, plan)
                -- The edits only exist in memory. Keep the game from unloading them.
                manager:AddLoadedAsset(slot, "TrollheimAPI")
                slot.Enabled = true
            end)
            if ok then ready = ready + 1; report(entry.key, nil)
            else report(entry.key, reason) end
        end
        revision, sample = current, core.weakObject(list[1])
        samplePath = list[1]:GetFullName():match("%s(.+)$")
        local count = 0
        for _ in pairs(custom) do count = count + 1 end
        log(ready .. " ready, with " .. count .. " custom items")
    end

    local timer = schedule(1000, function()
        local recipeSerial, itemSerial = recipes._revision(), api.items._revision()
        if stopped or not (recipeSerial or itemSerial) then return end
        local current = (recipeSerial or "") .. "/" .. (itemSerial or "")
        if current == revision then
            local object = live(StaticFindObject(samplePath))
            if object and (not sample or core.weakMatches(sample, object)) then return end
            revision, loaded = nil, 0
        end
        local list = gameRecipes()
        -- The game may still be loading. Wait until the count holds for a second.
        if #list == 0 or #list ~= loaded then loaded = #list; return end
        local ok, reason = pcall(refresh, list, current)
        if not ok then revision, loaded = nil, 0; report("update", reason) end
    end)

    return function()
        if stopped then return end
        stopped = true
        cancel(timer)
    end
end
