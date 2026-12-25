local wire = require("TrollheimAPI.multiplayer_wire")
local json = require("TrollheimAPI.world_json")
local recipes = {}
local storage = "TrollheimAPI/1/recipes/"
local maxRecipes, maxInputs, maxAmount = 300, 5, 999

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

---@class TrollheimRecipe
---@field mod string Installed mod folder name.
---@field id string Letters and digits. Never rename it.
---@field output string Item to make, such as "Item_MossCloak", or a custom item or building as "mod/id".
---@field amount? integer Defaults to 1.
---@field inputs table<string, integer> One to five items and their amounts.
---@field like string Game recipe whose stations and craft time to use, such as "Recipe_ImprovisedBandage".
---@field unlock? 'start'|'ingredients' Defaults to 'start'.

local fields = {mod=true, id=true, output=true, amount=true, inputs=true, like=true, unlock=true}
local function item(value)
    if type(value) ~= "string" or #value > 97 then return false end
    local mod, id = value:match("^([^/]+)/(%a%w*)$")
    if mod then return wire.validId(mod) and #id <= 32 end
    return value:match("^Item_[%w_]+$") ~= nil
end
local function amount(value) return math.type(value) == "integer" and value >= 1 and value <= maxAmount end

-- Add a recipe for a game item, or for one from api.items or api.buildings. Adding the same mod and ID again replaces it.
---@param recipe TrollheimRecipe
---@return fun() remove
function recipes.add(recipe)
    assert(type(recipe) == "table", "expected a recipe")
    for key in pairs(recipe) do assert(fields[key], "unknown recipe field: " .. tostring(key)) end
    assert(wire.validId(recipe.mod), "expected the installed mod folder name as mod")
    assert(type(recipe.id) == "string" and #recipe.id <= 32 and recipe.id:match("^%a%w*$"),
        "expected an id of up to 32 letters and digits, starting with a letter")
    assert(item(recipe.output), "expected an output like Item_MossCloak or MyMod/MyItem")
    assert(recipe.amount == nil or amount(recipe.amount), "expected an amount from 1 to " .. maxAmount)
    assert(type(recipe.like) == "string" and #recipe.like <= 96 and recipe.like:match("^Recipe_[%w_]+$"),
        "expected a game recipe such as Recipe_ImprovisedBandage as like")
    local unlock = recipe.unlock == nil and "start" or recipe.unlock
    assert(unlock == "start" or unlock == "ingredients", "expected unlock start or ingredients")
    assert(type(recipe.inputs) == "table", "expected inputs like {Item_KirskalLeaf=2}")
    local names, inputs = {}, {}
    for name, count in pairs(recipe.inputs) do
        assert(item(name) and amount(count), "expected inputs like {Item_KirskalLeaf=2}")
        names[#names+1] = name
    end
    assert(#names >= 1 and #names <= maxInputs, "expected one to five inputs")
    -- Every PC must list the ingredients in the same order.
    table.sort(names)
    for i, name in ipairs(names) do inputs[i] = {item=name, amount=recipe.inputs[name]} end

    local key = (recipe.mod .. "/" .. recipe.id):lower()
    local list, known = keys(), false
    for _, other in ipairs(list) do known = known or other == key end
    assert(known or #list < maxRecipes, "too many custom recipes")
    local serial = bump()
    put("recipe/" .. key, json.encode({mod=recipe.mod, id=recipe.id, output=recipe.output,
        amount=recipe.amount or 1, inputs=inputs, like=recipe.like, unlock=unlock, serial=serial}))
    if not known then list[#list+1] = key; put("index", table.concat(list, " ")) end
    return function()
        local current = get("recipe/" .. key)
        if not current or json.decode(current).serial ~= serial then return end
        local rest = {}
        for _, other in ipairs(keys()) do if other ~= key then rest[#rest+1] = other end end
        put("index", table.concat(rest, " "))
        put("recipe/" .. key, "")
        bump()
    end
end

---@return TrollheimRecipe[] recipes Added on this PC, in the order they were added.
function recipes.list()
    local result = {}
    for _, key in ipairs(keys()) do
        local value = get("recipe/" .. key)
        if value then
            value = json.decode(value)
            local inputs = {}
            for _, input in ipairs(value.inputs) do inputs[input.item] = input.amount end
            result[#result+1] = {mod=value.mod, id=value.id, output=value.output, amount=value.amount,
                inputs=inputs, like=value.like, unlock=value.unlock}
        end
    end
    return result
end

-- The runtime compares this number to see when anything changed.
function recipes._revision() return get("serial") end

-- Game recipes the runtime has rewritten. They must be recognized again after a script reload.
function recipes._claimed()
    local result = {}
    for name in (get("claimed") or ""):gmatch("%S+") do result[name] = true end
    return result
end
function recipes._claim(claimed)
    local names = {}
    for name in pairs(claimed) do names[#names+1] = name end
    table.sort(names)
    put("claimed", table.concat(names, " "))
end

return recipes
