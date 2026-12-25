-- Turns two unused items into a food and a tool, in memory:
--   Item_BlackberryJam becomes "Camp Snack": parts and food settings of the grilled blueberry, hunger buff changed.
--   Item_Cloth, a plain material, becomes "Camp Axe": the parts of the Flint Axe.
-- Each takes two Kirskal leaves by hand. F7 reports their state. Saves keep the unused items' names.
-- Use a test world.
local api = require("TrollheimAPI")
local TEMPLATE = "Recipe_ImprovisedBandage"
local TESTS = {
    {name="Camp Snack", item="/Game/Data/Item/Boiled/Item_BlackberryJam.Item_BlackberryJam_C",
        donor="/Game/Data/Item/Grilled/Item_Blueberry_Grilled.Item_Blueberry_Grilled_C",
        amount=3, stack=4, food={HungerBuff=7}, text="Sweet, sticky and gone in two bites."},
    {name="Camp Axe", item="/Game/Data/Item/Refined/Item_Cloth.Item_Cloth_C",
        donor="/Game/Data/Item/Wielded/Item_FlintAxe.Item_FlintAxe_C",
        amount=1, text="Tied together by the campfire."},
}
local NUMBERS = {"BurnBuff", "ColdBuff", "HungerBuff", "NourishedBuff", "TraumaBuff", "WarmthBuff", "Tier",
    "TierAdjustment", "ConsumeDuration", "ConsumeDurationAdjustment", "UseManualConsumeDuration",
    "LevelMultiplier", "ShouldGiveDefaultConsumeAbility"}
local LISTS = {"ConsumableEffects", "ConsumableGE"}
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file = io.open(folder .. "/gear-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[GearProbe] " .. text .. "\n")
    save(text)
end
local function guarded(title, fn, ...)
    local ok, reason = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(reason)) end
    return ok
end
local function live(object) return object and object:IsValid() and object or nil end
local function short(object) return live(object) and object:GetFName():ToString() or "none" end
local function find(path)
    return assert(live(StaticFindObject(path)) or live(LoadAsset(path)), "not loaded: " .. path)
end

local function gameRecipes()
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")))
    local result, recipes, count = {}, {}, 0
    library:GetPrimaryAssetObjectList({Name=FName("CraftingRecipe")}, result)
    for _, entry in ipairs(result) do
        local recipe = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(recipe) then recipes[short(recipe)] = recipe; count = count + 1 end
    end
    return recipes, count
