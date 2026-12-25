"""Makes the blank items, foods, buildings and recipes for mods to fill. No window is needed.

Copy this folder to a short path outside the repository first, then run there (ENGINE is Unreal Engine 5.7.4,
and all paths are full ones):

    ENGINE/Engine/Build/BatchFiles/Build.bat ModSlotsEditor Win64 Development -Project=ModSlots.uproject
    UnrealEditor-Cmd ModSlots.uproject -run=pythonscript -script=make_slots.py -unattended -nullrhi
    UnrealEditor-Cmd ModSlots.uproject -run=Cook -TargetPlatform=Windows -unversioned -CookDir=Content/Data -unattended -nullrhi
    python pack_slots.py ENGINE ModSlots.uproject OUTPUT
    python check_slots.py ENGINE GAME EMPTY_FOLDER OUTPUT

Saves refer to these names, and the runtime picks one by the length of each list (new_places.lua), so never
rename, remove or add one. More would need lists of their own. The first few of each kind are for tools/SlotProbe.
"""
import unreal

ITEM, BUILDING, RECIPE = "/Game/Data/Item/TrollheimApi", "/Game/Data/Construction/TrollheimApi", "/Game/Data/Crafting/TrollheimApi"
KINDS = [("Item_Mod", 400, ITEM, "/Script/VallhundGame.OL_InventoryItemDefinition"),
         ("Item_ModFood", 100, ITEM, "/Script/Angelscript.ConsumableItemDefinition"),
         ("Tile_ModProp", 200, BUILDING, "/Script/Angelscript.PlaceablePropDefinition"),
         ("Tile_ModTile", 100, BUILDING, "/Script/Angelscript.TileDefinition"),
         ("Recipe_Mod", 300, RECIPE, "/Script/Angelscript.CraftingRecipe")]
library, tools = unreal.EditorAssetLibrary, unreal.AssetToolsHelpers.get_asset_tools()
made = 0
for name, count, folder, path in KINDS:
    kind = unreal.load_class(None, path)
    for number in range(1, count + 1):
        short = f"{name}{number:03d}"
        if name == "Recipe_Mod":
            factory = unreal.DataAssetFactory()
            factory.set_editor_property("data_asset_class", kind)
            asset = tools.create_asset(short, folder, kind, factory)
            asset.set_editor_property("enabled", False)
        else:
            factory = unreal.BlueprintFactory()
            factory.set_editor_property("parent_class", kind)
            asset = tools.create_asset(short, folder, unreal.Blueprint, factory)
            defaults = unreal.get_default_object(asset.generated_class())
            # Both switches are off, as in the game's own unused items.
            defaults.set_editor_property("field0", False)
            defaults.set_editor_property("field1", False)
        if not library.save_loaded_asset(asset, False):
            raise RuntimeError("could not save " + short)
        made += 1
unreal.log_warning(f"RESULT {made} blanks")
