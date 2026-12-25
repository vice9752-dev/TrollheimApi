local api = require("TrollheimAPI")
if not (api.items and api.buildings and api.recipes and api.multiplayer) then
    print("[CampPack] Camp Pack needs TrollheimApi 1.1.0 or newer.\n")
    return
end
local scope = api.scope()
-- Everyone in a lobby needs the same version, or they see other items.
scope:defer(api.multiplayer.declare({id="CampPack", version="1.0.0", label="Camp Pack"}))

-- Never rename an ID. Saves depend on them.
local function item(item, recipe)
    item.mod, recipe.mod, recipe.id = "CampPack", "CampPack", "Make" .. item.id
    recipe.output = "CampPack/" .. item.id
    scope:defer(api.items.add(item))
    scope:defer(api.recipes.add(recipe))
end

-- These three are made by hand from what grows around a first camp.
item({
    id="CampSnack", name="Camp Snack", like="Item_Blueberry_Grilled", icon="icons/camp-snack.png",
    description="Eating this fills me up and keeps me warm.",
    flavor="Blueberries on a twig, glazed with resin. Mind the twig.",
    food={hunger=4, warmth=3}, stack=4
}, {inputs={Item_Blueberry=2, Item_FirTwig=1, Item_FirResin=1}, amount=2, like="Recipe_ImprovisedBandage"})
item({
    id="CampfireAxe", name="Campfire Axe", like="Item_FlintAxe", icon="icons/camp-axe.png",
    description="Used for chopping tough materials like wood or tree resin.",
    flavor="Tied together by the campfire. It has held so far."
}, {inputs={Item_Flint=1, Item_FirTwig=1, Item_KirskalLeaf=3}, like="Recipe_FlintHammer"})
item({
    id="ToadstoolHat", name="Toadstool Hat", like="Item_ClothingHatWoven01_Red", icon="icons/toadstool-hat.png",
    model="models/toadstool-hat.glb",
    description="An item of clothing.",
    flavor="Keeps the rain off, and most visitors."
}, {inputs={Item_Chanterelle=1, Item_Moss=4, Item_KirskalLeaf=2}, like="Recipe_ImprovisedBandage"})

-- The smock is as warm as the game's thick robe, so it takes wool and a weaver.
item({
    id="CampSmock", name="Camp Smock", like="Item_ClothingTop03", icon="icons/smock.png",
    garment="/Game/TrollheimMods/CampPack/SK_CampSmock",
    description="An item of clothing.",
    flavor="Patched twice, and still the warmest one here."
}, {inputs={Item_SoftString=4, Item_CoarseFiber=4, Item_KaveldunFluff=20}, like="Recipe_ClothingTop02"})

scope:defer(api.buildings.add({
    mod="CampPack", id="RedStool", name="Toadstool Stool", like="Tile_Stool_01",
    icon="icons/toadstool-stool.png", model="models/toadstool-stool.glb",
    description="Take the weight off your feet.",
    flavor="Three legs, so it never wobbles."
}))
scope:defer(api.recipes.add({
    mod="CampPack", id="BuildRedStool", output="CampPack/RedStool",
    inputs={Item_FirTwig=3, Item_Chanterelle=1}, like="Recipe_Chair_Granit_01"
}))
ModRef.OnUnload = function() scope:close() end
