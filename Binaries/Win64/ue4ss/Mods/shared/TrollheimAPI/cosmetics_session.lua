-- One instance runs in TrollheimRuntime. It adds registered colors to the game's gnome collection
-- and puts their buttons on the creation screen.
local core = require("TrollheimAPI.core")
local diag = require("TrollheimAPI.diagnostics")
local live = core.live
local collectionPath = "/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection"
local slots = {
    hat={tag="Customization.Slot.Hat", page="PageHat", group="ColorPickerGroup"},
    hair={tag="Customization.Slot.Hair", page="PageHair", group="HairColorPickerGroup"},
    beard={tag="Customization.Slot.FacialHair", page="PageBeard", group="BeardColorPickerGroup"}
}

local function log(message) print("[TrollheimRuntime] Custom colors: " .. tostring(message) .. "\n") end
local function definition(path) return assert(live(StaticFindObject(path)), "missing " .. path) end

-- Materials take linear light. Hex colors are sRGB.
local function linear(hex)
    local function channel(at)
        local value = tonumber(hex:sub(at, at + 1), 16) / 255
        return value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
    end
    return {R=channel(2), G=channel(4), B=channel(6), A=1.0}
end

local function gameNames(collection, tag, gender)
    local names = {}
    local function add(entry)
        local ok, text = pcall(function() return entry:ToString() end)
        names[ok and text or entry:get():ToString()] = true
    end
    local list = collection:GetAllNamesForParameterSlot({TagName=FName(tag)}, {TagName=FName(gender)})
    -- UE4SS can return an array as a Lua table or as its own array object.
    if type(list) == "table" then for _, entry in ipairs(list) do add(entry) end
    else list:ForEach(function(_, entry) add(entry) end) end
    return names
end

