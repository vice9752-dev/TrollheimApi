-- Saves store a building as the ID of its game asset, and Lua cannot add IDs. Each custom building takes
-- over one that no active recipe makes. Bombs, the boat and the dwelling post have code of their own. Most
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
add("TileDefinition", "ConstructionTiles", {"Tile_T_F_Wall_Quarter", "Tile_T_F_Wall_Half", "Tile_Stair_1_01",
    "Tile_Stair_2_01", "Tile_Stair_C_2_01", "Tile_Stair_C_4_01"})
local slots = require("TrollheimAPI.slot_file")("building-slots.txt", names, paths)
slots.kinds = kinds
return slots
