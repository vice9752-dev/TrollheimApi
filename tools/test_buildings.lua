-- Run in Lua 5.4 from the kit root. Fixtures model building classes, their defaults and copied parts.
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
    return setmetatable({list=list, Empty=function() for i = #list, 1, -1 do list[i] = nil end end, ForEach=function(_, fn)
        for i in ipairs(list) do
            fn(i, {get=function() return list[i] end, set=function(_, v) list[i] = v end})
        end
    end}, {__len=function() return #list end})
end
-- Unreal copies arrays on assignment. Unknown fields fail, like a misspelled property would.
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
local function map(values)
    local result, order = {}, {}
    for key, value in pairs(values or {}) do order[#order+1] = {key, value} end
    function result:ForEach(fn) for _, entry in ipairs(order) do fn({get=function() return entry[1] end}, {get=function() return entry[2] end}) end end
    function result:Add(key, value) order[#order+1] = {key, value} end
    function result:Empty() order = {} end
    return setmetatable(result, {__len=function() return #order end})
end
local look = "OL_InventoryFragment_WidgetAppearance"
local kinds = {}
local function kind(name) kinds[name] = kinds[name] or object(nil, name); return kinds[name] end
local function part(name)
    local value = object(nil, name .. "_0", {Icon="game icon"})
    function value:GetClass() return kind(name) end
    return value
end
function StaticConstructObject(class, _, name, _, _, _, _, template)
    local value = object(nil, name:ToString(), {Icon=template.Icon})
    function value:GetClass() return class end
    return value
end
local settings = {"ItemTags", "AllowAnyPlacementOnThis", "AssetTags", "BlockingTags", "CollisionProfile",
    "InteractableArchetpyeDefinition", "PlacementValidator", "AbilitySets", "GameplayCues", "GridQueryTags",
    "OccupiedSpaceHeight", "OccupiedSpaceRadius", "PreviewActorCues", "StructureMaterial",
    "FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources",
    "StructureData"}
local propOnly = {"FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources"}
local function tile(path, name, options)
    options = options or {}
    local list, parent = {part(look)}, options.parent or "PlaceablePropDefinition"
    for _, extra in ipairs(options.extra or {}) do list[#list+1] = part(extra) end
    local data = {DisplayName=FText(name), Description=FText("d"), GameplayDescription=FText("g"),
        ArtMeshOverrides=map(options.overrides), Fragments=array(list), bIsEnabled=options.off ~= true, BaseType=kind(options.actor or "PlaceableProp")}
    for _, field in ipairs(settings) do data[field] = name .. " " .. field end
    if parent == "TileDefinition" then
        for _, field in ipairs(propOnly) do data[field] = nil end
        data.AllowSocketList, data.TileDefinitions = name .. " AllowSocketList", array(options.variants or {})
    end
    local defaults = record(data, object(nil, "Default__" .. name))
    local class = object(path, name .. "_C")
    function class:GetCDO() return defaults end
    function class:GetSuperStruct() return kind(parent) end
    return class
end

-- An in-memory building-slots.txt
local files, realOpen = {}, io.open
local picture = "\137PNG\r\n\26\n\0\0\0\13IHDR" .. (">I4I4"):pack(256, 256) .. "rest"
io.open = function(path, mode)
    if path:find("/Mods/Camp/icons/table.png", 1, true) then
        return {read=function(_, count) return picture:sub(1, count) end, seek=function() return #picture end, close=function() end}
    end
    assert(not path:find("item-slots", 1, true), "touched the item file without an item")
    if not path:find("building-slots", 1, true) then return realOpen(path, mode) end
    if mode == "r" then
        if not files[path] then return nil, "missing", 2 end
        return {read=function() return files[path] end, close=function() return true end}
    end
    return {write=function(file, ...) files[path] = table.concat({...}); return file end, close=function() return true end}
end
os.remove = function(path) files[path] = nil; return true end
os.rename = function(from, to)
    if not files[from] then return nil, "missing" end
    files[to], files[from] = files[from], nil
    return true
end

-- Declarations
local buildings, recipes = require("TrollheimAPI.buildings"), require("TrollheimAPI.recipes")
local items = require("TrollheimAPI.items")
local function base(changes)
    local value = {mod="Camp", id="Table", name="Camp Table", like="Tile_Long", flavor="f"}
    for k, v in pairs(changes or {}) do value[k] = v end
    return value
end
local function fails(changes, why)
    local ok, reason = pcall(buildings.add, base(changes))
    assert(not ok and tostring(reason):find(why, 1, true), tostring(reason))
end
fails({mod="../x"}, "folder name"); fails({id="a b"}, "letters and digits"); fails({name=" "}, "expected a name")
fails({like="Item_Rope"}, "as like"); fails({icon="../x.png"}, "expected icon"); fails({model="x.obj"}, "expected model"); fails({model="../x.glb"}, "expected model"); fails({weight=1}, "unknown building field")
fails({description="a\nb"}, "description"); fails({flavor=("x"):rep(241)}, "flavor")
local stale = buildings.add(base({name="Old"}))
local remove = buildings.add(base())
stale()
assert(#buildings.list() == 1 and buildings.list()[1].name == "Camp Table", "a stale removal took its replacement")
local function recipe(changes)
    local value = {mod="Camp", id="Place", output="Camp/Table", inputs={Item_Leaf=2}, like="Recipe_Hearth"}
    for k, v in pairs(changes or {}) do value[k] = v end
    return value
end
recipes.add(recipe())

-- The game
local slots = require("TrollheimAPI.building_slots")
assert(#slots.old == 9 and #slots.names == 9 + 199 + 99 and slots.path:find("TrollheimRuntime/building%-slots%.txt$"))
local ghosts = {}
local function loadSlots()
    ghosts.Tile_BirdsNest = tile(slots.paths.Tile_BirdsNest .. "_C", "Tile_BirdsNest")
    ghosts.Tile_Pantry = tile(slots.paths.Tile_Pantry .. "_C", "Tile_Pantry",
        {actor="SmartObjectPropBase", extra={"SmartObjectDefinitionFragment"}})
    ghosts.Tile_ZiplinePole = tile(slots.paths.Tile_ZiplinePole .. "_C", "Tile_ZiplinePole", {off=true})
    for name, value in pairs(slots.kinds) do
        if value == "TileDefinition" and not slots.fresh[name] then
            ghosts[name] = tile(slots.paths[name] .. "_C", name, {parent=value, actor="SnapTile", variants={{TileDefinitions=array({})}}})
        end
    end
end
loadSlots()
local function material(name)
    local class = object(nil, name .. "_C")
    function class:GetSuperStruct() return kind("OL_InventoryItemDefinition") end
    return class
end
local leaf, bandage = material("Item_Leaf"), material("Item_Bandage")
local long = tile(nil, "Tile_Long")
local all = {}
local function gameRecipe(name, enabled, output, station)
    all[#all+1] = record({Enabled=enabled, InputItems=array({{ItemId=leaf, Amount=1}}), OutPutItem=output, OutputAmount=1,
        SourceTags=station or "Hammer", CraftingCue="cue", HasCraftTime=true, CraftingTime=1, DiscoveryCondition=1,
        SpecialItems=array({}), OtionalAdditionalOutputItems=array({})}, object("/R." .. name, name))
    return all[#all]
end
gameRecipe("Recipe_Bandage", true, bandage, "Hand"); gameRecipe("Recipe_Long", true, long)
gameRecipe("Recipe_Hearth", true, tile(nil, "Tile_Hearth", {actor="BP_Hearth_C"}), "Build")
gameRecipe("Recipe_Stool", true, tile(nil, "Tile_Stool", {actor="SmartObjectPropBase", extra={"SmartObjectDefinitionFragment"}}))
gameRecipe("Recipe_Bench", true, tile(nil, "Tile_Bench", {actor="Workbench", extra={"SmartObjectDefinitionFragment", "InventoryFragment_Upgrades"}, overrides={Wall="mesh"}}))
gameRecipe("Recipe_Odd", true, tile(nil, "Tile_Odd", {extra={"OddFragment"}}))
gameRecipe("Recipe_Seed", true, tile(nil, "Tile_Seed", {parent="FoliageDefinition"}))
local wall = tile(nil, "Tile_Wall", {parent="TileDefinition", actor="SnapTile"})
gameRecipe("Recipe_Wall", true, wall)
local pantry = gameRecipe("Recipe_Pantry", false, ghosts.Tile_Pantry)
for i = 1, 5 do gameRecipe("DEPRECATED_Recipe_" .. i, false, ghosts.Tile_BirdsNest) end
local library = object("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary", "Library")
function library:GetPrimaryAssetObjectList(id, result)
    if id.Name:ToString() == "ConstructionTile" then
        -- The game can list classes or their defaults.
        result[1] = wall
        for name, value in pairs(slots.kinds) do if value == "TileDefinition" and ghosts[name] then result[#result+1] = ghosts[name]:GetCDO() end end
        return
    end
    for i, value in ipairs(all) do result[i] = value end
end
local kismet = object("/Script/Engine.Default__KismetSystemLibrary", "Kismet")
function kismet:Conv_ObjectToSoftObjectReference(value)
    return {GetWeakPtr=function() return {Get=function() return value end} end}
end
function kismet:LoadAsset_Blocking(reference) return reference:GetWeakPtr():Get() end
local kept, manager = {}, object(nil, "Manager")
function manager:AddLoadedAsset(value) kept[value] = true end
function FindFirstOf() return manager end
local rendering = object("/Script/Engine.Default__KismetRenderingLibrary", "Rendering")
function rendering:ImportFileAsTexture2D() return object(nil, "Texture2D_1") end
local loops = {}
package.loaded["TrollheimAPI.diagnostics"] = {count=function() end, timers=function()
    return function(_, fn) local id = {}; loops[id] = fn; return id end, function(id) loops[id] = nil end
end}
local function tick() for _ = 1, 3 do for _, fn in pairs(loops) do fn() end end end
local api = {items=items, buildings=buildings, recipes=recipes, assets=require("TrollheimAPI.core").api.assets}
local session = require("TrollheimAPI.recipes_session")
local stop = session(api)
local function find(title)
    local found
    for name, class in pairs(ghosts) do
        if class:GetCDO().DisplayName:ToString() == title then assert(not found, "two named " .. title); found = name end
    end
    return found
end
-- The recipe that makes a building, while it is switched on.
local function makes(class)
    for _, value in ipairs(all) do
        if value.Enabled and value:GetFName():ToString():find("^DEPRECATED") and value.OutPutItem == class then return value end
    end
end

-- Placing a building
tick()
local slot = assert(find("Camp Table"), table.concat(printed))
local class = ghosts[slot]
local data = class:GetCDO()
for _, field in ipairs(settings) do assert(data[field] == "Tile_Long " .. field, field) end
assert(data.bIsEnabled and data.BaseType == kind("PlaceableProp") and #data.Fragments == 1 and kept[class])
assert(data.Fragments.list[1] ~= long:GetCDO().Fragments.list[1] and data.Description:ToString() == "f")
assert(long:GetCDO().DisplayName:ToString() == "Tile_Long", "changed the copied building")
local made = assert(makes(class), "no recipe makes the building")
assert(made.SourceTags == "Build" and made.OutputAmount == 1 and made.DiscoveryCondition == 0
    and made.InputItems.list[1].ItemId == leaf and made.InputItems.list[1].Amount == 2)
assert(files[slots.path] == "camp/table " .. slot .. "\n" and logged("1 ready, with 0 custom items and 1 buildings"))

-- The icon goes on the copy only.
buildings.add(base({icon="icons/table.png"})); tick()
assert(class:GetCDO().Fragments.list[1].Icon:GetWeakPtr():Get():GetFName():ToString() == "Texture2D_1")
assert(long:GetCDO().Fragments.list[1].Icon == "game icon" and find("Camp Table") == slot)
remove = buildings.add(base()); tick()

-- Wrong recipes are refused, and the building stays.
local function refused(changes, why)
    changes.id = "Bad"
    local undo = recipes.add(recipe(changes)); tick()
    assert(logged(why) and find("Camp Table") == slot and makes(class), why .. table.concat(printed))
    undo(); tick()
end
refused({like="Recipe_Bandage"}, "Recipe_Bandage makes an item, not a building")
refused({amount=2}, "a building recipe makes one building")
refused({output="Camp/Nothing"}, "no mod added the item Camp/Nothing")
refused({output="Item_Bandage", inputs={["Camp/Table"]=1}, like="Recipe_Bandage"}, "no mod added the item Camp/Table")
refused({output="Item_Bandage"}, "Recipe_Hearth makes a building, not an item")

-- Blueprint actors cannot be copied, and the reused buildings are not the game's any more.
local function rejected(like, why)
    local undo = buildings.add(base({id="Bad", name="Bad", like=like})); tick()
    assert(logged(why) and not find("Bad") and find("Camp Table") == slot, why .. table.concat(printed))
    undo(); tick()
end
rejected("Tile_Hearth", "Tile_Hearth cannot be copied, it uses BP_Hearth_C")
rejected("Tile_Odd", "Tile_Odd cannot be copied, it has a OddFragment")
rejected("Tile_Seed", "Tile_Seed cannot be copied, it is a FoliageDefinition")
rejected("Tile_Pantry", "no game recipe makes the building Tile_Pantry")
assert(files[slots.path] == "camp/table " .. slot .. "\n", "a refused building took a slot")

-- A removed building keeps its slot, so the three run out and the last one says why.
remove(); tick()
assert(not makes(class), "a removed building can still be made")
for i = 1, 2 do buildings.add({mod="Other", id="B" .. i, name="Other " .. i, like="Tile_Long"}); tick() end
assert(find("Other 1") ~= slot and find("Other 2") ~= slot)
local extra = buildings.add({mod="Other", id="B3", name="Other 3", like="Tile_Long"}); tick()
assert(not find("Other 3") and logged("no unused building of this kind left"))
extra()
remove = buildings.add(base()); tick()
assert(find("Camp Table") == slot and makes(class), "a reinstalled mod lost its slot")
local others = {find("Other 1"), find("Other 2")}
-- The game may read a building's price from its old, switched-off recipe.
for title, output in pairs({["Camp Table"]="Camp/Table", ["Other 1"]="Other/B1", ["Other 2"]="Other/B2"}) do
    if find(title) == "Tile_Pantry" then
        assert(title == "Camp Table" or pantry.InputItems.list[1].Amount == 1)
        local undo = recipes.add(recipe({id="Price", output=output, inputs={Item_Bandage=7}})); tick()
        assert(pantry.InputItems.list[1].Amount == 7 and pantry.InputItems.list[1].ItemId == bandage and not pantry.Enabled,
            "the old recipe kept its price")
        undo(); tick()
    end
end

-- A restart keeps every slot.
local function restart()
    stop(); values["TrollheimAPI/1/buildings/claimed"] = ""; values["TrollheimAPI/1/recipes/claimed"] = ""
    loadSlots()
    for _, value in ipairs(all) do if value:GetFName():ToString():find("^DEPRECATED") then value.Enabled = false end end
    pantry.OutPutItem, printed = ghosts.Tile_Pantry, {}
    stop = session(api); tick()
end
restart()
assert(find("Camp Table") == slot and find("Other 1") == others[1] and find("Other 2") == others[2], "a restart moved a building")

-- Seats and stations take the furniture slots, and keep the parts that make them work.
local function copyOf(like)
    local undo = buildings.add({mod="Other", id="B1", name="Other 1", like=like}); tick()
    local result = ghosts[others[1]]:GetCDO()
    assert(find("Other 1") == others[1], table.concat(printed))
    undo(); tick()
    return result
end
local seat = copyOf("Tile_Stool")
assert(seat.BaseType == kind("SmartObjectPropBase") and #seat.Fragments == 2 and seat.InteractionTiltLimit == "Tile_Stool InteractionTiltLimit")
local bench = copyOf("Tile_Bench")
assert(bench.BaseType == kind("Workbench") and #bench.Fragments == 3 and #bench.ArtMeshOverrides == 1)
buildings.add({mod="Other", id="B1", name="Other 1", like="Tile_Long"}); tick()
assert(#bench.ArtMeshOverrides == 0, "kept the other look of an earlier copy")

-- A model of its own replaces the main one, and the extra pieces and the look on walls go.
local importModel, wanted = package.loaded["TrollheimAPI.asset_models"], nil
local loadModel, ownMesh = importModel.load, object(nil, "OwnMesh", {BodySetup=object(nil, "Hollow")})
importModel.load = function(_, mods, building)
    if not building.model then return nil end
    wanted = mods .. building.mod .. "/" .. building.model
    if building.model == "bad.glb" then return nil, "the model is odd" end
    return {reference="own model", mesh=ownMesh}
end
local gameShape = object(nil, "GameShape")
local gameMesh = {GetWeakPtr=function() return {Get=function() return object(nil, "GameMesh", {BodySetup=gameShape}) end} end}
local original = {MainMesh=gameMesh, ArtMeshes=array({{MeshAsset="piece"}}), SnapSockets="sockets"}
local benchData = getmetatable(paths["/R.Recipe_Bench"].OutPutItem:GetCDO())
-- Unreal copies structs on assignment.
local function structs(class)
    local meta = getmetatable(class:GetCDO())
    local assign = meta.__newindex
    meta.__newindex = function(value, key, new)
        if key ~= "StructureData" or type(new) ~= "table" then return assign(value, key, new) end
        local pieces = {}
        for i, piece in ipairs(new.ArtMeshes.list) do pieces[i] = piece end
        meta.__index[key] = {MainMesh=new.MainMesh, ArtMeshes=array(pieces), SnapSockets=new.SnapSockets}
    end
end
benchData.__index.StructureData = original
structs(ghosts[others[1]])
local function modeled(model)
    buildings.add({mod="Other", id="B1", name="Other 1", like="Tile_Bench", model=model}); tick()
    assert(find("Other 1") == others[1], "a model moved the building")
    return ghosts[others[1]]:GetCDO()
end
local own = modeled("models/bench.glb")
assert(wanted:find("/Mods/Other/models/bench.glb", 1, true) and own.StructureData.MainMesh == "own model" and own.StructureData.SnapSockets == "sockets")
assert(#own.StructureData.ArtMeshes == 0 and #own.ArtMeshOverrides == 0 and #own.Fragments == 3)
assert(ownMesh.BodySetup == gameShape, "gnomes would walk through it")
assert(original.MainMesh == gameMesh and #original.ArtMeshes == 1, "changed the copied building")
own = modeled("bad.glb")
assert(own.StructureData.MainMesh == gameMesh and #own.StructureData.ArtMeshes == 1 and #own.ArtMeshOverrides == 1
    and logged("building other/b1 model: the model is odd"), "a bad model cost the building its look")
gameShape = nil
own = modeled("models/bench.glb")
assert(own.StructureData.MainMesh == "own model" and logged("building other/b1 solid shape: ")
    and logged("the copied building has no solid shape"), "a building without a solid shape lost its model")
importModel.load = loadModel
buildings.add({mod="Other", id="B1", name="Other 1", like="Tile_Long"}); tick()

-- Walls have slots of their own. One that the game's walls cycle to is skipped.
local probe = slots.order("camp/wall", "TileDefinition", false)
local tiles = {}
for _, name in ipairs(probe) do if slots.kinds[name] == "TileDefinition" then tiles[#tiles+1] = name end end
wall:GetCDO().TileDefinitions = array({{TileDefinitions=array({wall, ghosts[tiles[1]]})}})
buildings.add(base({id="Wall", name="Camp Wall", like="Tile_Wall"})); tick()
assert(find("Camp Wall") == tiles[2], table.concat(printed))
local placedWall = ghosts[tiles[2]]:GetCDO()
assert(placedWall.BaseType == kind("SnapTile") and placedWall.AllowSocketList == "Tile_Wall AllowSocketList" and #placedWall.TileDefinitions == 0
    and placedWall.StructureData == "Tile_Wall StructureData" and #wall:GetCDO().TileDefinitions == 1)
assert(ghosts[tiles[1]]:GetCDO().DisplayName:ToString() == tiles[1], "changed a variant")
restart()
assert(find("Camp Wall") == tiles[2] and find("Camp Table") == slot, "a restart moved the wall")
wall:GetCDO().TileDefinitions = array({{TileDefinitions=array({wall, ghosts[tiles[2]]})}})
restart()
assert(find("Camp Wall") == tiles[1] and logged(tiles[2] .. " is a variant of Tile_Wall, so this building moved"))

-- A damaged file places nothing.
local good = files[slots.path]
files[slots.path] = "camp/table Tile_Wall\n"
restart()
assert(logged("building-slots.txt is damaged") and not find("Camp Table") and not makes(ghosts[slot]))
files[slots.path] = good

-- A game update that uses the pantry again gets it back.
pantry.Enabled = true
restart()
assert(find("Tile_Pantry") == "Tile_Pantry" and logged("the game uses Tile_Pantry again"))
pantry.Enabled = false
assert(slots.kinds.Tile_ModProp002 == "PlaceablePropDefinition" and slots.kinds.Tile_ModTile100 == "TileDefinition" and not slots.kinds.Tile_ModProp001)

-- With the new places installed, saved buildings stay and new ones take them.
local kept, keptWall = find("Camp Table"), find("Camp Wall")
local loadOld = loadSlots
loadSlots = function()
    loadOld()
    for name in pairs(slots.fresh) do
        ghosts[name] = tile(slots.paths[name] .. "_C", name, {off=true, parent=slots.kinds[name], actor="None"})
    end
end
local undoTable = buildings.add({mod="Late", id="Table", name="Late Table", like="Tile_Long"})
local undoWall = buildings.add({mod="Late", id="Wall", name="Late Wall", like="Tile_Wall"})
restart()
local late, lateWall = assert(find("Late Table"), table.concat(printed)), assert(find("Late Wall"), table.concat(printed))
assert(find("Camp Table") == kept and find("Camp Wall") == keptWall, "installing the new places moved a building")
assert(late == slots.order("late/table", "PlaceablePropDefinition", true)[1] and lateWall == slots.order("late/wall", "TileDefinition", true)[1])
assert(slots.fresh[late] and slots.fresh[lateWall] and ghosts[late]:GetCDO().BaseType == kind("PlaceableProp"))
restart()
assert(find("Late Table") == late and find("Late Wall") == lateWall, "a restart moved a building out of its new place")
-- Without the mod, a placed one gets a plain form, even if no other mod adds buildings.
undoTable(); undoWall()
gameRecipe("Recipe_Table", true, tile(nil, "Tile_Table_1x1_01")); gameRecipe("Recipe_T_Wall", true, tile(nil, "Tile_T_F_Wall", {parent="TileDefinition", actor="SnapTile"}))
restart()
for _, name in ipairs({late, lateWall}) do
    local left = ghosts[name]:GetCDO()
    assert(left.DisplayName:ToString() == "Leftover Building" and left.bIsEnabled and not makes(ghosts[name]), table.concat(printed))
end
assert(ghosts[late]:GetCDO().BaseType == kind("PlaceableProp") and ghosts[lateWall]:GetCDO().BaseType == kind("SnapTile"))
assert(slots.remembers(true) and find("Camp Table") == kept)
stop()
print, io.open = realPrint, realOpen
