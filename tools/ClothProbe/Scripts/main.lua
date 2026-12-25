-- Puts a cooked garment on your gnome without an item, to check the files alone. The game needs its three files
-- in Content/Paks/~mods. F6 puts it on, F6 again takes it off. cloth-probe.txt gets the results, the garment's
-- material and pictures, and the gnome's rest pose, which clothes are built around.
-- Risky steps run one at a time. If the game stops in one, the next start skips it (see skipped.txt).
local core = require("TrollheimAPI.core")
local live = core.live
local GARMENT = "/Game/TrollheimMods/CampClothes/SK_CampSmock.SK_CampSmock"
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

-- Write each line at once so a crash keeps everything before it.
local function write(name, mode, text)
    local file = assert(io.open(folder .. "/" .. name, mode))
    file:write(text)
    file:close()
end
local function log(text, ...)
    write("cloth-probe.txt", "a", os.date("%H:%M:%S ") .. (select("#", ...) > 0 and text:format(...) or text) .. "\n")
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

local function player()
    local pawn = assert(core.api.pawn(core.api.controller()), "no gnome")
    local wearer
    for _, found in ipairs(FindAllOf("OL_CharacterCustomizationComponent") or {}) do
        local owner = live(found) and live(found:GetOwner())
        if owner and owner:GetAddress() == pawn:GetAddress() then wearer = found end
    end
    local body = assert(live(assert(wearer, "the gnome has no looks").MainCustomizationMesh), "the gnome has no body")
    return body
end

-- The rest pose, with rotations. Clothes for the game are built around it.
local function measure(body)
    local copy = assert(live(StaticConstructObject(find("/Script/GeometryFramework.DynamicMesh"), body,
        FName("ClothProbe_" .. os.time()))), "no model to fill")
    call(GEOMETRY .. "StaticMeshFunctions:CopyMeshFromSkeletalMesh", {FromSkeletalMeshAsset=body:GetSkeletalMeshAsset(), ToDynamicMesh=copy,
        AssetOptions={bApplyBuildSettings=true, bRequestTangents=false, bIgnoreRemoveDegenerates=true},
        RequestedLOD={LODType=3, LODIndex=0}, Outcome={}})
    local bones = {}
    call(GEOMETRY .. "MeshBoneWeightFunctions:GetAllBonesInfo", {TargetMesh=copy, BonesInfo=bones})
    log("rest pose, %d bones: name | parent | place in the body | rotation", #bones)
    for _, value in ipairs(bones) do
        local info = type(value) == "userdata" and value.get and value:get() or value
        local p, q = info.WorldTransform.Translation, info.WorldTransform.Rotation
        log("  %s | %d | %.3f %.3f %.3f | %.5f %.5f %.5f %.5f", info.Name:ToString(), info.ParentIndex, p.X, p.Y, p.Z, q.X, q.Y, q.Z, q.W)
    end
end

local shown, model
local function wear(body)
    local part = assert(live(body:GetOwner():AddComponentByClass(find("/Script/Engine.SkeletalMeshComponent"), false,
        {Rotation={X=0, Y=0, Z=0, W=1}, Translation={X=0, Y=0, Z=0}, Scale3D={X=1, Y=1, Z=1}}, false)), "no garment")
    shown = part
    part:SetCollisionEnabled(0)
    part:SetSkeletalMeshAsset(model)
    part:K2_AttachToComponent(body, FName("None"), 2, 2, 2, false)
    part:SetLeaderPoseComponent(body, true, false)
    log("  wearing %s, %d bones", short(part:GetSkeletalMeshAsset()), part:GetNumBones())
    local paint = live(part:GetMaterial(0))
    log("  material %s, made from %s", short(paint), short(paint and paint:GetBaseMaterial()))
    if not paint then return end
    paint.TextureParameterValues:ForEach(function(_, value)
        local entry = value:get()
        log("    %s = %s", entry.ParameterInfo.Name:ToString(), short(entry.ParameterValue))
    end)
end

-- LoadAsset only finds what is on the game's own list of assets, and added files are not on it. These calls
-- go by the exact name.
local WAYS = {
    {"by name", function()
        local package, name = GARMENT:match("^(.*)%.(.*)$")
        return find("/Script/AssetRegistry.Default__AssetRegistryHelpers"):GetAsset({PackageName=FName(package), AssetName=FName(name)})
    end},
    {"by path", function()
        local kismet = find("/Script/Engine.Default__KismetSystemLibrary")
        return kismet:LoadAsset_Blocking(kismet:Conv_SoftObjPathToSoftObjRef(kismet:MakeSoftObjectPath(GARMENT)))
    end},
}
local function load()
    for _, way in ipairs(WAYS) do
        if live(model) then return end
        risky("loading the garment " .. way[1], function()
            local loaded = live(way[2]()) or live(StaticFindObject(GARMENT))
            if not loaded then return log("  loading %s found nothing", way[1]) end
            assert(live(FindFirstOf("VallhundAssetManager"))):AddLoadedAsset(loaded, "ClothProbe")
            model = loaded
            local box = model:GetBounds()
            log("loaded %s: %s, middle %.1f %.1f %.1f, half size %.1f %.1f %.1f", way[1], model:GetFullName(), box.Origin.X, box.Origin.Y,
                box.Origin.Z, box.BoxExtent.X, box.BoxExtent.Y, box.BoxExtent.Z)
        end)
    end
end

local measured
local function press()
    if live(shown) then
        shown:K2_DestroyComponent(shown)
        shown = nil
        return log("F6: taken off")
    end
    log("F6")
    local body = player()
    if not live(model) then load() end
    if live(model) then risky("wearing the garment", wear, body) else log("  the garment was not loaded") end
    if not measured then measured = true; risky("measuring the rest pose", measure, body) end
    log("F6: done")
end

write("cloth-probe.txt", "w", "")
log("started")
RegisterKeyBind(Key.F6, function() ExecuteInGameThread(function() guarded("F6", press) end) end)
-- Load it early, so a crash happens in the main menu and not in a world.
ExecuteInGameThreadWithDelay(8000, function() guarded("loading", load) end)
