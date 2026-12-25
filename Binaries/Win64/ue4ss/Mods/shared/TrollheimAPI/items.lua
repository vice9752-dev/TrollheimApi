local wire = require("TrollheimAPI.multiplayer_wire")
local json = require("TrollheimAPI.world_json")
local items = {}
local storage = "TrollheimAPI/1/items/"
local maxItems, maxNumber = 28, 999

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
---@field like string Game material to copy the look and size from, such as "Item_TwinedRope".
---@field icon? string PNG in your mod folder, such as "icons/bundle.png". Defaults to the copied material's icon.
---@field weight? integer Defaults to the copied material's.
---@field stack? integer Defaults to the copied material's.

local fields = {mod=true, id=true, name=true, description=true, flavor=true, like=true, icon=true, weight=true, stack=true}
local function number(value, least)
    return value == nil or math.type(value) == "integer" and value >= least and value <= maxNumber
end

-- The path is joined to the mod's folder, so it must not lead out of it.
local function iconPath(value)
    if type(value) ~= "string" or #value > 96 or not value:lower():find("%.png$") then return false end
    for name in (value .. "/"):gmatch("(.-)/") do
        if not name:find("^[%w_][%w_%-%.]*$") then return false end
    end
    return true
end

-- Add a material. Recipes refer to it as "mod/id". Adding the same mod and ID again replaces it.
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
    assert(item.icon == nil or iconPath(item.icon), "expected icon as a PNG in your mod folder, such as icons/bundle.png")
    assert(number(item.weight, 0), "expected a weight from 0 to " .. maxNumber)
    assert(number(item.stack, 1), "expected a stack from 1 to " .. maxNumber)
    local key = (item.mod .. "/" .. item.id):lower()
    local list, known = keys(), false
    for _, other in ipairs(list) do known = known or other == key end
    assert(known or #list < maxItems, "too many custom items")
    local serial = bump()
    put("item/" .. key, json.encode({mod=item.mod, id=item.id, name=item.name, description=item.description,
        flavor=item.flavor, like=item.like, icon=item.icon, weight=item.weight, stack=item.stack, serial=serial}))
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
