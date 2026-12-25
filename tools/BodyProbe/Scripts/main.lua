-- Tests whether clothes can be made of stiff pieces that hang from the gnome's bones, because the game
-- can't load models with bones. F6 measures your gnome and hangs colored shapes on it. F6 again removes them.
-- body-probe.txt gets the results, and body-<model>.txt the points of the body and clothes for making models
-- that fit. Those come from the game's own models, so keep them on your PC.
-- Risky steps run one at a time. If the game stops in one, the next start skips it (see skipped.txt).
local core = require("TrollheimAPI.core")
local live = core.live
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function write(name, mode, text)
    local file = assert(io.open(folder .. "/" .. name, mode))
    file:write(text)
    file:close()
end
local function log(text, ...)
    write("body-probe.txt", "a", os.date("%H:%M:%S ") .. (select("#", ...) > 0 and text:format(...) or text) .. "\n")
end
local function readText(name)
    local file = io.open(folder .. "/" .. name, "r")
    local text = file and file:read("a") or ""
    if file then file:close() end
    return text
end
local function guarded(title, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then log("FAILED %s: %s", title, tostring(result)) end
    return ok, result
end
local interrupted = readText("running.txt")
if interrupted ~= "" then write("skipped.txt", "a", interrupted .. "\n"); write("running.txt", "w", "") end
local function risky(title, fn, ...)
    if ("\n" .. readText("skipped.txt")):find("\n" .. title .. "\n", 1, true) then
        return false, log("Skipped %s, because the game stopped there before", title)
    end
    write("running.txt", "w", title)
    local ok, result = guarded(title, fn, ...)
    write("running.txt", "w", "")
    return ok, result
end

local function short(object) return live(object) and object:GetFName():ToString() or "none" end
-- assert returns its message too, and the game refuses a call with an extra value. The brackets drop it.
local function find(path) return (assert(live(StaticFindObject(path)) or live(LoadAsset(path)) or live(StaticFindObject(path)), "not loaded: " .. path)) end

-- Calls an engine function by parameter name, in the order the game reports.
local function call(path, values)
    local owner, name = path:match("^(.*):(.*)$")
    local names, args = {}, {}
    assert(live(StaticFindObject(path)), "no function " .. path):ForEachProperty(function(property)
        local parameter = property:GetFName():ToString()
        if parameter ~= "ReturnValue" then names[#names+1] = parameter end
    end)
    for i, parameter in ipairs(names) do
        args[i] = values[parameter]
        assert(args[i] ~= nil or parameter == "Debug", name .. " also wants " .. parameter .. " of " .. table.concat(names, ","))
    end
    local object = find((owner:gsub("%.([^.]*)$", ".Default__%1")))
    return object[name](object, table.unpack(args, 1, #names))
end
local GEOMETRY = "/Script/GeometryScriptingCore.GeometryScriptLibrary_"

-- Turns v from the space of the body into the space of a bone with rotation q.
local function intoBone(q, v)
    local x, y, z, w = -q.X, -q.Y, -q.Z, q.W
    local tx, ty, tz = 2 * (y * v.Z - z * v.Y), 2 * (z * v.X - x * v.Z), 2 * (x * v.Y - y * v.X)
    return {X=v.X + w * tx + y * tz - z * ty, Y=v.Y + w * ty + z * tx - x * tz, Z=v.Z + w * tz + x * ty - y * tx}
end
-- Where a bone is now, in the space of the body.
local function bone(body, name)
    local now = body:GetSocketTransform(FName(name), 2)
    local p, q = now.Translation, now.Rotation
    return {X=p.X, Y=p.Y, Z=p.Z}, {X=q.X, Y=q.Y, Z=q.Z, W=q.W}
end

local function measureBones(body)
    local count = body:GetNumBones()
    log("%s has %d bones: name | parent | place in the body | rotation | place from its parent in the rest pose", short(body), count)
    for i = 0, count - 1 do
        local id = body:GetBoneName(i)
        local name = id:ToString()
        local place, turn = bone(body, name)
        local rest = body:GetRefPosePosition(i)
        log("  %s | %s | %.2f %.2f %.2f | %.4f %.4f %.4f %.4f | %.2f %.2f %.2f", name, body:GetParentBone(id):ToString(),
            place.X, place.Y, place.Z, turn.X, turn.Y, turn.Z, turn.W, rest.X, rest.Y, rest.Z)
    end
    for _, name in ipairs({"headSocket", "backpackSocket", "hand_lSocket", "hand_rSocket"}) do
        local place, turn = bone(body, name)
        log("  %s | %s | %.2f %.2f %.2f | %.4f %.4f %.4f %.4f", name, body:GetSocketBoneName(FName(name)):ToString(),
            place.X, place.Y, place.Z, turn.X, turn.Y, turn.Z, turn.W)
    end
end

-- Writes the points of a model in its rest pose.
local function measureModel(component)
    local mesh = assert(live(component:GetSkeletalMeshAsset()), "no model")
    local name = short(mesh)
    local copy = assert(live(StaticConstructObject(find("/Script/GeometryFramework.DynamicMesh"), component,
        FName("BodyProbe_" .. name .. os.time()))), "no model to fill")
    call(GEOMETRY .. "StaticMeshFunctions:CopyMeshFromSkeletalMesh", {FromSkeletalMeshAsset=mesh, ToDynamicMesh=copy,
        AssetOptions={bApplyBuildSettings=true, bRequestTangents=false, bIgnoreRemoveDegenerates=true},
        RequestedLOD={LODType=3, LODIndex=0}, Outcome={}})
    local query = find(GEOMETRY:gsub("%.([^.]*)$", ".Default__%1") .. "MeshQueryFunctions")
    local count = query:GetVertexCount(copy)
    local lines, step = {}, math.max(1, math.ceil(count / 3000))
    for i = 0, count - 1, step do
        local point = query:GetVertexPosition(copy, i, {})
        lines[#lines+1] = ("%.2f %.2f %.2f"):format(point.X, point.Y, point.Z)
    end
    log("  %s: %d points, wrote %d", name, count, #lines)
    if #lines > 0 then write("body-" .. name .. ".txt", "w", table.concat(lines, "\n") .. "\n") end
end

-- name, bone it follows, where it starts and ends, width, length beyond the ends, color. Without an end it hangs down.
local PIECES = {
    {"chest", "spine_04", "spine_02", "neck_01", 26, 0, {0.8, 0.1, 0.1}},
    {"skirt", "Pelvis", "Pelvis", nil, 32, 26, {0.1, 0.3, 0.9}},
    {"left upper arm", "upperarm_l", "upperarm_l", "lowerarm_l", 11, 2, {0.1, 0.7, 0.2}},
    {"left lower arm", "lowerarm_l", "lowerarm_l", "hand_l", 9, 2, {0.9, 0.8, 0.1}},
    {"right upper arm", "upperarm_r", "upperarm_r", "lowerarm_r", 11, 2, {0.1, 0.7, 0.2}},
    {"right lower arm", "lowerarm_r", "lowerarm_r", "hand_r", 9, 2, {0.9, 0.8, 0.1}},
}

local function hang(body, piece)
    local name, follows, from, to, width, extra, color = table.unpack(piece, 1, 7)
    local origin, turn = bone(body, follows)
    local first = bone(body, from)
    local last = to and bone(body, to) or {X=first.X, Y=first.Y, Z=first.Z - 1}
    local way = {X=last.X - first.X, Y=last.Y - first.Y, Z=last.Z - first.Z}
    local distance = math.sqrt(way.X ^ 2 + way.Y ^ 2 + way.Z ^ 2)
    assert(distance > 0.5, "the bones are in one place")
    local length = to and distance + extra or extra
    local along = to and 0.5 or length / 2
    local middle = {X=first.X + way.X * along - origin.X, Y=first.Y + way.Y * along - origin.Y, Z=first.Z + way.Z * along - origin.Z}
    local part = assert(live(body:GetOwner():AddComponentByClass(find("/Script/Engine.StaticMeshComponent"), false,
        {Rotation={X=0, Y=0, Z=0, W=1}, Translation={X=0, Y=0, Z=0}, Scale3D={X=1, Y=1, Z=1}}, false)), "no piece")
    part:SetMobility(2)
    part:SetCollisionEnabled(0)
    part:SetStaticMesh(find("/Engine/BasicShapes/Cylinder.Cylinder"))
    part:K2_AttachToComponent(body, FName(follows), 2, 2, 2, false)
    local maths = find("/Script/Engine.Default__KismetMathLibrary")
    part:K2_SetRelativeLocationAndRotation(intoBone(turn, middle), maths:MakeRotFromZ(intoBone(turn, way)), false, {}, true)
    part:SetRelativeScale3D({X=width / 100, Y=width / 100, Z=length / 100})
    guarded("the color of the " .. name, function()
        local paint = assert(live(part:CreateDynamicMaterialInstance(0, find("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"),
            FName("None"))), "no color")
        paint:SetVectorParameterValue(FName("Color"), {R=color[1], G=color[2], B=color[3], A=1})
    end)
    log("  %s on %s: %.1f cm long, %d cm wide", name, follows, length, width)
    return part
end

local shown = {}
local function press()
    local removed = 0
    for _, part in ipairs(shown) do
        if live(part) then part:K2_DestroyComponent(part); removed = removed + 1 end
    end
    shown = {}
    if removed > 0 then return log("F6: removed %d pieces", removed) end
    log("F6: measuring")
    local pawn = assert(core.api.pawn(core.api.controller()), "no gnome")
    local wearer
    for _, found in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do
        local owner = live(found) and live(found:GetOwner())
        if owner and owner:GetAddress() == pawn:GetAddress() then wearer = found end
    end
    local body = assert(live(assert(wearer, "the gnome has no looks").MainCustomizationMesh), "the gnome has no body")
    for i, piece in ipairs(PIECES) do
        local ok, part = risky("piece " .. i, hang, body, piece)
        if ok then shown[#shown+1] = part end
    end
    guarded("bones", measureBones, body)
    local models = {body}
    guarded("clothes", function()
        wearer.GeneratedCustomizationMeshes:ForEach(function(_, value) models[#models+1] = value:get() end)
    end)
    for _, component in ipairs(models) do
        guarded("a piece of clothing", function()
            local mesh = live(component:GetSkeletalMeshAsset())
            if not mesh then return end
            log("%s shows %s, attached to %s", short(component), mesh:GetFullName(), component:GetAttachSocketName():ToString())
            -- One failure would fail for every model.
            if not models.failed then models.failed = not risky("measuring " .. short(mesh), measureModel, component) end
        end)
    end
    log("F6: done with %d pieces", #shown)
end

write("body-probe.txt", "w", "")
log("started")
RegisterKeyBind(Key.F6, function() ExecuteInGameThread(function() guarded("F6", press) end) end)
