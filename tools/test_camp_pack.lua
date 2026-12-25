-- Run in Lua 5.4 from the kit root. Runs Camp Pack's script against the real API modules.
local main = io.open("CampPack/Scripts/main.lua")
if not main then return end -- The Developer Kit doesn't include Camp Pack.
main:close()
local shared = "Binaries/Win64/ue4ss/Mods/shared/"
package.path = shared .. "?.lua;" .. shared .. "?/?.lua;" .. package.path
package.loaded.UEHelpers = {}
local values, printed, realPrint = {}, {}, print
ModRef = {GetSharedVariable=function(_, k) return values[k] end,
    SetSharedVariable=function(_, k, v) assert(type(v) == "string"); values[k] = v end}
function print(s) printed[#printed+1] = s end
local api = {}
for _, name in ipairs({"items", "buildings", "recipes", "multiplayer"}) do api[name] = require("TrollheimAPI." .. name) end
api.scope = require("TrollheimAPI.scope")
if type(api.scope) == "table" then api.scope = api.scope.new end
package.loaded.TrollheimAPI = api

-- An older runtime gives a message instead of an error.
local items = api.items
api.items = nil
dofile("CampPack/Scripts/main.lua")
assert(#printed == 1 and printed[1]:find("needs TrollheimApi 1.1.0", 1, true) and not next(values))
api.items = items

dofile("CampPack/Scripts/main.lua")
assert(#api.items.list() == 4 and #api.buildings.list() == 1 and #api.recipes.list() == 5)
local function present(path)
    local file = assert(io.open("CampPack/" .. path, "rb"), path .. " is missing")
    assert(#file:read("a") > 100, path .. " is empty")
    file:close()
end
local made = {}
for _, list in ipairs({api.items.list(), api.buildings.list()}) do
    for _, thing in ipairs(list) do
        assert(thing.mod == "CampPack" and thing.icon and thing.description and thing.flavor)
        present(thing.icon)
        if thing.model then present(thing.model) end
        made[thing.mod .. "/" .. thing.id] = 0
        if thing.garment then
            local package = thing.garment:match("^/Game/TrollheimMods/(%w+)/")
            for _, kind in ipairs({"pak", "ucas", "utoc"}) do present("paks/" .. package .. "." .. kind) end
        end
    end
end
for _, recipe in ipairs(api.recipes.list()) do made[recipe.output] = made[recipe.output] + 1 end
for name, count in pairs(made) do assert(count == 1, name .. " needs exactly one recipe") end

-- Saves depend on these on every PC. If one changes, an ID or a slot list was changed.
local first = {
    {"item", "CampSmock", "Item_Mod396", "Item_FlintShard"}, {"item", "ToadstoolHat", "Item_Mod389", "Item_PureWaterCharge"},
    {"item", "CampfireAxe", "Item_Mod005", "Item_SleepArrow"}, {"food", "CampSnack", "Item_ModFood080", "Item_ForestJam"},
    {"building", "RedStool", "Tile_ModProp097", "Tile_ZiplinePole"}
}
for _, entry in ipairs(first) do
    local slots = require("TrollheimAPI." .. entry[1] .. "_slots")
    local kind = entry[1] == "building" and "PlaceablePropDefinition" or entry[1]
    for at, installed in ipairs({true, false}) do
        for _, name in ipairs(slots.order("camppack/" .. entry[2]:lower(), kind, installed)) do
            if kind ~= "PlaceablePropDefinition" or slots.kinds[name] == kind then
                assert(name == entry[2 + at], entry[2] .. " would take " .. name); break
            end
        end
    end
end
ModRef.OnUnload()
assert(#api.items.list() + #api.buildings.list() + #api.recipes.list() + #api.multiplayer.mods() == 0, "the mod left something behind")
print = realPrint
