-- Saves store a building as the ID of its game asset, and Lua cannot add IDs. Each custom building takes
-- over a new place, or one that no active recipe makes. Bombs, the boat and the dwelling post have code of their own. Most
-- other tiles without a recipe stand in the game's own houses, or are variants of tiles with one.
-- Never reorder or remove a name.
local names, paths, kinds = {}, {}, {}
local function add(kind, folder, list)
    for _, name in ipairs(list) do
        names[#names+1], kinds[name] = name, kind
        paths[name] = "/Game/Data/Construction/Definitions/" .. folder .. "/" .. name .. "." .. name
    end
end
add("PlaceablePropDefinition", "Stations", {"Tile_BirdsNest", "Tile_Pantry", "Tile_ZiplinePole"})
add("TileDefinition", "ConstructionTiles", {"Tile_Stair_1_01", "Tile_Stair_2_01",
    "Tile_Stair_C_2_01", "Tile_Stair_C_4_01", "Tile_Stick_1H", "Tile_Stick_2H"})
local places = require("TrollheimAPI.new_places")
local new = {PlaceablePropDefinition=places.furniture, TileDefinition=places.tiles}
for kind, list in pairs(new) do
    for _, name in ipairs(list.names) do kinds[name] = kind end
end
local slots = require("TrollheimAPI.slot_file")("building-slots.txt", names, paths, new)
slots.kinds = kinds
return slots
