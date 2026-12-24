-- Turns the unused item Item_Yarn into a test item, "Camp Bundle", in memory. It gets copies of
-- Item_TwinedRope's parts with its own weight and stack size. Two Kirskal leaves make three by hand.
-- F7 reports its state. Crafted bundles are saved as Item_Yarn. Use a test world.
local ITEM = "/Game/Data/Item/Refined/Item_Yarn.Item_Yarn_C"
local DONOR = "/Game/Data/Item/Refined/Item_TwinedRope.Item_TwinedRope_C"
local SLOT, TEMPLATE = "DEPRECATED_Recipe_BirdsNest", "Recipe_ImprovisedBandage"
local NAME, WEIGHT, STACK = "Camp Bundle", 2, 5
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file = io.open(folder .. "/item-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[ItemProbe] " .. text .. "\n")
    save(text)
end
local function guarded(title, fn, ...)
    local ok, reason = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(reason)) end
    return ok
end
local function live(object) return object and object:IsValid() and object or nil end
local function short(object) return live(object) and object:GetFName():ToString() or "none" end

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

local function parts(defaults)
    local list = {}
    defaults.Fragments:ForEach(function(_, value) list[#list+1] = value:get() end)
    return list
end
local function describe(class)
    local item = assert(live(class:GetCDO()), "no defaults for " .. short(class))
    local text = ("%s '%s' enabled %s"):format(short(class), item.DisplayName:ToString(), tostring(item.bIsEnabled))
    for _, part in ipairs(parts(item)) do
        local kind = short(live(part) and part:GetClass())
        text = text .. " | " .. kind
        if kind == "OL_ItemFragment_InventoryData" then
            text = ("%s weight %s stack %s"):format(text, tostring(part.ItemWeight), tostring(part.MaxStackSize))
        end
    end
    return text
end

-- Items that only switched-off recipes use could become slots for new items.
local function census(recipes)
    local used, unused = {}, {}
    local function visit(recipe, fn)
        fn(recipe.OutPutItem)
        recipe.InputItems:ForEach(function(_, value) fn(value:get().ItemId) end)
    end
    for _, recipe in pairs(recipes) do
        if recipe.Enabled then visit(recipe, function(class) used[short(class)] = true end) end
    end
    for _, recipe in pairs(recipes) do
        if not recipe.Enabled then visit(recipe, function(class)
            local name = short(class)
            if not used[name] and name:find("Item_") then unused[name] = class end
        end) end
    end
    local names = {}
    for name in pairs(unused) do names[#names+1] = name end
    table.sort(names)
    out("%d items are only in switched-off recipes", #names)
    for _, name in ipairs(names) do
        guarded("reading " .. name, function() save("  " .. describe(unused[name])) end)
    end
end

local converted = false
local function convertItem()
    local class = assert(live(StaticFindObject(ITEM)), "the unused item is not loaded")
    local source = assert(live(StaticFindObject(DONOR)), "the item to copy is not loaded")
    out("Before: %s", describe(class))
    out("Copying: %s", describe(source))
    local item, donor = assert(live(class:GetCDO())), assert(live(source:GetCDO()))
    local copies = {}
    for i, part in ipairs(parts(donor)) do
        save("  copying part " .. short(part))
        copies[i] = assert(live(StaticConstructObject(part:GetClass(), item,
            FName("CampBundle_" .. i .. "_" .. os.time()), 0, 0, false, false, part)), "a part was not copied")
    end
    save("  setting parts")
    item.Fragments = donor.Fragments
    item.Fragments:ForEach(function(i, value) value:set(copies[i]) end)
    for i, part in ipairs(parts(item)) do
        assert(part:GetAddress() == copies[i]:GetAddress(), "part " .. i .. " was not replaced")
    end
    save("  setting weight and stack size")
    for _, part in ipairs(copies) do
        if short(part:GetClass()) == "OL_ItemFragment_InventoryData" then
            part.ItemWeight, part.MaxStackSize = WEIGHT, STACK
        end
    end
    save("  setting tags")
    item.ItemTags = donor.ItemTags
    save("  setting text")
    item.DisplayName = FText(NAME)
    item.Description = FText("A tidy bundle of leaves, tied for the road.")
    item.GameplayDescription = FText("Made by a mod.")
    save("  enabling")
    item.bIsEnabled = true
    local manager = assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager")
    manager:AddLoadedAsset(class, "ItemProbe")
    out("After: %s", describe(class))
    out("Copied item is still: %s", describe(source))
    return class, manager
end

local function convertRecipe(recipes, class, manager)
    local recipe, template = assert(recipes[SLOT], "no recipe slot"), assert(recipes[TEMPLATE], "no template")
    assert(not recipe.Enabled, "the recipe slot is in use")
    for _, field in ipairs({"InputItems", "SpecialItems", "SourceTags", "DiscoveryCondition", "CraftingCue",
        "HasCraftTime", "CraftingTime", "OtionalAdditionalOutputItems"}) do recipe[field] = template[field] end
    recipe.OutPutItem, recipe.OutputAmount = class, 3
    manager:AddLoadedAsset(recipe, "ItemProbe")
    recipe.Enabled = true
    out("Recipe ready: 2 Kirskal leaves make 3 %s", NAME)
end

local function report(reason)
    local class = live(StaticFindObject(ITEM))
    if not class then out("%s: the item is no longer loaded", reason); return end
    out("%s: converted %s | %s", reason, tostring(converted), describe(class))
    guarded("game's own reading", function()
        local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_InventoryFunctionLibrary")))
        out("  the game reads weight %s", tostring(library:GetItemDefinitionWeight(class)))
    end)
end

local tries, last = 0, 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, recipes, count = pcall(gameRecipes)
        if ok and count > 100 and count == last then
            -- The runtime chooses its recipe slots first.
            ExecuteInGameThreadWithDelay(5000, function()
                guarded("list", census, recipes)
                guarded("item", function()
                    local class, manager = convertItem()
                    convertRecipe(recipes, class, manager)
                    converted = true
                end)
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
