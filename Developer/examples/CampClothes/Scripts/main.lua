local api = require("TrollheimAPI")
local scope = api.scope()
-- Everyone in a lobby needs this mod, or they can't see its colors.
scope:defer(api.multiplayer.declare({id="CampClothes", version="1.0.0", label="Camp Clothes"}))

-- Copying a garment makes one with the same shape and effects. "color" dyes it, but not every
-- garment takes a dye. The robe always stays brown.
local clothes = {
    {id="CampLuva", name="Camp Luva", flavor="Bright enough to find in the fog.",
        like="Item_ClothingHatWoven01_Red", color="#FFB000"},
    {id="CampRobe", name="Camp Robe", flavor="Thick wool for long nights by the fire.",
        like="Item_ClothingTop03"},
    {id="CampBottoms", name="Camp Bottoms", flavor="Matches the hat, more or less.",
        like="Item_ClothingBottom01_Blue", color="#FFB000"},
    -- A hat can also have a model of its own.
    {id="CampToadstool", name="Camp Toadstool Hat", flavor="Keeps the rain off, and most visitors.",
        like="Item_ClothingHatWoven01_Red", icon="icons/toadstool-hat.png", model="models/toadstool-hat.glb"},
    -- Other clothes need a model with bones. The files in this mod's paks folder belong in the game's
    -- Content/Paks/~mods folder. Without them, this one looks like the robe.
    {id="CampSmock", name="Camp Smock", flavor="Patched twice, and still the warmest one here.",
        like="Item_ClothingTop03", icon="icons/smock.png", garment="/Game/TrollheimMods/CampClothes/SK_CampSmock"}
}
for _, garment in ipairs(clothes) do
    garment.mod, garment.description = "CampClothes", "An item of clothing."
    scope:defer(api.items.add(garment))
    scope:defer(api.recipes.add({
        mod="CampClothes", id="Make" .. garment.id,
        output="CampClothes/" .. garment.id,
        inputs={Item_KirskalLeaf=2},
        like="Recipe_ImprovisedBandage"
    }))
end
ModRef.OnUnload = function() scope:close() end
