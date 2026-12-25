"""Imports a garment into an Unreal project, without a window. Run it with UnrealEditor-Cmd -run=pythonscript.

GARMENT_GLB is the model. GARMENT_FOLDER is the content folder, such as /Game/TrollheimMods/CampClothes.
GARMENT_POSE is gnome_pose.json: the script reports how far the imported bones are from it.
"""
import json
import os

import unreal

FOLDER = os.environ["GARMENT_FOLDER"]
POSE = json.load(open(os.environ["GARMENT_POSE"]))
library = unreal.EditorAssetLibrary


def report(text):
    unreal.log_warning("RESULT " + text)  # The editor leaves out plain messages here.


# AssetImportTask would crash here: after the import it wants the editor's windows.
manager = unreal.InterchangeManager.get_interchange_manager_scripted()
options = unreal.ImportAssetParameters()
options.is_automated, options.replace_existing = True, True
manager.import_asset(FOLDER, manager.create_source_data(os.environ["GARMENT_GLB"]), options)

found = {path: unreal.load_asset(path) for path in library.list_assets(FOLDER, True)}
for path, asset in found.items():
    report(f"{path} {asset.get_class().get_name()}")
for mesh in [asset for asset in found.values() if isinstance(asset, unreal.SkeletalMesh)]:
    # The game's material is set at runtime, so nothing here may point at the editor's own materials.
    slots = mesh.get_editor_property("materials")
    for n in range(len(slots)):
        slot = slots[n]
        slot.set_editor_property("material_interface", None)
        slots[n] = slot
    mesh.set_editor_property("materials", slots)
    box = mesh.get_bounds()
    report(f"middle {box.origin} half size {box.box_extent}")
    skeleton = unreal.SkeletonModifier()
    skeleton.set_skeletal_mesh(mesh)
    names, worst = skeleton.get_all_bone_names(), 0
    for name in names:
        bone, wanted = skeleton.get_bone_transform(name, True), POSE.get(str(name))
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
for path, asset in found.items():
    if isinstance(asset, unreal.MaterialInterface):
        library.delete_asset(path)
library.save_directory(FOLDER, False, True)
