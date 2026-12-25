-- Tests the new places that Developer/design/unreal/slots adds to the game's own list of assets. It logs
-- which ones the game lists, then fills one of each kind: a bundle, a snack, a table and a wall, each made
-- with a new recipe from two Ground Elder Leaves. They are saved under their new names, which nothing in
-- the game knows once the files are gone. The runtime never gives these places to a mod. Use a test world. F7 reports again.
local api = require("TrollheimAPI")
local parts = require("TrollheimAPI.asset_parts")
local gameItem = require("TrollheimAPI.game_items")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")
local ITEM, BUILDING = "/Game/Data/Item/TrollheimApi/", "/Game/Data/Construction/TrollheimApi/"
local KINDS = {
    {name="Item_Mod", count=400, type="InventoryItemDefinition", folder=ITEM, class="OL_InventoryItemDefinition"},
    {name="Item_ModFood", count=100, type="InventoryItemDefinition", folder=ITEM, class="ConsumableItemDefinition"},
    {name="Tile_ModProp", count=200, type="PlaceableProp", folder=BUILDING, class="PlaceablePropDefinition"},
    {name="Tile_ModTile", count=100, type="ConstructionTile", folder=BUILDING, class="TileDefinition"},
    {name="Recipe_Mod", count=300, type="CraftingRecipe"}
}
local FOOD = {"HungerBuff", "NourishedBuff", "WarmthBuff", "ColdBuff", "BurnBuff", "TraumaBuff", "Tier",
    "TierAdjustment", "ConsumeDuration", "ConsumeDurationAdjustment", "UseManualConsumeDuration", "LevelMultiplier",
    "ShouldGiveDefaultConsumeAbility", "ConsumableEffects", "ConsumableGE", "CueTag"}
local PLACED = {"ItemTags", "AllowAnyPlacementOnThis", "AssetTags", "BlockingTags", "CollisionProfile",
    "InteractableArchetpyeDefinition", "PlacementValidator", "AbilitySets", "GameplayCues", "GridQueryTags",
    "OccupiedSpaceHeight", "OccupiedSpaceRadius", "PreviewActorCues", "StructureMaterial", "BaseType", "StructureData"}
local PROP = {"FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources"}
local COST, PLACE = "Recipe_ImprovisedBandage", "Recipe_T_Fireplace"
local TESTS = {
    {slot="Item_Mod001", folder=ITEM, like="Item_TwinedRope", recipe="Recipe_Mod001", source=COST, name="New Place Bundle"},
    {slot="Item_ModFood001", folder=ITEM, like="Item_Blueberry_Grilled", recipe="Recipe_Mod002", source=COST, fields={FOOD},
        name="New Place Snack"},
    {slot="Tile_ModProp001", folder=BUILDING, like="Tile_Table_1x1_01", recipe="Recipe_Mod003", source=PLACE, fields={PLACED, PROP},
        name="New Place Table"},
    {slot="Tile_ModTile001", folder=BUILDING, like="Tile_T_F_Wall", recipe="Recipe_Mod004", source=PLACE, fields={PLACED, {"AllowSocketList"}},
        name="New Place Wall"}
}

-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file = io.open(folder .. "/slot-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[SlotProbe] " .. text .. "\n")
    save(text)
end
local function guarded(title, fn, ...)
    local ok, reason = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(reason)) end
    return ok
end
local function live(object) return object and object:IsValid() and object or nil end
local short = parts.short

local function assets(kind)
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")))
    local result, found, count = {}, {}, 0
    library:GetPrimaryAssetObjectList({Name=FName(kind)}, result)
    for _, entry in ipairs(result) do
        local asset = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(asset) then
            found[(short(asset):gsub("^Default__", ""):gsub("_C$", ""))] = asset
            count = count + 1
        end
    end
    return found, count
end

