-- Tests what api.buildings and api.items don't support yet, in memory:
--   Camp Stool: a seat. Camp Workbench: a crafting station. Camp Wall: a wall, in an unused tile.
--   Camp Nightcap: a hat with a model the game never uses. Camp Bucket: a hat with the model of a tool.
-- Each takes two Kirskal leaves. The runtime picks and remembers the slots of all but the wall, so they
-- become leftovers without this probe. It also lists the buildings that no active recipe makes.
--   Camp Sail: a triangular wall, and F8: a cone on your head. Their models are built while the game runs.
-- F7 reports what every player nearby wears and which test buildings stand nearby. Use a test world.
local api = require("TrollheimAPI")
local parts = require("TrollheimAPI.asset_parts")
local itemSlots = require("TrollheimAPI.item_slots")
local buildingSlots = require("TrollheimAPI.building_slots")
local TILES = "/Game/Data/Construction/Definitions/"
local EQUIPMENT = "/Game/Characters/Equipment/"
local COLLECTION = "/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection"
local BUILDINGS = {
    {id="CampStool", name="Camp Stool", copy=TILES .. "Furniture/Tile_Stool_01.Tile_Stool_01"},
    {id="CampWorkbench", name="Camp Workbench", copy=TILES .. "Stations/Tile_Workbench.Tile_Workbench"},
}
local WALL = {name="Camp Wall", copy=TILES .. "ConstructionTiles/Tile_T_F_Wall.Tile_T_F_Wall",
    slots={"Tile_T_F_Wall_Quarter", "Tile_T_F_Wall_Half", "Tile_MZ_T_F_Wall_Bell", "Tile_MZ_T_F_Wall_Dome"}}
