-- Gives hats a model of their own from a GLB. The game's clothes need a model with bones, and a GLB can only
-- be loaded without. So the copied hat turns invisible, and the model hangs from the head of each gnome
-- that wears it. items_session registers the hats, and recipes_session stops the watch.
local core = require("TrollheimAPI.core")
local diag = require("TrollheimAPI.diagnostics")
local gnome = require("TrollheimAPI.gnome_colors")
local copyShape = require("TrollheimAPI.gnome_shapes")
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

-- The gnome in the inventory has lights of its own. They only reach what is on their channel, so without
-- this the model is black there. The game can change the gnome's channels later.
local function light(entry, wearer, body)
    local on = {false, false, false}
    local function read(mesh)
        if not live(mesh) then return end
        local channels = mesh.LightingChannels
        for i = 1, 3 do on[i] = on[i] or channels["bChannel" .. i - 1] == true end
    end
    read(body)
    wearer.GeneratedCustomizationMeshes:ForEach(function(_, value) read(value:get()) end)
    local key = ("%s %s %s"):format(on[1], on[2], on[3])
    if entry.light == key then return end
    entry.part:SetLightingChannels(on[1], on[2], on[3])
    entry.light = key
end

local function dress(entry, wearer)
    local body = live(wearer.MainCustomizationMesh)
    local hat = body and worn(wearer)
    local part = live(entry.part)
    if part and entry.hat ~= hat then
        part:K2_DestroyComponent(part)
        part = nil
    end
    if hat and not part then part, entry.light = hang(body, hat.mesh), nil end
    entry.part, entry.hat = part, hat
    if part then light(entry, wearer, body) end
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

-- Returns a reference to the hat's shape for its item.
function hats.place(manager, item, original, model)
    local name = prefix .. item.mod .. "_" .. item.id
    local shape = copyShape(manager, tag, name, assert(original, item.like .. " has no shape"))
    if not live(StaticFindObject(invisible)) then LoadAsset(invisible) end
    local none = definition(invisible)
    manager:AddLoadedAsset(none, "TrollheimAPI")
    shape.OverrideMaterials = {none, none, none, none}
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
