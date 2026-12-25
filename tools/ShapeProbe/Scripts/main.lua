-- Tests ways to build a model from a file while the game runs. Uses toadstool-hat.obj, .glb and .png.
--   Camp Toadstool Hat: a hat item with its own model. Whoever wears it gets the model.
--   Camp Nightcap: a hat with a model from the game's files that no item uses.
--   Camp Sail: a building that shows the toadstool, if the game's importer accepts it. Otherwise it stays a wall.
--   F8: a row of toadstools in front of you, one for each way to build it. The log says which is which.
-- F7 reports what every player nearby wears and which test buildings stand nearby. Use a test world.
-- Risky steps run one at a time. If the game stops in one, the next start skips it (see skipped.txt).
local api = require("TrollheimAPI")
local core = require("TrollheimAPI.core")
local parts = require("TrollheimAPI.asset_parts")
local modelFile = require("TrollheimAPI.model_file")
local itemSlots = require("TrollheimAPI.item_slots")
local buildingSlots = require("TrollheimAPI.building_slots")
local CLOTHES = "/Game/Characters/Equipment/Clothing/ClothingSet/"
local COLLECTION = "/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection"
local WALL = "/Game/Data/Construction/Definitions/ConstructionTiles/Tile_T_F_Wall.Tile_T_F_Wall"
local SHAPE = "ModShape_Hat_"
local HATS = {
    {id="CampNightcap", name="Camp Nightcap", mesh=CLOTHES .. "CS_NIghtgown01/SK_NightGownHat01.SK_NightGownHat01"},
    -- The game still needs a skeletal model. This one stays hidden.
    {id="CampBucket", name="Camp Toadstool Hat", mesh=CLOTHES .. "CS_NIghtgown01/SK_NightGownHat01.SK_NightGownHat01", built=true},
}
local SAIL = "Camp Sail"
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file = io.open(folder .. "/shape-probe.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[ShapeProbe] " .. text .. "\n")
    save(text)
end
local function guarded(title, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(result)) end
    return ok, result
end
local function readText(name)
    local file = io.open(folder .. "/" .. name, "r")
    local text = file and file:read("a") or ""
    if file then file:close() end
    return text
end
local function writeText(name, text)
    local file = assert(io.open(folder .. "/" .. name, "w"))
    file:write(text)
    file:close()
end
local interrupted = readText("running.txt")
if interrupted ~= "" then writeText("skipped.txt", readText("skipped.txt") .. interrupted .. "\n"); writeText("running.txt", "") end
local function risky(title, fn, ...)
    if ("\n" .. readText("skipped.txt")):find("\n" .. title .. "\n", 1, true) then
        out("Skipped %s, because the game stopped there before", title)
        return false
    end
    writeText("running.txt", title)
    local ok, result = guarded(title, fn, ...)
    writeText("running.txt", "")
    return ok, result
end

