-- The parts ("fragments") of a game item or building, and icons for them.
local live = require("TrollheimAPI.core").live
local lookPart = "OL_InventoryFragment_WidgetAppearance"
local maxIcon, maxBytes = 1024, 4 * 1024 * 1024
local copies, textures = 0, {}
local parts = {look=lookPart}

local function short(object) return live(object) and object:GetFName():ToString() or "none" end
parts.short = short
function parts.kind(part) return short(live(part) and part:GetClass()) end
function parts.list(defaults)
    local list = {}
    defaults.Fragments:ForEach(function(_, value) list[#list+1] = value:get() end)
    return list
end

-- Returns a reference that the game's own fields for icons and models accept.
function parts.reference(object)
    local kismet = assert(live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")))
    local reference = kismet:Conv_ObjectToSoftObjectReference(object)
    local target = live(reference:GetWeakPtr():Get())
    assert(target and target:GetAddress() == object:GetAddress(), short(object) .. " has no usable reference")
    return reference
end

-- Check the file first, so the game never decodes something that is not a reasonable PNG.
local function checkPng(path)
    local file = assert(io.open(path, "rb"))
    local head, size = file:read(24), file:seek("end")
    file:close()
    assert(head and #head == 24 and head:sub(1, 8) == "\137PNG\r\n\26\n" and head:sub(13, 16) == "IHDR", "the icon is not a PNG")
    local width, height = (">I4I4"):unpack(head, 17)
    assert(width > 0 and height > 0 and width <= maxIcon and height <= maxIcon,
        ("the icon is %dx%d, but the limit is %dx%d"):format(width, height, maxIcon, maxIcon))
    assert(size <= maxBytes, "the icon file is larger than 4 MB")
end

local function loadIcon(manager, mods, item)
    local path = assert(mods, "cannot locate the mods folder") .. item.mod .. "/" .. item.icon
    local texture = live(textures[path])
    if not texture then
        checkPng(path)
        local rendering = assert(live(StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")),
            "the game cannot load images")
        texture = assert(live(rendering:ImportFileAsTexture2D(manager, path)), "the game could not read the icon")
        -- Items only refer to icons by path. Keep the game from unloading the texture.
        manager:AddLoadedAsset(texture, "TrollheimAPI")
        textures[path] = texture
    end
    return parts.reference(texture)
end

-- Returns the icon to use, or nil and the reason to keep the copied one.
function parts.icon(manager, mods, item)
    if not item.icon then return nil end
    local ok, result = pcall(loadIcon, manager, mods, item)
    if ok then return result end
    return nil, result
end

-- Returns a copy of a game object that belongs to outer.
function parts.clone(object, outer)
    copies = copies + 1
    return assert(live(StaticConstructObject(object:GetClass(), outer,
        FName(("TrollheimAPI_%d_%d"):format(os.time(), copies)), 0, 0, false, false, object)), "a part was not copied")
end

-- Gives target its own copies of the donor's parts. edit(kind, part) can change each copy first.
function parts.copy(target, donor, icon, edit)
    local made = {}
    for i, part in ipairs(parts.list(donor)) do
        made[i] = parts.clone(part, target)
        local kind = parts.kind(part)
        if icon and kind == lookPart then made[i].Icon = icon end
        if edit then edit(kind, made[i]) end
    end
    -- Copy a list of the right length, then replace its entries.
    target.Fragments = donor.Fragments
    target.Fragments:ForEach(function(i, value) value:set(made[i]) end)
    local written = parts.list(target)
    assert(#written == #made, "the parts were not saved")
    for i, part in ipairs(written) do assert(part:GetAddress() == made[i]:GetAddress(), "a part was not saved") end
end

function parts.text(target, item)
    target.DisplayName = FText(item.name)
    target.GameplayDescription = FText(item.description or "")
    target.Description = FText(item.flavor or "")
end

return parts
