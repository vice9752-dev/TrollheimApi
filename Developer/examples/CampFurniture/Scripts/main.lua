local api = require("TrollheimAPI")
local scope = api.scope()
-- Everyone in a lobby needs this mod, so guests are told if theirs is missing or different.
scope:defer(api.multiplayer.declare({id="CampFurniture", version="1.0.0", label="Camp Furniture"}))

-- "like" copies the look and size of plain game furniture. "icon" replaces its picture.
scope:defer(api.buildings.add({
    mod="CampFurniture", id="CampTable",
    name="Camp Table",
    description="A long table for the whole camp.",
    flavor="Smells faintly of crushed leaves.",
    like="Tile_Table_1x1_01",
    icon="icons/camp-table.png"
}))
-- The recipe's "like" is a game building. It decides the menu category and the hammer you need.
scope:defer(api.recipes.add({
    mod="CampFurniture", id="CampTable",
    output="CampFurniture/CampTable",
    inputs={Item_KirskalLeaf=2},
    like="Recipe_T_Fireplace"
}))
ModRef.OnUnload = function() scope:close() end
