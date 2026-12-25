-- Turns two unused items into lime green clothes, in memory:
--   Item_Brick becomes "Camp Hat", with the shape of a woven hat.
--   Item_CharredWood becomes "Camp Top", with the shape of a leafy top.
-- Each takes two Kirskal leaves by hand. F7 reports their state and what every gnome nearby wears.
-- Saves keep the unused items' names. Use a test world.
local api = require("TrollheimAPI")
local TEMPLATE = "Recipe_ImprovisedBandage"
local LIME = {R=0.2, G=1.0, B=0.0, A=1.0}
local CLOTHES = "/Game/Data/Item/Worn/Clothes/"
local TESTS = {
    {name="Camp Hat", item="/Game/Data/Item/Refined/Item_Brick.Item_Brick_C", id="WearProbe_Lime_Hat",
        donor=CLOTHES .. "Item_ClothingHatWoven01_Red.Item_ClothingHatWoven01_Red_C", text="Impossible to lose in the moss."},
    {name="Camp Top", item="/Game/Data/Item/Refined/Item_CharredWood.Item_CharredWood_C", id="WearProbe_Lime_Top",
        donor=CLOTHES .. "Item_ClothingTop01_Blue.Item_ClothingTop01_Blue_C", text="Goes with the hat."},
}
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file = io.open(folder .. "/wear-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[WearProbe] " .. text .. "\n")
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
local function kismet() return assert(live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")), "no Kismet library") end
local function load(reference) return live(kismet():LoadAsset_Blocking(reference)) end
local function tag(value) return value.TagName:ToString() end
local function assetManager() return assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager") end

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
local function kind(part) return short(live(part) and part:GetClass()) end
local function colors(asset)
    local names = {}
    asset.VectorParameters:ForEach(function(key) names[#names+1] = key:get():ToString() end)
    return names
end
local function wearable(class)
    for _, part in ipairs(parts(class:GetCDO())) do
        if kind(part) == "InventoryFragment_Customization" then return part end
    end
end
local function describe(class)
    local item = assert(live(class:GetCDO()), "no defaults for " .. short(class))
    local names = {}
    for _, part in ipairs(parts(item)) do names[#names+1] = kind(part) end
    local text = ("%s '%s' enabled %s | %s"):format(short(class), item.DisplayName:ToString(), tostring(item.bIsEnabled),
        table.concat(names, ", "))
    local part = wearable(class)
    if part then
        local color = load(part.CustomizationParameters)
        text = ("%s | slot %s | shape %s | color %s {%s}"):format(text, tag(part.CustomizationSlot),
            short(load(part.CustomizationMesh)), short(color), color and table.concat(colors(color), ", ") or "")
    end
    return text
end

-- Every garment that a recipe makes, to learn which ones share the same build.
local function census(recipes)
    local names, classes = {}, {}
    for _, recipe in pairs(recipes) do
        local class = live(recipe.OutPutItem)
        if class and not classes[short(class)] and short(class):find("^Item_") and wearable(class) then
            names[#names+1] = short(class); classes[short(class)] = class
        end
    end
    table.sort(names)
    out("%d garments have a recipe", #names)
    for _, name in ipairs(names) do guarded("reading " .. name, function() save("  " .. describe(classes[name])) end) end
end

local function collectionMap(slot)
    local collection = find("/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection")
    local map
    collection.CustomizationParameterAssets:ForEach(function(key, value)
        if tag(key:get()) == slot then map = value:get().Map end
    end)
    return assert(map, "the gnome has no colors for " .. slot), collection
end
local function resolves(id, slot)
    local _, collection = collectionMap(slot)
    return short(load(collection:GetCustomizationParameterAsset(FName(id), {TagName=FName(slot)})))
end

-- The gnome looks colors up by name, so a new color must also be in its collection.
local function addColor(test, part)
    local slot, original = tag(part.CustomizationSlot), assert(load(part.CustomizationParameters), "the garment has no color")
    local names = colors(original)
    assert(#names > 0, "the garment's color has no color values")
    local map = collectionMap(slot)
    local source, listed
    map:ForEach(function(key, value)
        local id = key:get():ToString()
        if id == short(original) then source = value:get() end
        if id == test.id then listed = true end
    end)
    assert(source, short(original) .. " is not in the gnome's colors for " .. slot)
    assert(not listed, test.id .. " is already there")
    save("  copying color " .. short(original))
    local copy = assert(live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(test.id),
        0, 0, false, false, original)), "the color was not copied")
    assetManager():AddLoadedAsset(copy, "WearProbe")
    for _, name in ipairs(names) do save("  setting " .. name); copy.VectorParameters:Add(FName(name), LIME) end
    save("  adding it to the gnome's colors")
    map:Add(FName(test.id), source)
    local entry = map:Find(FName(test.id)):get()
    entry.EntryId = FName(test.id)
    entry.EntryAsset = kismet():Conv_ObjectToSoftObjectReference(copy)
    test.slot = slot
    out("Color %s in %s resolves to %s", test.id, slot, resolves(test.id, slot))
    return copy
end

local function convertItem(test)
    local class, source = find(test.item), find(test.donor)
    out("Before: %s", describe(class))
    out("Copying: %s", describe(source))
    local item, donor = assert(live(class:GetCDO())), assert(live(source:GetCDO()))
    assert(not item.bIsEnabled, "the item is in use")
    local color = addColor(test, assert(wearable(source), "not a garment"))
    local copies = {}
    for i, part in ipairs(parts(donor)) do
        assert(live(part), "the item to copy has an empty part")
        save("  copying part " .. short(part))
        copies[i] = assert(live(StaticConstructObject(part:GetClass(), item,
            FName("WearProbe_" .. i .. "_" .. os.time()), 0, 0, false, false, part)), "a part was not copied")
        if kind(part) == "InventoryFragment_Customization" then
            save("  setting its color")
            copies[i].CustomizationParameters = kismet():Conv_ObjectToSoftObjectReference(color)
        end
    end
    save("  setting parts")
    item.Fragments = donor.Fragments
    item.Fragments:ForEach(function(i, value) value:set(copies[i]) end)
    for i, part in ipairs(parts(item)) do
        assert(part:GetAddress() == copies[i]:GetAddress(), "part " .. i .. " was not replaced")
    end
    save("  setting tags and text")
    item.ItemTags = donor.ItemTags
    item.DisplayName, item.Description = FText(test.name), FText(test.text)
    item.GameplayDescription = donor.GameplayDescription
    item.bIsEnabled = true
    assetManager():AddLoadedAsset(class, "WearProbe")
    out("After: %s", describe(class))
    out("Copied item is still: %s", describe(source))
    return class
end

local function convertRecipe(recipes, class, test)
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
    recipe.OutPutItem, recipe.OutputAmount = class, 1
    assetManager():AddLoadedAsset(recipe, "WearProbe")
    recipe.Enabled = true
    out("Recipe ready in %s: 2 Kirskal leaves make 1 %s", slot, test.name)
end

local function wearers()
    for _, component in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do
        if live(component) and component:GetFullName():find("SprygGnomePlayer", 1, true) then
            local worn = {}
            component.FinalCustomizationDescriptor.CustomizationSlots:ForEach(function(_, value)
                local slot = value:get()
                worn[#worn+1] = ("%s=%s/%s"):format(tag(slot.SlotTag):match("[^.]*$"), slot.SlotMesh:ToString(),
                    slot.SlotParameters:ToString())
            end)
            out("  a player wears %s", table.concat(worn, ", "))
        end
    end
end
local function report(reason)
    for _, test in ipairs(TESTS) do
        local class = live(StaticFindObject(test.item))
        out("%s: ready %s | %s", reason, tostring(test.ready == true), class and describe(class) or "not loaded")
        if test.slot then out("  %s resolves to %s", test.id, resolves(test.id, test.slot)) end
    end
    guarded("wearers", wearers)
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
                for _, test in ipairs(TESTS) do
                    guarded(test.name, function()
                        convertRecipe(recipes, convertItem(test), test)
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
