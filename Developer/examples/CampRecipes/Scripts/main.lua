local api = require("TrollheimAPI")
local scope = api.scope()

-- "like" copies the stations and craft time of a game recipe. Bandages can be made by hand.
scope:defer(api.recipes.add({
    mod="CampRecipes", id="LeafCloak",
    output="Item_MossCloak",
    inputs={Item_KirskalLeaf=2},
    like="Recipe_ImprovisedBandage"
}))
scope:defer(api.recipes.add({
    mod="CampRecipes", id="NeedleRope",
    output="Item_TwinedRope", amount=2,
    inputs={Item_KirskalLeaf=1, Item_FirNeedle=5},
    like="Recipe_ImprovisedBandage"
}))
ModRef.OnUnload = function() scope:close() end