local SAIL = {name="Camp Sail", copy=WALL.copy, slots={"Tile_T_F_Wall_Half", "Tile_MZ_T_F_Wall_Bell"}}
local HATS = {
    {id="CampNightcap", name="Camp Nightcap", mesh=EQUIPMENT .. "Clothing/ClothingSet/CS_NIghtgown01/SK_NightGownHat01.SK_NightGownHat01", body=true},
    {id="CampBucket", name="Camp Bucket", mesh=EQUIPMENT .. "Tools/ET_Bucket01/SK_ET_Bucket01.SK_ET_Bucket01"},
}
-- For comparison
local CENSUS = {WALL.copy, TILES .. "ConstructionTiles/Tile_T_F_Floor.Tile_T_F_Floor", BUILDINGS[1].copy, BUILDINGS[2].copy}
for _, name in ipairs({"Furniture/Tile_Chair_Wood_01", "Furniture/Tile_Bench_01", "Furniture/Tile_Sofa_01", "Furniture/Tile_GnomeBed",
    "Furniture/Tile_Lantern", "Furniture/Tile_StorageShelf_01", "Stations/Tile_Chest", "Stations/Tile_WorkStone", "Stations/Tile_Fireplace",
    "Stations/Tile_Cauldron", "Stations/Tile_Anvil", "Stations/Tile_Weaver", "Stations/Tile_DryingRack"}) do
    CENSUS[#CENSUS+1] = TILES .. name .. "." .. name:match("[^/]*$")
end
for _, name in ipairs(WALL.slots) do CENSUS[#CENSUS+1] = TILES .. "ConstructionTiles/" .. name .. "." .. name end
-- Achievement tags and the two map fields are left out.
local FIELDS = {"ItemTags", "AllowAnyPlacementOnThis", "AssetTags", "BlockingTags", "CollisionProfile",
    "InteractableArchetpyeDefinition", "PlacementValidator", "AbilitySets", "GameplayCues", "GridQueryTags",
    "OccupiedSpaceHeight", "OccupiedSpaceRadius", "PreviewActorCues", "StructureMaterial", "BaseType",
    "FoliageClearanceExtent", "InteractionTiltLimit", "LockRotationOnSnap", "bWillRemoveBlockingResources",
    "StructureData"}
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
local function live(object) return object and object:IsValid() and object or nil end
local function short(object) return live(object) and object:GetFName():ToString() or "none" end
local function find(path) return assert(live(StaticFindObject(path)) or live(LoadAsset(path)) or live(StaticFindObject(path)), "not loaded: " .. path) end
local function kismet() return find("/Script/Engine.Default__KismetSystemLibrary") end
local function manager() return assert(live(FindFirstOf("VallhundAssetManager")), "no asset manager") end
local function text(value) return type(value) == "string" and value or value:ToString() end

-- Reads a property that not every class has.
local function read(object, name)
    local ok, value = pcall(function() return object[name] end)
    return ok and value or nil
end
local function fieldsOf(class)
    local names, chain, struct = {}, {}, live(class)
    while struct do
        chain[#chain+1] = short(struct)
        struct:ForEachProperty(function(property) names[property:GetFName():ToString()] = true end)
        struct = live(struct:GetSuperStruct())
    end
    return names, table.concat(chain, " < ")
end

local function assets(kind)
    local found, result, count = {}, {}, 0
    find("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary"):GetPrimaryAssetObjectList({Name=FName(kind)}, result)
    for _, entry in ipairs(result) do
        local asset = type(entry) == "userdata" and entry.get and entry:get() or entry
        if live(asset) then found[short(asset):gsub("^Default__", ""):gsub("_C$", "")] = asset; count = count + 1 end
    end
    return found, count
end
local function madeByRecipes()
    local made = {}
    for _, recipe in pairs((assets("CraftingRecipe"))) do
        local output = recipe.Enabled and live(recipe.OutPutItem)
        if output then made[short(output):gsub("_C$", "")] = true end
    end
    return made
end

local function describe(class)
    local building = assert(live(class:GetCDO()), "no defaults")
    local fields, chain = fieldsOf(class)
    local list = {}
    for _, part in ipairs(parts.list(building)) do list[#list+1] = parts.kind(part) end
    local mesh = text(kismet():Conv_SoftObjectReferenceToString(building.StructureData.MainMesh)):match("[^/.]*$")
    return ("%s '%s' enabled %s | %s | actor %s | mesh %s | validator %s | material %s | parts %s | overrides %s"):format(short(class),
        building.DisplayName:ToString(), tostring(building.bIsEnabled), chain, fields.BaseType and short(building.BaseType) or "no field",
        mesh, short(building.PlacementValidator), short(building.StructureMaterial), table.concat(list, " "),
        fields.ArtMeshOverrides and tostring(#building.ArtMeshOverrides) or "no field")
end
local function census()
    local made = madeByRecipes()
    for _, kind in ipairs({"ConstructionTile", "PlaceableProp"}) do
        guarded("listing " .. kind, function()
            local found, count = assets(kind)
            local free = {}
            for name, asset in pairs(found) do
                if not made[name] then
                    -- The list can hold classes or their defaults.
                    local ok, defaults = pcall(function() return assert(live(asset:GetCDO())) end)
                    defaults = ok and defaults or asset
                    local readable, title = pcall(function() return defaults.DisplayName:ToString() end)
                    local actor, base = pcall(function() return short(defaults.BaseType) end)
                    free[#free+1] = ("%s '%s' %s%s"):format(name, readable and title or "?", actor and base or "?",
                        read(defaults, "bIsEnabled") == false and " off" or "")
                end
            end
            table.sort(free)
            out("%s: %d loaded, %d that no active recipe makes: %s", kind, count, #free, table.concat(free, ", "))
        end)
    end
    for _, path in ipairs(CENSUS) do
        guarded("reading " .. path, function()
            save("  loading " .. path)
            out("  %s", describe(assert(live(api.assets.blueprintClass(path)), "not loaded")))
        end)
    end
    -- Could a mod make models without Unreal Engine?
    for _, path in ipairs({"/Script/GeometryScriptingCore.Default__GeometryScriptLibrary_StaticMeshFunctions",
        "/Script/GeometryScriptingCore.Default__GeometryScriptLibrary_MeshPrimitiveFunctions", "/Script/GeometryFramework.DynamicMeshComponent",
        "/Script/ProceduralMeshComponent.ProceduralMeshComponent", "/Script/Engine.StaticMesh:BuildFromStaticMeshDescriptions",
        "/Script/Engine.StaticMesh:CreateStaticMeshDescription", "/Script/AssetRegistry.Default__AssetRegistryHelpers"}) do
        out("  has %s: %s", path:match("[^/]*$"), tostring(live(StaticFindObject(path)) ~= nil))
    end
end

local function rewrite(class, source, name)
    local target, donor = assert(live(class:GetCDO())), assert(live(source:GetCDO()))
    local have, wanted = fieldsOf(class), fieldsOf(source)
    save("  copying parts for " .. name)
    parts.copy(target, donor)
    for _, field in ipairs(FIELDS) do
        if wanted[field] then
            assert(have[field], short(class) .. " has no " .. field)
            save("  setting " .. field)
            target[field] = donor[field]
        end
    end
    parts.text(target, {name=name, description="Made by a mod.", flavor="A test."})
    target.bIsEnabled = true
    manager():AddLoadedAsset(class, "ShapeProbe")
    out("%s: %s", name, describe(class))
end

local function placed(slots, name)
    for _, slot in ipairs(slots.names) do
        local class = live(StaticFindObject(slots.paths[slot] .. "_C"))
        if class and class:GetCDO().DisplayName:ToString() == name then return class end
    end
end

-- Puts a copy of a wall in an unused tile, with a recipe of its own.
local built = {}
local function buildWall(wall, change)
    if built[wall.name] then return end
    local made, recipes = madeByRecipes(), assets("CraftingRecipe")
    local slot, unused = nil, {}
    for _, name in ipairs(wall.slots) do if not slot and not made[name] then slot = name end end
    assert(slot, "every candidate is in use")
    out("%s takes over %s", wall.name, slot)
    local class = assert(live(api.assets.blueprintClass(TILES .. "ConstructionTiles/" .. slot .. "." .. slot)), "the unused tile is not loaded")
    rewrite(class, assert(live(api.assets.blueprintClass(wall.copy)), "no wall"), wall.name)
    if change then change(class:GetCDO()) end
    for name, recipe in pairs(recipes) do
        if name:find("^DEPRECATED_Recipe_") and not recipe.Enabled then unused[#unused+1] = name end
    end
    table.sort(unused)
    local recipe = recipes[assert(unused[#unused], "no unused recipe is left")]
    for _, field in ipairs({"SourceTags", "DiscoveryCondition", "CraftingCue", "HasCraftTime", "CraftingTime", "SpecialItems",
        "OtionalAdditionalOutputItems"}) do recipe[field] = recipes.Recipe_T_Fireplace[field] end
    recipe.InputItems = recipes.Recipe_ImprovisedBandage.InputItems
    recipe.OutPutItem, recipe.OutputAmount = class, 1
    manager():AddLoadedAsset(recipe, "ShapeProbe")
    recipe.Enabled = true
    out("%s recipe is ready in %s", wall.name, unused[#unused])
    built[wall.name] = true
end

local shapes = {}
local function resolve(reference) return live(kismet():LoadAsset_Blocking(reference)) end
local function addShape(hat, part)
    if live(shapes[hat.id]) then return shapes[hat.id] end
    local tag, name = part.CustomizationSlot.TagName:ToString(), "ModShape_Hat_" .. hat.id
    local original = assert(resolve(part.CustomizationMesh), "the copied hat has no shape")
    out("  copied shape %s: mesh %s socket %s own animation %s materials %d", short(original), short(original.SkeletalMesh),
        original.AttachSocketName:ToString(), tostring(original.UseCustomAnimationBlueprint), #original.OverrideMaterials)
    local map, source, existing
    local collection = find(COLLECTION)
    collection.CustomizationMeshAssets:ForEach(function(key, value)
        if key:get().TagName:ToString() == tag then map = value:get().Map end
    end)
    assert(map, "no shape list for " .. tag)
    map:ForEach(function(key, value)
        local id, entry = key:get():ToString(), value:get()
        if id == name then existing = resolve(entry.EntryAsset) end
        local asset = not id:find("^ModShape_") and resolve(entry.EntryAsset)
        if asset and asset:GetAddress() == original:GetAddress() then source = entry end
    end)
    local shape = existing
    if not shape then
        assert(source, "the copied shape is not in the list")
        save("  loading " .. hat.mesh)
        local mesh = find(hat.mesh)
        save("  creating " .. name)
        shape = assert(live(StaticConstructObject(original:GetClass(), original:GetOuter(), FName(name), 0, 0, false, false, original)), "no copy")
        manager():AddLoadedAsset(mesh, "ShapeProbe")
        manager():AddLoadedAsset(shape, "ShapeProbe")
        shape.SkeletalMesh = mesh
        assert(short(shape.SkeletalMesh) == short(mesh), "the model was not saved")
        if #shape.OverrideMaterials > 0 then
            save("  clearing materials")
            guarded("clearing materials", function() shape.OverrideMaterials:Empty() end)
        end
        if hat.body then
            -- This model was made in place on the whole body, like hair.
            shape.AttachSocketName = FName("None")
            shape.UseCustomAnimationBlueprint = false
        end
        save("  adding " .. name)
        map:Add(FName(name), source)
        local entry = map:Find(FName(name)):get()
        entry.EntryId = FName(name)
        entry.EntryAsset = kismet():Conv_ObjectToSoftObjectReference(shape)
    end
    shapes[hat.id] = shape
    out("  %s: mesh %s, socket %s, own animation %s, list has %d", name, short(shape.SkeletalMesh),
        shape.AttachSocketName:ToString(), tostring(shape.UseCustomAnimationBlueprint), #map)
    return shape
end
local function giveShape(hat)
    local class = assert(placed(itemSlots, hat.name), "the runtime has not added it")
    for _, part in ipairs(parts.list(class:GetCDO())) do
        if parts.kind(part) == "InventoryFragment_Customization" then
            local shape = addShape(hat, part)
            part.CustomizationMesh = kismet():Conv_ObjectToSoftObjectReference(shape)
            out("%s is %s with shape %s", hat.name, short(class), short(resolve(part.CustomizationMesh)))
        end
    end
end

-- Models built while the game runs
local function signature(path)
    local fn = live(StaticFindObject(path))
    if not fn then return nil end
    local list = {}
    fn:ForEachProperty(function(property) list[#list+1] = property:GetFName():ToString() end)
    return list
end
local function listFunctions(path)
    local class = live(StaticFindObject(path))
    if not class then out("  no %s", path); return end
    local list = {}
    class:ForEachFunction(function(fn)
        local name = fn:GetFName():ToString()
        list[#list+1] = name .. "(" .. table.concat(signature(path .. ":" .. name) or {}, ",") .. ")"
    end)
    out("  %s: %s", path:match("[^.]*$"), table.concat(list, " "))
end
-- Corners are {x, y, z, u, v}. Triangles are lists of three corner numbers.
local function buildModel(name, outer, material, corners, triangles)
    local class, defaults = find("/Script/Engine.StaticMesh"), find("/Script/Engine.Default__StaticMesh")
    save("  describing " .. name)
    local description = assert(live(defaults:CreateStaticMeshDescription(outer)), "no description")
    save("  adding a group")
    local group = description:CreatePolygonGroup()
    save("  naming the group")
    description:SetPolygonGroupMaterialSlotName(group, FName("Main"))
    save("  adding triangles")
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
    save("  creating the mesh")
    local mesh = assert(live(StaticConstructObject(class, outer, FName(name))), "no mesh")
    manager():AddLoadedAsset(mesh, "ShapeProbe")
    save("  adding the material " .. short(material))
    mesh:AddMaterial(material)
    save("  building")
    local count = #assert(signature("/Script/Engine.StaticMesh:BuildFromStaticMeshDescriptions"), "cannot build")
    if count >= 3 then mesh:BuildFromStaticMeshDescriptions({description}, true, true)
    elseif count == 2 then mesh:BuildFromStaticMeshDescriptions({description}, true)
    else mesh:BuildFromStaticMeshDescriptions({description}) end
    save("  measuring")
    local box = mesh:GetBoundingBox()
    out("  built %s: %d triangles, from %.0f %.0f %.0f to %.0f %.0f %.0f", name, mesh:GetNumTriangles(0),
        box.Min.X, box.Min.Y, box.Min.Z, box.Max.X, box.Max.Y, box.Max.Z)
    return mesh
end
local function buildSail(building)
    local data = building.StructureData
    local wall = assert(resolve(data.MainMesh), "the wall has no model")
    local box = wall:GetBoundingBox()
    local low, high = box.Min, box.Max
    out("  the wall model goes from %.0f %.0f %.0f to %.0f %.0f %.0f and has %d more parts", low.X, low.Y, low.Z,
        high.X, high.Y, high.Z, #data.ArtMeshes)
    -- A thin triangle across the wide side, visible from both sides
    local wide = high.X - low.X > high.Y - low.Y
    local middle = wide and (low.Y + high.Y) / 2 or (low.X + high.X) / 2
    local corners = {}
    for _, offset in ipairs({-2, 2}) do
        for _, at in ipairs({{0, low.Z, 0, 1}, {1, low.Z, 1, 1}, {0, high.Z, 0, 0}}) do
            local x = wide and low.X + (high.X - low.X) * at[1] or middle + offset
            local y = wide and middle + offset or low.Y + (high.Y - low.Y) * at[1]
            corners[#corners+1] = {x, y, at[2], at[3], at[4]}
        end
    end
    local mesh = buildModel("ShapeProbe_Sail", wall:GetOuter(), wall:GetMaterial(0), corners, {{1, 2, 3}, {3, 2, 1}, {4, 5, 6}, {6, 5, 4}})
    data.MainMesh = kismet():Conv_ObjectToSoftObjectReference(mesh)
    out("  the sail's model is now %s", short(resolve(building.StructureData.MainMesh)))
end
local cone
local function buildCone()
    if live(cone) then return end
    local wall = assert(resolve(assert(live(api.assets.blueprintClass(WALL.copy))):GetCDO().StructureData.MainMesh), "no material to borrow")
    local hat = find("/Game/Characters/Equipment/Clothing/ClothingSet/CS_LeafSet/SK_CS_HatWoven_01.SK_CS_HatWoven_01")
    local radius = 15
    guarded("measuring a hat", function()
        local size = hat:GetBounds().BoxExtent
        out("  a woven hat measures %.0f %.0f %.0f from its middle", size.X, size.Y, size.Z)
        radius = math.max(4, math.min(60, math.min(size.X, size.Y, size.Z)))
    end)
    local corners, triangles = {{0, 0, radius * 3, 0.5, 0}}, {}
    for i = 0, 11 do
        local angle = i / 12 * 2 * math.pi
        corners[#corners+1] = {radius * math.cos(angle), radius * math.sin(angle), 0, i / 12, 1}
    end
    for i = 0, 11 do
        local a, b = i + 2, (i + 1) % 12 + 2
        triangles[#triangles+1] = {1, a, b}
        triangles[#triangles+1] = {b, a, 1}
    end
    cone = buildModel("ShapeProbe_Cone", wall:GetOuter(), wall:GetMaterial(0), corners, triangles)
end
local function wearCone()
    assert(live(cone), "the cone was not built")
    for _, component in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do
        local body = live(component) and component:GetFullName():find("SprygGnomePlayer", 1, true) and live(component.MainCustomizationMesh)
        if body then
            local actor = body:GetOwner()
            save("  adding a component")
            local part = assert(live(actor:AddComponentByClass(find("/Script/Engine.StaticMeshComponent"), false,
                {Rotation={X=0, Y=0, Z=0, W=1}, Translation={X=0, Y=0, Z=0}, Scale3D={X=1, Y=1, Z=1}}, false)), "no component")
            save("  setting it up")
            part:SetMobility(2)
            part:SetCollisionEnabled(0)
            part:SetStaticMesh(cone)
            save("  hanging it on headSocket")
            local hung = part:K2_AttachToComponent(body, FName("headSocket"), 2, 2, 2, false)
            out("The cone hangs on %s: %s", short(actor), tostring(hung))
        end
    end
end

local function apply()
    for _, building in ipairs(BUILDINGS) do
        guarded(building.name, function()
            local class = assert(placed(buildingSlots, building.name), "the runtime has not added it")
            rewrite(class, assert(live(api.assets.blueprintClass(building.copy)), "nothing to copy"), building.name)
        end)
    end
    guarded("Camp Wall", buildWall, WALL)
    for _, hat in ipairs(HATS) do guarded(hat.name, giveShape, hat) end
    -- Last, because these are the most likely to go wrong
    for _, path in ipairs({"/Script/Engine.StaticMesh", "/Script/StaticMeshDescription.StaticMeshDescription", "/Script/Engine.StaticMeshDescription",
        "/Script/MeshDescription.MeshDescriptionBase", "/Script/GeometryScriptingCore.GeometryScriptLibrary_StaticMeshFunctions"}) do
        guarded("listing " .. path, listFunctions, path)
    end
    -- If the game crashes here, this file stays behind and the next start skips the models.
    local marker = folder .. "/building-models.txt"
    local before = io.open(marker, "r")
    if before then before:close(); out("Skipped the models, because the game stopped while building them"); return end
    local file = assert(io.open(marker, "w"))
    file:write("Delete this file to try again.\n"); file:close()
    guarded("cone", buildCone)
    guarded("Camp Sail", buildWall, SAIL, buildSail)
    os.remove(marker)
end

local function report(reason)
    out("%s:", reason)
    for _, component in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do
        if live(component) and component:GetFullName():find("SprygGnomePlayer", 1, true) then
            guarded("gnome", function()
                local worn = {}
                component.FinalCustomizationDescriptor.CustomizationSlots:ForEach(function(_, value)
                    local slot = value:get()
                    worn[#worn+1] = ("%s=%s/%s"):format(slot.SlotTag.TagName:ToString():match("[^.]*$"), slot.SlotMesh:ToString(), slot.SlotParameters:ToString())
                end)
                out("  %s | %s", component:GetFullName():match("[^.:]*%.[^.]*$") or "?", table.concat(worn, " "))
                component.GeneratedCustomizationMeshes:ForEach(function(_, value)
                    local mesh = live(value:get())
                    if mesh then
                        local at = mesh:K2_GetComponentLocation()
                        out("    %s mesh %s on %s at %.0f %.0f %.0f", short(mesh), short(mesh:GetSkeletalMeshAsset()),
                            mesh:GetAttachSocketName():ToString(), at.X, at.Y, at.Z)
                    end
                end)
            end)
        end
    end
    local counts = {}
    for _, prop in ipairs(FindAllOf("PlaceableStructure") or {}) do
        local definition = live(prop) and live(prop.PlaceableDefinition)
        local name = definition and definition.DisplayName:ToString()
        if name and name:find("^Camp ") then counts[name] = (counts[name] or 0) + 1 end
    end
    for name, count in pairs(counts) do out("  %d %s nearby", count, name) end
end

local scope = api.scope()
for _, building in ipairs(BUILDINGS) do
    scope:defer(api.buildings.add({mod="CampFurniture", id=building.id, name=building.name, like="Tile_Table_1x1_01"}))
    scope:defer(api.recipes.add({mod="CampFurniture", id=building.id, output="CampFurniture/" .. building.id,
        inputs={Item_KirskalLeaf=2}, like="Recipe_T_Fireplace"}))
end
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
            for _, building in ipairs(BUILDINGS) do if not placed(buildingSlots, building.name) then return false end end
            for _, hat in ipairs(HATS) do if not placed(itemSlots, hat.name) then return false end end
            return true
        end)
        if ok and ready then
            -- The runtime finishes its recipes first.
            ExecuteInGameThreadWithDelay(5000, function() guarded("census", census); guarded("changes", apply) end)
        elseif tries < 120 then wait()
        else out("Gave up waiting for the runtime"); guarded("census", census); guarded("changes", apply) end
    end)
end
RegisterKeyBind(Key.F8, function() ExecuteInGameThread(function() guarded("wearing the cone", wearCone) end) end)
RegisterKeyBind(Key.F7, function() ExecuteInGameThread(function() guarded("report", report, "F7") end) end)
scope:defer(api.onPlayerReady(function()
    ExecuteInGameThreadWithDelay(5000, function()
        guarded("report", report, "In the world")
    end)
end))
ModRef.OnUnload = function() scope:close() end
out("--- %s started", os.date("%Y-%m-%d"))
wait()
