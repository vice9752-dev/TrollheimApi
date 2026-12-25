# Make clothes that bend

A shirt or a robe has to bend with the gnome, so its model needs bones. The game can't load such a model from a GLB. It has to be prepared ("cooked") with the Unreal Editor, and the result goes into the game's `Paks` folder. For a hat, [a GLB](custom-models.md) is much easier.

```lua
scope:defer(api.items.add({
    mod = "CampClothes",
    id = "CampSmock",
    name = "Camp Smock",
    like = "Item_ClothingTop03",
    icon = "icons/smock.png",
    garment = "/Game/TrollheimMods/CampClothes/SK_CampSmock"
}))
```

`garment` is the path of the cooked model. It has to start with `/Game/TrollheimMods/`. Put your mod's name next, so two mods never use the same path. The slot, warmth and other effects come from the garment in `like`. A dropped one looks like the game's bundle of clothes. `color` doesn't change a garment with its own model.

If the model can't be loaded, the item keeps the copied look and `UE4SS.log` gives the reason.

**Tested so far:** a plain tunic made this way loaded in the game and bent with a gnome that walked, crouched and raised its arms. The Camp Smock, added with `garment`, was worn in the game with its own shape and pictures. Hair lies on top of it, it has an inside, and it was still in the backpack after a full restart. Skin came through its chest and back when the gnome stood idle, and later behind the armpits while running. A thin inner layer fixed that. The legs came through the skirt while running, until it lifted with the thighs. Both fixes were confirmed in the game, and so were crouching, sitting and taking it off. A dropped garment looks like the game garment it copies. Multiplayer hasn't been tried.

## Install the files

A garment comes as three files with the same name, ending in `.pak`, `.ucas` and `.utoc`. Players copy all three to this folder, and make `~mods` if it isn't there:

```text
TrollheimGnomes/Content/Paks/~mods
```

Your mod folder doesn't load them by itself. The files of the example are in `Developer/examples/CampClothes/paks`. Everyone in a lobby needs them to see the garment.

## What you need

- **Unreal Engine 5.7.4**, from the Epic Games Launcher. The game uses this version, and files from another one may not load.
- An empty project for your clothes. In `Config/DefaultEngine.ini`:

  ```ini
  [/Script/Engine.RendererSettings]
  r.VirtualTextures=True
  ```

  In `Config/DefaultGame.ini`:

  ```ini
  [/Script/UnrealEd.ProjectPackagingSettings]
  bUseIoStore=True
  bUseZenStore=False
  bShareMaterialShaderCode=False
  ```

  The project also needs the Python Editor Script Plugin.

## Make the model

- Build the garment around the gnome's rest pose. [gnome_pose.json](../Developer/design/unreal/gnome_pose.json) has the place (in centimeters) and rotation of the 94 bones that clothes need. `idle_place` and `idle_turn` are the same for a gnome that stands idle. Keep the names and parents, and don't add bones of your own.
- To see the body, copy `tools/BodyProbe` to the game's `Mods` folder and press F6 in a world. It writes the points of the body, head and hair to text files. These come from the game's own model, so don't share them.
- Copy how much each point follows each bone from the skin under it. The gnome has bones for the muscles of the chest, shoulder blades and armpits, such as `clavicle_pec_l`. A garment that follows only the spine and arms lets the skin through as soon as the arms hang down. [read_body.py](../Developer/design/unreal/read_body.py) reads this from your own copy of the game. Don't share that file.
- Add a thin layer of the same cloth about 4 mm above the skin, as `undershirt` in `smock.py` does. A wide garment can't clear the armpits in every movement, and then cloth shows there instead of skin.
- Let a skirt follow the thighs fully, starting just below the hips. A running gnome lifts them until they are almost level.
- Test the garment in the idle pose too, and with the arms swung back as in a run. In the rest pose, the arms are held out and everything seems to fit.
- Leave about 1 cm between the garment and the body. Much more, and braids and beards poke through the chest and back, because they lie close to the body.
- Give the garment an inside. The game only draws the front of a surface, so without one, people see straight through it from below or into the collar.
- Export a GLB with one mesh and at most four bones for each point. Unreal's GLB importer ignores any more without a message.
- Add three pictures next to it: `name_C.png` for the color, `name_N.png` for the relief and `name_ORM.png` with shade, roughness and metal in red, green and blue.

[smock.py](../Developer/design/unreal/smock.py) makes the whole Camp Smock in Blender: the model, how it follows the bones, the pictures and the icon.

## Cook and pack it

These commands run without a window. Set `GARMENT_GLB`, `GARMENT_PATH` and `GARMENT_POSE` first. The top of [import_garment.py](../Developer/design/unreal/import_garment.py) explains them.

```text
UnrealEditor-Cmd.exe PROJECT.uproject -run=pythonscript -script=import_garment.py -unattended -nullrhi
UnrealEditor-Cmd.exe PROJECT.uproject -run=cook -targetplatform=Windows -cookdir=PROJECT/Content/TrollheimMods -iostore -SkipZenStore -unattended -nullrhi
python pack_garments.py ENGINE PROJECT.uproject NAME OUTPUT
```

The first cook takes a few minutes. Give your files a name of their own, such as your mod's.

The garment uses the game's own material `M_Vallhund_SkeletalMesh`. The import script makes an empty stand-in with the same path, because the editor needs one, and the game then uses its own. Pack only what is under `Content/TrollheimMods`, as [pack_garments.py](../Developer/design/unreal/pack_garments.py) does. Otherwise the stand-in would replace the game's material for everyone.

[Guide contents](../README.md)
