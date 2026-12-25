"""Imports a garment into an Unreal project, without a window. Run it with UnrealEditor-Cmd -run=pythonscript.

GARMENT_GLB is the model, such as smock.glb. Its pictures lie next to it: smock_C.png is the color, smock_N.png
the relief (OpenGL style, as Blender bakes it) and smock_ORM.png the shade, roughness and metal.
GARMENT_PATH is the asset to make, such as /Game/TrollheimMods/CampClothes/SK_CampSmock.
GARMENT_POSE is gnome_pose.json. The script reports how far the imported bones are from it.

The garment uses one of the game's own materials, so it gets the game's light. Mods can't include that
material, so this makes an empty one with the same path and the same picture names. The game later uses
its own instead. Pack only TrollheimMods, or the empty one would replace the game's.
"""
import json
import os

import unreal

SOURCE, TARGET = os.environ["GARMENT_GLB"], os.environ["GARMENT_PATH"]
FOLDER, NAME = TARGET.rsplit("/", 1)
POSE = json.load(open(os.environ["GARMENT_POSE"]))
MATERIAL = "/Game/Materials/MasterMats/M_Vallhund_SkeletalMesh"
kinds, samplers = unreal.TextureCompressionSettings, unreal.MaterialSamplerType
PICTURES = {"C": ("AlbedoTexture", True, kinds.TC_DEFAULT, samplers.SAMPLERTYPE_VIRTUAL_COLOR),
            "N": ("NormalTexture", False, kinds.TC_NORMALMAP, samplers.SAMPLERTYPE_VIRTUAL_NORMAL),
            "ORM": ("ORMTExture", False, kinds.TC_MASKS, samplers.SAMPLERTYPE_VIRTUAL_MASKS)}
library, materials = unreal.EditorAssetLibrary, unreal.MaterialEditingLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()


def report(text):
    unreal.log_warning("RESULT " + text)  # The editor leaves out plain messages here.


# AssetImportTask would crash here: after the import it wants the editor's windows.
manager = unreal.InterchangeManager.get_interchange_manager_scripted()


def load(path, folder):
    options = unreal.ImportAssetParameters()
    options.is_automated, options.replace_existing = True, True
    before = set(library.list_assets(folder, True))
    manager.import_asset(folder, manager.create_source_data(path), options)
    return [unreal.load_asset(made) for made in library.list_assets(folder, True) if made not in before]


def move(asset, path):
    if not library.rename_asset(asset.get_path_name(), path):
        raise RuntimeError(f"could not name {path}")


scratch = FOLDER + "/Import"
textures = {}
for kind, (_, color, compression, _) in PICTURES.items():
    texture = next(made for made in load(f"{SOURCE[:-4]}_{kind}.png", f"{scratch}/{kind}") if isinstance(made, unreal.Texture2D))
    texture.set_editor_property("srgb", color)
    texture.set_editor_property("compression_settings", compression)
    texture.set_editor_property("flip_green_channel", kind == "N")
    # The game's clothing materials only take virtual textures. A normal one is ignored.
    texture.set_editor_property("virtual_texture_streaming", True)
    move(texture, f"{FOLDER}/T_{NAME[3:]}_{kind}")
    textures[kind] = texture

base = tools.create_asset(MATERIAL.rsplit("/", 1)[1], MATERIAL.rsplit("/", 1)[0], unreal.Material, unreal.MaterialFactoryNew())
base.set_editor_property("used_with_skeletal_mesh", True)
places = {"C": unreal.MaterialProperty.MP_BASE_COLOR, "N": unreal.MaterialProperty.MP_NORMAL, "ORM": unreal.MaterialProperty.MP_ROUGHNESS}
for row, (kind, (name, _, _, sampler)) in enumerate(PICTURES.items()):
    node = materials.create_material_expression(base, unreal.MaterialExpressionTextureSampleParameter2D, -400, row * 300)
    node.set_editor_property("parameter_name", name)
    node.set_editor_property("texture", textures[kind])
    node.set_editor_property("sampler_type", sampler)
    materials.connect_material_property(node, "G" if kind == "ORM" else "RGB", places[kind])
materials.recompile_material(base)
paint = tools.create_asset(f"MI_{NAME[3:]}", FOLDER, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
materials.set_material_instance_parent(paint, base)
for kind, (name, *_) in PICTURES.items():
    # This call always returns False, so look at the result.
    materials.set_material_instance_texture_parameter_value(paint, name, textures[kind])
    if materials.get_material_instance_texture_parameter_value(paint, name) != textures[kind]:
        raise RuntimeError(f"could not set {name}")
materials.update_material_instance(paint)

made = load(SOURCE, scratch + "/Model")
mesh = next(asset for asset in made if isinstance(asset, unreal.SkeletalMesh))
skeleton = mesh.get_editor_property("skeleton")
slots = mesh.get_editor_property("materials")
for n in range(len(slots)):
    slot = slots[n]
    slot.set_editor_property("material_interface", paint)
    slots[n] = slot
mesh.set_editor_property("materials", slots)
mesh.set_editor_property("physics_asset", None)
move(skeleton, f"{FOLDER}/{NAME}_Skeleton")
move(mesh, TARGET)
library.delete_directory(scratch)
library.save_directory("/Game", False, True)

mesh = unreal.load_asset(TARGET)
box = mesh.get_bounds()
report(f"middle {box.origin.x:.1f} {box.origin.y:.1f} {box.origin.z:.1f}, half size {box.box_extent.x:.1f} {box.box_extent.y:.1f} {box.box_extent.z:.1f}")
bones = unreal.SkeletonModifier()
bones.set_skeletal_mesh(mesh)
names, worst = bones.get_all_bone_names(), 0
for name in names:
    bone, wanted = bones.get_bone_transform(name, True), POSE.get(str(name))
    if not wanted:
        report(f"unknown bone {name}")
        continue
    at, turn = bone.translation, bone.rotation
    away = max(abs(a - b) for a, b in zip((at.x, at.y, at.z), wanted["place"]))
    same = abs(sum(a * b for a, b in zip((turn.x, turn.y, turn.z, turn.w), wanted["turn"])))
    worst = max(worst, away)
    if away > 0.05 or same < 0.9995:
        report(f"{name} is off by {away:.2f} cm, rotation match {same:.4f}, scale {bone.scale3d}")
report(f"{len(names)} bones, worst place {worst:.4f} cm off")
report(f"material {mesh.get_editor_property('materials')[0].material_interface.get_path_name()}")
for path in library.list_assets("/Game", True):
    report(f"{path} {unreal.load_asset(path).get_class().get_name()}")
