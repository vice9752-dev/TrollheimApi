local api = require("TrollheimAPI")
local scope = api.scope()
-- Everyone in a lobby needs this mod, so guests are told if theirs is missing or different.
scope:defer(api.multiplayer.declare({id="CampItems", version="1.0.0", label="Camp Items"}))

-- "like" copies the look and size of a game material. "icon" replaces its picture.
scope:defer(api.items.add({
    mod="CampItems", id="LeafBundle",
    name="Leaf Bundle",
    description="Unpack it by hand to get the leaves back.",
    flavor="A tidy bundle of leaves, tied for the road.",
    like="Item_TwinedRope",
    icon="icons/leaf-bundle.png",
    weight=1, stack=10
}))
-- Recipes refer to a custom item as "mod/id".
scope:defer(api.recipes.add({
    mod="CampItems", id="PackLeaves",
    output="CampItems/LeafBundle",
    inputs={Item_KirskalLeaf=4},
    like="Recipe_ImprovisedBandage"
}))
scope:defer(api.recipes.add({
    mod="CampItems", id="UnpackLeaves",
    output="Item_KirskalLeaf", amount=4,
    inputs={["CampItems/LeafBundle"]=1},
    like="Recipe_ImprovisedBandage"
}))
ModRef.OnUnload = function() scope:close() end