local function census()
    for _, kind in ipairs(KINDS) do
        guarded("listing " .. kind.name, function()
            local found, count = assets(kind.type)
            local listed = 0
            for i = 1, kind.count do if found[("%s%03d"):format(kind.name, i)] then listed = listed + 1 end end
            out("%s: the game lists %d of %d (%d %s in all)", kind.name, listed, kind.count, count, kind.type)
        end)
        if kind.folder then
            guarded("loading " .. kind.name, function()
                local name = kind.name .. "001"
                save("  loading " .. name)
                local class = assert(live(api.assets.blueprintClass(kind.folder .. name .. "." .. name)), "the game cannot load it")
                local defaults = assert(live(class:GetCDO()), "it has no defaults")
                out("  %s is a %s, switched on: %s", name, short(class:GetSuperStruct()), tostring(defaults.bIsEnabled))
                assert(short(class:GetSuperStruct()) == kind.class, "it has the wrong kind")
                local id = defaults:K2_GetPrimaryAssetId()
                out("  its ID is %s:%s", id.PrimaryAssetType.Name:ToString(), id.PrimaryAssetName:ToString())
            end)
        end
    end
    local recipes = assets("CraftingRecipe")
    if recipes.Recipe_Mod001 then
        out("  Recipe_Mod001 is switched on: %s, ingredients %d", tostring(recipes.Recipe_Mod001.Enabled), #recipes.Recipe_Mod001.InputItems)
    end
end

local function fill(test, manager)
    local recipes = assets("CraftingRecipe")
    local recipe = assert(recipes[test.recipe], "the game does not list " .. test.recipe)
    local source, donorClass = assert(recipes[test.source], "no " .. test.source), nil
    for _, other in pairs(recipes) do
        local output = live(other.OutPutItem)
        if output and short(output) == test.like .. "_C" then donorClass = output end
    end
    donorClass = donorClass or gameItem(api, {items={}}, test.like)
    local donor = assert(live(donorClass:GetCDO()))
    local class = assert(live(api.assets.blueprintClass(test.folder .. test.slot .. "." .. test.slot)), "the game cannot load it")
    local target = class:GetCDO()
    save("  copying parts")
    parts.copy(target, donor)
    for _, list in ipairs(test.fields or {{"ItemTags"}}) do
        for _, field in ipairs(list) do
            save("  setting " .. field)
            target[field] = donor[field]
        end
    end
    target.ItemTags = donor.ItemTags
    save("  setting text")
    parts.text(target, {name=test.name, description="It uses a new place.", flavor="Made by the slot test."})
    manager:AddLoadedAsset(class, "SlotProbe")
    target.bIsEnabled = true

    save("  writing " .. test.recipe)
    for _, field in ipairs({"SourceTags", "CraftingCue", "HasCraftTime", "CraftingTime", "SpecialItems",
        "OtionalAdditionalOutputItems"}) do recipe[field] = source[field] end
    recipe.InputItems = assert(recipes[COST], "no " .. COST).InputItems
    recipe.DiscoveryCondition = 0
    recipe.OutPutItem, recipe.OutputAmount = class, 1
    manager:AddLoadedAsset(recipe, "SlotProbe")
    recipe.Enabled = true
    assert(recipe.OutPutItem:GetAddress() == class:GetAddress(), "the output was not saved")
    out("%s is ready in %s, made by %s like %s", test.name, test.slot, test.recipe, short(source))
end

local function run()
    guarded("census", census)
    local manager = assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager")
    for _, test in ipairs(TESTS) do guarded(test.name, fill, test, manager) end
    out("done")
end

local tries, last = 0, 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, _, count = pcall(assets, "CraftingRecipe")
        if ok and count > 100 and count == last then
            -- The runtime fills its own places first.
            ExecuteInGameThreadWithDelay(5000, function() guarded("test", run) end)
        elseif tries < 300 then last = ok and count or 0; wait()
        else out("Gave up waiting for recipes") end
    end)
end
RegisterKeyBind(Key.F7, function() ExecuteInGameThread(function() guarded("census", census) end) end)
out("--- %s started", os.date("%Y-%m-%d"))
wait()
