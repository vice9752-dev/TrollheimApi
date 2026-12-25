-- Food settings belong to the class of a game item, so custom foods can only take over unused foods.
local names, paths = {}, {}
local function add(folder, list)
    for _, short in ipairs(list) do
        local name = "Item_" .. short
        names[#names+1] = name
        paths[name] = "/Game/Data/Item/" .. folder .. "/" .. name .. "." .. name
    end
end
-- Never reorder or remove a name. The position decides where a new food goes first.
add("Boiled", {"BlackberryJam", "BlueberryJam", "FirconeJam", "ForestJam"})
add("Brews/Unique", {"LurasMoonAle"})

return require("TrollheimAPI.slot_file")("food-slots.txt", names, paths)