local function live(object) return object and object:IsValid() and object or nil end
local function short(object) return live(object) and object:GetFName():ToString() or "none" end
-- assert returns its message too, and the game refuses a call with an extra value. The brackets drop it.
local function find(path) return (assert(live(StaticFindObject(path)) or live(LoadAsset(path)) or live(StaticFindObject(path)), "not loaded: " .. path)) end
local function kismet() return find("/Script/Engine.Default__KismetSystemLibrary") end
local function manager() return (assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager")) end
local function keep(object) manager():AddLoadedAsset(object, "ShapeProbe"); return object end
local function resolve(reference) return live(kismet():LoadAsset_Blocking(reference)) end
local function placed(slots, name)
    for _, slot in ipairs(slots.names) do
        local class = live(StaticFindObject(slots.paths[slot] .. "_C"))
        if class and class:GetCDO().DisplayName:ToString() == name then return class, slot end
    end
end

-- Calls an engine function by parameter name, in the order the game reports.
local signatures = {}
local function call(path, values, object)
    local owner, name = path:match("^(.*):(.*)$")
    local names = signatures[path]
    if not names then
        names = {}
        assert(live(StaticFindObject(path)), "no function " .. path):ForEachProperty(function(property)
            local parameter = property:GetFName():ToString()
            if parameter ~= "ReturnValue" then names[#names+1] = parameter end
        end)
        signatures[path] = names
        save("  first call of " .. name .. "(" .. table.concat(names, ",") .. ")")
    end
    local args = {}
    for i, parameter in ipairs(names) do
        args[i] = values[parameter]
        assert(args[i] ~= nil or parameter == "Debug", name .. " also wants " .. parameter .. " of " .. table.concat(names, ","))
    end
    object = object or find((owner:gsub("%.([^.]*)$", ".Default__%1")))
    return object[name](object, table.unpack(args, 1, #names))
end
local GEOMETRY = "/Script/GeometryScriptingCore.GeometryScriptLibrary_"

-- M_Placeholder is the only material of the game's own that took a loaded PNG. Others want virtual textures.
local function material(name, texture, surface)
    local made = keep((assert(live(call("/Script/Engine.KismetMaterialLibrary:CreateDynamicMaterialInstance",
        {WorldContextObject=manager(), Parent=find("/Game/Materials/Placeholder/M_Placeholder.M_Placeholder"),
        OptionalName=FName(name), CreationFlags=0})), "no material")))
    made:SetTextureParameterValue(FName("BaseColor"), texture)
    made:SetTextureParameterValue(FName("Orm"), surface)
    -- Without this, the model gets the relief of the material's own sticks.
    made:SetTextureParameterValue(FName("Normal"), find("/Engine/EngineMaterials/FlatNormal.FlatNormal"))
    for _, setting in ipairs({"BaseColor", "Orm", "Normal"}) do
        out("  %s is %s", setting, short(made:K2_GetTextureParameterValue(FName(setting))))
    end
    return made
end
local function picture(file)
    local path = folder:match("^(.*/)[^/]+$") .. file
    local texture = assert(live(find("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(manager(), path)), "no picture")
    return keep(texture)
end

-- Models
local shape, paint, imported, importedPaint, plain
-- Keeps shared corners. The game has no function to say how light falls on this kind of model.
local function describe(name)
    local mesh = keep((assert(live(StaticConstructObject(find("/Script/Engine.StaticMesh"), manager(), FName(name))), "no mesh")))
    local slot = mesh:AddMaterial(paint)
    slot = type(slot) == "string" and FName(slot) or slot
    local description = assert(live(find("/Script/Engine.Default__StaticMesh"):CreateStaticMeshDescription(manager())), "no description")
    local group, corners = description:CreatePolygonGroup(), {}
    description:SetPolygonGroupMaterialSlotName(group, slot)
    for i, point in ipairs(shape.points) do
        local vertex = description:CreateVertex()
        description:SetVertexPosition(vertex, {X=point[1], Y=point[2], Z=point[3]})
        corners[i] = description:CreateVertexInstance(vertex)
        description:SetVertexInstanceUV(corners[i], {X=shape.uvs[i][1], Y=shape.uvs[i][2]}, 0)
    end
    for _, triangle in ipairs(shape.triangles) do
        description:CreateTriangle(group, {corners[triangle[1]], corners[triangle[2]], corners[triangle[3]]}, {})
    end
    mesh:BuildFromStaticMeshDescriptions({description}, true, true)
    out("  %s has %d triangles", name, mesh:GetNumTriangles(0))
    return mesh
end
local function vectors(list)
    local result = {}
    for i, v in ipairs(list) do result[i] = {X=v[1], Y=v[2], Z=v[3]} end
    return result
end
local SECTION = "/Script/ProceduralMeshComponent.ProceduralMeshComponent:CreateMeshSection_LinearColor"
local function procedural(part)
    local triangles = {}
    for _, triangle in ipairs(shape.triangles) do
        for i = 1, 3 do triangles[#triangles+1] = triangle[i] - 1 end
    end
    call(SECTION, {SectionIndex=0, Vertices=vectors(shape.points), Triangles=triangles, Normals=vectors(shape.normals),
        UV0=vectors(shape.uvs), UV1={}, UV2={}, UV3={}, VertexColors={}, Tangents={}, bCreateCollision=false, bSRGBConversion=false}, part)
    out("  procedural: %d sections", part:GetNumSections())
end
local EDIT = GEOMETRY .. "MeshBasicEditFunctions:"
local function count(target, name)
    out("  %s: %d triangles", name, find(GEOMETRY:gsub("%.([^.]*)$", ".Default__%1") .. "MeshQueryFunctions"):GetNumTriangleIDs(target))
end
local function buffers(part)
    local target, triangles = assert(live(part:GetDynamicMesh()), "no model to fill"), {}
    for i, t in ipairs(shape.triangles) do triangles[i] = {X=t[1] - 1, Y=t[2] - 1, Z=t[3] - 1} end
    call(EDIT .. "AppendBuffersToMesh", {TargetMesh=target, Buffers={Vertices=vectors(shape.points), Normals=vectors(shape.normals),
        UV0=vectors(shape.uvs), Triangles=triangles}, NewTriangleIndicesList={}, MaterialID=0, bDeferChangeNotifications=false})
    guarded("counting", count, target, "buffers")
end
local function steps(part)
    local target = assert(live(part:GetDynamicMesh()), "no model to fill")
    for _, point in ipairs(shape.points) do
        call(EDIT .. "AddVertexToMesh", {TargetMesh=target, NewPosition={X=point[1], Y=point[2], Z=point[3]}, NewVertexIndex={}, bDeferChangeNotifications=true})
    end
    for _, t in ipairs(shape.triangles) do
        call(EDIT .. "AddTriangleToMesh", {TargetMesh=target, NewTriangle={X=t[1] - 1, Y=t[2] - 1, Z=t[3] - 1},
            NewTriangleIndex={}, NewTriangleGroupID=0, bDeferChangeNotifications=true})
    end
    for i, t in ipairs(shape.triangles) do
        local uv = vectors({shape.uvs[t[1]], shape.uvs[t[2]], shape.uvs[t[3]]})
        call(GEOMETRY .. "MeshUVFunctions:SetMeshTriangleUVs", {TargetMesh=target, UVSetIndex=0, TriangleID=i - 1,
            UVs={UV0=uv[1], UV1=uv[2], UV2=uv[3]}, bIsValidTriangle={}, bDeferChangeNotifications=true})
    end
    call(GEOMETRY .. "MeshNormalsFunctions:SetPerVertexNormals", {TargetMesh=target})
    guarded("counting", count, target, "steps")
end
-- The game's own importer. It may finish later.
local function findImported()
    for _, mesh in ipairs(FindAllOf("StaticMesh") or {}) do
        local name = short(mesh)
        if name:lower():find("toadstool", 1, true) and not name:find("^ShapeProbe") and mesh:GetNumTriangles(0) > 0 then return mesh end
    end
end
local function import()
    local owner = find("/Script/InterchangeEngine.Default__InterchangeManager")
    local source = keep((assert(live(owner:CreateSourceData(folder .. "/toadstool-hat.glb")), "no source")))
    local importer = assert(live(owner:GetInterchangeManagerScripted()), "no importer")
    local results = {}
    local answer = call("/Script/InterchangeEngine.InterchangeManager:ImportAsset", {ContentPath="/Game/ShapeProbe", SourceData=source,
        ImportAssetParameters={bIsAutomated=true, bReplaceExisting=true}, OutImportedObjects=results}, importer)
    out("  the importer answered %s with %d results", tostring(answer), #results)
end
local function useImported(mesh)
    imported = keep(mesh)
    importedPaint = live(mesh:GetMaterial(0))
    if importedPaint then keep(importedPaint) end
    out("  imported %s: %d triangles, material %s, collision %s", short(mesh), mesh:GetNumTriangles(0), short(importedPaint), short(mesh.BodySetup))
    mesh:SetMaterial(0, paint)
    local class, slot = placed(buildingSlots, SAIL)
    local data = assert(class, "the runtime has not added it"):GetCDO().StructureData
    data.MainMesh = kismet():Conv_ObjectToSoftObjectReference(mesh)
    out("%s is %s with the model %s", SAIL, slot, short(resolve(class:GetCDO().StructureData.MainMesh)))
end
-- Hats
local function giveShape(hat)
    local class = assert(placed(itemSlots, hat.name), "the runtime has not added it")
    for _, part in ipairs(parts.list(class:GetCDO())) do
        if parts.kind(part) == "InventoryFragment_Customization" then
            local tag, name = part.CustomizationSlot.TagName:ToString(), SHAPE .. hat.id
            local original, map, source = assert(resolve(part.CustomizationMesh), "the copied hat has no shape"), nil, nil
            find(COLLECTION).CustomizationMeshAssets:ForEach(function(key, value)
                if key:get().TagName:ToString() == tag then map = value:get().Map end
            end)
            assert(map, "no shape list for " .. tag):ForEach(function(key, value)
                local asset = not key:get():ToString():find("^" .. SHAPE) and resolve(value:get().EntryAsset)
                if asset and asset:GetAddress() == original:GetAddress() then source = value:get() end
            end)
            assert(source, "the copied shape is not in the list")
            local piece = keep(assert(live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(name), 0, 0, false, false, original)), "no copy"))
            piece.SkeletalMesh = keep(find(hat.mesh))
            piece.AttachSocketName = FName("None")
            piece.UseCustomAnimationBlueprint = false
            -- The game shows this model for a moment before the watcher finds it.
            if hat.built then
                risky("invisible hat", function()
                    local none = keep(find("/Game/Materials/Misc/M_Invisible.M_Invisible"))
                    piece.OverrideMaterials = {none, none, none, none}
                    out("  the hidden hat has %d invisible materials", #piece.OverrideMaterials)
                end)
            end
            map:Add(FName(name), source)
            local entry = map:Find(FName(name)):get()
            entry.EntryId = FName(name)
            entry.EntryAsset = kismet():Conv_ObjectToSoftObjectReference(piece)
            part.CustomizationMesh = kismet():Conv_ObjectToSoftObjectReference(piece)
            out("%s is %s with shape %s", hat.name, short(class), short(resolve(part.CustomizationMesh)))
        end
    end
end
local function hang(body, class, offset, prepare)
    local part = assert(live(body:GetOwner():AddComponentByClass(find(class), false,
        {Rotation={X=0, Y=0, Z=0, W=1}, Translation={X=0, Y=0, Z=0}, Scale3D={X=1, Y=1, Z=1}}, false)), "no component")
    part:SetMobility(2)
    part:SetCollisionEnabled(0)
    prepare(part)
    part:K2_AttachToComponent(body, FName("headSocket"), 2, 2, 2, false)
    if offset ~= 0 then part:K2_SetRelativeLocation({X=0, Y=0, Z=offset}, false, {}, true) end
    return part
end
local gnomes = {}
local function track(component)
    -- Every class has a hidden template, which is not in the world.
    if not live(component) or component:GetFullName():find("Default__", 1, true) then return end
    for _, gnome in ipairs(gnomes) do if core.weakMatches(gnome.ref, component) then return end end
    local ref = core.weakObject(component)
    if ref then gnomes[#gnomes+1] = {ref=ref} end
end
local function wears(component)
    local name = ""
    component.FinalCustomizationDescriptor.CustomizationSlots:ForEach(function(_, value)
        local slot = value:get()
        if slot.SlotTag.TagName:ToString():find("%.Hat$") then name = slot.SlotMesh:ToString() end
    end)
    return name == SHAPE .. "CampBucket"
end
-- The hair ends near 10 above the socket.
local LIFT = 8
local ready = false
local function dress(gnome, component)
    local body = live(component.MainCustomizationMesh)
    local wanted = body and wears(component)
    if wanted and not live(gnome.hat) then
        if live(imported) then gnome.hat = hang(body, "/Script/Engine.StaticMeshComponent", LIFT, function(part) part:SetStaticMesh(imported) end)
        else
            local ok, hat = risky("procedural hat", hang, body, "/Script/ProceduralMeshComponent.ProceduralMeshComponent", LIFT, function(part)
                procedural(part)
                part:SetMaterial(0, paint)
            end)
            gnome.hat = ok and hat or hang(body, "/Script/Engine.StaticMeshComponent", LIFT, function(part) part:SetStaticMesh(plain) end)
        end
        out("%s put the toadstool hat on", component:GetFullName():match("[^.:]*%.[^.]*$") or "?")
    elseif not wanted and live(gnome.hat) then
        gnome.hat:K2_DestroyComponent(gnome.hat)
        gnome.hat = nil
        out("Took the toadstool hat off")
    end
    -- The game makes the hidden hat again whenever the clothes change.
    if wanted then
        component.GeneratedCustomizationMeshes:ForEach(function(_, value)
            local mesh = live(value:get())
            if mesh and short(mesh:GetSkeletalMeshAsset()) == "SK_NightGownHat01" then mesh:SetVisibility(false, false) end
        end)
    end
end
local failed = false
local function watch()
    ExecuteInGameThreadWithDelay(500, function()
        for i = #gnomes, 1, -1 do
            local component = live(gnomes[i].ref:Get())
            if not component then table.remove(gnomes, i)
            elseif ready and not failed then
                failed = not guarded("dressing a gnome", dress, gnomes[i], component)
            end
        end
        watch()
    end)
end
-- A row in front of the gnome, one for each way. Each keeps its place, so a gap shows which one failed.
local WAYS = {
    {name="static, flat light", class="/Script/Engine.StaticMeshComponent", fill=function(part) part:SetStaticMesh(plain) end},
    {name="procedural", class="/Script/ProceduralMeshComponent.ProceduralMeshComponent", fill=procedural},
    {name="buffers", class="/Script/GeometryFramework.DynamicMeshComponent", fill=buffers},
    {name="steps", class="/Script/GeometryFramework.DynamicMeshComponent", fill=steps},
    {name="imported", class="/Script/Engine.StaticMeshComponent", fill=function(part) part:SetStaticMesh((assert(live(imported), "not imported"))) end},
    {name="imported with its own material", class="/Script/Engine.StaticMeshComponent", own=true,
        fill=function(part) part:SetStaticMesh((assert(live(imported), "not imported"))) end}
}
local function lineUp()
    if not ready then return out("Not ready yet. Press F8 again in a moment") end
    for _, gnome in ipairs(gnomes) do
        local component = live(gnome.ref:Get())
        local body = component and component:GetFullName():find("SprygGnomePlayer", 1, true) and live(component.MainCustomizationMesh)
        if body and not gnome.row then
            gnome.row = true
            for i, way in ipairs(WAYS) do
                local size = i == 1 and 1.4 or 1
                local ok = risky("row " .. way.name, function()
                    local part = assert(live(body:GetOwner():AddComponentByClass(find(way.class), false, {Rotation={X=0, Y=0, Z=0, W=1},
                        Translation={X=130, Y=(i - 3.5) * 62, Z=0}, Scale3D={X=size, Y=size, Z=size}}, false)), "no component")
                    part:SetMobility(2)
                    part:SetCollisionEnabled(0)
                    way.fill(part)
                    part:SetMaterial(0, way.own and assert(importedPaint, "no material of its own") or paint)
                end)
                if ok then out("  %d is %s", i, way.name) end
            end
        end
    end
end

local function finish(title)
    ready = live(plain) ~= nil
    out(title)
end
local function apply()
    guarded(HATS[1].name, giveShape, HATS[1])
    guarded(HATS[2].name, giveShape, HATS[2])
    shape = modelFile.load(folder .. "/toadstool-hat.obj")
    paint = material("ShapeProbe_Toadstool", picture("ShapeProbe/toadstool-hat.png"), picture("ShapeProbe/surface.png"))
    local ok, mesh = risky("static model", describe, "ShapeProbe_Plain")
    plain = ok and mesh or nil
    if not risky("importer", import) then return finish("Ready, without the importer") end
    -- If the game stops while it waits, the next start skips the importer.
    writeText("running.txt", "importer")
    local waited = 0
    local function look()
        waited = waited + 1
        local found, result = guarded("looking for the import", findImported)
        if found and not result and waited < 20 then return ExecuteInGameThreadWithDelay(1000, look) end
        writeText("running.txt", "")
        if found and result then risky("imported model", useImported, result) else out("The importer made no model") end
        finish("Ready after " .. waited .. " looks")
    end
    look()
end

local function report(reason)
    out("%s:", reason)
    for _, gnome in ipairs(gnomes) do
        local component = live(gnome.ref:Get())
        if component then
            guarded("gnome", function()
                local worn = {}
                component.FinalCustomizationDescriptor.CustomizationSlots:ForEach(function(_, value)
                    local slot = value:get()
                    worn[#worn+1] = ("%s=%s/%s"):format(slot.SlotTag.TagName:ToString():match("[^.]*$"), slot.SlotMesh:ToString(), slot.SlotParameters:ToString())
                end)
                out("  %s | %s", component:GetFullName():match("[^.:]*%.[^.]*$") or "?", table.concat(worn, " "))
            end)
        end
    end
    local counts = {}
    for _, prop in ipairs(FindAllOf("PlaceableStructure") or {}) do
        local definition = live(prop) and live(prop.PlaceableDefinition)
        local name = definition and definition.DisplayName:ToString()
        if name and name:find("^Camp ") then
            name = name .. " (" .. short(definition):gsub("^Default__", "") .. ", " .. short(prop:GetClass()) .. ")"
            counts[name] = (counts[name] or 0) + 1
        end
    end
    for name, count in pairs(counts) do out("  %d %s nearby", count, name) end
end

local scope = api.scope()
scope:defer(api.buildings.add({mod="ShapeProbe", id="Sail", name=SAIL, like="Tile_T_F_Wall"}))
scope:defer(api.recipes.add({mod="ShapeProbe", id="Sail", output="ShapeProbe/Sail", inputs={Item_KirskalLeaf=2}, like="Recipe_T_Fireplace"}))
for _, hat in ipairs(HATS) do
    scope:defer(api.items.add({mod="CampClothes", id=hat.id, name=hat.name, description="An item of clothing.", flavor="A test.",
        like="Item_ClothingHatWoven01_Red"}))
    scope:defer(api.recipes.add({mod="CampClothes", id="Make" .. hat.id, output="CampClothes/" .. hat.id,
        inputs={Item_KirskalLeaf=2}, like="Recipe_ImprovisedBandage"}))
end

local tries = 0
local function wait()
    ExecuteInGameThreadWithDelay(1000, function()
        tries = tries + 1
        local ok, ready = pcall(function()
            return placed(itemSlots, HATS[1].name) and placed(itemSlots, HATS[2].name) and placed(buildingSlots, SAIL)
        end)
        if ok and ready or tries >= 30 then
            if not (ok and ready) then out("Not everything was added. See UE4SS.log") end
            -- The runtime finishes its recipes first.
            ExecuteInGameThreadWithDelay(3000, function() guarded("changes", apply) end)
        else wait() end
    end)
end
NotifyOnNewObject("/Script/VallhundGame.OL_CharacterCustomizationComponent", function(component)
    -- The game is still making it here.
    ExecuteInGameThread(function() guarded("tracking", track, component) end)
end)
RegisterKeyBind(Key.F8, function() ExecuteInGameThread(function() guarded("row", lineUp) end) end)
RegisterKeyBind(Key.F7, function() ExecuteInGameThread(function() guarded("report", report, "F7") end) end)
scope:defer(api.onPlayerReady(function()
    ExecuteInGameThreadWithDelay(5000, function()
        for _, component in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do guarded("tracking", track, component) end
        guarded("report", report, "In the world")
    end)
end))
ModRef.OnUnload = function() scope:close() end
out("--- %s started", os.date("%Y-%m-%d"))
wait()
watch()
