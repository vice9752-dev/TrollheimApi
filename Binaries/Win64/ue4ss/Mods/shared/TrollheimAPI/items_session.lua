-- Turns new places and unused game items into the items mods added. recipes_session calls this before it adds
-- recipes, because recipes can use custom items.
local core = require("TrollheimAPI.core")
local live = core.live
local parts = require("TrollheimAPI.asset_parts")
local gameItem = require("TrollheimAPI.game_items")
local gnome = require("TrollheimAPI.gnome_colors")
local models = require("TrollheimAPI.asset_models")
local hats = require("TrollheimAPI.hats_session")
local garments = require("TrollheimAPI.garments_session")
local short = parts.short
local dataPart, wornPart = "OL_ItemFragment_InventoryData", "InventoryFragment_Customization"
local worldPart, visualPart = "OL_InventoryFragment_WorldSettings", "InventoryFragment_VisualRepresentation"
-- Materials and tools share the unused items. Foods have their own.
local missing = "the new places are missing, so the game's few unused ones are used. Install Content and Mods from the runtime's ZIP"
local kinds = {
    item={name="item", slots=require("TrollheimAPI.item_slots"), leftover="Item_TwinedRope",
        missing="the game has no unused item left"},
    food={name="food", slots=require("TrollheimAPI.food_slots"), leftover="Item_Blueberry_Grilled",
        missing="the game has no unused food left"}
}
-- Copying these parts was tested in the game. Bows, instruments, stews and gliders have others.
local common = {dataPart, parts.look, worldPart, visualPart}
kinds.item.parts = {InventoryFragment_Abilities=true, InventoryFragment_CompatibleItem=true, InventoryFragment_CombatEffects=true,
    [wornPart]=true, InventoryFragment_EffectConfigurators=true}
kinds.food.parts = {InventoryFragment_SimpleProcessing=true}
for _, kind in pairs(kinds) do
    for _, name in ipairs(common) do kind.parts[name] = true end
end
local parents = {OL_InventoryItemDefinition=kinds.item, ConsumableItemDefinition=kinds.food}

local effects = {hunger="HungerBuff", nourished="NourishedBuff", warmth="WarmthBuff", cold="ColdBuff",
    burn="BurnBuff", trauma="TraumaBuff"}
local foodFields = {"HungerBuff", "NourishedBuff", "WarmthBuff", "ColdBuff", "BurnBuff", "TraumaBuff", "Tier",
    "TierAdjustment", "ConsumeDuration", "ConsumeDurationAdjustment", "UseManualConsumeDuration", "LevelMultiplier",
    "ShouldGiveDefaultConsumeAbility", "ConsumableEffects", "ConsumableGE", "CueTag"}

local function unused(class, claimed, name, fresh)
    if fresh[name] then return true end
    local defaults = assert(live(class:GetCDO()), "the game item has no data")
    return claimed[name] or not defaults.bIsEnabled and defaults.DisplayName:ToString():find("^DEPRECATED") ~= nil
end

local function resolve(reference)
    return live(gnome.definition("/Script/Engine.Default__KismetSystemLibrary"):LoadAsset_Blocking(reference))
end
-- Returns the slot, the color and the shape of a garment, or nil.
local function garment(donor)
    for _, part in ipairs(parts.list(donor)) do
        if parts.kind(part) == wornPart then
            return part.CustomizationSlot.TagName:ToString(), resolve(part.CustomizationParameters), resolve(part.CustomizationMesh)
        end
    end
end

local function check(api, item, game)
    local class = gameItem(api, game, item.like)
    local kind = assert(parents[short(class:GetSuperStruct())], item.like .. " cannot be copied yet")
    assert(kind == kinds.food or not item.food, item.like .. " is not a food")
    local found = false
    for _, part in ipairs(parts.list(class:GetCDO())) do
        local name = parts.kind(part)
        assert(kind.parts[name], item.like .. " cannot be copied yet, because it has " .. name)
        found = found or name == dataPart
    end
    assert(found, item.like .. " has no inventory data")
    if item.color then
        local _, color = garment(class:GetCDO())
        assert(color, item.like .. " has no color to change")
    end
    assert(not item.model or garment(class:GetCDO()) == hats.tag, item.like .. " is not a hat, and only hats can have their own model")
    assert(not item.garment or garment(class:GetCDO()), item.like .. " is not a garment")
    return class:GetCDO(), kind
end