end
local function parts(item)
    local list = {}
    item.Fragments:ForEach(function(_, value) list[#list+1] = value:get() end)
    return list
end
local function describe(class, food)
    local item = assert(live(class:GetCDO()), "no defaults for " .. short(class))
    local text = ("%s '%s' enabled %s"):format(short(class), item.DisplayName:ToString(), tostring(item.bIsEnabled))
    for _, part in ipairs(parts(item)) do
        local kind = short(live(part) and part:GetClass())
        text = text .. " | " .. kind
        if kind == "OL_ItemFragment_InventoryData" then
            text = ("%s weight %s stack %s"):format(text, tostring(part.ItemWeight), tostring(part.MaxStackSize))
        end
    end
    if food then
        for _, field in ipairs(NUMBERS) do text = text .. (" | %s=%s"):format(field, tostring(item[field])) end
        for _, field in ipairs(LISTS) do
            local names = {}
            item[field]:ForEach(function(_, value) names[#names+1] = short(value:get()) end)
            text = text .. (" | %s={%s}"):format(field, table.concat(names, ", "))
        end
    end
    return text
end

local function convertItem(test)
    local class, source = find(test.item), find(test.donor)
    out("Before: %s", describe(class, test.food))
    out("Copying: %s", describe(source, test.food))
    local item, donor = assert(live(class:GetCDO())), assert(live(source:GetCDO()))
    assert(not item.bIsEnabled, "the item is in use")
    local copies = {}
    for i, part in ipairs(parts(donor)) do
        assert(live(part), "the item to copy has an empty part")
        save("  copying part " .. short(part))
        copies[i] = assert(live(StaticConstructObject(part:GetClass(), item,
            FName("GearProbe_" .. i .. "_" .. os.time()), 0, 0, false, false, part)), "a part was not copied")
    end
    save("  setting parts")
    item.Fragments = donor.Fragments
    item.Fragments:ForEach(function(i, value) value:set(copies[i]) end)
    for i, part in ipairs(parts(item)) do
        assert(part:GetAddress() == copies[i]:GetAddress(), "part " .. i .. " was not replaced")
    end
    for _, part in ipairs(copies) do
        if test.stack and short(part:GetClass()) == "OL_ItemFragment_InventoryData" then part.MaxStackSize = test.stack end
    end
    save("  setting tags")
    item.ItemTags = donor.ItemTags
    if test.food then
        for _, field in ipairs(NUMBERS) do save("  setting " .. field); item[field] = donor[field] end
        for _, field in ipairs(LISTS) do save("  setting " .. field); item[field] = donor[field] end
        save("  setting CueTag")
        item.CueTag = donor.CueTag
        for field, value in pairs(test.food) do save("  changing " .. field); item[field] = value end
    end
    save("  setting text")
    item.DisplayName, item.Description = FText(test.name), FText(test.text)
    item.GameplayDescription = donor.GameplayDescription
    item.bIsEnabled = true
    local manager = assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager")
    manager:AddLoadedAsset(class, "GearProbe")
    out("After: %s", describe(class, test.food))
    out("Copied item is still: %s", describe(source, test.food))
    return class, manager
end

local function convertRecipe(recipes, class, manager, test)
    local names, template = {}, assert(recipes[TEMPLATE], "no template")
    -- The runtime has taken its slots by now, so the ones still off are free.
    for name, recipe in pairs(recipes) do
        if name:find("^DEPRECATED_Recipe_") and not recipe.Enabled then names[#names+1] = name end
    end
    table.sort(names)
    local slot = assert(names[1], "no free recipe slot")
    local recipe = recipes[slot]
    for _, field in ipairs({"InputItems", "SpecialItems", "SourceTags", "DiscoveryCondition", "CraftingCue",
        "HasCraftTime", "CraftingTime", "OtionalAdditionalOutputItems"}) do recipe[field] = template[field] end
    recipe.OutPutItem, recipe.OutputAmount = class, test.amount
    manager:AddLoadedAsset(recipe, "GearProbe")
    recipe.Enabled = true
    out("Recipe ready in %s: 2 Kirskal leaves make %d %s", slot, test.amount, test.name)
end

local function report(reason)
    for _, test in ipairs(TESTS) do
        local class = live(StaticFindObject(test.item))
        out("%s: ready %s | %s", reason, tostring(test.ready == true), class and describe(class, test.food) or "not loaded")
    end
end

local tries, last = 0, 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, recipes, count = pcall(gameRecipes)
        if ok and count > 100 and count == last then
            -- The runtime chooses its recipe slots first.
            ExecuteInGameThreadWithDelay(5000, function()
                for _, test in ipairs(TESTS) do
                    guarded(test.name, function()
                        local class, manager = convertItem(test)
                        convertRecipe(recipes, class, manager, test)
                        test.ready = true
                    end)
                end
            end)
        elseif tries < 300 then last = ok and count or 0; wait()
        else out("Gave up waiting for recipes") end
    end)
end
RegisterKeyBind(Key.F7, function() ExecuteInGameThread(function() guarded("report", report, "F7") end) end)
ModRef.OnUnload = api.onPlayerReady(function()
    ExecuteInGameThreadWithDelay(5000, function() guarded("report", report, "In the world") end)
end)
out("--- %s started", os.date("%Y-%m-%d"))
wait()
