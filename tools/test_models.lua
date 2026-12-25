-- Run in Lua 5.4 from the kit root. Checks model files, and hats on simulated gnomes.
local shared = "Binaries/Win64/ue4ss/Mods/shared/"
package.path = shared .. "?.lua;" .. shared .. "?/?.lua;" .. package.path
package.loaded.UEHelpers = {}
function FName(text) return {ToString=function() return text end} end
function LoadAsset() end
function ExecuteInGameThread(fn) fn() end
local printed, realPrint = {}, print
function print(text) printed[#printed+1] = text end

local paths, next_ = {}, 0
local function object(path, name, fields)
    next_ = next_ + 1
    local value, address = fields or {}, next_
    if path then paths[path] = value end
    function value:GetAddress() return address end
    function value:IsValid() return not value.gone end
    function value:GetFName() return FName(name) end
    function value:GetFullName() return "Class " .. (path or name) end
    return value
end
function StaticFindObject(path) return paths[path] end
local kismet = object("/Script/Engine.Default__KismetSystemLibrary", "Kismet")
function kismet:Conv_ObjectToSoftObjectReference(value)
    return {GetWeakPtr=function() return {Get=function() return value end} end}
end
function kismet:LoadAsset_Blocking(reference) return reference:GetWeakPtr():Get() end
local kept, manager = {}, object(nil, "Manager")
function manager:AddLoadedAsset(value) kept[value] = true end
local loops = {}
package.loaded["TrollheimAPI.diagnostics"] = {count=function() end, timers=function()
    return function(_, fn) local id = {}; loops[id] = fn; return id end, function(id) loops[id] = nil end
end}
local function tick() for _, fn in pairs(loops) do fn() end end

-- Files
local models, json = require("TrollheimAPI.asset_models"), require("TrollheimAPI.world_json")
local function glb(changes)
    local file = {asset={version="2.0"}, accessors={{count=8}, {count=36}}, meshes={{primitives={{attributes={POSITION=0}, indices=1}}}}}
    for key, value in pairs(changes or {}) do file[key] = value end
    local text = json.encode(file)
    text = text .. (" "):rep(-#text % 4)
    return "glTF" .. ("<I4I4I4c4"):pack(2, 20 + #text, #text, "JSON") .. text
end
local function refused(data, why)
    local ok, reason = pcall(models.check, data)
    assert(not ok and tostring(reason):find(why, 1, true), why .. ": " .. tostring(reason))
end
models.check(glb())
refused("", "not a GLB file"); refused(("x"):rep(40), "not a GLB file"); refused(glb():sub(1, -5), "incomplete")
refused("glTF" .. ("<I4I4I4c4"):pack(1, 20, 0, "JSON"), "not a glTF 2.0 file")
refused("glTF" .. ("<I4I4I4c4"):pack(2, 20, 4000, "JSON"), "incomplete")
refused(glb({extensionsRequired={"KHR_draco_mesh_compression"}}), "needs KHR_draco_mesh_compression")
refused(glb({images={{uri="x.png"}}}), "refers to other files"); refused(glb({buffers={{uri="x.bin"}}}), "refers to other files")
refused(glb({skins={{joints={0}}}}), "has bones"); refused(glb({meshes={}}), "exactly one mesh")
refused(glb({accessors={{count=8}, {count=300000}}}), "has 100000 triangles, but the limit is 50000")
refused(glb({meshes={{primitives={{mode=1, attributes={POSITION=0}}}}}}), "not made of triangles")
for _, path in ipairs({"CampClothes/models/toadstool-hat.glb", "CampFurniture/models/toadstool-stool.glb"}) do
    local file = assert(io.open("Developer/examples/" .. path, "rb"))
    models.check(file:read("a"))
    file:close()
end

-- A copy for the ground. Two parts share their points, and other data lies between the points.
local function points(changes)
    local data = ("<fffffffff"):pack(1, 0.25, 2, 9, 9, 9, 1, 0.5, 2) .. ("<fff"):pack(7, 7, 7)
    local file = glb({accessors={{count=2, componentType=5126, bufferView=0}, {count=3}}, bufferViews={{byteStride=24}},
        meshes={{primitives={{attributes={POSITION=0}, indices=1}, {attributes={POSITION=0}, indices=1}}}}, nodes={changes or {mesh=0}}})
    file = file .. ("<I4"):pack(#data) .. "BIN\0" .. data
    return file:sub(1, 8) .. ("<I4"):pack(#file) .. file:sub(13), #file - #data
end
local original, first = points()
local lowered = models.lower(original)
models.check(lowered)
local values = {("<ffffffffffff"):unpack(lowered, first + 1)}
for i, value in ipairs({1, -0.01, 2, 9, 9, 9, 1, 0.24, 2, 7, 7, 7}) do assert(math.abs(values[i] - value) < 1e-6, i .. ": " .. values[i]) end
assert(lowered:sub(1, first) == original:sub(1, first) and #lowered == #original)
local ok, reason = pcall(models.lower, (points({mesh=0, scale={2, 2, 2}})))
assert(not ok and tostring(reason):find("not applied", 1, true))

-- Loading
local meshes, given = {}, {}
function FindAllOf(name) return name == "StaticMesh" and meshes or {} end
local importer, owner = object(nil, "Importer"), object("/Script/InterchangeEngine.Default__InterchangeManager", "Default")
function owner:CreateSourceData(path) return object(nil, "Source", {path=path}) end
function owner:GetInterchangeManagerScripted() return importer end
function importer:ImportAsset(folder, source, settings, results)
    assert(settings.bIsAutomated and type(results) == "table" and kept[source])
    given[#given+1] = source.path
    if importer.fails then return false end
    local mesh = object(folder .. "/hat/StaticMeshes/hat.hat", "hat")
    function mesh:GetNumTriangles() return 12 end
    meshes[#meshes+1] = object("/Game/Other.Other", "Other", {GetNumTriangles=function() return 5 end})
    meshes[#meshes+1] = mesh
    return true
end
local folder, item = "Developer/examples/", {mod="CampClothes", id="Hat", like="Item_Cap", model="models/toadstool-hat.glb"}
importer.fails = true
local model, why = models.load(manager, folder, item)
assert(not model and why == "the game could not read the model")
importer.fails = false
model = assert(models.load(manager, folder, item))
assert(model.mesh == meshes[2] and kept[model.mesh] and model.reference:GetWeakPtr():Get() == model.mesh)
assert(given[2] == folder .. "CampClothes/models/toadstool-hat.glb")
assert(models.load(manager, folder, item).mesh == model.mesh and #given == 2, "loaded the same model twice")
model, why = models.load(manager, folder, {mod="CampClothes", model="models/none.glb"})
assert(not model and why:find("none.glb", 1, true) and #given == 2)
assert(select("#", models.load(manager, folder, {mod="CampClothes"})) == 1, "complained about an item without a model")
model = models.load(manager, folder, item)

-- The copy for the ground is written next to the slot files and removed again.
local open, remove, copies, removed = io.open, os.remove, {}, 0
io.open = function(path, mode)
    if mode ~= "wb" then return open(path, mode) end
    return {write=function(_, data) copies[path] = data end, close=function() end}
end
os.remove = function(path) assert(copies[path]); removed = removed + 1 end
local lying = assert(models.lying(manager, folder, item)):GetWeakPtr():Get()
local copy = folder .. "TrollheimRuntime/dropped-model.glb"
assert(lying ~= model.mesh and kept[lying] and given[3] == copy and removed == 1)
models.check(copies[copy])
assert(models.lying(manager, folder, item):GetWeakPtr():Get() == lying and #given == 3, "made the same copy twice")
importer.fails = true
local missing, why2 = models.lying(manager, folder, {mod="CampFurniture", model="models/toadstool-stool.glb"})
assert(not missing and why2 == "the game could not read the model" and removed == 2, "left the copy behind")
importer.fails, io.open, os.remove = false, open, remove

-- Hats
local created
function NotifyOnNewObject(path, fn)
    assert(path == "/Script/VallhundGame.OL_CharacterCustomizationComponent" and not created, "listens twice")
    created = fn
end
object("/Script/Engine.StaticMeshComponent", "StaticMeshComponent")
local none = object("/Game/Materials/Misc/M_Invisible.M_Invisible", "M_Invisible")
local cap = object("/Game/Cap.Cap", "Cap", {OverrideMaterials={}})
function cap:GetClass() return "shape" end
function cap:GetOuter() return "outer" end
function StaticConstructObject(class, outer, name, _, _, _, _, template)
    assert(class == "shape" and outer == "outer" and template == cap)
    return object("/Game/" .. name:ToString(), name:ToString(), {OverrideMaterials={}})
end
-- Unreal maps copy structs on Add.
local list = {}
local function add(name, value) list[#list+1] = {name, value} end
local map = {ForEach=function(_, fn)
    for _, entry in ipairs(list) do fn({get=function() return FName(entry[1]) end}, {get=function() return entry[2] end}) end
end}
function map:Add(name, value) add(name:ToString(), {EntryId=value.EntryId, EntryAsset=value.EntryAsset}) end
function map:Find(name)
    for _, entry in ipairs(list) do if entry[1] == name:ToString() then return {get=function() return entry[2] end} end end
end
add("Cap", {EntryId=FName("Cap"), EntryAsset=kismet:Conv_ObjectToSoftObjectReference(cap)})
local function tagged(name) return {TagName=FName(name)} end
object("/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection", "Gnomes", {CustomizationMeshAssets={
    ForEach=function(_, fn) fn({get=function() return tagged("Customization.Slot.Hat") end}, {get=function() return {Map=map} end}) end}})

local function gnome(name)
    local slots, hung = {}, {}
    local actor = object(nil, "Actor")
    function actor:AddComponentByClass(class)
        assert(class == paths["/Script/Engine.StaticMeshComponent"])
        local part = object(nil, "Part")
        function part:SetMobility(value) assert(value == 2) end
        function part:SetCollisionEnabled(value) assert(value == 0) end
        function part:SetStaticMesh(mesh) part.mesh = mesh end
        function part:K2_AttachToComponent(_, socket) assert(socket:ToString() == "headSocket"); hung[#hung+1] = part end
        function part:K2_DestroyComponent() part.gone = true end
        part.lit = 0
        function part:SetLightingChannels(...)
            assert(select("#", ...) == 3)
            part.light, part.lit = table.concat({(...) and "0" or "", select(2, ...) and "1" or "", select(3, ...) and "2" or ""}), part.lit + 1
        end
        return part
    end
    local function channels() return {bChannel0=true, bChannel1=false, bChannel2=false} end
    local body = object(nil, "Body", {GetOwner=function() return actor end, LightingChannels=channels()})
    local beard = object(nil, "Beard", {LightingChannels=channels()})
    local wearer = object(nil, name, {MainCustomizationMesh=body, GeneratedCustomizationMeshes=setmetatable({beard=beard,
        ForEach=function(_, fn) fn(1, {get=function() return beard end}) end}, {__len=function() return 1 end}), FinalCustomizationDescriptor={CustomizationSlots={ForEach=function(_, fn)
        for tag, shape in pairs(slots) do fn(1, {get=function() return {SlotTag=tagged(tag), SlotMesh=FName(shape)} end}) end
    end}}})
    -- Returns the model on the head.
    local function shown()
        local found
        for _, part in ipairs(hung) do if not part.gone then assert(not found, "two hats"); found = part end end
        return found and found.mesh, found
    end
    return wearer, slots, shown
end
local hats = require("TrollheimAPI.hats_session")
assert(hats.tag == "Customization.Slot.Hat" and not next(loops) and not created, "watches gnomes without a hat")
local shape = hats.place(manager, item, cap, model):GetWeakPtr():Get()
assert(shape:GetFName():ToString() == "ModShape_Hat_CampClothes_Hat" and shape ~= cap and #shape.OverrideMaterials == 4
    and shape.OverrideMaterials[1] == none and #cap.OverrideMaterials == 0 and kept[shape] and kept[none])
assert(#list == 2 and list[2][2].EntryId:ToString() == list[2][1] and list[1][2].EntryId:ToString() == "Cap", "changed the copied hat")
assert(hats.place(manager, item, cap, model):GetWeakPtr():Get() == shape and #list == 2, "listed the hat twice")

local wearer, slots, shown = gnome("Wearer")
created(object("/Script/VallhundGame.Default__Template", "Default__Template"))
created(wearer); created(wearer); tick()
assert(not shown(), "a hat for a bare head")
slots["Customization.Slot.Torso"] = "ModShape_Hat_CampClothes_Hat"; tick()
assert(not shown(), "a hat on the wrong slot")
slots["Customization.Slot.Hat"] = "ModShape_Hat_CampClothes_Hat"; tick(); tick()
assert(shown() == model.mesh, table.concat(printed))
-- The hat takes the gnome's light, also when the game changes it later, and is only told about changes.
local _, part = shown()
assert(part.light == "0" and part.lit == 1)
wearer.GeneratedCustomizationMeshes.beard.LightingChannels = {bChannel0=false, bChannel1=true, bChannel2=false}
wearer.MainCustomizationMesh.LightingChannels = {bChannel0=false, bChannel1=true, bChannel2=false}
tick(); tick()
assert(part.light == "1" and part.lit == 2, "the hat stays dark in the inventory")
slots["Customization.Slot.Hat"] = nil; tick()
slots["Customization.Slot.Hat"] = "ModShape_Hat_CampClothes_Hat"; tick()
_, part = shown()
assert(part.light == "1" and part.lit == 1, "a new hat forgot the light")
slots["Customization.Slot.Hat"] = "Cap"; tick()
assert(not shown(), "kept the model under another hat")
local other = {mesh=object(nil, "OtherMesh")}
hats.place(manager, {mod="Camp", id="Other", like="Item_Cap"}, cap, other)
slots["Customization.Slot.Hat"] = "ModShape_Hat_CampClothes_Hat"; tick()
slots["Customization.Slot.Hat"] = "ModShape_Hat_Camp_Other"; tick()
assert(shown() == other.mesh, "kept the first of two models")
-- A gnome that is still loading has no body. Another one's hat must not wait for it.
local loading = gnome("Loading")
loading.MainCustomizationMesh, loading.FinalCustomizationDescriptor = nil, nil
created(loading); slots["Customization.Slot.Hat"] = nil; tick()
assert(not shown() and #printed == 0, table.concat(printed))
local broken = gnome("Broken")
broken.FinalCustomizationDescriptor = {}
created(broken); slots["Customization.Slot.Hat"] = "ModShape_Hat_Camp_Other"; tick(); tick()
assert(shown() == other.mesh and #printed == 1 and printed[1]:find("Custom hats", 1, true), "one broken gnome stopped the others")
wearer.gone = true; tick()
local uncopied = object("/Game/Odd.Odd", "Odd")
assert(not pcall(hats.place, manager, {mod="Camp", id="Odd", like="Item_Odd"}, uncopied, other), "copied an unlisted shape")
assert(not pcall(hats.place, manager, {mod="Camp", id="Odd", like="Item_Odd"}, nil, other))

-- Stopping takes the models off. A later start doesn't listen twice.
local second, worn, visible = gnome("Second")
worn["Customization.Slot.Hat"] = "ModShape_Hat_CampClothes_Hat"
created(second); tick()
assert(visible() == model.mesh)
hats.stop()
assert(not visible() and not next(loops))
created(gnome("Late"))
hats.place(manager, item, cap, model)
created(second); tick()
assert(visible() == model.mesh, "no hats after a second start")
hats.stop()

-- Clothes that bend
local garments = require("TrollheimAPI.garments_session")
local cooked, asked = object("/Game/TrollheimMods/Camp/SK_Smock.SK_Smock", "SK_Smock"), 0
function cooked:GetClass() return object(nil, "SkeletalMesh") end
local plain = object("/Game/TrollheimMods/Camp/SM_Plain.SM_Plain", "SM_Plain")
function plain:GetClass() return object(nil, "StaticMesh") end
local registry = object("/Script/AssetRegistry.Default__AssetRegistryHelpers", "Registry")
function registry:GetAsset(data)
    asked = asked + 1
    return paths[data.PackageName:ToString() .. "." .. data.AssetName:ToString()]
end
local robe = {mod="Camp", id="Smock", like="Item_Cap", garment="/Game/TrollheimMods/Camp/SK_Smock"}
cap.AttachSocketName, cap.UseCustomAnimationBlueprint = FName("headSocket"), true
local before = #list
local bending = garments.place(manager, robe, hats.tag, cap):GetWeakPtr():Get()
assert(bending:GetFName():ToString() == "ModGarment_Hat_Camp_Smock" and bending.SkeletalMesh == cooked and kept[cooked] and kept[bending])
assert(bending.AttachSocketName:ToString() == "None" and bending.UseCustomAnimationBlueprint == false and cap.SkeletalMesh == nil
    and cap.AttachSocketName:ToString() == "headSocket", "changed the copied garment")
assert(#list == before + 1 and garments.place(manager, robe, hats.tag, cap):GetWeakPtr():Get() == bending and #list == before + 1, "listed the garment twice")
for path, why in pairs({["/Game/TrollheimMods/Camp/SK_None"]="Content/Paks/~mods", ["/Game/TrollheimMods/Camp/SM_Plain"]="not a model with bones"}) do
    local worked, reason2 = pcall(garments.place, manager, {mod="Camp", id="Bad", like="Item_Cap", garment=path}, hats.tag, cap)
    assert(not worked and reason2:find(why, 1, true) and #list == before + 1, reason2)
end
print = realPrint
