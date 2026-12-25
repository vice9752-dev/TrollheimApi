-- Turns the unused building Tile_BirdsNest into a test building, "Camp Table", in memory. It gets the
-- data of Tile_Table_1x1_01. Two Kirskal leaves place one, with the tool a fireplace needs. A placed
-- table is saved as Default__Tile_BirdsNest_C. Use a test world. F7 reports its state.
local FURNITURE = "/Game/Data/Construction/Definitions/Furniture/"
local STATIONS = "/Game/Data/Construction/Definitions/Stations/"
local PLACEABLES = "/Game/Data/Construction/Definitions/Placeables/"
local TILE, DONOR = STATIONS .. "Tile_BirdsNest.Tile_BirdsNest", FURNITURE .. "Tile_Table_1x1_01.Tile_Table_1x1_01"
local COST, PLACE = "Recipe_ImprovisedBandage", "Recipe_T_Fireplace"
local NAME = "Camp Table"
-- Buildings that only switched-off recipes make, then two in use for comparison
local CENSUS = {TILE, STATIONS .. "Tile_Pantry.Tile_Pantry", STATIONS .. "Tile_DwellingHub.Tile_DwellingHub",
    STATIONS .. "Tile_ZiplinePole.Tile_ZiplinePole", PLACEABLES .. "Vehicles/Tile_SmallBoat.Tile_SmallBoat",
    PLACEABLES .. "Weapons/Tile_DazzleBomb.Tile_DazzleBomb", PLACEABLES .. "Weapons/Tile_KnockBomb.Tile_KnockBomb",
    PLACEABLES .. "Weapons/Tile_SleepBomb.Tile_SleepBomb", PLACEABLES .. "Weapons/Tile_SlowBomb.Tile_SlowBomb",
    DONOR, FURNITURE .. "Tile_Stool_01.Tile_Stool_01"}
-- Achievement tags and the two map fields stay as they are.
local FIELDS = {"ItemTags", "AllowAnyPlacementOnThis", "AssetTags", "BlockingTags", "CollisionProfile",
    "InteractableArchetpyeDefinition", "PlacementValidator", "AbilitySets", "GameplayCues", "GridQueryTags",
    "OccupiedSpaceHeight", "OccupiedSpaceRadius", "PreviewActorCues", "StructureMaterial", "BaseType",
    "FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources",
    "StructureData"}
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file = io.open(folder .. "/building-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[BuildingProbe] " .. text .. "\n")
    save(text)
end
local function guarded(title, fn, ...)
    local ok, reason = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(reason)) end
    return ok
end
local function live(object) return object and object:IsValid() and object or nil end
local function short(object) return live(object) and object:GetFName():ToString() or "none" end

local function assets(kind)
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")))
    local result, found, count = {}, {}, 0
    library:GetPrimaryAssetObjectList({Name=FName(kind)}, result)
    for _, entry in ipairs(result) do
        local asset = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(asset) then found[short(asset)] = asset; count = count + 1 end
    end
    return found, count
end

