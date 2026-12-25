-- Run in Lua 5.4 from the kit root. Fixtures model UE4SS arrays, which copy their entries on assignment.
local shared = "Binaries/Win64/ue4ss/Mods/shared/"
package.path = shared .. "?.lua;" .. shared .. "?/?.lua;" .. package.path
package.loaded.UEHelpers = {}
local values = {}
ModRef = {GetSharedVariable=function(_, k) return values[k] end,
    SetSharedVariable=function(_, k, v) assert(type(v) == "string"); values[k] = v end}
function FName(text) return {ToString=function() return text end} end
function IsInGameThread() return true end
local printed, realPrint = {}, print
function print(s) printed[#printed+1] = s end
local function logged(text) return table.concat(printed):find(text, 1, true) ~= nil end

local slots, paths, next_ = {}, {}, 0
local function object(path, name, fields)
    next_ = next_ + 1
    local value, address = fields or {}, next_
    slots[address] = value
    paths[path] = value
    function value:GetAddress() return address end
    function value:IsValid() return slots[address] == value end
    function value:GetFName() return FName(name) end
    function value:GetFullName() return "CraftingRecipe " .. path end
    return value
end
function StaticFindObject(path) return paths[path] end
local function array(list)
    return setmetatable({ForEach=function(_, fn)
        for i, v in ipairs(list) do fn(i, {get=function() return v end}) end
    end, list=list}, {__len=function() return #list end})
end
local function copied(source)
    local list = {}
    for i, entry in ipairs(source.list) do
        list[i] = {}
        for k, v in pairs(entry) do list[i][k] = v end
    end
    return array(list)
end
local arrays = {InputItems=true, SpecialItems=true, OtionalAdditionalOutputItems=true}
local classes, writes = {}, 0
local function class(name)
    classes[name] = classes[name] or object("/Game/Items/" .. name .. "." .. name .. "_C", name .. "_C")
    return classes[name]
end
local function recipe(name, fields)
    local inputs, data = {}, {}
    for i, input in ipairs(fields.inputs) do inputs[i] = {ItemId=class(input[1]), Amount=input[2]} end
    data.InputItems, data.OutPutItem = array(inputs), class(fields.output)
    data.SpecialItems, data.OtionalAdditionalOutputItems = array(fields.special or {}), array(fields.extra or {})
    data.Enabled, data.DiscoveryCondition, data.OutputAmount = fields.enabled ~= false, 1, 7
    data.SourceTags, data.CraftingCue, data.HasCraftTime, data.CraftingTime = fields.station, "cue", true, fields.time or 1
    local value = object("/Game/Recipes/" .. name .. "." .. name, name)
    return setmetatable(value, {__index=data, __newindex=function(_, key, new)
        writes = writes + 1
        assert(data[key] ~= nil and new ~= nil, key)
        if arrays[key] then new = copied(new) end
        data[key] = new
    end})
end

-- Declarations
local recipes = require("TrollheimAPI.recipes")
local function base(changes)
    local value = {mod="Camp", id="Cloak", output="Item_Cloak", inputs={Item_Leaf=2}, like="Recipe_Bandage"}
    for k, v in pairs(changes or {}) do value[k] = v end
    return value
end
local function fails(changes, why)
    local ok, reason = pcall(recipes.add, base(changes))
    assert(not ok and tostring(reason):find(why, 1, true), tostring(reason))
end
fails({mod="../x"}, "folder name"); fails({id="a_b"}, "letters and digits")
fails({output="Tile_Wall"}, "expected an output"); fails({output="Item_X Y"}, "expected an output")
fails({amount=0}, "expected an amount"); fails({amount=1.5}, "expected an amount"); fails({amount=1000}, "expected an amount")
fails({like="Cloak"}, "as like"); fails({unlock="never"}, "expected unlock"); fails({station="x"}, "unknown recipe field")
fails({inputs={}}, "one to five"); fails({inputs={"Item_Leaf"}}, "expected inputs"); fails({inputs={Item_Leaf=0}}, "expected inputs")
fails({inputs={Item_A=1, Item_B=1, Item_C=1, Item_D=1, Item_E=1, Item_F=1}}, "one to five")
assert(#recipes.list() == 0)
local stale = recipes.add(base({amount=5}))
local removeCloak = recipes.add(base())
stale()
assert(#recipes.list() == 1 and recipes.list()[1].amount == 1, "a stale removal took its replacement")

-- Runtime
local loops = {}
package.loaded["TrollheimAPI.diagnostics"] = {count=function() end, timers=function()
    return function(_, fn) local id = {}; loops[id] = fn; return id end, function(id) loops[id] = nil end
end}
local kismet = object("/Script/Engine.Default__KismetSystemLibrary", "Kismet")
function kismet:Conv_ObjectToSoftObjectReference(value)
    return {GetWeakPtr=function() return {Get=function() if value:IsValid() then return value end end} end}
end
local all, kept, reads = {}, {}, 0
local library = object("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary", "Library")
function library:GetPrimaryAssetObjectList(kind, result)
    assert(kind.Name:ToString() == "CraftingRecipe")
    reads = reads + 1
    for i, value in ipairs(all) do result[i] = value end
end
local manager = object("/Manager", "Manager")
function manager:AddLoadedAsset(value) kept[value] = true end
function FindFirstOf(name) return name == "VallhundAssetManager" and manager or nil end
local function tick(count) for _ = 1, count or 1 do for _, fn in pairs(loops) do fn() end end end
local session = require("TrollheimAPI.recipes_session")
local api = {recipes=recipes, items=require("TrollheimAPI.items"), buildings=require("TrollheimAPI.buildings")}
local stop = session(api)
tick(3)
assert(writes == 0, "worked before the game loaded its recipes")

local function loadGame()
    all = {
        recipe("Recipe_Bandage", {inputs={{"Item_Leaf", 3}}, output="Item_Bandage", station="Hand", time=4}),
        recipe("Recipe_Cloak", {inputs={{"Item_Moss", 24}, {"Item_String", 4}}, output="Item_Cloak", station="Loom",
            special={{x=1}}, extra={{x=1}}}),
        recipe("Recipe_Wall", {inputs={{"Item_Twig", 1}}, output="Tile_Wall", station="Tile"}),
        recipe("Recipe_Unused", {inputs={{"Item_Twig", 1}}, output="Item_Old", station="Hand", enabled=false}),
        recipe("DEPRECATED_Recipe_Live", {inputs={{"Item_Twig", 1}}, output="Item_Old", station="Hand"}),
        recipe("DEPRECATED_Recipe_B", {inputs={{"Item_Twig", 9}, {"Item_Ghost", 1}}, output="Item_Ghost", station="none",
            enabled=false, extra={{x=1}}, special={{x=1}}}),
        recipe("Deprecated_Recipe_A", {inputs={}, output="Item_Ghost", station="none", enabled=false})
    }
end
local function custom()
    local found = {}
    for _, value in ipairs(all) do
        local name = value:GetFName():ToString()
        if name:lower():find("^deprecated") and name ~= "DEPRECATED_Recipe_Live" and value.Enabled then
            found[value.OutPutItem:GetFName():ToString()] = value
        end
    end
    return found
end
loadGame()
tick()
assert(writes == 0, "did not wait for the recipe count to settle")
tick()
local cloak = assert(custom().Item_Cloak_C, "the recipe is missing: " .. table.concat(printed))
assert(cloak.OutputAmount == 1 and cloak.SourceTags == "Hand" and cloak.CraftingTime == 4 and cloak.DiscoveryCondition == 0)
assert(#cloak.InputItems == 1 and cloak.InputItems.list[1].ItemId == class("Item_Leaf") and cloak.InputItems.list[1].Amount == 2)
assert(#cloak.SpecialItems == 0 and #cloak.OtionalAdditionalOutputItems == 0 and kept[cloak])
assert(all[1].InputItems.list[1].Amount == 3 and all[2].OutputAmount == 7 and not all[4].Enabled, "changed a game recipe")
local before = writes
tick(5)
assert(writes == before, "wrote again without a change")

-- Two inputs, a second slot, and the same slots whatever order the mods start in.
local removeRope = recipes.add(base({id="Rope", output="Item_Bandage", amount=2, unlock="ingredients",
    inputs={Item_Twig=1, Item_Leaf=5}}))
tick(2)
local rope = custom().Item_Bandage_C
assert(rope.OutputAmount == 2 and rope.DiscoveryCondition == 1 and #rope.InputItems == 2)
assert(rope.InputItems.list[1].ItemId == class("Item_Leaf") and rope.InputItems.list[1].Amount == 5
    and rope.InputItems.list[2].ItemId == class("Item_Twig"), "inputs are not in a fixed order")
local placed = {custom().Item_Cloak_C:GetFullName(), rope:GetFullName()}
removeCloak(); tick(2)
assert(not custom().Item_Cloak_C and custom().Item_Bandage_C, "a removed recipe stayed")
removeCloak = recipes.add(base()); tick(2)
assert(custom().Item_Cloak_C:GetFullName() == placed[1] and custom().Item_Bandage_C:GetFullName() == placed[2],
    "the start order changed the slots")

-- A script reload finds the rewritten recipes again.
stop(); stop()
assert(next(loops) == nil)
stop = session(api); tick(2)
assert(custom().Item_Cloak_C:GetFullName() == placed[1] and custom().Item_Bandage_C:GetFullName() == placed[2])

-- Recipes that cannot work are reported and stay off. The others keep working.
recipes.add(base({id="Zed"})); tick(2)
assert(logged("no unused recipe left"))
removeRope()
local function rejected(changes, why)
    changes.id = "Zed"
    recipes.add(base(changes)); tick(2)
    local count = 0
    for _ in pairs(custom()) do count = count + 1 end
    assert(logged(why) and count == 1 and custom().Item_Cloak_C, why)
end
rejected({output="Item_Ghost"}, "the game has no usable item Item_Ghost")
rejected({like="Recipe_None"}, "the game has no recipe Recipe_None")
rejected({like="Recipe_Wall"}, "makes a building")
rejected({inputs={Item_Leaf=1, Item_Moss=1, Item_Twig=1}}, "no game recipe has 3 inputs")

-- Freshly loaded game recipes are rewritten again.
for _, value in ipairs(all) do slots[value:GetAddress()] = nil end
loadGame(); tick(3)
assert(custom().Item_Cloak_C, "a reloaded game lost the recipe")

-- The new places are only for recipes that don't fit in the game's unused ones, and are never copied.
for number = 1, 300 do
    all[#all+1] = recipe(("Recipe_Mod%03d"):format(number), {inputs={}, output="Item_None", station="none", enabled=false})
end
local codes = {}
api.multiplayer = {_places=function(code) codes[#codes+1] = code end}
local held = custom().Item_Cloak_C:GetFullName()
local undo = {}
for i = 1, 40 do undo[i] = recipes.add(base({id="Many" .. i, output="Item_Moss"})) end
tick(3)
local taken, made, first = 0, 0, {}
for _, value in ipairs(all) do
    local name = value:GetFName():ToString()
    if value.Enabled and value.OutPutItem == class("Item_Moss") then made = made + 1 end
    if name:find("^Recipe_Mod") and value.Enabled then
        taken = taken + 1; first[name] = true
        assert(value.SourceTags == "Hand" and #value.InputItems == 1 and #value.SpecialItems == 0)
        assert(tonumber(name:match("%d+$")) > 4, "took a place of the probe")
    end
end
assert(made == 40 and taken >= 39, "a recipe found no place: " .. made .. ", " .. taken)
assert(custom().Item_Cloak_C:GetFullName() == held, "new places moved an old recipe")
stop(); stop = session(api); tick(3)
for _, value in ipairs(all) do
    local name = value:GetFName():ToString()
    if name:find("^Recipe_Mod") then assert(value.Enabled == (first[name] == true), "a restart moved " .. name) end
end
assert(codes[1] and #codes[1] == 8 and codes[#codes] == codes[1], "the same places gave another code")
undo[1](); tick(3)
assert(codes[#codes] ~= codes[1], "other places gave the same code")
stop()
print = realPrint
