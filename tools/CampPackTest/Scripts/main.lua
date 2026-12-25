-- Makes Camp Pack's smock by hand from three leaves, for testing in a world without a weaver.
local api = require("TrollheimAPI")
local scope = api.scope()
scope:defer(api.recipes.add({
    mod="CampPackTest", id="EasySmock",
    output="CampPack/CampSmock",
    inputs={Item_KirskalLeaf=3},
    like="Recipe_ImprovisedBandage"
}))
ModRef.OnUnload = function() scope:close() end
