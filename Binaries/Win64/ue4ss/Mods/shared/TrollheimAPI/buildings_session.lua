-- Rewrites unused game buildings into the ones mods added. recipes_session calls this before it adds recipes.
local core = require("TrollheimAPI.core")
local parts = require("TrollheimAPI.asset_parts")
local slots = require("TrollheimAPI.building_slots")
local live, short = core.live, parts.short
-- Achievement tags are left out, so a copy of a game building doesn't count as the original.
local copied = {"ItemTags", "AllowAnyPlacementOnThis", "AssetTags", "BlockingTags", "CollisionProfile",
    "InteractableArchetpyeDefinition", "PlacementValidator", "AbilitySets", "GameplayCues", "GridQueryTags",
    "OccupiedSpaceHeight", "OccupiedSpaceRadius", "PreviewActorCues", "StructureMaterial", "BaseType",
    "FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources",
    "StructureData"}

-- Furniture on the shared actor is only data. Beds, chests and stations have actors or parts of their own.
local function check(building, game)
    local class = assert(game.items[building.like], "no game recipe makes the building " .. building.like)
    local plain = short(class:GetSuperStruct()) == "PlaceablePropDefinition"
    local donor = plain and class:GetCDO()
    plain = plain and short(donor.BaseType) == "PlaceableProp"
    if plain then
        for _, part in ipairs(parts.list(donor)) do plain = plain and parts.kind(part) == parts.look end
    end
    assert(plain, building.like .. " is not plain furniture")
    return donor
end

local function write(target, building, donor, icon)
    parts.copy(target, donor, icon)
    for _, field in ipairs(copied) do target[field] = donor[field] end
    assert(target.BaseType:GetAddress() == donor.BaseType:GetAddress(), "the building's actor was not saved")
    parts.text(target, building)
    target.bIsEnabled = true
end

-- Returns the class of each placed building by its key.
return function(api, game, manager, report)
    local list, claimed, placed = api.buildings.list(), api.buildings._claimed(), {}
    -- Custom buildings own these assets, so copies must not treat them as the game's.
    for _, name in ipairs(slots.names) do game.items[name] = nil end
    if #list == 0 then return placed end
    local saved, taken = slots.load(), {}
    for _, name in pairs(saved) do taken[name] = true end

    local entries = {}
    for _, building in ipairs(list) do
        entries[#entries+1] = {key=(building.mod .. "/" .. building.id):lower(), building=building}
    end
    table.sort(entries, function(a, b) return a.key < b.key end)
    local changed = false
    for _, entry in ipairs(entries) do
        local ok, reason = pcall(function()
            entry.donor = check(entry.building, game)
            local name = saved[entry.key]
            if name and game.active[name] then
                -- A game update can bring a building back. The saved ones belong to the game then.
                report(entry.key, "the game uses " .. name .. " again, so this building moved")
                name = nil
            end
            if not name then
                for _, other in ipairs(slots.order(entry.key)) do
                    if not taken[other] and not game.active[other] then name = other; break end
                end
                assert(name, "no unused building left, see building-slots.txt")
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
                claimed[entry.slot] = true
                api.buildings._claim(claimed)
                local icon, why = parts.icon(manager, slots.mods, entry.building)
                report(entry.key .. " icon", why)
                write(class:GetCDO(), entry.building, entry.donor, icon)
                manager:AddLoadedAsset(class, "TrollheimAPI")
                placed[entry.key] = class
                report(entry.key, nil)
            end)
            if not ok then report(entry.key, reason) end
        end
    end
    return placed
end
