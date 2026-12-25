-- Turns new places and unused game buildings into the ones mods added. recipes_session calls this before it adds recipes.
local core = require("TrollheimAPI.core")
local parts = require("TrollheimAPI.asset_parts")
local models = require("TrollheimAPI.asset_models")
local slots = require("TrollheimAPI.building_slots")
local live, short = core.live, parts.short
-- Achievement tags are left out, so a copy of a game building doesn't count as the original.
local copied = {"ItemTags", "AllowAnyPlacementOnThis", "AssetTags", "BlockingTags", "CollisionProfile",
    "InteractableArchetpyeDefinition", "PlacementValidator", "AbilitySets", "GameplayCues", "GridQueryTags",
    "OccupiedSpaceHeight", "OccupiedSpaceRadius", "PreviewActorCues", "StructureMaterial", "BaseType",
    "StructureData"}
local copiedByKind = {
    PlaceablePropDefinition={"FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources"},
    TileDefinition={"AllowSocketList"}
}
-- Shared actors that take everything from the definition. Beds, chests and others have Blueprints of their own.
local actors = {
    PlaceablePropDefinition={PlaceableProp=true, SmartObjectPropBase=true, Workbench=true},
    TileDefinition={SnapTile=true}
}
-- What a new place shows once its mod is gone.
local leftovers = {PlaceablePropDefinition="Tile_Table_1x1_01", TileDefinition="Tile_T_F_Wall"}
local partKinds = {[parts.look]=true, SmartObjectDefinitionFragment=true, InventoryFragment_Upgrades=true}

local function check(building, game)
    local class = assert(game.items[building.like], "no game recipe makes the building " .. building.like)
    local kind = short(class:GetSuperStruct())
    local donor = assert(actors[kind] and live(class:GetCDO()), building.like .. " cannot be copied, it is a " .. kind)
    local actor = short(donor.BaseType)
    assert(actors[kind][actor], building.like .. " cannot be copied, it uses " .. actor)
    for _, part in ipairs(parts.list(donor)) do
        assert(partKinds[parts.kind(part)], building.like .. " cannot be copied, it has a " .. parts.kind(part))
    end
    return donor, kind
end

-- Players can cycle a tile through its variants, which have no recipe of their own.
local function variants()
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")),
        "the game's tiles are unavailable")
    local result, used, count = {}, {}, 0
    library:GetPrimaryAssetObjectList({Name=FName("ConstructionTile")}, result)
    for _, entry in ipairs(result) do
        local asset = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(asset) then
            local name = short(asset)
            local tile = name:find("^Default__") and asset or asset:GetCDO()
            name, count = name:gsub("^Default__", ""):gsub("_C$", ""), count + 1
            tile.TileDefinitions:ForEach(function(_, group)
                group:get().TileDefinitions:ForEach(function(_, value)
                    local other = short(value:get()):gsub("_C$", "")
                    if other ~= name then used[other] = name end
                end)
            end)
        end
    end
    assert(count > 0, "the game's tiles are not loaded")
    return used
end

