-- Rewrites unused game items into the items mods added. recipes_session calls this before it adds
-- recipes, because recipes can use custom items.
local core = require("TrollheimAPI.core")
local slots = require("TrollheimAPI.item_slots")
local live = core.live
local dataPart = "OL_ItemFragment_InventoryData"
-- Copying these parts was tested in the game. Tools, clothes and food have others.
local plainParts = {[dataPart]=true, OL_InventoryFragment_WidgetAppearance=true,
    OL_InventoryFragment_WorldSettings=true, InventoryFragment_VisualRepresentation=true}
local copies = 0

local function short(object) return live(object) and object:GetFName():ToString() or "none" end
local function parts(defaults)
    local list = {}
    defaults.Fragments:ForEach(function(_, value) list[#list+1] = value:get() end)
    return list
end

local function unused(class, claimed, name)
    local defaults = assert(live(class:GetCDO()), "the game item has no data")
    return claimed[name] or not defaults.bIsEnabled and defaults.DisplayName:ToString():find("^DEPRECATED") ~= nil
end

local function check(item, game)
    local class = assert(game.items[item.like], "no game recipe uses the item " .. item.like)
    assert(short(class:GetSuperStruct()) == "OL_InventoryItemDefinition", item.like .. " is not a plain material")
    local list = parts(class:GetCDO())
    local found = false
    for _, part in ipairs(list) do
        local kind = short(live(part) and part:GetClass())
        assert(plainParts[kind], item.like .. " is not a plain material")
        found = found or kind == dataPart
    end
    assert(found, item.like .. " has no inventory data")
    return class:GetCDO(), list
end

local function write(target, item, donor, list)
    local made = {}
    for i, part in ipairs(list) do
        copies = copies + 1
        made[i] = assert(live(StaticConstructObject(part:GetClass(), target,
            FName(("TrollheimAPI_%d_%d"):format(os.time(), copies)), 0, 0, false, false, part)), "a part was not copied")
        if short(part:GetClass()) == dataPart then
            if item.weight then made[i].ItemWeight = item.weight end
            if item.stack then made[i].MaxStackSize = item.stack end
        end
    end
    -- Copy a list of the right length, then replace its entries.
    target.Fragments = donor.Fragments
    target.Fragments:ForEach(function(i, value) value:set(made[i]) end)
    local written = parts(target)
    assert(#written == #made, "the parts were not saved")
    for i, part in ipairs(written) do assert(part:GetAddress() == made[i]:GetAddress(), "a part was not saved") end
    target.ItemTags = donor.ItemTags
    target.DisplayName = FText(item.name)
    target.GameplayDescription = FText(item.description or "")
    target.Description = FText(item.flavor or "")
end

-- Returns the class of each placed item by its key.
return function(api, game, manager, report)
    local list, claimed, placed = api.items.list(), api.items._claimed(), {}
    -- Custom items own these assets, so recipes and copies must not treat them as game items.
    for _, name in ipairs(slots.names) do game.items[name] = nil end
    if #list == 0 and not next(claimed) then return placed end
    local classes = {}
    local function load(name)
        classes[name] = classes[name] or api.assets.blueprintClass(slots.paths[name])
        return live(classes[name])
    end
    for name in pairs(claimed) do
        local class = load(name)
        if class then class:GetCDO().bIsEnabled = false end
    end
    local saved, taken = slots.load(), {}
    for _, name in pairs(saved) do taken[name] = true end

    local entries = {}
    for _, item in ipairs(list) do entries[#entries+1] = {key=(item.mod .. "/" .. item.id):lower(), item=item} end
    table.sort(entries, function(a, b) return a.key < b.key end)
    local changed = false
    for _, entry in ipairs(entries) do
        local ok, reason = pcall(function()
            entry.donor, entry.parts = check(entry.item, game)
            local name = saved[entry.key]
            if name then
                -- A game update can bring an item back. Its saved stacks belong to the game then.
                if not unused(assert(load(name), "cannot load " .. name), claimed, name) then
                    report(entry.key, "the game uses " .. name .. " again, so this item moved")
                    name = nil
                end
            end
            if not name then
                for _, other in ipairs(slots.order(entry.key)) do
                    local class = not taken[other] and load(other)
                    if class and unused(class, claimed, other) then name = other; break end
                end
                assert(name, "the game has no unused item left")
                taken[name], saved[entry.key], changed = true, name, true
            end
            entry.slot = name
        end)
        if not ok then report(entry.key, reason) end
    end
    -- Without a saved choice, the next start could pick another asset for items already in a backpack.
    if changed then slots.save(saved) end
    for _, entry in ipairs(entries) do
        if entry.slot then
            local ok, reason = pcall(function()
                claimed[entry.slot] = true
                api.items._claim(claimed)
                local class = classes[entry.slot]
                write(class:GetCDO(), entry.item, entry.donor, entry.parts)
                manager:AddLoadedAsset(class, "TrollheimAPI")
                class:GetCDO().bIsEnabled = true
                placed[entry.key] = class
                report(entry.key, nil)
            end)
            if not ok then report(entry.key, reason) end
        end
    end
    return placed
end
