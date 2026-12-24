local wire = require("TrollheimAPI.multiplayer_wire")
local json = require("TrollheimAPI.world_json")
local cosmetics = {}
local storage = "TrollheimAPI/1/cosmetics/"
local slots = {hat="Hat", hair="Hair", beard="Beard"}
local maxColors = 64

-- Shared variables stay strings for their lifetime. An empty string retires a slot.
local function put(key, value) ModRef:SetSharedVariable(storage .. key, value) end
local function get(key)
    local value = ModRef:GetSharedVariable(storage .. key)
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

---@class TrollheimColor
---@field mod string Installed mod folder name.
---@field id string Letters and digits. Saves store it, so never rename it.
---@field slot 'hat'|'hair'|'beard'
---@field color string "#RRGGBB"

local function keys()
    local result = {}
    for key in (get("index") or ""):gmatch("%S+") do result[#result+1] = key end
    return result
end

-- Add a colour to the gnome creation screen. Adding the same mod, slot and ID again replaces it.
---@param color TrollheimColor
---@return fun() remove
function cosmetics.addColor(color)
    assert(type(color) == "table", "expected a color")
    for key in pairs(color) do
        assert(key == "mod" or key == "id" or key == "slot" or key == "color", "unknown color field: " .. tostring(key))
    end
    assert(wire.validId(color.mod), "expected the installed mod folder name as mod")
    -- Without separators in the ID, two mods can never produce the same saved name.
    assert(type(color.id) == "string" and #color.id <= 32 and color.id:match("^%a%w*$"),
        "expected an id of up to 32 letters and digits, starting with a letter")
    assert(type(color.slot) == "string" and slots[color.slot], "expected slot hat, hair or beard")
    assert(type(color.color) == "string" and color.color:match("^#%x%x%x%x%x%x$"), "expected a color like #FF0099")
    local key = (color.slot .. "/" .. color.mod .. "/" .. color.id):lower()
    local list, known = keys(), false
    for _, other in ipairs(list) do known = known or other == key end
    assert(known or #list < maxColors, "too many custom colors")
    -- The serial tells a reloaded mod's color apart from the one it replaced.
    local serial = (tonumber(get("serial") or "") or 0) + 1
    put("serial", tostring(serial))
    put("color/" .. key, json.encode({mod=color.mod, id=color.id, slot=color.slot,
        color=color.color:upper(), serial=serial}))
    if not known then list[#list+1] = key; put("index", table.concat(list, " ")) end
    return function()
        local current = get("color/" .. key)
        if not current or json.decode(current).serial ~= serial then return end
        local rest = {}
        for _, other in ipairs(keys()) do if other ~= key then rest[#rest+1] = other end end
        put("index", table.concat(rest, " "))
        put("color/" .. key, "")
        put("serial", tostring((tonumber(get("serial") or "") or 0) + 1))
    end
end

---@return TrollheimColor[] colors Registered on this PC, in the order they were added.
function cosmetics.colors()
    local result = {}
    for _, key in ipairs(keys()) do
        local value = get("color/" .. key)
        if value then
            value = json.decode(value)
            result[#result+1] = {mod=value.mod, id=value.id, slot=value.slot, color=value.color}
        end
    end
    return result
end

-- The runtime compares this number to see when anything changed.
function cosmetics._revision() return get("serial") end

-- The name saved with a gnome that wears the color.
function cosmetics._assetName(color)
    return ("ModColor_%s_%s_%s"):format(slots[color.slot], color.mod, color.id)
end

return cosmetics
