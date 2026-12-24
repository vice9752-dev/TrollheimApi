-- Lists every recipe, then turns one disabled recipe into a test recipe in memory:
-- the ingredients of Recipe_ImprovisedBandage make the item of Recipe_MossCloak.
-- F7 reports its state. F6 unlocks it, which the world save remembers. Use a test world.
local TEMPLATE, OUTPUT = "Recipe_ImprovisedBandage", "Recipe_MossCloak"
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

local function save(text)
    local file = io.open(folder .. "/recipe-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[RecipeProbe] " .. text .. "\n")
    save(text)
end
local function guarded(title, fn, ...)
    local ok, reason = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(reason)) end
    return ok
end
local function live(object) return object and object:IsValid() and object or nil end
local function short(object) return live(object) and object:GetFName():ToString() or "none" end
local function tags(container)
    local names = {}
    container.GameplayTags:ForEach(function(_, tag) names[#names+1] = tag:get().TagName:ToString() end)
    return #names > 0 and table.concat(names, " ") or "none"
end
local function inputs(recipe)
    local names = {}
    recipe.InputItems:ForEach(function(_, value)
        local item = value:get()
        names[#names+1] = item.Amount .. "x" .. short(item.ItemId)
    end)
    return table.concat(names, " ")
end
local function describe(recipe)
    return ("%s | enabled %s | discovery %s | sources %s | %s -> %sx%s"):format(short(recipe),
        tostring(recipe.Enabled), tostring(recipe.DiscoveryCondition), tags(recipe.SourceTags),
        inputs(recipe), tostring(recipe.OutputAmount), short(recipe.OutPutItem))
end

-- Only recipes in this list have an ID the game can craft.
local function official()
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")))
    local result, recipes = {}, {}
    library:GetPrimaryAssetObjectList({Name=FName("CraftingRecipe")}, result)
    for _, entry in ipairs(result) do
        local recipe = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(recipe) then recipes[#recipes+1] = recipe end
    end
    return recipes
end

local chosen
local function find(name)
    for _, recipe in ipairs(official()) do if short(recipe) == name then return recipe end end
end

local function convert(recipes)
    local byName, disabled, unreachable = {}, {}, {}
    for _, recipe in ipairs(recipes) do
        byName[short(recipe)] = recipe
        if not guarded("reading " .. short(recipe), function()
            save("  " .. describe(recipe))
            if not recipe.Enabled then disabled[#disabled+1] = short(recipe)
            elseif tags(recipe.SourceTags) == "none" then unreachable[#unreachable+1] = short(recipe) end
        end) then return end
    end
    table.sort(disabled); table.sort(unreachable)
    out("%d recipes | disabled %d: %s", #recipes, #disabled, table.concat(disabled, " "))
    out("enabled without a station %d: %s", #unreachable, table.concat(unreachable, " "))
    local template, product = byName[TEMPLATE], byName[OUTPUT]
    assert(template and product, "the template or product recipe is missing")
    assert(#disabled > 0, "the game has no disabled recipe to use")
    local recipe = byName[disabled[1]]
    chosen = disabled[1]
    out("Before: %s", describe(recipe))
    -- One field at a time, so the log shows which edit failed.
    for _, field in ipairs({"InputItems", "SpecialItems", "SourceTags", "DiscoveryCondition", "CraftingCue",
        "HasCraftTime", "CraftingTime", "OtionalAdditionalOutputItems"}) do
        save("  setting " .. field)
        recipe[field] = template[field]
    end
    save("  setting output")
    recipe.OutPutItem = product.OutPutItem
    recipe.OutputAmount = 1
    local manager = live(FindFirstOf("VallhundAssetManager"))
    if manager then manager:AddLoadedAsset(recipe, "RecipeProbe") end
    recipe.Enabled = true
    out("After: %s", describe(recipe))
    out("Template: %s", describe(template))
end

local function tracker()
    local session = api.session()
    for _, item in ipairs(FindAllOf("CraftingRecipeTracker") or {}) do
        local owner = live(item) and live(item:GetOwner())
        if owner and session.controller and (owner:GetAddress() == session.controller:GetAddress()
            or live(session.controller.PlayerState) and owner:GetAddress() == session.controller.PlayerState:GetAddress()) then
            return item
        end
    end
end

local function report(reason)
    if not chosen then out("%s: no recipe was converted", reason); return end
    local recipe = find(chosen)
    if not recipe then out("%s: %s is no longer listed", reason, chosen); return end
    out("%s: %s", reason, describe(recipe))
    guarded("group", function()
        local groups = live(FindFirstOf("CraftingRecipeGroupsSubsystem"))
        if groups then
            out("  group %s | fallback group %s", short(groups:FindRecipeGroupForRecipe(recipe)), short(groups:GetUngroupedRecipeGroup()))
        end
    end)
    guarded("unlocked list", function()
        local progress = live(FindFirstOf("RevelRecipeProgressionComponent"))
        if not progress then out("  no unlocked recipe list"); return end
        local count, known = 0, false
        progress.Recipes.Items:ForEach(function(_, value)
            count = count + 1
            if value:get().Recipe.PrimaryAssetName:ToString() == chosen then known = true end
        end)
        out("  unlocked recipes %d | test recipe unlocked %s", count, tostring(known))
    end)
end

local function unlock()
    local recipe = assert(chosen and find(chosen), "no recipe was converted")
    local item = assert(tracker(), "no recipe tracker for this player")
    out("Unlocking through %s", item:GetFullName())
    item:DiscoverRecipe(recipe:GetPrimaryAssetId())
    ExecuteInGameThreadWithDelay(2000, function() guarded("report", report, "After F6") end)
end

local tries = 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, recipes = pcall(official)
        if ok and #recipes >= 100 then
            out("Recipes ready after %d s", tries)
            guarded("conversion", convert, recipes)
        elseif tries < 300 then wait()
        else out("Gave up: %s", ok and #recipes .. " recipes loaded" or tostring(recipes)) end
    end)
end
RegisterKeyBind(Key.F6, function() ExecuteInGameThread(function() guarded("unlock", unlock) end) end)
RegisterKeyBind(Key.F7, function() ExecuteInGameThread(function() guarded("report", report, "F7") end) end)
ModRef.OnUnload = api.onPlayerReady(function()
    ExecuteInGameThreadWithDelay(5000, function() guarded("report", report, "In the world") end)
end)
out("--- %s started", os.date("%Y-%m-%d"))
wait()