local function parts(defaults)
    local list = {}
    defaults.Fragments:ForEach(function(_, value) list[#list+1] = value:get() end)
    return list
end
local function meshName(defaults)
    local kismet = assert(live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")))
    local path = kismet:Conv_SoftObjectReferenceToString(defaults.StructureData.MainMesh)
    return (type(path) == "string" and path or path:ToString()):match("[^/.]*$")
end
local function describe(class)
    local building = assert(live(class:GetCDO()), "no defaults for " .. short(class))
    local text = ("%s '%s' enabled %s | actor %s"):format(short(class), building.DisplayName:ToString(),
        tostring(building.bIsEnabled), short(building.BaseType))
    local ok, mesh = pcall(meshName, building)
    text = ("%s | mesh %s | validator %s | radius %s height %s | parts"):format(text, ok and mesh or "unreadable",
        short(building.PlacementValidator), tostring(building.OccupiedSpaceRadius), tostring(building.OccupiedSpaceHeight))
    for _, part in ipairs(parts(building)) do text = text .. " " .. short(live(part) and part:GetClass()) end
    return ("%s | achievements %d %d"):format(text, #building.SteamAchievementBinaryTags, #building.SteamAchievementIncrementalTags)
end

local function census()
    for _, kind in ipairs({"PlaceableProp", "ConstructionTile"}) do
        guarded("listing " .. kind, function()
            local found, count = assets(kind)
            out("%d %s assets are loaded. Listed: %s", count, kind,
                tostring(found.Default__Tile_BirdsNest_C ~= nil or found.Tile_BirdsNest_C ~= nil))
        end)
    end
    for _, path in ipairs(CENSUS) do
        guarded("reading " .. path, function()
            save("  loading " .. path)
            out("  %s", describe(assert(live(api.assets.blueprintClass(path)), "not loaded")))
        end)
    end
end

local converted = false
local function convertBuilding()
    local class = assert(live(api.assets.blueprintClass(TILE)), "the unused building is not loaded")
    local source = assert(live(api.assets.blueprintClass(DONOR)), "the building to copy is not loaded")
    local building, donor = assert(live(class:GetCDO())), assert(live(source:GetCDO()))
    local copies = {}
    for i, part in ipairs(parts(donor)) do
        save("  copying part " .. short(part))
        copies[i] = assert(live(StaticConstructObject(part:GetClass(), building,
            FName("CampTable_" .. i .. "_" .. os.time()), 0, 0, false, false, part)), "a part was not copied")
    end
    save("  setting parts")
    building.Fragments = donor.Fragments
    building.Fragments:ForEach(function(i, value) value:set(copies[i]) end)
    for i, part in ipairs(parts(building)) do
        assert(part:GetAddress() == copies[i]:GetAddress(), "part " .. i .. " was not replaced")
    end
    for _, field in ipairs(FIELDS) do
        save("  setting " .. field)
        building[field] = donor[field]
    end
    assert(short(building.BaseType) == short(donor.BaseType), "the actor was not copied")
    save("  setting text")
    building.DisplayName = FText(NAME)
    building.Description = FText("A small table for the camp.")
    building.GameplayDescription = FText("Made by a mod.")
    save("  enabling")
    building.bIsEnabled = true
    local manager = assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager")
    manager:AddLoadedAsset(class, "BuildingProbe")
    out("After: %s", describe(class))
    out("Copied building is still: %s", describe(source))
    return class, manager
end

local function convertRecipe(class, manager)
    local recipes = assets("CraftingRecipe")
    local names = {}
    for name, recipe in pairs(recipes) do
        if name:find("^DEPRECATED_Recipe_") and not recipe.Enabled then names[#names+1] = name end
    end
    table.sort(names)
    local recipe = recipes[assert(names[1], "no unused recipe is left")]
    local cost, place = assert(recipes[COST], "no " .. COST), assert(recipes[PLACE], "no " .. PLACE)
    for _, field in ipairs({"SourceTags", "DiscoveryCondition", "CraftingCue", "HasCraftTime", "CraftingTime",
        "SpecialItems", "OtionalAdditionalOutputItems"}) do recipe[field] = place[field] end
    recipe.InputItems = cost.InputItems
    recipe.OutPutItem, recipe.OutputAmount = class, 1
    manager:AddLoadedAsset(recipe, "BuildingProbe")
    recipe.Enabled = true
    out("Recipe ready in %s: 2 Kirskal leaves place 1 %s", names[1], NAME)
end

-- Reports each Camp Table in the world once, and how many there are when that changes.
local seen, lastCount = {}, nil
local function watch()
    local class = live(StaticFindObject(TILE .. "_C"))
    if not converted or not class then return end
    local wanted, count = class:GetCDO():GetAddress(), 0
    for _, prop in ipairs(FindAllOf("PlaceableProp") or {}) do
        local definition = live(prop) and live(prop.PlaceableDefinition)
        if definition and definition:GetAddress() == wanted then
            count = count + 1
            local id = prop:GetFullName()
            if not seen[id] then
                seen[id] = true
                local at, mesh = prop:K2_GetActorLocation(), live(prop.MainMesh)
                out("Placed: %s mesh %s at %.0f %.0f %.0f", short(prop), short(mesh and mesh.StaticMesh), at.X, at.Y, at.Z)
            end
        end
    end
    if count ~= lastCount then lastCount = count; out("%d %s in the world", count, NAME) end
end
local function report(reason)
    out("%s: converted %s | %s", reason, tostring(converted), describe(assert(live(StaticFindObject(TILE .. "_C")), "not loaded")))
    lastCount = nil
    watch()
end

local tries, last = 0, 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, _, count = pcall(assets, "CraftingRecipe")
        if ok and count > 100 and count == last then
            -- The runtime chooses its recipe slots first.
            ExecuteInGameThreadWithDelay(5000, function()
                guarded("census", census)
                converted = guarded("building", function() convertRecipe(convertBuilding()) end)
            end)
        elseif tries < 300 then last = ok and count or 0; wait()
        else out("Gave up waiting for recipes") end
    end)
end
local checks = 0
local function keepWatching()
    ExecuteInGameThreadWithDelay(15000, function()
        checks = checks + 1
        if guarded("watch", watch) and checks < 160 then keepWatching() end
    end)
end
RegisterKeyBind(Key.F7, function() ExecuteInGameThread(function() guarded("report", report, "F7") end) end)
ModRef.OnUnload = api.onPlayerReady(function()
    ExecuteInGameThreadWithDelay(5000, function() guarded("report", report, "In the world") end)
end)
out("--- %s started", os.date("%Y-%m-%d"))
wait()
keepWatching()
