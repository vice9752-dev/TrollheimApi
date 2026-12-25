-- Gives clothes a model of their own that bends with the gnome. Such a model has bones, so it has to be
-- cooked with the Unreal Editor and added to the game's Paks folder. See docs/custom-clothes.md.
local live = require("TrollheimAPI.core").live
local definition = require("TrollheimAPI.gnome_colors").definition
local copyShape = require("TrollheimAPI.gnome_shapes")
local parts = require("TrollheimAPI.asset_parts")
local garments = {}

local function load(manager, path)
    -- LoadAsset only finds what is on the game's own list of assets, and added files are not on it.
    local mesh = live(definition("/Script/AssetRegistry.Default__AssetRegistryHelpers"):GetAsset({
        PackageName=FName(path), AssetName=FName(path:match("[^/]*$"))}))
    assert(mesh, "the game has no " .. path .. ". Its .pak, .ucas and .utoc belong in Content/Paks/~mods")
    assert(parts.kind(mesh) == "SkeletalMesh", path .. " is not a model with bones")
    manager:AddLoadedAsset(mesh, "TrollheimAPI")
    return mesh
end

-- Returns a reference to the garment's shape for its item. Gnomes wear it like one of the game's own.
function garments.place(manager, item, tag, original)
    local mesh = load(manager, item.garment)
    local name = ("ModGarment_%s_%s_%s"):format(tag:match("[^.]*$"), item.mod, item.id)
    local shape = copyShape(manager, tag, name, assert(original, item.like .. " has no shape"))
    shape.SkeletalMesh = mesh
    assert(live(shape.SkeletalMesh) and shape.SkeletalMesh:GetAddress() == mesh:GetAddress(), "the garment was not saved")
    -- The model brings its own materials and follows the whole body.
    if #shape.OverrideMaterials > 0 then shape.OverrideMaterials = {} end
    shape.AttachSocketName = FName("None")
    shape.UseCustomAnimationBlueprint = false
    return parts.reference(shape)
end

return garments
