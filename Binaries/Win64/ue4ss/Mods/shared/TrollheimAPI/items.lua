local wire = require("TrollheimAPI.multiplayer_wire")
local json = require("TrollheimAPI.world_json")
local modFile = require("TrollheimAPI.mod_file")
local items = {}
local storage = "TrollheimAPI/1/items/"
-- 28 unused materials and tools, and 5 unused foods
local maxItems, maxNumber, maxEffect = 500, 999, 7

-- Shared variables stay strings for their lifetime. An empty string retires a slot.
local function put(key, value) ModRef:SetSharedVariable(storage .. key, value) end
local function get(key)
    local value = ModRef:GetSharedVariable(storage .. key)
    if type(value) == "string" and value ~= "" then return value end
    return nil
end
local function keys()
    local result = {}
    for key in (get("index") or ""):gmatch("%S+") do result[#result+1] = key end
    return result
end
local function bump()
    local serial = (tonumber(get("serial") or "") or 0) + 1
    put("serial", tostring(serial))
    return serial
end

---@class TrollheimItem
---@field mod string Installed mod folder name.
---@field id string Letters and digits. Saves depend on it, so never rename it.
---@field name string
---@field description? string
---@field flavor? string Shown in italics below the description.
---@field like string Game material, food, tool or garment to copy, such as "Item_TwinedRope".
---@field icon? string PNG in your mod folder, such as "icons/bundle.png". Defaults to the copied item's icon.
---@field model? string GLB in your mod folder, such as "models/hat.glb", only when like is a hat.
---@field garment? string Cooked model with bones, such as "/Game/TrollheimMods/CampClothes/SK_CampSmock", only when like is a garment.
---@field weight? integer Defaults to the copied item's.
---@field stack? integer Defaults to the copied item's.
---@field color? string "#RRGGBB", only when like is a garment with a color. Defaults to the copied garment's.
---@field food? TrollheimFood Only when like is a food. Defaults to the copied food's effects.

---@class TrollheimFood Strength of each effect from 0 (none) to 7 (strongest).
---@field hunger? integer
---@field nourished? integer
---@field warmth? integer
---@field cold? integer
---@field burn? integer
---@field trauma? integer

local fields = {mod=true, id=true, name=true, description=true, flavor=true, like=true, icon=true, model=true, garment=true, weight=true, stack=true, food=true, color=true}
local effects = {hunger=true, nourished=true, warmth=true, cold=true, burn=true, trauma=true}
local function number(value, least)
    return value == nil or math.type(value) == "integer" and value >= least and value <= maxNumber
end

local function food(value)
    if value == nil then return true end
    if type(value) ~= "table" or not next(value) then return false end
    for name, level in pairs(value) do
        if not effects[name] or math.type(level) ~= "integer" or level < 0 or level > maxEffect then return false end
    end
    return true
end

-- Add a material, food, tool or garment. Recipes refer to it as "mod/id". Adding the same mod and ID again replaces it.
---@param item TrollheimItem
---@return fun() remove
function items.add(item)
    assert(type(item) == "table", "expected an item")
    for key in pairs(item) do assert(fields[key], "unknown item field: " .. tostring(key)) end
    assert(wire.validId(item.mod), "expected the installed mod folder name as mod")
    assert(type(item.id) == "string" and #item.id <= 32 and item.id:match("^%a%w*$"),
        "expected an id of up to 32 letters and digits, starting with a letter")
    assert(wire.validText(item.name, 48), "expected a name of up to 48 bytes")
    assert(item.description == nil or wire.validText(item.description, 240), "expected a description of up to 240 bytes")
    assert(item.flavor == nil or wire.validText(item.flavor, 240), "expected flavor text of up to 240 bytes")
    assert(type(item.like) == "string" and #item.like <= 96 and item.like:match("^Item_[%w_]+$"),
        "expected a game item such as Item_TwinedRope as like")
    assert(item.icon == nil or modFile(item.icon, ".png"), "expected icon as a PNG in your mod folder, such as icons/bundle.png")
    assert(item.model == nil or modFile(item.model, ".glb"), "expected model as a GLB in your mod folder, such as models/hat.glb")
    assert(item.garment == nil or type(item.garment) == "string" and #item.garment <= 160 and item.garment:match("^/Game/TrollheimMods/[%w_/]*[%w_]$")
        and not item.garment:find("//", 1, true), "expected garment as a cooked model, such as /Game/TrollheimMods/CampClothes/SK_CampSmock")
    assert(not (item.garment and item.model), "expected either model or garment")
    assert(number(item.weight, 0), "expected a weight from 0 to " .. maxNumber)
    assert(number(item.stack, 1), "expected a stack from 1 to " .. maxNumber)
    assert(item.color == nil or type(item.color) == "string" and item.color:match("^#%x%x%x%x%x%x$"), "expected a color like #FF0099")
    assert(food(item.food), "expected food effects from 0 to " .. maxEffect .. ", such as {hunger=4}")
    local key = (item.mod .. "/" .. item.id):lower()
    local list, known = keys(), false
    for _, other in ipairs(list) do known = known or other == key end
    assert(known or #list < maxItems, "too many custom items")
    local serial = bump()
    put("item/" .. key, json.encode({mod=item.mod, id=item.id, name=item.name, description=item.description,
        flavor=item.flavor, like=item.like, icon=item.icon, model=item.model, garment=item.garment, weight=item.weight, stack=item.stack, food=item.food, color=item.color and item.color:upper(), serial=serial}))
    if not known then list[#list+1] = key; put("index", table.concat(list, " ")) end
    return function()
        local current = get("item/" .. key)
        if not current or json.decode(current).serial ~= serial then return end
        local rest = {}
        for _, other in ipairs(keys()) do if other ~= key then rest[#rest+1] = other end end
        put("index", table.concat(rest, " "))
        put("item/" .. key, "")
        bump()
    end
end

---@return TrollheimItem[] items Added on this PC, in the order they were added.
function items.list()
    local result = {}
    for _, key in ipairs(keys()) do
        local value = get("item/" .. key)
        if value then
            value = json.decode(value)
            value.serial = nil
            result[#result+1] = value
        end
    end
    return result
end

-- The runtime compares this number to see when anything changed.
function items._revision() return get("serial") end

-- Game items the runtime has rewritten. They must be recognized again after a script reload.
function items._claimed()
    local result = {}
    for name in (get("claimed") or ""):gmatch("%S+") do result[name] = true end
    return result
end
function items._claim(claimed)
    local names = {}
    for name in pairs(claimed) do names[#names+1] = name end
    table.sort(names)
    put("claimed", table.concat(names, " "))
end

return items
