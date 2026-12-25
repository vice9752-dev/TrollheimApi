-- Records what dropped items look like in drop-probe.txt: at the start how each piece of clothing and each
-- custom item describes its dropped look, and on F8 every dropped item in the world. It changes nothing.
local parts = require("TrollheimAPI.asset_parts")
local live = require("TrollheimAPI.core").live
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")
local file = assert(io.open(folder .. "/drop-probe.txt", "w"))
local function log(...)
    file:write(os.date("%H:%M:%S "), string.format(...), "\n")
    file:flush()
end
local function try(what, fn)
    local ok, why = pcall(fn)
    if not ok then log("%s failed: %s", what, tostring(why)) end
end
local function kismet() return live(StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")) end
local function resolve(reference) return live(kismet():LoadAsset_Blocking(reference)) end

local function describeMesh(mesh)
    if not mesh then return "none" end
    local text = parts.kind(mesh) .. " " .. parts.short(mesh)
    pcall(function()
        local box, shapes = mesh:GetBoundingBox(), mesh.BodySetup.AggGeom
        text = text .. (" z %.1f to %.1f, collision: %d boxes, %d convex, %d spheres, %d capsules"):format(box.Min.Z, box.Max.Z,
            #shapes.BoxElems, #shapes.ConvexElems, #shapes.SphereElems, #shapes.SphylElems)
    end)
    return text
end

local function describeLook(name, look)
    local visual = live(look.Visual)
    log("  %s: %s", name, visual and visual:GetFullName() or "none")
    if parts.kind(visual) ~= "ItemVisualRepresentation_Mesh_StaticMesh" then return end
    log("    mesh %s | material %s", describeMesh(resolve(visual.Mesh)), parts.short(resolve(visual.OverrideMaterial)))
end

local function items()
    local library = live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary"))
    if not library or not kismet() then return false end
    local recipes, seen, ours = {}, {}, false
    library:GetPrimaryAssetObjectList({Name=FName("CraftingRecipe")}, recipes)
    for _, entry in ipairs(recipes) do
        local recipe = type(entry) == "userdata" and entry.get and entry:get() or entry
        local class = live(recipe) and recipe.Enabled and live(recipe.OutPutItem)
        local name = class and parts.short(class)
        if name and not seen[name] and not name:find("^Tile_") then
            seen[name] = true
            local item = class:GetCDO()
            local title = item.DisplayName:ToString()
            if name:find("Clothing") or title:find("^Camp ") then
                ours = ours or title == "Camp Toadstool Hat"
                log("%s '%s'", name, title)
                for _, part in ipairs(parts.list(item)) do
                    if parts.kind(part) == "InventoryFragment_VisualRepresentation" then
                        try("look", function()
                            describeLook("default", part.Default)
                            part.Overrides:ForEach(function(_, value)
                                describeLook("override " .. value:get().Context.TagName:ToString(), value:get().Visual)
                            end)
                        end)
                    elseif parts.kind(part) == "OL_InventoryFragment_WorldSettings" then
                        try("world settings", function()
                            log("  world settings: mesh %s | material %s", describeMesh(resolve(part.Mesh)), parts.short(resolve(part.OverrideMaterial)))
                        end)
                    end
                end
            end
        end
    end
    return ours
end

local function world()
    log("F8: dropped items")
    for _, component in ipairs(FindAllOf("StaticMeshComponent") or {}) do
        try("component", function()
            local mesh = live(component) and live(component.StaticMesh)
            local owner = mesh and live(component:GetOwner())
            local name = mesh and parts.short(mesh)
            if owner and (name == "SM_Clothes_Dropped" or name:find("toadstool%-hat") or name:find("dropped%-model")) then
                local spot = component:K2_GetComponentLocation()
                log("  %s on %s at %.0f %.0f %.0f, visible %s, physics %s, collision %s, material %s", name, owner:GetFullName(),
                    spot.X, spot.Y, spot.Z, tostring(component:IsVisible()), tostring(component:IsSimulatingPhysics(FName("None"))),
                    tostring(component:GetCollisionEnabled()), parts.short(component:GetMaterial(0)))
            end
        end)
    end
    log("F8 done")
end

RegisterKeyBind(Key.F8, function() ExecuteInGameThread(function() try("F8", world) end) end)
local tries = 0
local function wait()
    ExecuteInGameThreadWithDelay(5000, function()
        tries = tries + 1
        local done = false
        try("items", function() done = items() end)
        if done then log("items done") elseif tries < 12 then log("the hat is not ready yet"); wait() end
    end)
end
wait()