local function paint(asset, value)
    local names = {}
    asset.VectorParameters:ForEach(function(key) names[#names+1] = key:get():ToString() end)
    assert(#names > 0, "the game's color has no color values")
    for _, name in ipairs(names) do asset.VectorParameters:Add(FName(name), value) end
end

local function slotMap(collection, tag)
    local found
    collection.CustomizationParameterAssets:ForEach(function(key, value)
        if key:get().TagName:ToString() == tag then found = value:get().Map end
    end)
    return assert(found, "the gnome has no slot " .. tag)
end

-- Returns the path of an asset that the game resolves by name.
local function install(collection, name, slot, value)
    local kismet = definition("/Script/Engine.Default__KismetSystemLibrary")
    local map = slotMap(collection, slot.tag)
    local source, original, existing
    map:ForEach(function(key, param)
        local entry, id = param:get(), key:get():ToString()
        if id == name then existing = entry
        elseif not source and not id:find("^ModColor_") then
            local asset = live(kismet:LoadAsset_Blocking(entry.EntryAsset))
            if asset and asset.bShowInCustomizationScreen and #asset.VectorParameters > 0 then
                source = {id=id, entry=entry, gender=entry.EntryGenderTag.TagName:ToString()}
                original = asset
            end
        end
    end)
    -- The game keeps an earlier copy after a script reload. Repaint it instead of adding another.
    if existing then
        local asset = assert(live(kismet:LoadAsset_Blocking(existing.EntryAsset)), "an earlier copy is no longer in memory")
        paint(asset, value)
        return asset:GetFullName():match("%s(.+)$")
    end
    assert(source, "found no game color to copy")
    -- Write only when Lua and the game read the same map the same way.
    assert(gameNames(collection, slot.tag, source.gender)[source.id], "the game's color list has an unexpected layout")
    local manager = assert(live(FindFirstOf("VallhundAssetManager")), "the asset manager is unavailable")
    local copy = live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(name),
        0, 0, false, false, original))
    assert(copy, "the game did not create a color")
    -- The collection holds soft references. The asset manager keeps the copy in memory.
    manager:AddLoadedAsset(copy, "TrollheimAPI")
    paint(copy, value)
    map:Add(FName(name), source.entry)
    local entry = map:Find(FName(name)):get()
    entry.EntryId = FName(name)
    entry.EntryAsset = kismet:Conv_ObjectToSoftObjectReference(copy)
    assert(gameNames(collection, slot.tag, source.gender)[name], "the game did not list the new color")
    return copy:GetFullName():match("%s(.+)$")
end

return function(api)
    local cosmetics = api.cosmetics
    local schedule, cancel = diag.timers("cosmetics")
    local items, revision, collectionRef = {}, nil, nil
    local screen, buttons, watching, noticed, stopped = nil, {}, nil, false, false
    local reported = {}

    local function report(name, reason)
        if reported[name] ~= reason then reported[name] = reason; log(name .. ": " .. tostring(reason)) end
    end

    -- The creation screen looks assets up in a list Lua cannot extend, so it skips added names.
    -- Give each color its own button. The game refills a page when the gnome type changes.
    local function addButton(item)
        local page = live(screen[item.slot.page])
        local group = page and live(page[item.slot.group])
        local panel = group and live(group.ColorPickerGroupContent)
        local selection = group and live(group.ButtonGroup)
        if not panel or not selection or panel:GetChildrenCount() < 2 then return end
        local button = live(buttons[item.name])
        if button and panel:HasChild(button) then return end
        local asset = assert(live(StaticFindObject(item.path)), "the color is no longer in memory")
        local player = assert(live(screen:GetOwningPlayer()), "the screen has no player")
        local factory = definition("/Script/UMG.Default__WidgetBlueprintLibrary")
        local sibling = panel:GetChildAt(panel:GetChildrenCount() - 1)
        button = assert(live(factory:Create(player, group.ColorPickerClass, player)), "the game did not create a button")
        button:SetNamedAssetToPresent(FName(item.name), asset)
        button.PickColor = item.value
        button.ColorVisualizer:SetColorAndOpacity(item.value)
        local place = panel:AddChild(button)
        place:SetPadding(sibling.Slot.Padding)
        selection:AddWidget(button)
        buttons[item.name] = button
    end

    local function endWatch()
        if watching then cancel(watching) end
        watching, screen, buttons = nil, nil, {}
    end

    local function watch(opened)
        endWatch()
        screen = opened
        for _, item in ipairs(items) do item.failed = nil end
        watching = schedule(250, function()
            if stopped or not live(screen) then endWatch(); return end
            for _, item in ipairs(items) do
                if not item.failed then
                    local ok, reason = pcall(addButton, item)
                    if not ok then item.failed = true; report(item.name, reason) end
                end
            end
        end)
    end

    local function refresh(collection)
        local current = cosmetics._revision()
        local loaded = collectionRef and core.weakMatches(collectionRef, collection)
        if loaded and current == revision then return end
        local list = {}
        for _, color in ipairs(cosmetics.colors()) do
            local name, slot, value = cosmetics._assetName(color), slots[color.slot], linear(color.color)
            local ok, result = pcall(install, collection, name, slot, value)
            if ok then list[#list+1] = {name=name, slot=slot, value=value, path=result}; reported[name] = nil
            else report(name, result) end
        end
        items, revision, collectionRef = list, current, core.weakObject(collection)
        log(#list .. " ready")
    end

    local timer = schedule(1000, function()
        if stopped or not cosmetics._revision() then return end
        local collection = live(StaticFindObject(collectionPath))
        if not collection then return end
        local ok, reason = pcall(refresh, collection)
        if not ok then report("update", reason) end
        if not noticed then
            noticed = true
            local listening, why = pcall(NotifyOnNewObject, "/Script/Angelscript.CharacterCustomizationScreenWidget_AS",
                function(opened)
                    if stopped then return true end
                    -- The widget is still being built here.
                    ExecuteInGameThread(function() if not stopped then watch(opened) end end)
                end)
            if not listening then report("creation screen", why) end
        end
    end)

    return function()
        if stopped then return end
        stopped = true
        cancel(timer)
        endWatch()
    end
end
