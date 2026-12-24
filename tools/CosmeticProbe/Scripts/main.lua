-- Adds a magenta hat colour and hair colour to the gnome creation screen.
-- Use it only in a new world you can afford to lose: the save stores the new colour's name.
local MAGENTA = {R=1.0, G=0.0, B=0.6, A=1.0}
local SLOTS = {"Hat", "Hair"}
local folder = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("[/\\]Scripts[/\\][^/\\]*$", "")

-- Write each line at once so a crash keeps everything before it.
local function out(text, ...)
    text = select("#", ...) > 0 and string.format(text, ...) or text
    print("[CosmeticProbe] " .. text .. "\n")
    local file = io.open(folder .. "/cosmetic-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end

local function live(object) return object and object:IsValid() and object or nil end

local function gnomeCollection()
    for _, collection in ipairs(FindAllOf("OL_CharacterCustomizationCollection") or {}) do
        if live(collection) and collection:GetFName():ToString() == "GnomeCustomizationCollection" then
            return collection
        end
    end
end

-- The game's own answer for which names a slot offers.
local function listedNames(collection, tag, gender)
    local names, count = {}, 0
    local function add(entry)
        local ok, text = pcall(function() return entry:ToString() end)
        names[ok and text or entry:get():ToString()] = true
        count = count + 1
    end
    -- UE4SS can hand back an array as a Lua table or as its own array object.
    local returned = collection:GetAllNamesForParameterSlot({TagName=FName(tag)}, {TagName=FName(gender)})
    if type(returned) == "table" then for _, entry in ipairs(returned) do add(entry) end
    else returned:ForEach(function(_, entry) add(entry) end) end
    return names, count
end

local function slotEntries(slotMap)
    local entries = {}
    slotMap:ForEach(function(key, value)
        local entry = value:get()
        entries[#entries+1] = {name=key:get():ToString(), entry=entry,
            gender=entry.EntryGenderTag.TagName:ToString()}
    end)
    return entries
end

local function vectorNames(asset)
    local names = {}
    asset.VectorParameters:ForEach(function(key) names[#names+1] = key:get():ToString() end)
    return names
end

local added = {}
local function addColour(collection, tag, slotMap)
    local kismet = assert(live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")), "no Kismet library")
    local manager = assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager")
    local entries = slotEntries(slotMap)
    local source, original, colours
    for _, item in ipairs(entries) do
        local asset = live(kismet:LoadAsset_Blocking(item.entry.EntryAsset))
        local names = asset and vectorNames(asset) or {}
        out("  %s | gender %s | shown %s | state %s | colours: %s", item.name, item.gender,
            asset and tostring(asset.bShowInCustomizationScreen) or "not loaded",
            asset and tostring(asset.ReleasableState) or "-", table.concat(names, ", "))
        if not source and asset and asset.bShowInCustomizationScreen and #names > 0 then
            source, original, colours = item, asset, names
        end
    end
    assert(source, "no visible colour to copy")

    -- Stop before writing unless Lua and the game read the same map the same way.
    local before, count = listedNames(collection, tag, source.gender)
    assert(before[source.name], "the game does not list " .. source.name .. ", so the map was not changed")

    local id = "CosmeticProbe_Magenta_" .. tag:match("[^.]+$")
    assert(not before[id], id .. " is already there")
    out("  copying %s", source.name)
    local copy = live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(id),
        0, 0, false, false, original))
    assert(copy, "the game did not create a copy")
    -- The list holds only soft references, so ask the asset manager to keep the copy in memory.
    manager:AddLoadedAsset(copy, "CosmeticProbe")
    for _, name in ipairs(colours) do copy.VectorParameters:Add(FName(name), MAGENTA) end
    out("  copy made: %s", copy:GetFullName())

    slotMap:Add(FName(id), source.entry)
    local entry = slotMap:Find(FName(id)):get()
    entry.EntryId = FName(id)
    entry.EntryAsset = kismet:Conv_ObjectToSoftObjectReference(copy)
    added[#added+1] = {tag=tag, gender=source.gender, id=id, source=source.name, last=tag:match("[^.]+$"),
        path=copy:GetFullName():match("%s(.+)$")}

    local after, newCount = listedNames(collection, tag, source.gender)
    out("  names %d -> %d | game lists the new one: %s", count, newCount, tostring(after[id] == true))
end

local function check(reason)
    local collection = gnomeCollection()
    if not collection then out("%s: no gnome collection", reason); return end
    local kismet = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    for _, item in ipairs(added) do
        local names = listedNames(collection, item.tag, item.gender)
        local soft = collection:GetCustomizationParameterAsset(FName(item.id), {TagName=FName(item.tag)})
        local asset = live(kismet:LoadAsset_Blocking(soft))
        out("%s: %s listed %s | resolves to %s", reason, item.id, tostring(names[item.id] == true),
            asset and asset:GetFullName() or "nothing")
    end
end

-- The creation screen looks assets up in the asset manager's list, not in the collection.
local function officialAssets()
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")))
    local result, names, count = {}, {}, 0
    library:GetPrimaryAssetObjectList({Name=FName("CustomizationAsset")}, result)
    for _, entry in ipairs(result) do
        local asset = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(asset) then names[asset:GetFName():ToString()] = true; count = count + 1 end
    end
    return names, count
end

-- Which characters wear a magenta colour right now.
local function wearers()
    for _, component in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do
        if live(component) then
            component.FinalCustomizationDescriptor.CustomizationSlots:ForEach(function(_, value)
                local slot = value:get()
                local parameters = slot.SlotParameters:ToString()
                if parameters:find("CosmeticProbe", 1, true) then
                    out("WORN %s in %s by %s", parameters, slot.SlotTag.TagName:ToString(), component:GetFullName())
                end
            end)
        end
    end
end

local function guarded(title, fn, ...)
    local ok, reason = pcall(fn, ...)
    if not ok then out("  FAILED %s: %s", title, tostring(reason)) end
end

-- Where each page keeps its colour buttons.
local GROUPS = {Hat={page="PageHat", group="ColorPickerGroup"}, Hair={page="PageHair", group="HairColorPickerGroup"}}

local function hasButton(panel, item)
    return item.button and live(item.button) and panel:HasChild(item.button)
end

local function addButton(screen, item)
    local where = GROUPS[item.last]
    local page = live(screen[where.page])
    local group = page and live(page[where.group])
    local panel = group and live(group.ColorPickerGroupContent)
    local buttons = group and live(group.ButtonGroup)
    -- The game fills the page after creating it, and refills it when the gnome type changes.
    if not panel or not buttons or panel:GetChildrenCount() < 2 or hasButton(panel, item) then return end

    local sibling = panel:GetChildAt(panel:GetChildrenCount() - 1)
    local factory = assert(live(StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")), "no widget library")
    local player = assert(live(screen:GetOwningPlayer()), "the screen has no player")
    out("%s: adding a button after %d others", item.last, panel:GetChildrenCount())
    local button = assert(live(factory:Create(player, group.ColorPickerClass, player)), "no button created")
    local asset = live(StaticFindObject(item.path))
    assert(asset, "the magenta asset is no longer in memory")
    button:SetNamedAssetToPresent(FName(item.id), asset)
    button.PickColor = MAGENTA
    local slot = panel:AddChild(button)
    buttons:AddWidget(button)
    item.button = button
    guarded("button colour", function() button.ColorVisualizer:SetColorAndOpacity(MAGENTA) end)
    guarded("button spacing", function() slot:SetPadding(sibling.Slot.Padding) end)
    out("%s: button added, %d in the panel, %d in the group", item.last, panel:GetChildrenCount(), buttons:GetButtonCount())
end

local function reportPick(screen, item)
    if not item.button or not live(item.button) then return end
    local picked = item.button:GetSelected()
    if picked ~= item.picked then
        item.picked = picked
        out("%s: magenta button %s", item.last, picked and "SELECTED" or "not selected")
        if picked then guarded("wearers", wearers) end
    end
end

-- Runs only while a creation screen exists.
local function watch(screen, ticks)
    ExecuteInGameThreadWithDelay(500, function()
        if not live(screen) then out("Creation screen closed"); return end
        for _, item in ipairs(added) do
            if not item.failed then
                local ok, reason = pcall(addButton, screen, item)
                if not ok then item.failed = true; out("  FAILED %s button: %s", item.last, tostring(reason)) end
                pcall(reportPick, screen, item)
            end
        end
        if ticks < 1200 then watch(screen, ticks + 1) end
    end)
end

local function register(collection)
    out("Gnome collection found")
    local slots = {}
    collection.CustomizationParameterAssets:ForEach(function(key, value)
        slots[#slots+1] = {tag=key:get().TagName:ToString(), map=value:get().Map}
    end)
    for _, slot in ipairs(slots) do
        out("Slot %s | %d entries", slot.tag, #slot.map)
        local last = slot.tag:match("[^.]+$")
        for _, wanted in ipairs(SLOTS) do
            if last == wanted then guarded(slot.tag, addColour, collection, slot.tag, slot.map) end
        end
    end
    guarded("check", check, "After adding")
    guarded("official list", function()
        local names, count = officialAssets()
        out("Official cosmetic list: %d assets", count)
        for _, item in ipairs(added) do out("  %s in it: %s", item.id, tostring(names[item.id] == true)) end
    end)
    guarded("screen notice", function()
        NotifyOnNewObject("/Script/Angelscript.CharacterCustomizationScreenWidget_AS", function(screen)
            out("Creation screen created")
            for _, item in ipairs(added) do item.button, item.picked, item.failed = nil, nil, nil end
            watch(screen, 1)
        end)
        out("Waiting for the creation screen")
    end)
end

-- The colours must be in the list before the creation screen opens.
local tries = 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, collection = pcall(gnomeCollection)
        if ok and collection then guarded("register", register, collection)
        elseif tries < 300 then wait()
        else out("Gave up: the gnome collection never loaded") end
    end)
end

RegisterKeyBind(Key.F7, function()
    ExecuteInGameThread(function() guarded("check", check, "F7 check"); guarded("wearers", wearers) end)
end)
out("--- %s started", os.date("%Y-%m-%d"))
wait()
