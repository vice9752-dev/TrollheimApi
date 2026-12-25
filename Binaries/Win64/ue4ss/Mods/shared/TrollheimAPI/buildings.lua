local wire = require("TrollheimAPI.multiplayer_wire")
local json = require("TrollheimAPI.world_json")
local buildings = {}
local storage = "TrollheimAPI/1/buildings/"
local maxBuildings = 9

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

---@class TrollheimBuilding
---@field mod string Installed mod folder name.
---@field id string Letters and digits. Saves depend on it, so never rename it.
---@field name string
---@field description? string
---@field flavor? string Shown in italics below the description.
---@field like string Game furniture, seat, crafting station, wall or floor to copy, such as "Tile_Table_1x1_01".
---@field icon? string PNG in your mod folder, such as "icons/bundle.png". Defaults to the copied building's icon.

local fields = {mod=true, id=true, name=true, description=true, flavor=true, like=true, icon=true}
-- The path is joined to the mod's folder, so it must not lead out of it.
local function iconPath(value)
    if type(value) ~= "string" or #value > 96 or not value:lower():find("%.png$") then return false end
    for name in (value .. "/"):gmatch("(.-)/") do
        if not name:find("^[%w_][%w_%-%.]*$") then return false end
    end
    return true
end

-- Add a building. A recipe with the output "mod/id" puts it in the building menu. Adding the same
-- mod and ID again replaces it.
---@param building TrollheimBuilding
---@return fun() remove
function buildings.add(building)
    assert(type(building) == "table", "expected a building")
    for key in pairs(building) do assert(fields[key], "unknown building field: " .. tostring(key)) end
    assert(wire.validId(building.mod), "expected the installed mod folder name as mod")
    assert(type(building.id) == "string" and #building.id <= 32 and building.id:match("^%a%w*$"),
        "expected an id of up to 32 letters and digits, starting with a letter")
    assert(wire.validText(building.name, 48), "expected a name of up to 48 bytes")
    assert(building.description == nil or wire.validText(building.description, 240), "expected a description of up to 240 bytes")
    assert(building.flavor == nil or wire.validText(building.flavor, 240), "expected flavor text of up to 240 bytes")
    assert(type(building.like) == "string" and #building.like <= 96 and building.like:match("^Tile_[%w_]+$"),
        "expected a game building such as Tile_Table_1x1_01 as like")
    assert(building.icon == nil or iconPath(building.icon), "expected icon as a PNG in your mod folder, such as icons/bundle.png")
    local key = (building.mod .. "/" .. building.id):lower()
    local list, known = keys(), false
    for _, other in ipairs(list) do known = known or other == key end
    assert(known or #list < maxBuildings, "too many custom buildings")
    local serial = bump()
    put("building/" .. key, json.encode({mod=building.mod, id=building.id, name=building.name, description=building.description,
        flavor=building.flavor, like=building.like, icon=building.icon, serial=serial}))
    if not known then list[#list+1] = key; put("index", table.concat(list, " ")) end
    return function()
        local current = get("building/" .. key)
        if not current or json.decode(current).serial ~= serial then return end
        local rest = {}
        for _, other in ipairs(keys()) do if other ~= key then rest[#rest+1] = other end end
        put("index", table.concat(rest, " "))
        put("building/" .. key, "")
        bump()
    end
end

---@return TrollheimBuilding[] buildings Added on this PC, in the order they were added.
function buildings.list()
    local result = {}
    for _, key in ipairs(keys()) do
        local value = get("building/" .. key)
        if value then
            value = json.decode(value)
            value.serial = nil
            result[#result+1] = value
        end
    end
    return result
end

-- The runtime compares this number to see when anything changed.
function buildings._revision() return get("serial") end

-- Game buildings the runtime has rewritten. They must be recognized again after a script reload.
function buildings._claimed()
    local result = {}
    for name in (get("claimed") or ""):gmatch("%S+") do result[name] = true end
    return result
end
function buildings._claim(claimed)
    local names = {}
    for name in pairs(claimed) do names[#names+1] = name end
    table.sort(names)
    put("claimed", table.concat(names, " "))
end

return buildings
