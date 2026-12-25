-- Gives hats a model of their own. The game's clothes need a model with bones, and mods can only load
-- models without. So the copied hat turns invisible, and the model hangs from the head of each gnome
-- that wears it. items_session registers the hats, and recipes_session stops the watch.
local core = require("TrollheimAPI.core")
local diag = require("TrollheimAPI.diagnostics")
local gnome = require("TrollheimAPI.gnome_colors")
local live, definition = core.live, gnome.definition
local tag, prefix = "Customization.Slot.Hat", "ModShape_Hat_"
local component = "/Script/VallhundGame.OL_CharacterCustomizationComponent"
local invisible = "/Game/Materials/Misc/M_Invisible.M_Invisible"
local schedule, cancel = diag.timers("hats")
-- Each known hat by the name gnomes wear it under.
local known, gnomes, timer, listening, reported = {}, {}, nil, false, nil
local hats = {tag=tag}

local function track(found)
    -- Every class has a hidden template, which is not in the world.
    if not live(found) or found:GetFullName():find("Default__", 1, true) then return end
    for _, entry in ipairs(gnomes) do if core.weakMatches(entry.ref, found) then return end end
    local ref = core.weakObject(found)
    if ref then gnomes[#gnomes+1] = {ref=ref} end
end

local function worn(wearer)
    local name
    wearer.FinalCustomizationDescriptor.CustomizationSlots:ForEach(function(_, value)
        local slot = value:get()
        if slot.SlotTag.TagName:ToString() == tag then name = slot.SlotMesh:ToString() end
    end)
    return name and known[name]
end

local function hang(body, mesh)
    local part = assert(live(body:GetOwner():AddComponentByClass(definition("/Script/Engine.StaticMeshComponent"), false,
        {Rotation={X=0, Y=0, Z=0, W=1}, Translation={X=0, Y=0, Z=0}, Scale3D={X=1, Y=1, Z=1}}, false)), "the game made no hat")
    part:SetMobility(2)
    part:SetCollisionEnabled(0)
    part:SetStaticMesh(mesh)
    part:K2_AttachToComponent(body, FName("headSocket"), 2, 2, 2, false)
    return part
end

local function dress(entry, wearer)
    local body = live(wearer.MainCustomizationMesh)
    local hat = body and worn(wearer)
    local part = live(entry.part)
    if part and entry.hat ~= hat then
        part:K2_DestroyComponent(part)
        part = nil
    end
    if hat and not part then part = hang(body, hat.mesh) end
    entry.part, entry.hat = part, hat
end

local function watch()
    if not listening then
        listening = true
        NotifyOnNewObject(component, function(found)
            -- The game is still making it here.
            ExecuteInGameThread(function() if timer then track(found) end end)
        end)
    end
    if timer then return end
    for _, found in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do track(found) end
    timer = schedule(250, function()
        for i = #gnomes, 1, -1 do
            local wearer = live(gnomes[i].ref:Get())
            if not wearer then table.remove(gnomes, i)
            else
                local ok, reason = pcall(dress, gnomes[i], wearer)
                if not ok and reported ~= reason then
                    reported = reason
                    print("[TrollheimRuntime] Custom hats: " .. tostring(reason) .. "\n")
                end
            end
        end
    end)
end

-- Lists a copy of the hat's shape in the gnome's collection, where gnomes look it up by name.
local function shapeOf(manager, name, original)
    local kismet = definition("/Script/Engine.Default__KismetSystemLibrary")
    local map, source, existing
    gnome.load().CustomizationMeshAssets:ForEach(function(key, value)
        if key:get().TagName:ToString() == tag then map = value:get().Map end
    end)
    assert(map, "the gnome has no hats"):ForEach(function(key, value)
        local id, entry = key:get():ToString(), value:get()
        if id == name then existing = entry
        elseif not source and not id:find("^Mod%a+_") then
            local asset = live(kismet:LoadAsset_Blocking(entry.EntryAsset))
            if asset and asset:GetAddress() == original:GetAddress() then source = entry end
        end
    end)
    -- The game keeps an earlier copy after a script reload.
    if existing then return (assert(live(kismet:LoadAsset_Blocking(existing.EntryAsset)), "an earlier hat is no longer in memory")) end
    assert(source, "the copied hat is not in the gnome's list")
    if not live(StaticFindObject(invisible)) then LoadAsset(invisible) end
    local none = definition(invisible)
    local copy = assert(live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(name),
        0, 0, false, false, original)), "the game did not create a hat")
    manager:AddLoadedAsset(copy, "TrollheimAPI")
    manager:AddLoadedAsset(none, "TrollheimAPI")
    copy.OverrideMaterials = {none, none, none, none}
    map:Add(FName(name), source)
    local entry = map:Find(FName(name)):get()
    entry.EntryId = FName(name)
    entry.EntryAsset = kismet:Conv_ObjectToSoftObjectReference(copy)
    return copy
end

-- Returns a reference to the hat's shape for its item.
function hats.place(manager, item, original, model)
    local name = prefix .. item.mod .. "_" .. item.id
    local shape = shapeOf(manager, name, assert(original, item.like .. " has no shape"))
    known[name] = {mesh=model.mesh}
    watch()
    return definition("/Script/Engine.Default__KismetSystemLibrary"):Conv_ObjectToSoftObjectReference(shape)
end

function hats.stop()
    if timer then cancel(timer) end
    for _, entry in ipairs(gnomes) do
        local part = live(entry.part)
        if part then part:K2_DestroyComponent(part) end
    end
    known, gnomes, timer, reported = {}, {}, nil, nil
end

return hats
