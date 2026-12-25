-- Lists a copy of a garment's shape in the gnome's collection, where gnomes look it up by name.
local live = require("TrollheimAPI.core").live
local gnome = require("TrollheimAPI.gnome_colors")

-- Returns the copy of original, which has to be a shape for the slot in tag.
return function(manager, tag, name, original)
    local kismet = gnome.definition("/Script/Engine.Default__KismetSystemLibrary")
    local map, source, existing
    gnome.load().CustomizationMeshAssets:ForEach(function(key, value)
        if key:get().TagName:ToString() == tag then map = value:get().Map end
    end)
    assert(map, "the gnome has nothing to wear there"):ForEach(function(key, value)
        local id, entry = key:get():ToString(), value:get()
        if id == name then existing = entry
        elseif not source and not id:find("^Mod%a+_") then
            local asset = live(kismet:LoadAsset_Blocking(entry.EntryAsset))
            if asset and asset:GetAddress() == original:GetAddress() then source = entry end
        end
    end)
    -- The game keeps an earlier copy after a script reload.
    if existing then return (assert(live(kismet:LoadAsset_Blocking(existing.EntryAsset)), "an earlier copy is no longer in memory")) end
    assert(source, "the copied garment is not in the gnome's list")
    local copy = assert(live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(name),
        0, 0, false, false, original)), "the game did not create a shape")
    manager:AddLoadedAsset(copy, "TrollheimAPI")
    map:Add(FName(name), source)
    local entry = map:Find(FName(name)):get()
    entry.EntryId = FName(name)
    entry.EntryAsset = kismet:Conv_ObjectToSoftObjectReference(copy)
    return copy
end
