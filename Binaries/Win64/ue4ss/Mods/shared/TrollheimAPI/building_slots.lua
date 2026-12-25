-- Saves store a building as the ID of its game asset, and Lua cannot add IDs. Each custom building takes
-- over a plain one that no active recipe makes. Bombs, the boat and the dwelling post have code of their own.
-- Never reorder or remove a name.
local names, paths = {"Tile_BirdsNest", "Tile_Pantry", "Tile_ZiplinePole"}, {}
for _, name in ipairs(names) do
    paths[name] = "/Game/Data/Construction/Definitions/Stations/" .. name .. "." .. name
end
return require("TrollheimAPI.slot_file")("building-slots.txt", names, paths)
