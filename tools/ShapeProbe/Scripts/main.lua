-- Tests models built while the game runs, in memory. Uses hat.png.
--   Camp Sail: a triangular wall, through api.buildings with a swapped model.
--   Camp Bucket, now named Camp Cone Hat: a hat item whose model is built here. Whoever wears it gets the model.
--   Camp Nightcap: a hat with a model from the game's files that no item uses.
--   F8: a row of cones in front of you, one for each material that might take a picture or a color.
-- F7 reports what every player nearby wears and which test buildings stand nearby. Use a test world.
-- Risky steps run one at a time. If the game stops in one, the next start skips it (see skipped.txt).
local api = require("TrollheimAPI")
local core = require("TrollheimAPI.core")
local parts = require("TrollheimAPI.asset_parts")
local itemSlots = require("TrollheimAPI.item_slots")
local buildingSlots = require("TrollheimAPI.building_slots")
local CLOTHES = "/Game/Characters/Equipment/Clothing/ClothingSet/"
local COLLECTION = "/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection"
local WALL = "/Game/Data/Construction/Definitions/ConstructionTiles/Tile_T_F_Wall.Tile_T_F_Wall"
local SHAPE = "ModShape_Hat_"
local HATS = {
    {id="CampNightcap", name="Camp Nightcap", mesh=CLOTHES .. "CS_NIghtgown01/SK_NightGownHat01.SK_NightGownHat01"},
    -- The game still needs a skeletal model. This one stays hidden.
    {id="CampBucket", name="Camp Cone Hat", mesh=CLOTHES .. "CS_NIghtgown01/SK_NightGownHat01.SK_NightGownHat01", built=true},
}
local SAIL = "Camp Sail"
local MATERIALS = "/Game/Materials/MasterMats/"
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
local function call(path, values)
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
    local object = find((owner:gsub("%.([^.]*)$", ".Default__%1")))
    return object[name](object, table.unpack(args, 1, #names))
end
local GEOMETRY = "/Script/GeometryScriptingCore.GeometryScriptLibrary_"

-- Materials. Most of the game's take only virtual textures, and a loaded PNG is not one, so models turn black.
local CANDIDATES = {
    "/Engine/BasicShapes/BasicShapeMaterial", MATERIALS .. "M_SingleColor", "/Game/Materials/Characters/M_Vallhund_Clothes",
    "/Engine/EngineMaterials/Widget3DPassThrough_Opaque", "/Engine/Plugins/2D/Paper2D/Content/DefaultSpriteMaterial",
    "/Paper2D/DefaultSpriteMaterial", MATERIALS .. "M_VertexColorOnly", MATERIALS .. "M_Vallhund_SkeletalMesh", MATERIALS .. "M_Amber",
    MATERIALS .. "M_Vallhund_Transparent", MATERIALS .. "M_MossUvMapped_LEGACY", "/Engine/MapTemplates/Materials/BasicAsset01",
    "/Engine/MapTemplates/Materials/BasicAsset03", "/Engine/VREditor/BasicMeshes/M_Floor_01", "/Game/Materials/M_Statue",
    "/Game/Materials/M_TEMP_01", "/Game/Materials/Placeholder/M_Placeholder", "/Game/Materials/Gym/M_GymMaster",
    "/Game/Materials/Gym/M_Gym_BarkRough", "/Game/Construction/Materials/Placeholder/M_Rope", "/Game/Construction/Materials/Placeholder/M_Flicker",
    "/Game/Construction/Actors/Cultivator/Materials/M_Cultivator", "/Game/Construction/Actors/CookingPot/StaticMeshes/M_CookingSurface",
    "/Game/Construction/StaticMeshes/Cladding/MeshSockets/M_Tiles_004", "/Game/Construction/StaticMeshes/Cladding/FirScales/M_FirScales",
    "/Game/Blueprints/AI/Characters/CharacterMaterials/M_SimpleCharacterMaterial",
    "/Game/Characters/Equipment/Clothing/Upper/Outfit01Draeng/Materials/M_Outfit01Draeng",
    "/Game/Characters/Equipment/Tools/ET_Bucket01/Materials/M_ET_Bucket01", "/Game/Characters/Equipment/Tools/ET_Harp01/Materials/M_Harp01",
    "/Game/Characters/Equipment/Weapons/Shields/EW_Shield02Big/Materials/M_EW_Shield02Big",
    "/Game/Characters/Vaesen/Lilvaett/Materials/M_Lilvaett_Loincloth", "/Game/Textures/Gnomes/TEMP/M_PortraitMaterial_TEMP"
}
-- These are shown even if no usable picture setting is found.
local SHOWN = {BasicShapeMaterial=true, M_SingleColor=true, M_Vallhund_Clothes=true, M_VertexColorOnly=true}
local NAMES = {T={"Texture", "Diffuse", "DiffuseTexture", "ColorTexture", "BaseColorTexture", "BaseColor", "Base Color", "Albedo", "BC", "Color",
    "MainTexture", "Tex", "SpriteTexture", "SlateUI", "Param", "BaseColorMap", "AlbedoTexture", "Image", "T_Color"},
    V={"Color", "BaseColor", "Base Color", "Tint", "TintColorAndOpacity", "SingleColor", "Colour", "MainColor", "Param", "Albedo", "ClothColor"}}
-- Adds the settings of every material in use to the names to try.
local function settings()
    local known = {T={}, V={}}
    for letter, list in pairs(NAMES) do for _, name in ipairs(list) do known[letter][name] = true end end
    for _, instance in ipairs(FindAllOf("MaterialInstanceConstant") or {}) do
        for letter, field in pairs({T="TextureParameterValues", V="VectorParameterValues"}) do
            instance[field]:ForEach(function(_, value)
                local name = value:get().ParameterInfo.Name:ToString()
                if not known[letter][name] then known[letter][name] = true; NAMES[letter][#NAMES[letter]+1] = name end
            end)
        end
    end
    out("%d picture and %d color settings to try", #NAMES.T, #NAMES.V)
end
local function looksLikeColor(name)
    name = name:lower()
    for _, word in ipairs({"normal", "orm", "ors", "rough", "mask", "frost", "rot", "noise", "detail", "ao", "moss"}) do
        if name:find(word, 1, true) then return false end
    end
    return true
end
local ORANGE = {R=1, G=0.2, B=0.01, A=1}
local swatches = {}
local function try(path, texture)
    local short_ = path:match("[^/]*$")
    local parent = find(path .. "." .. short_)
    local material = keep((assert(live(call("/Script/Engine.KismetMaterialLibrary:CreateDynamicMaterialInstance",
        {WorldContextObject=manager(), Parent=parent, OptionalName=FName("ShapeProbe_" .. short_), CreationFlags=0})), "no material")))
    local seen, usable = {}, 0
    for _, name in ipairs(NAMES.T) do
        local current = live(material:K2_GetTextureParameterValue(FName(name)))
        if current then
            local ok, virtual = pcall(function() return current.VirtualTextureStreaming end)
            seen[#seen+1] = ("%s=%s%s"):format(name, short(current), ok and virtual == true and " (virtual)" or ok and virtual == false and "" or " (?)")
            if ok and virtual == false and texture and looksLikeColor(name) then
                material:SetTextureParameterValue(FName(name), texture)
                usable = usable + 1
            end
        end
    end
    for _, name in ipairs(NAMES.V) do
        local color = material:K2_GetVectorParameterValue(FName(name))
        if color and (color.R ~= 0 or color.G ~= 0 or color.B ~= 0) then
            seen[#seen+1] = ("%s=%.2f/%.2f/%.2f"):format(name, color.R, color.G, color.B)
            if usable == 0 and looksLikeColor(name) then material:SetVectorParameterValue(FName(name), ORANGE) end
        end
    end
    -- A setting that is black by default looks like a missing one.
    if usable == 0 and SHOWN[short_] then
        for _, name in ipairs({"Color", "BaseColor", "Base Color", "Tint", "SingleColor"}) do material:SetVectorParameterValue(FName(name), ORANGE) end
    end
    out("  %s: %d pictures changed | %s", short_, usable, table.concat(seen, ", "))
    if (usable > 0 or SHOWN[short_]) and #swatches < 14 then swatches[#swatches+1] = {name=short_, material=material} end
end
local function picture(file)
    local path = folder:match("^(.*/)[^/]+$") .. file
    local texture = assert(live(find("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(manager(), path)), "no picture")
    return keep(texture)
end

-- Models. Corners are {x, y, z, u, v}. Triangles are lists of three corner numbers.
local function lathe(profile, sides)
    local corners, triangles = {}, {}
    for i, point in ipairs(profile) do
        for side = 0, sides do
            local angle = side / sides * 2 * math.pi
            corners[#corners+1] = {point[1] * math.cos(angle), point[1] * math.sin(angle), point[2], side / sides, 1 - (i - 1) / (#profile - 1)}
        end
    end
    local row = sides + 1
    for i = 0, #profile - 2 do
        for side = 1, sides do
            local a, b, c, d = i * row + side, i * row + side + 1, (i + 1) * row + side, (i + 1) * row + side + 1
            for _, triangle in ipairs({{a, b, c}, {b, d, c}, {c, b, a}, {c, d, b}}) do triangles[#triangles+1] = triangle end
        end
    end
    return corners, triangles
end
-- The face is near 0 and the hair ends near 10.
local HAT = {{18, 5}, {10, 7}, {9, 13}, {4, 27}, {0.1, 40}}
local function buildModel(name, material, corners, triangles)
    local class, defaults = find("/Script/Engine.StaticMesh"), find("/Script/Engine.Default__StaticMesh")
    save("  creating " .. name)
    local mesh = keep(assert(live(StaticConstructObject(class, manager(), FName(name))), "no mesh"))
    -- Triangles find their material by this name.
    local slot = mesh:AddMaterial(material)
    slot = type(slot) == "string" and FName(slot) or slot
    save("  describing it")
    local description = assert(live(defaults:CreateStaticMeshDescription(manager())), "no description")
    local group = description:CreatePolygonGroup()
    description:SetPolygonGroupMaterialSlotName(group, slot)
    for _, triangle in ipairs(triangles) do
        local instances = {}
        for i, number in ipairs(triangle) do
            local corner = corners[number]
            local vertex = description:CreateVertex()
            description:SetVertexPosition(vertex, {X=corner[1], Y=corner[2], Z=corner[3]})
            instances[i] = description:CreateVertexInstance(vertex)
            description:SetVertexInstanceUV(instances[i], {X=corner[4], Y=corner[5]}, 0)
        end
        description:CreateTriangle(group, instances, {})
    end
    save("  building")
    mesh:BuildFromStaticMeshDescriptions({description}, true, true)
    out("  built %s: %d triangles, material %s in %s, found as %s", name, mesh:GetNumTriangles(0), short(mesh:GetMaterial(0)),
        slot:ToString(), tostring(mesh:GetMaterialIndex(slot)))
    return mesh
end
local function buildSail(material)
    local class, slot = placed(buildingSlots, SAIL)
    local data = assert(class, "the runtime has not added it"):GetCDO().StructureData
    local box = assert(resolve(data.MainMesh), "the wall has no model"):GetBoundingBox()
    local low, high = box.Min, box.Max
    local corners = {}
    for _, y in ipairs({-2, 2}) do
        corners[#corners+1] = {low.X, y, low.Z, 0, 1}
        corners[#corners+1] = {high.X, y, low.Z, 1, 1}
        corners[#corners+1] = {low.X, y, high.Z, 0, 0}
    end
    local mesh = buildModel("ShapeProbe_Sail", material, corners, {{1, 2, 3}, {3, 2, 1}, {4, 5, 6}, {6, 5, 4}})
    data.MainMesh = kismet():Conv_ObjectToSoftObjectReference(mesh)
    out("%s is %s with the model %s", SAIL, slot, short(resolve(class:GetCDO().StructureData.MainMesh)))
end
-- The same hat with Geometry Script, which works out how light falls on it.
local function fill(target)
    local corners, triangles = lathe(HAT, 16)
    local edit = GEOMETRY .. "MeshBasicEditFunctions:"
    -- The inside gets corners of its own, so each side has its own light.
    for _ = 1, 2 do
        for _, corner in ipairs(corners) do
            call(edit .. "AddVertexToMesh", {TargetMesh=target, NewPosition={X=corner[1], Y=corner[2], Z=corner[3]}, NewVertexIndex={}, bDeferChangeNotifications=true})
        end
    end
    for i, triangle in ipairs(triangles) do
        local first = (i - 1) % 4 < 2 and -1 or #corners - 1
        call(edit .. "AddTriangleToMesh", {TargetMesh=target, NewTriangle={X=triangle[1] + first, Y=triangle[2] + first, Z=triangle[3] + first},
            NewTriangleIndex={}, NewTriangleGroupID=0, bDeferChangeNotifications=true})
    end
    call(GEOMETRY .. "MeshNormalsFunctions:SetPerVertexNormals", {TargetMesh=target})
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
            local shape = keep(assert(live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(name), 0, 0, false, false, original)), "no copy"))
            shape.SkeletalMesh = keep(find(hat.mesh))
            shape.AttachSocketName = FName("None")
            shape.UseCustomAnimationBlueprint = false
            map:Add(FName(name), source)
            local entry = map:Find(FName(name)):get()
            entry.EntryId = FName(name)
            entry.EntryAsset = kismet():Conv_ObjectToSoftObjectReference(shape)
            part.CustomizationMesh = kismet():Conv_ObjectToSoftObjectReference(shape)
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
local hatModel, hatMaterial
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
local function dress(gnome, component)
    local body = live(component.MainCustomizationMesh)
    local wanted = body and wears(component)
    if wanted and not live(gnome.hat) then
        gnome.hat = hang(body, "/Script/Engine.StaticMeshComponent", 0, function(part) part:SetStaticMesh(hatModel) end)
        out("%s put the cone hat on", component:GetFullName():match("[^.:]*%.[^.]*$") or "?")
    elseif not wanted and live(gnome.hat) then
        gnome.hat:K2_DestroyComponent(gnome.hat)
        gnome.hat = nil
        out("Took the cone hat off")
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
            elseif live(hatModel) and not failed then
                failed = not guarded("dressing a gnome", dress, gnomes[i], component)
            end
        end
        watch()
    end)
end
-- A row of cones in front of the gnome, one for each material. The ones above are made with Geometry Script.
local function lineUp()
    for _, gnome in ipairs(gnomes) do
        local component = live(gnome.ref:Get())
        local body = component and component:GetFullName():find("SprygGnomePlayer", 1, true) and live(component.MainCustomizationMesh)
        if body and not gnome.row then
            gnome.row = true
            local actor, names = body:GetOwner(), {}
            for i, swatch in ipairs(swatches) do
                local size = i == 1 and 1.4 or 1
                -- The hat model is missing if its step was skipped after a crash.
                local classes = live(hatModel) and {"/Script/Engine.StaticMeshComponent", "/Script/GeometryFramework.DynamicMeshComponent"}
                    or {[2]="/Script/GeometryFramework.DynamicMeshComponent"}
                for level, class in pairs(classes) do
                    local part = assert(live(actor:AddComponentByClass(find(class), false, {Rotation={X=0, Y=0, Z=0, W=1},
                        Translation={X=90, Y=(i - (#swatches + 1) / 2) * 42, Z=level * 60 - 80}, Scale3D={X=size, Y=size, Z=size}}, false)), "no component")
                    part:SetMobility(2)
                    part:SetCollisionEnabled(0)
                    if level == 1 then part:SetStaticMesh(hatModel) else fill((assert(live(part:GetDynamicMesh()), "no model to fill"))) end
                    part:SetMaterial(0, swatch.material)
                end
                names[i] = i .. " " .. swatch.name
            end
            out("The row has %s", table.concat(names, ", "))
        end
    end
end

local function apply()
    guarded(HATS[1].name, giveShape, HATS[1])
    guarded(HATS[2].name, giveShape, HATS[2])
    guarded("listing materials", settings)
    local striped, stripes = risky("hat picture", picture, "ShapeProbe/hat.png")
    for _, path in ipairs(CANDIDATES) do risky("material " .. path, try, path, striped and stripes or nil) end
    hatMaterial = assert(swatches[1], "no material can be used").material
    risky("sail model", buildSail, (swatches[2] or swatches[1]).material)
    local made, model = risky("hat model", function()
        local corners, triangles = lathe(HAT, 16)
        return buildModel("ShapeProbe_Hat", hatMaterial, corners, triangles)
    end)
    hatModel = made and model or nil
    out("Ready")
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
RegisterKeyBind(Key.F8, function() ExecuteInGameThread(function() risky("row of cones", lineUp) end) end)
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
