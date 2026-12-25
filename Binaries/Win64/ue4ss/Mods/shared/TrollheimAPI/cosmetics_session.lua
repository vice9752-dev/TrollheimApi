-- One instance runs in TrollheimRuntime. It adds registered colors to the game's gnome collection
-- and puts their buttons on the creation screen.
local core = require("TrollheimAPI.core")
local diag = require("TrollheimAPI.diagnostics")
local gnome = require("TrollheimAPI.gnome_colors")
local live, definition = core.live, gnome.definition
local slots = {
    hat={tag="Customization.Slot.Hat", page="PageHat", group="ColorPickerGroup"},
    hair={tag="Customization.Slot.Hair", page="PageHair", group="HairColorPickerGroup"},
    beard={tag="Customization.Slot.FacialHair", page="PageBeard", group="BeardColorPickerGroup"}
}

local function log(message) print("[TrollheimRuntime] Custom colors: " .. tostring(message) .. "\n") end

-- Copy a color that the creation screen shows, so the new one can be shown too.
local function visible(_, asset) return asset.bShowInCustomizationScreen and #asset.VectorParameters > 0 end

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
            local name, slot, value = cosmetics._assetName(color), slots[color.slot], gnome.linear(color.color)
            local ok, result = pcall(gnome.install, collection, name, slot.tag, value, visible)
            if ok then
                list[#list+1] = {name=name, slot=slot, value=value, path=result:GetFullName():match("%s(.+)$")}
                reported[name] = nil
            else report(name, result) end
        end
        items, revision, collectionRef = list, current, core.weakObject(collection)
        log(#list .. " ready")
    end

    local timer = schedule(1000, function()
        if stopped or not cosmetics._revision() then return end
        local collection = live(StaticFindObject(gnome.collection))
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