-- The importer gives models no solid shape, so gnomes would walk through them. Use the copied building's.
local function solid(model, donor)
    local kismet = assert(live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")))
    local original = assert(live(kismet:LoadAsset_Blocking(donor.StructureData.MainMesh)), "the copied building has no main model")
    local shape = assert(live(original.BodySetup), "the copied building has no solid shape")
    model.mesh.BodySetup = shape
    assert(model.mesh.BodySetup:GetAddress() == shape:GetAddress(), "the solid shape was not saved")
end

local function write(target, building, donor, kind, icon, model)
    parts.copy(target, donor, icon)
    for _, field in ipairs(copied) do target[field] = donor[field] end
    for _, field in ipairs(copiedByKind[kind]) do target[field] = donor[field] end
    -- Some stations look or sit differently on a wall.
    if #target.ArtMeshOverrides > 0 then target.ArtMeshOverrides:Empty() end
    if model then
        local shape = target.StructureData
        shape.MainMesh = model.reference
        if #shape.ArtMeshes > 0 then shape.ArtMeshes:Empty() end
    else
        donor.ArtMeshOverrides:ForEach(function(key, value) target.ArtMeshOverrides:Add(key:get(), value:get()) end)
    end
    -- Cycling a custom wall must not turn it into one of the game's.
    if kind == "TileDefinition" and #target.TileDefinitions > 0 then target.TileDefinitions:Empty() end
    assert(target.BaseType:GetAddress() == donor.BaseType:GetAddress(), "the building's actor was not saved")
    parts.text(target, building)
    target.bIsEnabled = true
end

-- Returns the class of each placed building by its key.
return function(api, game, manager, report)
    local list, claimed, placed = api.buildings.list(), api.buildings._claimed(), {}
    -- Custom buildings own these assets, so copies must not treat them as the game's.
    for _, name in ipairs(slots.names) do game.items[name] = nil end
    if #list == 0 and not next(claimed) and not slots.remembers(true) then return placed end
    local saved, taken = slots.load(), {}
    for _, name in pairs(saved) do taken[name] = true end

    local entries = {}
    for _, building in ipairs(list) do
        entries[#entries+1] = {key=(building.mod .. "/" .. building.id):lower(), building=building}
    end
    table.sort(entries, function(a, b) return a.key < b.key end)
    local changed, used = false, nil
    -- Says why the game still needs an asset, or nil.
    local function needed(name)
        if game.active[name] then return "the game uses " .. name .. " again" end
        if slots.fresh[name] or slots.kinds[name] ~= "TileDefinition" then return nil end
        used = used or variants()
        return used[name] and name .. " is a variant of " .. used[name]
    end
    for _, entry in ipairs(entries) do
        local ok, reason = pcall(function()
            entry.donor, entry.kind = check(entry.building, game)
            local name = saved[entry.key]
            local why = name and (slots.kinds[name] ~= entry.kind and name .. " is of another kind" or needed(name))
            if why then
                -- A game update can bring a building back. The saved ones belong to the game then.
                report(entry.key, why .. ", so this building moved")
                name = nil
            end
            if not name then
                local installed = slots.installed(api, entry.kind)
                report("places", not installed and "the new places are missing, see docs/installation.md" or nil)
                for _, other in ipairs(slots.order(entry.key, entry.kind, installed)) do
                    if slots.kinds[other] == entry.kind and not taken[other] and not needed(other) then name = other; break end
                end
                assert(name, "no unused building of this kind left, see building-slots.txt")
                taken[name], saved[entry.key], changed = true, name, true
            end
            entry.slot = name
        end)
        if not ok then report(entry.key, reason) end
    end
    -- Without a saved choice, the next start could turn placed buildings into others.
    if changed then slots.save(saved) end
    for _, entry in ipairs(entries) do
        if entry.slot then
            local ok, reason = pcall(function()
                local class = assert(live(api.assets.blueprintClass(slots.paths[entry.slot])), "cannot load " .. entry.slot)
                assert(short(class:GetSuperStruct()) == entry.kind, entry.slot .. " changed its kind")
                claimed[entry.slot] = true
                api.buildings._claim(claimed)
                local icon, why = parts.icon(manager, slots.mods, entry.building)
                report(entry.key .. " icon", why)
                local model, problem = models.load(manager, slots.mods, entry.building)
                report(entry.key .. " model", problem)
                local ok, why = true, nil
                if model then ok, why = pcall(solid, model, entry.donor) end
                report(entry.key .. " solid shape", not ok and why or nil)
                write(class:GetCDO(), entry.building, entry.donor, entry.kind, icon, model)
                manager:AddLoadedAsset(class, "TrollheimAPI")
                placed[entry.key] = class
                report(entry.key, nil)
            end)
            if not ok then report(entry.key, reason) end
        end
    end
    -- A new place is empty without its mod, and saves may still hold the building. Give it a plain form.
    local used = {}
    for _, entry in ipairs(entries) do if entry.slot then used[entry.slot] = true end end
    for key, name in pairs(saved) do
        if slots.fresh[name] and not used[name] then
            local ok, reason = pcall(function()
                local like = leftovers[slots.kinds[name]]
                local building = {like=like, name="Leftover Building", flavor=key,
                    description="It came from a mod that isn't running. I can remove it."}
                local donor, kind = check(building, game)
                local class = assert(live(api.assets.blueprintClass(slots.paths[name])), "cannot load " .. name)
                claimed[name] = true
                api.buildings._claim(claimed)
                write(class:GetCDO(), building, donor, kind)
                manager:AddLoadedAsset(class, "TrollheimAPI")
            end)
            report(key .. " leftover", not ok and reason or nil)
        end
    end
    return placed
end