-- Returns a reference to the garment's own color. Gnomes and other players look it up by its name.
local function dye(item, donor)
    local collection = gnome.load()
    local tag, original = garment(donor)
    local name = ("ModCloth_%s_%s_%s"):format(tag:match("[^.]*$"), item.mod, item.id)
    local color = gnome.install(collection, name, tag, gnome.linear(item.color),
        function(_, asset) return asset:GetAddress() == original:GetAddress() end)
    return gnome.definition("/Script/Engine.Default__KismetSystemLibrary"):Conv_ObjectToSoftObjectReference(color)
end

-- Returns the garment's or hat's shape with its model, or nil and the reason to keep the copied look.
local function shape(manager, item, donor)
    if item.garment then
        local ok, result = pcall(function()
            local slot, _, original = garment(donor)
            return {shape=garments.place(manager, item, slot, original)}
        end)
        if ok then return result end
        return nil, result
    end
    local model, why = models.load(manager, kinds.item.slots.mods, item)
    if not model then return nil, why end
    local ok, result = pcall(function()
        local _, _, original = garment(donor)
        model.shape = hats.place(manager, item, original, model)
        local paint = live(model.mesh:GetMaterial(0))
        model.paint = paint and parts.reference(paint)
        model.lying, model.problem = models.lying(manager, kinds.item.slots.mods, item)
        return model
    end)
    if ok then return result end
    return nil, result
end

local function sizeOf(donor)
    for _, part in ipairs(parts.list(donor)) do
        if parts.kind(part) == dataPart then return ("%dx%d"):format(part.ItemSize.X, part.ItemSize.Y) end
    end
end

-- Makes a dropped hat show its own model. The part refers to an object with the model in it, which the
-- copied part may share with the game's hat, so this gives it one of its own. The part's Overrides hide
-- the item while it is worn, so they stay.
local function dropped(part, model)
    local visual = live(part.Default.Visual)
    local kind = parts.kind(visual)
    assert(kind == "ItemVisualRepresentation_Mesh_StaticMesh", "a dropped one keeps the copied look, which is " .. kind)
    visual = parts.clone(visual, part)
    visual.Mesh = model.lying or model.reference
    if model.paint then visual.OverrideMaterial = model.paint end
    part.Default.Visual = visual
    assert(part.Default.Visual:GetAddress() == visual:GetAddress(), "the look of a dropped one was not saved")
end

local function write(target, item, donor, size, icon, color, model)
    parts.copy(target, donor, icon, function(kind, part)
        if color and kind == wornPart then part.CustomizationParameters = color end
        if model and kind == wornPart then part.CustomizationMesh = model.shape end
        -- A dropped garment looks like the game's own, which is a bundle of clothes.
        if model and model.reference and kind == visualPart then
            local ok, why = pcall(dropped, part, model)
            if not ok then model.problem = why end
        end
        if model and model.reference and kind == worldPart then
            part.Mesh = model.lying or model.reference
            if model.paint then part.OverrideMaterial = model.paint end
        end
        if kind ~= dataPart then return end
        if size then
            local width, height = size:match("^(%d+)x(%d+)$")
            part.ItemSize.X, part.ItemSize.Y = tonumber(width), tonumber(height)
            assert(("%dx%d"):format(part.ItemSize.X, part.ItemSize.Y) == size, "the item size was not saved")
        end
        if item.weight then part.ItemWeight = item.weight end
        if item.stack then part.MaxStackSize = item.stack end
    end)
    target.ItemTags = donor.ItemTags
    parts.text(target, item)
end

local function writeFood(target, item, donor)
    for _, field in ipairs(foodFields) do target[field] = donor[field] end
    local montage = live(donor.MontageOverride)
    if montage then target.MontageOverride = montage end
    for effect, level in pairs(item.food or {}) do target[effects[effect]] = level end
end

-- Without its mod, a saved item would be a switched-off game item of another size. Dropping it then removes
-- some of its squares and leaves the others stuck. Give it a plain form of its own size until the mod returns.
local function writeLeftover(api, game, kind, key, class, size)
    local donor = gameItem(api, game, kind.leftover):GetCDO()
    local item = {name="Leftover Item", description="It came from a mod that isn't running. I can drop it.",
        flavor=key, weight=0, stack=999}
    write(class:GetCDO(), item, donor, size)
    if kind == kinds.food then writeFood(class:GetCDO(), item, donor) end
end

local session = {}

-- Tells whether saves may hold custom items, even if no mod adds any now.
function session.remembers()
    for _, kind in pairs(kinds) do
        if kind.slots.remembers() then return true end
    end
    return false
end

