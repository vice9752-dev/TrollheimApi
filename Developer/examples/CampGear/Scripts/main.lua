local api = require("TrollheimAPI")
local scope = api.scope()
-- Everyone in a lobby needs this mod, so guests are told if theirs is missing or different.
scope:defer(api.multiplayer.declare({id="CampGear", version="1.0.0", label="Camp Gear"}))

-- Copying a food makes a food. Each effect goes from 0 (none) to 7 (strongest).
scope:defer(api.items.add({
    mod="CampGear", id="CampSnack",
    name="Camp Snack",
    description="Eating this fills me up and keeps me warm.",
    flavor="Sweet, sticky and gone in two bites.",
    like="Item_Blueberry_Grilled",
    food={hunger=7, warmth=4},
    stack=4
}))
-- Copying a tool makes a tool that does the same work.
scope:defer(api.items.add({
    mod="CampGear", id="CampAxe",
    name="Camp Axe",
    description="Used for chopping tough materials like wood or tree resin.",
    flavor="Tied together by the campfire.",
    like="Item_FlintAxe"
}))
scope:defer(api.recipes.add({
    mod="CampGear", id="MakeSnack",
    output="CampGear/CampSnack", amount=3,
    inputs={Item_KirskalLeaf=2},
    like="Recipe_ImprovisedBandage"
}))
scope:defer(api.recipes.add({
    mod="CampGear", id="MakeAxe",
    output="CampGear/CampAxe",
    inputs={Item_KirskalLeaf=2},
    like="Recipe_ImprovisedBandage"
}))
ModRef.OnUnload = function() scope:close() end
