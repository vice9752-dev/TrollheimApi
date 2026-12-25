-- Adds colors to the game's gnome collection. Gnomes look up colors by name there. The creation screen
-- colors and custom clothes share this.
local live = require("TrollheimAPI.core").live
local colors = {collection="/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection"}

local function definition(path) return assert(live(StaticFindObject(path)), "missing " .. path) end
colors.definition = definition

-- Returns the gnome's collection, which the game may not have loaded yet.
function colors.load()
    if not live(StaticFindObject(colors.collection)) then LoadAsset(colors.collection) end
    return definition(colors.collection)
end

-- Materials take linear light. Hex colors are sRGB.
function colors.linear(hex)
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

-- Copies a game color, repaints it and lists it under a name in the gnome's collection. choose(id, asset)
-- picks the color to copy. Returns the new color.
function colors.install(collection, name, tag, value, choose)
    local kismet = definition("/Script/Engine.Default__KismetSystemLibrary")
    local map = slotMap(collection, tag)
    local source, original, existing
    map:ForEach(function(key, param)
        local entry, id = param:get(), key:get():ToString()
        if id == name then existing = entry
        elseif not source and not id:find("^Mod%a+_") then
            local asset = live(kismet:LoadAsset_Blocking(entry.EntryAsset))
            if asset and choose(id, asset) then
                source = {id=id, entry=entry, gender=entry.EntryGenderTag.TagName:ToString()}
                original = asset
            end
        end
    end)
    -- The game keeps an earlier copy after a script reload. Repaint it instead of adding another.
    if existing then
        local asset = assert(live(kismet:LoadAsset_Blocking(existing.EntryAsset)), "an earlier copy is no longer in memory")
        paint(asset, value)
        return asset
    end
    assert(source, "found no game color to copy")
    -- Write only when Lua and the game read the same map the same way.
    assert(gameNames(collection, tag, source.gender)[source.id], "the game's color list has an unexpected layout")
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
    assert(gameNames(collection, tag, source.gender)[name], "the game did not list the new color")
    return copy
end

return colors
