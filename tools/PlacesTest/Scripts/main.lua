-- Adds a material, a food, a tool, a table and a wall through the API. All of them are new IDs, so each has to
-- take one of the new places (see new_places.lua). Everything costs a few Ground Elder Leaves. Use a test world.
local api = require("TrollheimAPI")
local scope = api.scope()
local flavor = "Made by the places test."
local function add(kind, id, name, like, recipe, leaves, more)
    local thing = {mod="PlacesTest", id=id, name=name, like=like, description="The API gave it a new place.", flavor=flavor}
    for key, value in pairs(more or {}) do thing[key] = value end
    scope:defer(api[kind].add(thing))
    scope:defer(api.recipes.add({mod="PlacesTest", id=id, output="PlacesTest/" .. id,
        inputs={Item_KirskalLeaf=leaves}, like=recipe}))
end
add("items", "Rope", "API Rope", "Item_TwinedRope", "Recipe_ImprovisedBandage", 1)
add("items", "Snack", "API Snack", "Item_Blueberry_Grilled", "Recipe_ImprovisedBandage", 1, {food={hunger=1}})
add("items", "Axe", "API Axe", "Item_FlintAxe", "Recipe_ImprovisedBandage", 2)
add("buildings", "Table", "API Table", "Tile_Table_1x1_01", "Recipe_T_Fireplace", 1)
add("buildings", "Stool", "API Stool", "Tile_Stool_01", "Recipe_T_Fireplace", 1)
add("buildings", "Wall", "API Wall", "Tile_T_F_Wall", "Recipe_T_Fireplace", 1)
ModRef.OnUnload = function() scope:close() end
