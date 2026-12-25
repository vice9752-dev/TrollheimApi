local api = require("TrollheimAPI")
local scope = api.scope()
-- Everyone in a lobby needs this mod, so guests are told if theirs is missing or different.
scope:defer(api.multiplayer.declare({id="CampFurniture", version="1.0.0", label="Camp Furniture"}))

-- "like" is the game building to copy. "icon" replaces its picture.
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

-- Seats, crafting stations, walls and floors work the same way. "model" replaces the copied look.
for _, building in ipairs({
    {id="CampStool", name="Camp Stool", like="Tile_Stool_01", description="Take the weight off your feet.",
        icon="icons/toadstool-stool.png", model="models/toadstool-stool.glb"},
    {id="CampWorkbench", name="Camp Workbench", like="Tile_Workbench", description="An Artisan Table that costs two leaves."},
    {id="CampWall", name="Camp Wall", like="Tile_T_F_Wall", description="Keeps the draft out of the camp."}
}) do
    building.mod = "CampFurniture"
    scope:defer(api.buildings.add(building))
    scope:defer(api.recipes.add({
        mod="CampFurniture", id=building.id,
        output="CampFurniture/" .. building.id,
        inputs={Item_KirskalLeaf=2},
        like="Recipe_T_Fireplace"
    }))
end
ModRef.OnUnload = function() scope:close() end
