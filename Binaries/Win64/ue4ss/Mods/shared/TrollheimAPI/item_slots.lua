-- Saves store an item as the path of its game asset. Lua cannot add assets, so each custom item takes over
-- a new place, or one that the developers switched off and renamed to "DEPRECATED".

local folders = {
    Refined={"Brick", "CharredWood", "Cloth", "CoarseNettleFiber", "CuredFirTwig", "FineNettleFiber",
        "MooseFur_Cloth", "StrippedFiber", "StrongRope", "Wood", "Yarn"},
    Boiled={"WoodAshLye"},
    Crafted={"PinePitchGlue"},
    Ammo={"PureWaterArrow", "SleepArrow", "SlowingArrow", "SmokeArrow", "SoundArrow"},
    ["Wielded/Throwable"]={"DazzleCharge", "DozeCharge", "PureWaterCharge", "SlowingCharge", "SmokeCharge"},
    ["Wielded/Instrument"]={"HandWhistle"},
    Wielded={"Bucket", "FlintShard", "KrisSword", "OffensiveShield"}
}
-- Never reorder or remove a name. The position decides where a new item goes first.
local names, paths = {}, {}
for folder, list in pairs(folders) do
    for _, short in ipairs(list) do
        local name = "Item_" .. short
        names[#names+1] = name
        paths[name] = "/Game/Data/Item/" .. folder .. "/" .. name .. "." .. name
    end
end
table.sort(names)

return require("TrollheimAPI.slot_file")("item-slots.txt", names, paths,
    {item=require("TrollheimAPI.new_places").items})
