-- Loads a mod's own 3D models with the importer that comes with the game.
local live = require("TrollheimAPI.core").live
local json = require("TrollheimAPI.world_json")
local parts = require("TrollheimAPI.asset_parts")
local maxBytes, maxHeader, maxTriangles = 16 * 1024 * 1024, 128 * 1024, 50000
local loaded, lying, imports = {}, {}, 0
local models = {}

-- Check the file first, so the importer never gets something it can't read.
function models.check(data)
    assert(#data >= 20 and data:sub(1, 4) == "glTF", "the model is not a GLB file")
    local version, length, size, kind = ("<I4I4I4c4"):unpack(data, 5)
    assert(version == 2 and kind == "JSON", "the model is not a glTF 2.0 file")
    assert(length == #data and size <= length - 20, "the model file is incomplete")
    assert(size <= maxHeader, "the model has too many parts")
    local file = json.decode(data:sub(21, 20 + size))
    local extension = file.extensionsRequired and file.extensionsRequired[1]
    assert(not extension, "the model needs " .. tostring(extension) .. ". Export it without compression")
    for _, list in ipairs({file.buffers or {}, file.images or {}}) do
        for _, entry in ipairs(list) do assert(not entry.uri, "the model refers to other files. Export it as one GLB file") end
    end
    assert(not file.skins or #file.skins == 0, "the model has bones, which can't be used")
    assert(file.meshes and #file.meshes == 1, "the model needs exactly one mesh. Join its parts")
    local triangles = 0
    for _, part in ipairs(file.meshes[1].primitives) do
        assert(part.mode == nil or part.mode == 4, "the model is not made of triangles")
        local corners = file.accessors[(part.indices or part.attributes.POSITION) + 1].count
        triangles = triangles + corners // 3
    end
    assert(triangles > 0 and triangles <= maxTriangles,
        ("the model has %d triangles, but the limit is %d"):format(triangles, maxTriangles))
end

local function read(path)
    local file = assert(io.open(path, "rb"))
    local size = file:seek("end")
    local data = size <= maxBytes and file:seek("set") and file:read("a")
    file:close()
    models.check(assert(data, "the model file is larger than 16 MB"))
    return data
end

-- Returns the file with the model moved up or down, so that its lowest point is 1 cm under its origin.
-- The model's ends (min and max) are not corrected, because the importer measures it itself.
function models.lower(data)
    local size = ("<I4"):unpack(data, 13)
    local file, binary = json.decode(data:sub(21, 20 + size)), 20 + size + 8
    assert(data:sub(binary - 3, binary) == "BIN\0", "the model has no data")
    for _, node in ipairs(file.nodes or {}) do
        assert(not (node.rotation or node.scale or node.matrix or node.translation), "the model's location, rotation or scale is not applied")
    end
    local heights, seen, low = {}, {}, math.huge
    for _, part in ipairs(file.meshes[1].primitives) do
        local index = part.attributes.POSITION
        local points = file.accessors[index + 1]
        if not seen[index] then
            seen[index] = true
            assert(points.componentType == 5126 and points.bufferView and not points.sparse, "the model's points can't be read")
            local view = file.bufferViews[points.bufferView + 1]
            local first = binary + (view.byteOffset or 0) + (points.byteOffset or 0) + 5
            for i = 0, points.count - 1 do
                local at = first + i * (view.byteStride or 12)
                local height = ("<f"):unpack(data, at)
                heights[#heights+1], low = {at, height}, math.min(low, height)
            end
        end
    end
    table.sort(heights, function(a, b) return a[1] < b[1] end)
    local pieces, done = {}, 1
    for _, entry in ipairs(heights) do
        pieces[#pieces+1] = data:sub(done, entry[1] - 1)
        pieces[#pieces+1] = ("<f"):pack(entry[2] - low - 0.01)
        done = entry[1] + 4
    end
    pieces[#pieces+1] = data:sub(done)
    return table.concat(pieces)
end

local function import(manager, path)
    local owner = assert(live(StaticFindObject("/Script/InterchangeEngine.Default__InterchangeManager")), "the game cannot load models")
    local source = assert(live(owner:CreateSourceData(path)), "the game could not open the model")
    manager:AddLoadedAsset(source, "TrollheimAPI")
    local importer = assert(live(owner:GetInterchangeManagerScripted()), "the game cannot load models")
    imports = imports + 1
    local folder = ("/Game/TrollheimAPI/Model_%d_%d"):format(os.time(), imports)
    importer:ImportAsset(folder, source, {bIsAutomated=true, bReplaceExisting=true}, {})
    for _, mesh in ipairs(FindAllOf("StaticMesh") or {}) do
        if mesh:GetFullName():find(folder .. "/", 1, true) and mesh:GetNumTriangles(0) > 0 then return mesh end
    end
    error("the game could not read the model", 0)
end

-- Returns {mesh, reference} for item.model, or nil and the reason to keep the copied look.
function models.load(manager, mods, item)
    if not item.model then return nil end
    local ok, result = pcall(function()
        local path = assert(mods, "cannot locate the mods folder") .. item.mod .. "/" .. item.model
        if not live(loaded[path]) then
            read(path)
            local mesh = import(manager, path)
            -- Buildings only refer to models by path. Keep the game from unloading it.
            manager:AddLoadedAsset(mesh, "TrollheimAPI")
            loaded[path] = mesh
        end
        return {mesh=loaded[path], reference=parts.reference(loaded[path])}
    end)
    if ok then return result end
    return nil, result
end

-- Returns a reference to a copy of a loaded hat that lies on the ground, or nil and the reason. The origin
-- of a hat is inside the head, so a dropped one would float.
function models.lying(manager, mods, item)
    local ok, result = pcall(function()
        local path = mods .. item.mod .. "/" .. item.model
        if not live(lying[path]) then
            local copy = mods .. "TrollheimRuntime/dropped-model.glb"
            local data = models.lower(read(path))
            local file = assert(io.open(copy, "wb"))
            file:write(data)
            file:close()
            local done, mesh = pcall(import, manager, copy)
            os.remove(copy)
            if not done then error(mesh, 0) end
            manager:AddLoadedAsset(mesh, "TrollheimAPI")
            lying[path] = mesh
        end
        return parts.reference(lying[path])
    end)
    if ok then return result end
    return nil, result
end

return models
