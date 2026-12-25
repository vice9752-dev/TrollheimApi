-- Writes the size of every building that players can make to model-sizes.txt, once per start. Use the
-- numbers to give your own model the size of the building it copies. All sizes are in cm.
local parts = require("TrollheimAPI.asset_parts")
local live = require("TrollheimAPI.core").live
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

local function sizeOf(mesh)
    local box = mesh:GetBoundingBox()
    local low, high = box.Min, box.Max
    local setup = live(mesh.BodySetup)
    local shapes = setup and setup.AggGeom
    local solid = shapes and #shapes.BoxElems + #shapes.ConvexElems + #shapes.SphereElems + #shapes.SphylElems or 0
    return ("%.1f x %.1f x %.1f, from %.1f %.1f %.1f, %d triangles, %d solid shapes"):format(high.X - low.X, high.Y - low.Y, high.Z - low.Z,
        low.X, low.Y, low.Z, mesh:GetNumTriangles(0), solid)
end

local function write()
    local library = live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary"))
    local kismet = live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"))
    if not library or not kismet then return false end
    local recipes, lines, seen = {}, {}, {}
    library:GetPrimaryAssetObjectList({Name=FName("CraftingRecipe")}, recipes)
    for _, entry in ipairs(recipes) do
        local recipe = type(entry) == "userdata" and entry.get and entry:get() or entry
        local class = live(recipe) and recipe.Enabled and live(recipe.OutPutItem)
        local name = parts.short(class or nil):gsub("_C$", "")
        if class and name:find("^Tile_") and not seen[name] then
            seen[name] = true
            local ok, line = pcall(function()
                local building = class:GetCDO()
                local mesh = live(kismet:LoadAsset_Blocking(building.StructureData.MainMesh))
                return ("%s: %s, %d extra pieces, %s"):format(building.DisplayName:ToString(), mesh and sizeOf(mesh) or "no main model",
                    #building.StructureData.ArtMeshes, parts.short(building.BaseType))
            end)
            lines[#lines+1] = name .. " | " .. tostring(line)
        end
    end
    if #lines == 0 then return false end
    table.sort(lines)
    local file = assert(io.open(folder .. "/model-sizes.txt", "w"))
    file:write("Asset | name: length x width x height, lowest corner\n", table.concat(lines, "\n"), "\n")
    file:close()
    print(("[ModelSizes] Wrote %d sizes\n"):format(#lines))
    return true
end

local tries = 0
local function wait()
    ExecuteInGameThreadWithDelay(5000, function()
        tries = tries + 1
        local ok, done = pcall(write)
        if not ok then print("[ModelSizes] " .. tostring(done) .. "\n") end
        if not (ok and done) and tries < 12 then wait() end
    end)
end
wait()
