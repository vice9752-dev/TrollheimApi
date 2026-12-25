-- Run in Lua 5.4 from the kit root. Fixtures model item classes, their defaults and copied parts.
local shared = "Binaries/Win64/ue4ss/Mods/shared/"
package.path = shared .. "?.lua;" .. shared .. "?/?.lua;" .. package.path
package.loaded.UEHelpers = {}
local values = {}
ModRef = {GetSharedVariable=function(_, k) return values[k] end,
    SetSharedVariable=function(_, k, v) assert(type(v) == "string"); values[k] = v end}
function FName(text) return {ToString=function() return text end} end
FText = FName
function IsInGameThread() return true end
local printed, realPrint = {}, print
function print(s) printed[#printed+1] = s end
local function logged(text) return table.concat(printed):find(text, 1, true) ~= nil end

local paths, next_ = {}, 0
local function object(path, name, fields)
    next_ = next_ + 1
    local value, address = fields or {}, next_
    if path then paths[path] = value end
    function value:GetAddress() return address end
    function value:IsValid() return true end
    function value:GetFName() return FName(name) end
    function value:GetFullName() return "Class " .. tostring(path) end
    return value
end
function StaticFindObject(path) return paths[path] end
function LoadAsset() end
local function array(list)
    return setmetatable({list=list, ForEach=function(_, fn)
        for i in ipairs(list) do
            fn(i, {get=function() return list[i] end, set=function(_, v) list[i] = v end})
        end
    end}, {__len=function() return #list end})
end
-- Unreal copies arrays on assignment. Entries that are objects stay shared.
local function record(data, value)
    return setmetatable(value, {__index=data, __newindex=function(_, key, new)
        assert(data[key] ~= nil and new ~= nil, key)
        if type(new) == "table" and new.list then
            local list = {}
            for i, entry in ipairs(new.list) do
                if entry.GetAddress then list[i] = entry
                else list[i] = {}; for k, v in pairs(entry) do list[i][k] = v end end
            end
            new = array(list)
        end
        data[key] = new
    end})
end
local kinds, material = {}, object(nil, "OL_InventoryItemDefinition")
local function part(kind, fields)
    kinds[kind] = kinds[kind] or object(nil, kind)
    local value = object(nil, kind .. "_0", fields or {})
    function value:GetClass() return kinds[kind] end
    return value
end
-- Unreal maps copy structs on Add.
local Map = {}
Map.__index, Map.__len = Map, function(map) return #map.order end
local function newMap() return setmetatable({order={}, items={}}, Map) end
function Map:Add(key, value)
    key = key:ToString()
    if not self.items[key] then self.order[#self.order+1] = key end
    self.items[key] = {}
    for k, v in pairs(value) do self.items[key][k] = v end
end
function Map:Find(key) return {get=function() return self.items[key:ToString()] end} end
function Map:ForEach(fn)
    for _, key in ipairs({table.unpack(self.order)}) do
        fn({get=function() return FName(key) end}, {get=function() return self.items[key] end})
    end
end
local function colorMap(source)
    local map = newMap()
    source:ForEach(function(key, value) map:Add(key:get(), value:get()) end)
    return map
end
function StaticConstructObject(class, _, name, _, _, _, _, template)
    local value = object(nil, name:ToString(), {ItemWeight=template.ItemWeight, MaxStackSize=template.MaxStackSize, Icon=template.Icon,
        ItemSize=template.ItemSize and {X=template.ItemSize.X, Y=template.ItemSize.Y},
        CustomizationSlot=template.CustomizationSlot, CustomizationParameters=template.CustomizationParameters,
        CustomizationMesh=template.CustomizationMesh, Mesh=template.Mesh, OverrideMaterial=template.OverrideMaterial,
        Default=template.Default and {Visual=template.Default.Visual}, Overrides=template.Overrides,
        VectorParameters=template.VectorParameters and colorMap(template.VectorParameters)})
    function value:GetClass() return class end
    return value
end
local function item(path, name, options)
    options = options or {}
    local list = options.blank and {} or {part("OL_InventoryFragment_WidgetAppearance", {Icon="game icon"}),
        part("OL_ItemFragment_InventoryData", {ItemWeight=3, MaxStackSize=30, ItemSize=options.size or {X=2, Y=1}})}
    if options.extra then list[3] = part(options.extra, options.fields) end
    if options.world then list[4] = part("OL_InventoryFragment_WorldSettings", {Mesh="game model", OverrideMaterial="game paint"}) end
    if options.visual then list[5] = part("InventoryFragment_VisualRepresentation", {Default={Visual=options.visual}, Overrides=array({})}) end
    local defaults = record({DisplayName=FText(options.title or name), Description=FText("d"),
        GameplayDescription=FText("g"), ItemTags=name, Fragments=array(list), bIsEnabled=not options.off}, object(nil, "Default__" .. name))
    local class = object(path, name .. "_C")
    function class:GetCDO() return defaults end
    function class:GetSuperStruct() return options.parent or material end
    return class
end
local function data(class)
    for _, value in ipairs(class:GetCDO().Fragments.list) do if value.MaxStackSize then return value end end
end

-- An in-memory item-slots.txt
local files, broken, pictures = {}, nil, {}
local realOpen = io.open
io.open = function(path, mode)
    if path:find("%.png$") then
        local picture = pictures[path:match("/Mods/(.+)$")]
        if not picture then return nil, "no such file", 2 end
        return {read=function(_, count) return picture:sub(1, count) end, seek=function() return #picture end, close=function() end}
    end
    if not path:find("%-slots%.txt") then return realOpen(path, mode) end
    if mode == "r" then
        if broken == "read" then return nil, "denied", 13 end
        if not files[path] then return nil, "missing", 2 end
        return {read=function() return files[path] end, close=function() return true end}
    end
    if broken == "write" then return nil, "disk full", 28 end
    return {write=function(file, ...) files[path] = table.concat({...}); return file end, close=function() return true end}
end
os.remove = function(path) files[path] = nil; return true end
os.rename = function(from, to)
    if not files[from] then return nil, "missing" end
    files[to], files[from] = files[from], nil
    return true
end

-- Declarations
local items, recipes = require("TrollheimAPI.items"), require("TrollheimAPI.recipes")
local function base(changes)
    local value = {mod="Camp", id="Bundle", name="Camp Bundle", like="Item_Rope", weight=2, stack=5}
    for k, v in pairs(changes or {}) do value[k] = v end
    return value
end
local function fails(changes, why)
    local ok, reason = pcall(items.add, base(changes))
    assert(not ok and tostring(reason):find(why, 1, true), tostring(reason))
end
fails({mod="../x"}, "folder name"); fails({id="a b"}, "letters and digits"); fails({name=" "}, "expected a name")
fails({name="<b>x"}, "expected a name"); fails({description="a\nb"}, "description"); fails({flavor=("x"):rep(241)}, "flavor")
fails({like="Rope"}, "as like"); fails({weight=-1}, "weight"); fails({stack=0}, "stack"); for _, bad in ipairs({1, {}, {hunger=8}, {hunger=-1}, {hunger=1.5}, {speed=1}}) do fails({food=bad}, "food effects") end
for _, bad in ipairs({"red", "#12345", "112233", 1}) do fails({color=bad}, "expected a color like") end
fails({colour="x"}, "unknown item field")
for _, bad in ipairs({"x", "x.png", "../x.glb", ".glb", 1}) do fails({model=bad}, "expected model") end
for _, bad in ipairs({"x", 1, "/Game/Other/SK_X", "/Game/TrollheimMods/", "/Game/TrollheimMods/../SK_X", "/Game/TrollheimMods//SK_X", "/Game/TrollheimMods/SK_X.SK_X"}) do
    fails({garment=bad}, "expected garment")
end
fails({garment="/Game/TrollheimMods/Camp/SK_X", model="models/hat.glb"}, "either model or garment")
for _, bad in ipairs({"x", "x.jpg", "../x.png", "a/../x.png", "/x.png", "C:/x.png", "a\\x.png", "a//x.png", ".png", "a/.png", "x .png", 1}) do
    fails({icon=bad}, "expected icon")
end
assert(#items.list() == 0)
local stale = items.add(base({name="Old"}))
local removeBundle = items.add(base())
stale()
assert(#items.list() == 1 and items.list()[1].name == "Camp Bundle", "a stale removal took its replacement")
local function recipe(id, output, inputs)
    return {mod="Camp", id=id, output=output, inputs=inputs, like="Recipe_Bandage"}
end
for _, bad in ipairs({"Camp/a_b", "../x", "Camp/", "/x", "a/b/c"}) do
    assert(not pcall(recipes.add, recipe("X", bad, {Item_Leaf=1})), bad)
end
recipes.add(recipe("Pack", "Camp/Bundle", {Item_Leaf=2}))
recipes.add(recipe("Unpack", "Item_Leaf", {["Camp/Bundle"]=1}))

-- The game
local slots = require("TrollheimAPI.item_slots")
assert(#slots.old == 28 and #slots.names == 28 + 399 and slots.path:find("TrollheimRuntime/item%-slots%.txt$"))
local foodSlots = require("TrollheimAPI.food_slots")
assert(#foodSlots.old == 5 and #foodSlots.names == 5 + 99 and foodSlots.path:find("TrollheimRuntime/food%-slots%.txt$"))
local ghosts, consumable = {}, object(nil, "ConsumableItemDefinition")
local numbers = {"HungerBuff", "NourishedBuff", "WarmthBuff", "ColdBuff", "BurnBuff", "TraumaBuff", "Tier",
    "TierAdjustment", "ConsumeDuration", "ConsumeDurationAdjustment", "LevelMultiplier"}
local function edible(class, value)
    local defaults = class:GetCDO()
    local raw = getmetatable(defaults).__index
    for _, name in ipairs(numbers) do raw[name] = value end
    raw.UseManualConsumeDuration, raw.ShouldGiveDefaultConsumeAbility, raw.CueTag = false, true, "cue" .. value
    raw.ConsumableEffects, raw.ConsumableGE = array({}), array({})
    return class
end
local function loadSlots()
    for _, name in ipairs(slots.old) do
        ghosts[name] = item(slots.paths[name] .. "_C", name, {off=true, title="DEPRECATED " .. name})
    end
    for _, name in ipairs(foodSlots.old) do
        ghosts[name] = edible(item(foodSlots.paths[name] .. "_C", name, {off=true, title="DEPRECATED " .. name, parent=consumable}), 0)
    end
end
loadSlots()
local leaf, rope = item(nil, "Item_Leaf"), item(nil, "Item_Rope")
local sword = item(nil, "Item_Sword", {extra="InventoryFragment_Abilities"})
local food = edible(item(nil, "Item_Food", {parent=consumable, extra="InventoryFragment_SimpleProcessing"}), 2)
local bow, stew = item(nil, "Item_Bow", {extra="InventoryFragment_Ranged"}), item(nil, "Item_Stew", {parent=consumable, extra="InventoryFragment_ReturnableVessel"})
local hat = item(nil, "Item_Hat", {parent=object(nil, "HatDefinition")})
local all = {}
local function gameRecipe(name, enabled, input, output)
    all[#all+1] = record({Enabled=enabled, InputItems=array({{ItemId=input, Amount=1}}), OutPutItem=output, OutputAmount=1,
        SourceTags="Hand", CraftingCue="cue", HasCraftTime=true, CraftingTime=1, DiscoveryCondition=1,
        SpecialItems=array({}), OtionalAdditionalOutputItems=array({})}, object("/R." .. name, name))
end
gameRecipe("Recipe_Bandage", true, leaf, rope); gameRecipe("Recipe_Sword", true, leaf, sword)
gameRecipe("Recipe_Bow", true, leaf, bow); gameRecipe("Recipe_Stew", true, leaf, stew); gameRecipe("Recipe_Hat", true, leaf, hat)
gameRecipe("Recipe_Food", true, leaf, food); gameRecipe("Recipe_Jam", false, leaf, ghosts.Item_ForestJam); gameRecipe("Recipe_Brick", false, leaf, ghosts.Item_Brick)
for i = 1, 4 do gameRecipe("DEPRECATED_Recipe_" .. i, false, leaf, ghosts.Item_Wood) end
local library = object("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary", "Library")
function library:GetPrimaryAssetObjectList(_, result) for i, value in ipairs(all) do result[i] = value end end
local kismet = object("/Script/Engine.Default__KismetSystemLibrary", "Kismet")
function kismet:Conv_ObjectToSoftObjectReference(value)
    return {GetWeakPtr=function() return {Get=function() return value end} end}
end
function kismet:LoadAsset_Blocking(reference) return reference and reference:GetWeakPtr():Get() end
local kept = {}
local manager = object(nil, "Manager")
function manager:AddLoadedAsset(value) kept[value] = true end
function FindFirstOf() return manager end
local rendering, imports, unreadable = object("/Script/Engine.Default__KismetRenderingLibrary", "Rendering"), 0, false
function rendering:ImportFileAsTexture2D(context, path)
    assert(context == manager and path:find("/Mods/Camp/icons/", 1, true), path)
    imports = imports + 1
    if unreadable then return {IsValid=function() return false end} end
    return object(nil, "Texture2D_" .. imports)
end
local loops = {}
package.loaded["TrollheimAPI.diagnostics"] = {count=function() end, timers=function()
    return function(_, fn) local id = {}; loops[id] = fn; return id end, function(id) loops[id] = nil end
end}
local function tick() for _ = 1, 3 do for _, fn in pairs(loops) do fn() end end end
local api = {items=items, buildings=require("TrollheimAPI.buildings"), recipes=recipes, assets=require("TrollheimAPI.core").api.assets}
local session = require("TrollheimAPI.recipes_session")
local stop = session(api)
local function find(title)
    local found
    for name, class in pairs(ghosts) do
        if class:GetCDO().DisplayName:ToString() == title and class:GetCDO().bIsEnabled then
            assert(not found, "two items named " .. title); found = name
        end
    end
    return found
end
local function makes(class)
    for _, value in ipairs(all) do
        if value.Enabled and value:GetFName():ToString():find("^DEPRECATED") and value.OutPutItem == class then return value end
    end
end

-- Placing an item, and recipes in both directions
tick()
local slot = assert(find("Camp Bundle"), table.concat(printed))
local bundle = ghosts[slot]
assert(data(bundle).ItemWeight == 2 and data(bundle).MaxStackSize == 5 and kept[bundle] and bundle:GetCDO().ItemTags == "Item_Rope")
assert(bundle:GetCDO().Description:ToString() == "" and data(rope).ItemWeight == 3 and data(rope).MaxStackSize == 30, "changed the copied item")
assert(makes(bundle) and makes(leaf).InputItems.list[1].ItemId == bundle)
assert(files[slots.path] == "camp/bundle " .. slot .. " 2x1\n" and logged("2 ready, with 1 custom items"))

-- Icons
local function look(class) return class:GetCDO().Fragments.list[1].Icon end
local function png(width, height) return "\137PNG\r\n\26\n\0\0\0\13IHDR" .. (">I4I4"):pack(width, height) .. "rest" end
local function withIcon(changes)
    changes.icon = changes.icon or "icons/bundle.png"
    items.add(base(changes)); tick()
    assert(find(changes.name or "Camp Bundle") == slot, "an icon moved or removed the item")
    return look(bundle)
end
assert(look(bundle) == "game icon")
assert(withIcon({}) == "game icon" and logged("item camp/bundle icon: ") and logged("no such file"))
pictures["Camp/icons/bundle.png"] = "GIF89a, and enough other bytes to read"
assert(withIcon({}) == "game icon" and logged("the icon is not a PNG"))
pictures["Camp/icons/bundle.png"] = png(2048, 64)
assert(withIcon({}) == "game icon" and logged("the icon is 2048x64"))
pictures["Camp/icons/bundle.png"] = png(64, 64) .. ("x"):rep(4 * 1024 * 1024)
assert(withIcon({}) == "game icon" and logged("larger than 4 MB") and imports == 0, "the game was given a bad file")
pictures["Camp/icons/bundle.png"] = png(256, 256)
unreadable = true
assert(withIcon({}) == "game icon" and logged("could not read the icon"))
unreadable = false
local picture = withIcon({}):GetWeakPtr():Get()
assert(picture:GetFName():ToString() == "Texture2D_2" and kept[picture] and look(rope) == "game icon", "changed the copied item")
assert(withIcon({weight=2}):GetWeakPtr():Get() == picture and imports == 2, "loaded the same icon twice")
removeBundle = items.add(base()); tick()
assert(look(bundle) == "game icon", "kept a removed icon")

-- An item keeps its slot when other mods come and go, even one that would have taken it.
local rival
for i = 1, 5000 do
    if slots.order("a/r" .. i, "item", false)[1] == slot then rival = "r" .. i; break end
end
local removeRival = items.add({mod="A", id=rival, name="Rival", like="Item_Rope"})
tick()
assert(find("Camp Bundle") == slot and find("Rival") ~= slot and data(ghosts[find("Rival")]).MaxStackSize == 30)
removeBundle(); tick()
assert(not find("Camp Bundle") and logged("no mod added the item Camp/Bundle"), "a removed item stayed")
items.add({mod="A", id="Third", name="Third", like="Item_Rope"}); tick()
assert(find("Third") ~= slot, "gave away the slot of a removed mod")
removeBundle = items.add(base()); tick()
assert(find("Camp Bundle") == slot, "a reinstalled mod lost its slot")

-- A restart reads the file. A script reload recognizes the rewritten items.
stop(); stop = session(api); tick()
assert(find("Camp Bundle") == slot)
local third = find("Third")
stop(); values["TrollheimAPI/1/items/claimed"] = ""; values["TrollheimAPI/1/recipes/claimed"] = ""
loadSlots()
for _, value in ipairs(all) do
    if value:GetFName():ToString():find("^DEPRECATED") then value.Enabled = false end
end
stop = session(api); tick()
assert(find("Camp Bundle") == slot and find("Third") == third, "a restart moved an item")

-- Tools use the same slots as materials, foods have their own, and both keep them.
local removeSword = items.add(base({id="Sword", name="Camp Sword", like="Item_Sword"}))
local removeSnack = items.add(base({id="Snack", name="Camp Snack", like="Item_Food", food={hunger=7, warmth=0}}))
tick()
local blade, snack = assert(find("Camp Sword")), assert(find("Camp Snack"), table.concat(printed))
assert(slots.paths[blade] and foodSlots.paths[snack] and #ghosts[blade]:GetCDO().Fragments.list == 3)
assert(files[foodSlots.path] == "camp/snack " .. snack .. " 2x1\n" and not files[slots.path]:find("snack"))
local eaten = ghosts[snack]:GetCDO()
assert(eaten.HungerBuff == 7 and eaten.WarmthBuff == 0 and eaten.NourishedBuff == 2 and eaten.Tier == 2 and eaten.CueTag == "cue2")
assert(food:GetCDO().HungerBuff == 2 and food:GetCDO().WarmthBuff == 2, "changed the copied food")
items.add(base({id="Snack", name="Camp Snack", like="Item_Food"})); tick()
assert(find("Camp Snack") == snack and eaten.HungerBuff == 2 and eaten.WarmthBuff == 2, "kept old effects")
local extra = {}
for i = 1, 5 do extra[i] = items.add(base({id="Meal" .. string.char(64 + i), name="Meal" .. i, like="Item_Food"})) end
tick()
assert(logged("the game has no unused food left") and find("Camp Snack") == snack and find("Camp Bundle") == slot)
for _, remove in ipairs(extra) do remove() end
items.add(base({id="Snack", name="Camp Snack", like="Item_Food"}))()
removeSword(); tick()
assert(not find("Camp Sword") and not find("Camp Snack"))

-- Other kinds cannot be copied yet, and slots are not game items.
local function rejected(changes, why)
    changes.id = "Bad"; changes.name = "Bad"
    local remove = items.add(base(changes)); tick()
    assert(logged(why) and not find("Bad") and find("Camp Bundle") == slot, why)
    remove()
end
rejected({like="Item_Bow"}, "Item_Bow cannot be copied yet, because it has InventoryFragment_Ranged")
rejected({like="Item_Stew"}, "because it has InventoryFragment_ReturnableVessel")
rejected({like="Item_Hat"}, "Item_Hat cannot be copied yet")
rejected({food={hunger=1}}, "Item_Rope is not a food")
rejected({like="Item_ForestJam"}, "the game has no usable item Item_ForestJam")
rejected({like="Item_Brick"}, "the game has no usable item Item_Brick")

-- Foods cooked on a fire have no recipe. They can still be copied and used in recipes.
files[foodSlots.path] = nil -- The foods above still hold all five slots.
local grilled = "/Game/Data/Item/Grilled/Item_Blueberry_Grilled.Item_Blueberry_Grilled_C"
rejected({like="Item_Blueberry_Grilled"}, "cannot load Item_Blueberry_Grilled")
local berry = edible(item(grilled, "Item_Blueberry_Grilled", {parent=consumable, extra="InventoryFragment_SimpleProcessing"}), 1)
local removeBerry = items.add(base({id="Berry", name="Camp Berry", like="Item_Blueberry_Grilled", food={hunger=7}}))
local removeUse = recipes.add(recipe("UseBerry", "Camp/Berry", {Item_Blueberry_Grilled=1}))
tick()
local cooked = ghosts[assert(find("Camp Berry"), table.concat(printed))]
assert(cooked:GetCDO().HungerBuff == 7 and makes(cooked).InputItems.list[1].ItemId == berry)
removeUse(); removeBerry(); tick()
local off = item("/Game/Data/Item/Grilled/Item_Hjortron_Grilled.Item_Hjortron_Grilled_C", "Item_Hjortron_Grilled", {off=true})
rejected({like="Item_Hjortron_Grilled"}, "the game does not use Item_Hjortron_Grilled")

-- Clothes keep the copied shape and get their own color, which gnomes find by its name.
local tag = "Customization.Slot.Hat"
local function color(name)
    local values = newMap()
    values:Add(FName("ClothColor"), {R=0.5, G=0.5, B=0.5, A=1})
    local value = object("/Game/" .. name, name, {VectorParameters=values})
    function value:GetClass() return "color" end
    function value:GetOuter() return "outer" end
    return value
end
local red, blue, hats = color("Red"), color("Blue"), newMap()
for name, value in pairs({Red=red, Blue=blue}) do
    hats:Add(FName(name), {EntryId=FName(name), EntryGenderTag={TagName=FName("Any")}, EntryAsset=kismet:Conv_ObjectToSoftObjectReference(value)})
end
local function garment(title, value)
    local class = item(nil, title, {extra="InventoryFragment_Customization", fields={CustomizationSlot={TagName=FName(tag)},
        CustomizationParameters=value and kismet:Conv_ObjectToSoftObjectReference(value)}})
    gameRecipe("Recipe_" .. title, true, leaf, class)
    return class
end
local cap, cloak = garment("Item_Cap", red), garment("Item_Cloak")
local function worn(class) return class:GetCDO().Fragments.list[3].CustomizationParameters:GetWeakPtr():Get() end
rejected({like="Item_Cloak", color="#00FF00"}, "Item_Cloak has no color to change")
rejected({color="#00FF00"}, "Item_Rope has no color to change")
stop(); values["TrollheimAPI/1/items/claimed"] = ""; loadSlots()
for _, value in ipairs(all) do if value:GetFName():ToString():find("^DEPRECATED") then value.Enabled = false end end
stop = session(api)
items.add(base({id="Cap", name="Camp Cap", like="Item_Cap", color="#00ff00"})); tick()
local capSlot = assert(find("Camp Cap"), table.concat(printed))
assert(worn(ghosts[capSlot]) == red and logged("item camp/cap color: "), "a garment without its color was lost")
local collection = object("/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection", "Gnomes",
    {CustomizationParameterAssets={ForEach=function(_, fn) fn({get=function() return {TagName=FName(tag)} end}, {get=function() return {Map=hats} end}) end}})
function collection:GetAllNamesForParameterSlot()
    local list = {}
    for i, name in ipairs(hats.order) do list[i] = FName(name) end
    return list
end
items.add(base({id="Cap", name="Camp Cap", like="Item_Cap", color="#00ff00"})); tick()
local dyed = worn(ghosts[capSlot])
assert(find("Camp Cap") == capSlot and dyed:GetFName():ToString() == "ModCloth_Hat_Camp_Cap" and kept[dyed], table.concat(printed))
assert(dyed.VectorParameters.items.ClothColor.G == 1 and dyed.VectorParameters.items.ClothColor.R == 0)
assert(#hats == 3 and hats.items.ModCloth_Hat_Camp_Cap.EntryId:ToString() == "ModCloth_Hat_Camp_Cap")
assert(worn(cap) == red and red.VectorParameters.items.ClothColor.R == 0.5, "changed the copied garment")
items.add(base({id="Cap", name="Camp Cap", like="Item_Cap", color="#0000FF"})); tick()
assert(worn(ghosts[capSlot]) == dyed and dyed.VectorParameters.items.ClothColor.B == 1 and #hats == 3, "added a color twice")
items.add(base({id="Cap", name="Camp Cap", like="Item_Cap"})); tick()
assert(worn(ghosts[capSlot]) == red, "kept a removed color")
items.add(base({id="Cap", name="Camp Cap", like="Item_Cloak"})); tick()
assert(find("Camp Cap") == capSlot and not ghosts[capSlot]:GetCDO().Fragments.list[3].CustomizationParameters)
items.add(base({id="Cap", name="Camp Cap", like="Item_Cloak"}))(); tick()

-- A hat can have a model of its own. It also shows when the hat is dropped.
local models, hatShapes = package.loaded["TrollheimAPI.asset_models"], package.loaded["TrollheimAPI.hats_session"]
local loadModel, placeHat, mesh, felt, badModel = models.load, hatShapes.place, object(nil, "Mesh"), object(nil, "Felt"), nil
function mesh:GetMaterial() return felt end
models.load = function(_, mods, value)
    if not value.model then return nil end
    assert(mods:find("/Mods/$") and value.mod == "Camp" and value.model == "models/hat.glb")
    if badModel == "file" then return nil, "the model is odd" end
    return {mesh=mesh, reference=kismet:Conv_ObjectToSoftObjectReference(mesh)}
end
local loadLying, ground = models.lying, object(nil, "Ground")
models.lying = function(_, _, value)
    assert(value.model == "models/hat.glb")
    if badModel == "lying" then return nil, "the model is not applied" end
    return kismet:Conv_ObjectToSoftObjectReference(ground)
end
local gameShape = object(nil, "Shape")
hatShapes.place = function(_, value, original, model)
    assert(value.id == "Cap" and original == gameShape and model.mesh == mesh)
    if badModel == "shape" then error("the hat is not in the list", 0) end
    return "own shape"
end
local meshLook = "ItemVisualRepresentation_Mesh_StaticMesh"
local gameLook = part(meshLook, {Mesh="game bundle", OverrideMaterial="game paint"})
local felthat = item(nil, "Item_Felt", {extra="InventoryFragment_Customization", world=true, visual=gameLook, fields={CustomizationSlot={TagName=FName(tag)},
    CustomizationMesh=kismet:Conv_ObjectToSoftObjectReference(gameShape)}})
gameRecipe("Recipe_Felt", true, leaf, felthat)
gameRecipe("Recipe_Shirt", true, leaf, item(nil, "Item_Shirt", {extra="InventoryFragment_Customization",
    fields={CustomizationSlot={TagName=FName("Customization.Slot.Torso")}}}))
rejected({like="Item_Shirt", model="models/hat.glb"}, "Item_Shirt is not a hat, and only hats can have their own model")
rejected({model="models/hat.glb"}, "Item_Rope is not a hat")
local function hatParts(model)
    items.add(base({id="Cap", name="Camp Cap", like="Item_Felt", model=model})); tick()
    local list = ghosts[assert(find("Camp Cap"), table.concat(printed))]:GetCDO().Fragments.list
    return list[3], list[4], list[5].Default.Visual
end
local wornPart, worldPart, look = hatParts("models/hat.glb")
assert(wornPart.CustomizationMesh == "own shape" and worldPart.Mesh:GetWeakPtr():Get() == ground
    and worldPart.OverrideMaterial:GetWeakPtr():Get() == felt, table.concat(printed))
assert(look ~= gameLook and look.Mesh:GetWeakPtr():Get() == ground and look.OverrideMaterial:GetWeakPtr():Get() == felt
    and gameLook.Mesh == "game bundle" and gameLook.OverrideMaterial == "game paint", "the game's hat changed too")
badModel = "lying"
wornPart, worldPart, look = hatParts("models/hat.glb")
assert(look.Mesh:GetWeakPtr():Get() == mesh and logged("item camp/cap dropped look: the model is not applied"), "a dropped hat lost its model")
badModel = nil
-- A look of another kind stays, and the hat still works.
felthat:GetCDO().Fragments.list[5].Default.Visual = part("ItemVisualRepresentation_Empty", {})
wornPart, worldPart, look = hatParts("models/hat.glb")
assert(wornPart.CustomizationMesh == "own shape" and look.Mesh == nil
    and logged("item camp/cap dropped look: ") and logged("a dropped one keeps the copied look, which is ItemVisualRepresentation_Empty"), table.concat(printed))
felthat:GetCDO().Fragments.list[5].Default.Visual = gameLook
for problem, why in pairs({file="the model is odd", shape="the hat is not in the list"}) do
    badModel = problem
    wornPart, worldPart, look = hatParts("models/hat.glb")
    assert(look == gameLook and wornPart.CustomizationMesh:GetWeakPtr():Get() == gameShape and worldPart.Mesh == "game model"
        and worldPart.OverrideMaterial == "game paint" and logged("item camp/cap model: " .. why), "a bad model cost the hat its look")
end
models.load, models.lying, hatShapes.place = loadModel, loadLying, placeHat

-- Any garment can have a cooked model that bends. The rest of the item stays like the copied one.
local garments = package.loaded["TrollheimAPI.garments_session"]
local placeGarment, smock, badGarment = garments.place, "/Game/TrollheimMods/Camp/SK_Smock", false
garments.place = function(_, value, slot, original)
    assert(value.garment == smock and slot == tag and original == gameShape)
    if badGarment then error("the game has no smock", 0) end
    return "bending shape"
end
rejected({garment=smock}, "Item_Rope is not a garment")
local function garmentParts()
    items.add(base({id="Cap", name="Camp Cap", like="Item_Felt", garment=smock})); tick()
    local list = ghosts[assert(find("Camp Cap"), table.concat(printed))]:GetCDO().Fragments.list
    return list[3], list[4], list[5].Default.Visual
end
wornPart, worldPart, look = garmentParts()
assert(wornPart.CustomizationMesh == "bending shape" and worldPart.Mesh == "game model" and worldPart.OverrideMaterial == "game paint"
    and look == gameLook, table.concat(printed))
badGarment = true
wornPart = garmentParts()
assert(wornPart.CustomizationMesh:GetWeakPtr():Get() == gameShape and logged("item camp/cap model: the game has no smock"), "a missing model cost the garment its look")
garments.place = placeGarment
items.add(base({id="Cap", name="Camp Cap", like="Item_Cloak"}))(); tick()

-- A saved item whose mod is gone becomes something players can drop, even when no mod adds items.
local cordage = item("/Game/Data/Item/Refined/Item_TwinedRope.Item_TwinedRope_C", "Item_TwinedRope", {size={X=2, Y=2}})
local big = item(nil, "Item_Log", {size={X=3, Y=2}})
gameRecipe("Recipe_Log", true, leaf, big)
local function size(class) local value = data(class).ItemSize; return value.X .. "x" .. value.Y end
local function leftover(name) return ghosts[name]:GetCDO() end
removeBundle = items.add(base()); tick()
assert(find("Camp Bundle") == slot)
removeBundle(); tick()
assert(leftover(slot).bIsEnabled and leftover(slot).DisplayName:ToString() == "Leftover Item"
    and leftover(slot).Description:ToString() == "camp/bundle" and data(ghosts[slot]).MaxStackSize == 999
    and size(ghosts[slot]) == "2x1", table.concat(printed))
local free = 0
for _, name in ipairs(slots.old) do
    if not files[slots.path]:find(name .. " ", 1, true) then
        free = free + 1
        assert(not leftover(name).bIsEnabled, "switched on an item nobody saved")
    end
end
assert(free > 0 and data(cordage).MaxStackSize == 30 and size(cordage) == "2x2", "changed the copied material")
items.add(base()); tick()
assert(find("Camp Bundle") == slot and data(ghosts[slot]).MaxStackSize == 5, "a returning mod did not get its item back")
-- Saves list the squares an item covers. An update that copies a bigger item must not change them.
items.add(base({like="Item_Log"})); tick()
assert(find("Camp Bundle") == slot and size(ghosts[slot]) == "2x1" and size(big) == "3x2" and logged("size: stays 2x1"), table.concat(printed))
items.add(base()); tick()
-- An entry from before sizes were kept gets one.
files[slots.path] = files[slots.path]:gsub("(camp/bundle %S+) 2x1", "%1"); tick()
items.add(base()); tick()
assert(files[slots.path]:find("camp/bundle " .. slot .. " 2x1", 1, true), files[slots.path])
stop()
local before = {}
for key, value in pairs(values) do before[key] = value; values[key] = nil end
loadSlots()
stop = session(api); tick()
assert(leftover(slot).DisplayName:ToString() == "Leftover Item" and leftover(slot).bIsEnabled, "leftovers need another mod")
local jam = files[foodSlots.path] and files[foodSlots.path]:match("^%S+ (%S+)")
assert(not jam or leftover(jam).DisplayName:ToString() == "Leftover Item")
stop()
for key, value in pairs(before) do values[key] = value end
loadSlots(); values["TrollheimAPI/1/items/claimed"] = ""
stop = session(api); tick()
assert(find("Camp Bundle") == slot)

-- Without a trustworthy file nothing is placed, so saved items cannot turn into others.
local good = files[slots.path]
local function refused(why)
    printed = {}
    local remove = items.add(base({id="New", name="New"})); tick()
    assert(logged(why) and not find("New") and not find("Camp Bundle"), why .. table.concat(printed))
    remove()
end
files[slots.path] = "camp/bundle Item_Nothing\n"; refused("item-slots.txt is damaged")
files[slots.path] = "camp/bundle " .. slot .. " 0x2\n"; refused("item-slots.txt is damaged")
files[slots.path] = good
broken = "read"; refused("denied")
broken = "write"; refused("disk full")
broken = nil
assert(files[slots.path] == good)
tick(); items.add(base()); tick()
assert(find("Camp Bundle") == slot)

-- A game update brings a slot back. The item moves instead of replacing the game's own.
stop(); values["TrollheimAPI/1/items/claimed"] = ""
loadSlots()
ghosts[slot] = item(slots.paths[slot] .. "_C", slot, {title="Real Item"})
stop = session(api); tick()
assert(find("Camp Bundle") ~= slot and ghosts[slot]:GetCDO().DisplayName:ToString() == "Real Item")
assert(logged("uses " .. slot .. " again"))
assert(logged("item places: the new places are missing"))

-- With the new places installed, what is saved stays and only new things take them.
local kept = find("Camp Bundle")
local function install()
    for _, pool in ipairs({slots, foodSlots}) do
        for name in pairs(pool.fresh) do
            ghosts[name] = item(pool.paths[name] .. "_C", name, {off=true, title="", blank=true, parent=pool == foodSlots and consumable or nil})
            if pool == foodSlots then edible(ghosts[name], 0) end
        end
    end
end
install(); printed = {}
local removeNew = items.add(base({id="New", name="New", like="Item_Sword"}))
local removeMeal = items.add(base({id="Meal", name="Meal", like="Item_Food", food={hunger=5}}))
tick()
local place, plate = assert(find("New"), table.concat(printed)), assert(find("Meal"), table.concat(printed))
assert(find("Camp Bundle") == kept and not slots.fresh[kept], "installing the new places moved an item")
assert(place == slots.order("camp/new", "item", true)[1] and slots.fresh[place] and not logged("missing"))
assert(plate == foodSlots.order("camp/meal", "food", true)[1] and foodSlots.fresh[plate])
assert(#ghosts[place]:GetCDO().Fragments.list == 3 and ghosts[plate]:GetCDO().HungerBuff == 5)
assert(files[slots.path]:find("camp/new " .. place .. " 2x1", 1, true))
local function restart(installed)
    stop(); values["TrollheimAPI/1/items/claimed"], values["TrollheimAPI/1/recipes/claimed"] = "", ""
    for name in pairs(ghosts) do paths[(slots.paths[name] or foodSlots.paths[name]) .. "_C"], ghosts[name] = nil, nil end
    loadSlots()
    if installed then install() end
    printed = {}
    stop = session(api); tick()
end
restart(true)
assert(find("New") == place and find("Meal") == plate, "a restart moved an item out of its new place")
-- Without their mods they become leftovers, because an empty place has no size.
removeNew(); removeMeal(); restart(true)
assert(leftover(place).DisplayName:ToString() == "Leftover Item" and leftover(plate).DisplayName:ToString() == "Leftover Item")
assert(leftover(place).bIsEnabled and #leftover(place).Fragments.list > 0)
-- If the files go missing, a saved item waits for them instead of moving.
items.add(base({id="New", name="New", like="Item_Sword"})); restart(false)
assert(not find("New") and logged("cannot load " .. place) and files[slots.path]:find("camp/new " .. place, 1, true))
restart(true)
assert(find("New") == place)
stop()
print, io.open = realPrint, realOpen
