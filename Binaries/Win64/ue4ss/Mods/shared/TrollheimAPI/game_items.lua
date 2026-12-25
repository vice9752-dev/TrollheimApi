-- Finds a game item by name. Recipes only mention some items. A grilled blueberry, for example, is made
-- on a fire without a recipe. This lists where the game keeps the others, without the unused ones that
-- custom items take over. tools/test_game_items.py rebuilds the list from Developer/reference.json.
local live = require("TrollheimAPI.core").live
local folders = {
    [""]=[[
Amber Amber_Corrupted BirchLeaf BirchSap BirchTwig BogIron Bone Braeken Clay CoarseFiber DelicateFeather
DragonflyWing Eggshell Feather FirNeedle FirResin FirTwig Fircone ForgedIron GromildrMoss HardBark Kaveldun
KaveldunCigarr KaveldunFluff Moosefur Moss Mussel MusselMeat MusselPearl MusselShell OakLeaf OakTwig
PineNeedle PineTwig Renlav Resin_Concentrated SawDust ScrapedFeather SoftFiber StingingNettleStem Stone
SturdyFiber TemperedIron ToughFiber VattenKloverFlower VattenKloverPetal]],
    ["Ammo"]=[[
BoneArrow_StrippedBirch BoneArrow_StrippedPine BoneRopeArrow_StrippedBirch BoneRopeArrow_StrippedFir
BoneRopeArrow_StrippedPine DazzleArrow DistractionArrow FireArrow_Small FlintArrow_StrippedFir
FlintArrow_StrippedPine ForgedIronArrow_StrippedOak SharpBoneArrow StinkArrow_StrippedFir
TemperedIronArrow_StrippedBirch TemperedIronArrow_StrippedOak TrainingArrow_Fir]],
    ["Baked"]=[[
BlackberryBread Blackberry_DoughLean BlueberryBread Blueberry_DoughLean ChanterelleBread
Chanterelle_DoughRich DoughLean DoughRich LeanBread LingonberryBread Lingonberry_DoughLean MycenaBread
Mycena_DoughRich PorcinoBread Porcino_DoughRich RichBread]],
    ["Brews"]=[[
BrewableStandIn]],
    ["Brews/Unique"]=[[
LurasMoonAle_Recipe]],
    ["Cooking"]=[[
BirchBarkCup Brew_BirchBarkCup Brew_FiredClayCup Brew_UnfiredClayCup EkollonBowl FiredClayBowl FiredClayCup
GenericBrew GenericStew Stew_EkollonBowl Stew_FiredClayBowl Stew_UnfiredClayBowl UnfiredClayBowl
UnfiredClayCup]],
    ["Crafted"]=[[
FieldBandage HeavyBandage ImprovisedBandage ReinforcedBandage WeakBurnSalve]],
    ["Dried"]=[[
Baeckmurkling_Dried Blackberry_Dried Blueberry_Dried Braenaessla_Dried Chanterelle_Dried FirNeedle_Dried
Goliatmusseron_Dried Harsyra_Dried Hjortron_Dried Lingonberry_Dried LjungFlower_Dried Moss_Dried
Mycena_Dried Porcino_Dried Smultron_Dried Toppmurkla_Dried]],
    ["Fermented"]=[[
Blackberry_Fermented Blueberry_Fermented FermentedMooseDropping Hjortron_Fermented Lingonberry_Fermented
Smultron_Fermented]],
    ["Grilled"]=[[
BaeckMurkling_Grilled Blackberry_Grilled Blueberry_Grilled BraenaesslaRoot_Grilled Chanterelle_Grilled
Goliatmusseron_Grilled HarsyraRoot_Grilled Hazelnut_Grilled Hjortron_Grilled KirskalRoot_Grilled
Lingonberry_Grilled MusselMeat_Grilled Mycena_Grilled NaeckrosRoot_Grilled Porcino_Grilled Smultron_Grilled
StensotaRoot_Grilled Toppmurkla_Grilled]],
    ["Harvested"]=[[
AngsullFlowerNew AngsullLeafNew Baeckmurkling Blackberry Blueberry BraekenStem Braenaessla BraenaesslaFlower
BraenaesslaRoot Brandnava BrandnavaLeaf Brandticka Brannmossa BurntTwig Chanterelle Ekollon Goliatmusseron
Harsyra HarsyraRoot Hazelnut Hjortron HjortronLeaf KirskalLeaf KirskalRoot Lingonberry Ljung LjungFlower
MosippaFlower MosippaLeaf Mycena Naeckros NaeckrosFlower NaeckrosRoot Porcino Roksvamp RotinnFlower Smultron
SmultronFlower SmultronLeaf StensotaLeaf StensotaRoot Svedjeskal Ticka Toppmurkla TuvstarrNew Vitsippa
VitsippaLeaf]],
    ["Picked"]=[[
Flint GraniteRock MooseDroppings Pinecone]],
    ["Quest_Items"]=[[
LostGnomeDwellingTotem LostGnomeReward01 LostItem_Gnome01 LostItem_Gnome02 LostItem_Gnome03 LostItem_Gnome04
LostItem_Gnome05 LostItem_Gnome06 LostItem_Gnome07 LostItem_Gnome08 LostItem_Gnome09 LostItem_Gnome10
LostItem_Gnome11 LostItem_Gnome12 LostItem_Gnome13 LostItem_Gnome14 LostItem_Gnome15 LostItem_Gnome16
LostItem_Gnome17 LostItem_Gnome18 LostItem_Gnome19 LostItem_Gnome20 LostItem_Gnome21 LostItem_Gnome22
LostItem_Gnome23 LostItem_Gnome24 LostItem_Gnome25 LostItem_Gnome26 LostItem_Gnome27 LostItem_Gnome28
LostItem_Gnome29 LostItem_Gnome30]],
    ["Refined"]=[[
BarkFlakes BirchBark Coal CoarseString DoubleTwinedRope FirConeFlour FirconeScale FirconeSeed FungalFlour
HerbalOil PineconeSeed PlantOil ReinforcedTwinedRope ResinPowder ResinousBarkFiber SapPaste SharpBone
SharpFlint SharpGranite ShellPowder SoftString StrippedBirchTwig StrippedFirTwig StrippedOakTwig
StrippedPineTwig SturdyString ToughString TwinedRope]],
    ["Stew"]=[[
BlackMorelStew BlackMorelStewMix ChanterelleStew ChanterelleStewMix HeatherTea HeatherTeaMix MossTea
MossTeaMix MycenaStew MycenaStewMix NettleTea NettleTeaMix PorcinoStew PorcinoStewMix]],
    ["Surface"]=[[
StoneHook WoodHook]],
    ["VaesenSpecific/HaslTroll"]=[[
HaslTroll_PointyRock HaslTroll_ThrowingRock]],
    ["VaesenSpecific/LiljeFaerie"]=[[
LiljeFaerie_Unarmed]],
    ["VaesenSpecific/Lillvaett"]=[[
BeakMask Lilvaett_Rock LoinCloth]],
    ["VaesenSpecific/MossTroll"]=[[
MossTroll_Boulder MossTroll_Pick MossTroll_Unarmed]],
    ["Wielded"]=[[
BirchDigtool BirchRake BoneHammer DebugMiner DefensiveShield_Level1 DefensiveShield_Level2
DefensiveShield_Level3 FeatherBow FirRake FlintAxe FlintHammer FlintSickle ForgedIronAxe ForgedIronHammer
ForgedIronSickle GnomeChime GraniteHammer GrapplingHook ImprovedFeatherBow ImprovedWoodBow PineDigtool
PortableLantern Punch SharpBoneAxe SharpBoneSickle SharpFlintAxe SharpFlintSickle SmokeDispenser Spyglass
Staff Stick TemperedIronAxe TemperedIronHammer TemperedIronSickle Torch TwigEgg WoodBow]],
    ["Wielded/Instrument"]=[[
Bass Flute Guitar Violin]],
    ["Wielded/Placeables"]=[[
DazzleBomb KnockBomb SleepBomb SlowBomb SmallBoat]],
    ["Wielded/Throwable"]=[[
KnockCharge PureWaterDrop]],
    ["Worn"]=[[
Basket ClimbingHook01 ClimbingHook02 ClimbingHook03 ClimbingHook04 ClimbingHook05 GromildrMossCloak
HangGlider01 HangGlider02 HangGlider03 MossCloak Parachute RenlavMossCloak SprygDraengOveralls SprygHat
SprygRobes SprygShoes]],
    ["Worn/Clothes"]=[[
ClothingBottom01_Blue ClothingBottom01_Green ClothingBottom01_Orange ClothingBottom01_Purple
ClothingBottom01_Red ClothingBottom01_Turquoise ClothingBottom01_Yellow ClothingBottom02 ClothingBottom03
ClothingHat01_BarkBrown ClothingHat01_DarkForestGreen ClothingHat01_DuskGrey ClothingHat01_LichenGrey
ClothingHat01_MossGreen ClothingHat01_Pink ClothingHat02_BarkBrown ClothingHat02_DarkForestGreen
ClothingHat02_DuskGrey ClothingHat02_LichenGrey ClothingHat02_MossGreen ClothingHat02_Pink
ClothingHatWoven01_Blue ClothingHatWoven01_Brown ClothingHatWoven01_Green ClothingHatWoven01_Orange
ClothingHatWoven01_Pink ClothingHatWoven01_Purple ClothingHatWoven01_Red ClothingHatWoven02_Blue
ClothingHatWoven02_Brown ClothingHatWoven02_Green ClothingHatWoven02_Orange ClothingHatWoven02_Pink
ClothingHatWoven02_Purple ClothingHatWoven02_Red ClothingHatWoven03_Blue ClothingHatWoven03_Brown
ClothingHatWoven03_Green ClothingHatWoven03_Orange ClothingHatWoven03_Pink ClothingHatWoven03_Purple
ClothingHatWoven03_Red ClothingTop01_Blue ClothingTop01_Green ClothingTop01_Orange ClothingTop01_Purple
ClothingTop01_Red ClothingTop01_Turquoise ClothingTop01_Yellow ClothingTop02 ClothingTop03]],
}
-- End of the list
local paths = {}
for folder, names in pairs(folders) do
    for short in names:gmatch("%S+") do
        local name = "Item_" .. short
        paths[name] = "/Game/Data/Item/" .. (folder == "" and "" or folder .. "/") .. name .. "." .. name
    end
end

return function(api, game, name)
    if game.items[name] then return game.items[name] end
    assert(paths[name], "the game has no usable item " .. name)
    local class = assert(live(api.assets.blueprintClass(paths[name])), "cannot load " .. name)
    assert(class:GetCDO().bIsEnabled, "the game does not use " .. name)
    game.items[name] = class
    return class
end