-- Returns the class of each placed item by its key.
function session.place(api, game, manager, report)
    local list, claimed, placed = api.items.list(), api.items._claimed(), {}
    -- Custom items own these assets, so recipes and copies must not treat them as game items.
    local paths = {}
    for _, kind in pairs(kinds) do
        for _, name in ipairs(kind.slots.names) do
            game.items[name], paths[name] = nil, kind.slots.paths[name]
        end
    end
    if #list == 0 and not next(claimed) and not session.remembers() then return placed end
    local classes = {}
    local function load(name)
        classes[name] = classes[name] or api.assets.blueprintClass(paths[name])
        return live(classes[name])
    end
    for name in pairs(claimed) do
        local class = load(name)
        if class then class:GetCDO().bIsEnabled = false end
    end
    local saved, sizes, taken, changed = {}, {}, {}, {}
    for _, kind in pairs(kinds) do
        saved[kind], sizes[kind] = kind.slots.load()
        for _, name in pairs(saved[kind]) do taken[name] = true end
    end

    local entries = {}
    for _, item in ipairs(list) do entries[#entries+1] = {key=(item.mod .. "/" .. item.id):lower(), item=item} end
    table.sort(entries, function(a, b) return a.key < b.key end)
    for _, entry in ipairs(entries) do
        local ok, reason = pcall(function()
            local donor, kind = check(api, entry.item, game)
            entry.donor, entry.kind = donor, kind
            local name = saved[kind][entry.key]
            if name then
                -- A game update can bring an item back. Its saved stacks belong to the game then.
                if not unused(assert(load(name), "cannot load " .. name), claimed, name, kind.slots.fresh) then
                    report(entry.key, "the game uses " .. name .. " again, so this item moved")
                    name = nil
                end
            end
            if not name then
                local installed = kind.slots.installed(api, kind.name)
                report("places", not installed and missing or nil)
                for _, other in ipairs(kind.slots.order(entry.key, kind.name, installed)) do
                    local class = not taken[other] and load(other)
                    if class and unused(class, claimed, other, kind.slots.fresh) then name = other; break end
                end
                assert(name, kind.missing)
                sizes[kind][entry.key] = nil
                taken[name], saved[kind][entry.key], changed[kind] = true, name, true
            end
            -- Backpacks may already hold this item, so it keeps its first size even if the mod copies another.
            local size = sizes[kind][entry.key]
            if not size then
                size = sizeOf(donor)
                sizes[kind][entry.key], changed[kind] = size, true
            end
            report(entry.key .. " size", size ~= sizeOf(donor)
                and "stays " .. size .. ", because saves may hold it. Use a new id for another size" or nil)
            entry.slot, entry.size = name, size
        end)
        if not ok then report(entry.key, reason) end
    end
    -- Without a saved choice, the next start could pick another asset for items already in a backpack.
    for kind in pairs(changed) do kind.slots.save(saved[kind], sizes[kind]) end
    for _, entry in ipairs(entries) do
        if entry.slot then
            local ok, reason = pcall(function()
                claimed[entry.slot] = true
                api.items._claim(claimed)
                local class = classes[entry.slot]
                -- An item without its icon or color still works, and players may already carry it.
                local icon, why = parts.icon(manager, kinds.item.slots.mods, entry.item)
                report(entry.key .. " icon", why)
                local dyed, color = true, nil
                if entry.item.color then dyed, color = pcall(dye, entry.item, entry.donor) end
                report(entry.key .. " color", not dyed and color or nil)
                local model, problem = shape(manager, entry.item, entry.donor)
                report(entry.key .. " model", problem)
                write(class:GetCDO(), entry.item, entry.donor, entry.size, icon, dyed and color or nil, model)
                report(entry.key .. " dropped look", model and model.problem)
                if entry.kind == kinds.food then writeFood(class:GetCDO(), entry.item, entry.donor) end
                manager:AddLoadedAsset(class, "TrollheimAPI")
                class:GetCDO().bIsEnabled = true
                placed[entry.key] = class
                report(entry.key, nil)
            end)
            if not ok then report(entry.key, reason) end
        end
    end
    local used = {}
    for _, entry in ipairs(entries) do if entry.slot then used[entry.slot] = true end end
    for _, kind in pairs(kinds) do
        for key, name in pairs(saved[kind]) do
            if not used[name] then
                local ok, reason = pcall(function()
                    local class = assert(load(name), "cannot load " .. name)
                    if not unused(class, claimed, name, kind.slots.fresh) then return end
                    claimed[name] = true
                    api.items._claim(claimed)
                    writeLeftover(api, game, kind, key, class, sizes[kind][key])
                    manager:AddLoadedAsset(class, "TrollheimAPI")
                    class:GetCDO().bIsEnabled = true
                end)
                report(key .. " leftover", not ok and reason or nil)
            end
        end
    end
    return placed
end

return session
