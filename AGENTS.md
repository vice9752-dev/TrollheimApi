# Agent guide

A fork of [hiccup444/TrollheimGnomesAPI](https://github.com/hiccup444/TrollheimGnomesAPI), a modding API for Trollheim: Gnomes. This fork builds the two features planned upstream: custom content and multiplayer mod compatibility. Work happens on `multiplayer-compat`.

This file holds the current state and what isn't obvious from the code. Update it in the same commit as the change that makes it out of date. Don't log sessions here. Check `git log` and `git status` first, since they may be newer than this file.

## Status

Use these levels, and never raise one without the evidence it names: **Planned**, **In progress**, **Implemented** (committed), **Tested** (offline tests seen passing), **Verified** (the owner confirmed it in the real game).

| Feature | Lua | Not covered yet |
| --- | --- | --- |
| Gnome colors (`api.cosmetics`) | Verified in singleplayer, including after a restart | A guest's view of the host's colors, rejoining. The host saw the guest's |
| Recipes for existing items (`api.recipes`) | Verified in singleplayer: made by hand, one and two ingredients | Other stations, three or more ingredients, `unlock = "ingredients"`, multiplayer |
| Multiplayer mod checks (`api.multiplayer`) | Verified with two players: the guest's list of missing, different and extra mods, Stay, Leave, the notice, and no notice when the mods match | The notice after creating a gnome, more than two players |
| New materials (`api.items`) | Verified in singleplayer: crafted, used as an ingredient and kept after a restart. With two players: a guest picked up one the host dropped | Two mods competing for a slot in the game |
| Item icons (`icon` in `api.items`) | Verified in singleplayer: a PNG from a mod folder shows in the backpack. A guest sees it too | The crafting screen |
| New food and tools (`api.items`) | Verified in singleplayer with the CampGear example: a food with its own hunger and warmth was crafted and eaten, and a copy of the Flint Axe chopped and gave chopping experience. Saves written after a full restart still held both | The nourished, cold, burn and trauma effects, other tools, multiplayer |
| New clothes (`color` in `api.items`) | Verified in singleplayer with the CampClothes example: a hat, a robe and bottoms were crafted and worn, and stayed on through a reload and a full restart. The hat and bottoms showed their own color, and the robe kept its Cold Resistance and Damage Resistance. `tools/WearProbe`, which uses the same method, also showed a dyed top | Cloaks, which other garments take a dye, multiplayer |
| Clothes that bend (`garment` in `api.items`) | Verified in singleplayer by hand only: a plain test tunic cooked with the Unreal Editor loaded in the game, and the owner's screenshots show it bending with a gnome that walked, crouched and raised its arms. The `garment` option showed the Camp Smock of the CampClothes example on a gnome, with its shape and pictures (the owner's screenshots). It now has a full lining and hair lies on top of it, which the owner confirmed, and a save written after a full restart still held it. Skin came through the chest and back in the idle pose. The version that follows the skin's own bones is Implemented, not seen in the game | The corrected smock, taking it off, multiplayer |
| New furniture (`api.buildings`) | Verified in singleplayer: listed in the building menu with its own icon, text and cost, placed and saved. With two players: a guest saw the right model, placed one and removed one, and tables were still there after both rejoined. With `tools/BuildingProbe`, which uses the same method, a table was kept after a full restart and removing one gave the leaves back. Tables and stools placed through the API were still there after restarts | |
| Walls, seats and stations (`api.buildings`) | Verified in singleplayer with the CampFurniture example: a gnome sat on the stool, and the workbench was placed and offered Use and Upgrade. The save also held the wall. Sitting looks the same as on the game's own stool. The owner found the workbench's place a bit off, so its other model for walls (`ArtMeshOverrides`) is now copied too, and it seems to look the same as the original. Crafting at it works | Floors, removing, a restart, multiplayer. Beds, chests and other Blueprint actors are refused |
| Own 3D models (`model` in `api.items` and `api.buildings`) | Verified in singleplayer with the CampClothes and CampFurniture examples: the Camp Toadstool Hat sits right on the head, front and back, without a flash, shows its icon and shows its model when it is dropped. The three-legged Camp Stool was placed, a gnome sits right on its seat, and it stops gnomes that walk into it | A dropped hat still floats on a slope, and flat ground hasn't been checked since the last fix. The owner accepts that. Multiplayer. Clothes other than hats |

The C++ wrappers for these have only been compiled against stand-in headers. A real build needs the setup in [developer-quickstart.md](docs/developer-quickstart.md), including a GitHub account linked to Epic Games.

## Rules

- Never say something works without a test. Say whether it was tested offline or in the game.
- Commit and push finished work to this fork (`origin`). Ask the owner before opening a pull request to `upstream`, merging to `main` or publishing a release.
- The fork is public. Commit with the GitHub no-reply address, and keep names, emails and personal paths out of files and commits.
- Leave `AGENTS.md`, `CLAUDE.md` and their `.gitignore` lines out of any upstream pull request. Upstream ignores agent files on purpose.
- Copy files into the game only while it's closed. Mods load at startup, so the owner has to restart the game.
- Test in the world `World_195` or a new one, never in another save. Unlocked recipes and gnome colors are written to saves.
- Don't edit or delete saves.

## Workflow

Run from the repo root with Python and `lupa` installed (`python -m pip install lupa`):

```
python tools/test_kit.py
```

It runs every `tools/test_*.lua` against a simulated game. Passing doesn't prove that the real game accepts a change.

To install, copy the changed files from `Binaries/Win64/ue4ss/Mods` to the same place under the game's `TrollheimGnomes` folder, then compare the two copies. Examples in `Developer/examples` are whole mod folders. UE4SS starts a mod whose folder contains `enabled.txt`.

Evidence from the game:

- `Binaries/Win64/ue4ss/UE4SS.log` is replaced at each start. Look for `[TrollheimRuntime]` lines such as `Custom recipes: 2 ready`.
- `Saved/SaveGames/<world>/AutoSave_*/*.json` are readable. An autosave can be older than what the player just did.

For an unknown part of the game, write a small probe mod first, as in `tools/*Probe`. Write each line to a file at once so a crash keeps the log. Let the owner run it, then build the feature on what it proved. Probes change the running game, so disable them afterwards.

## Compatibility

- UE4SS 4.0.0 with Lua 5.4.
- `Developer/reference.json` describes game build 27233514. The Verified results above come from build 27576488. After a game update, follow [maintaining-the-kit.md](docs/maintaining-the-kit.md).
- These are stored in saves or shared between PCs, so don't change them: the color name `ModColor_<Slot>_<mod>_<id>`, how `recipes_session.lua` sorts recipes and hashes `mod/id` to choose a slot, and the names and order in `item_slots.lua` and `building_slots.lua`.
- `item-slots.txt`, `food-slots.txt` and `building-slots.txt` in the game's `Mods/TrollheimRuntime` record which asset each custom item and building uses. Never delete or overwrite them when installing.
- C++ mods call `TrollheimAddColorV1`, `TrollheimAddItemV1`, `TrollheimAddBuildingV1` and `TrollheimAddRecipeV1`. For an incompatible change, add a `V2` and keep `V1`.

## How the runtime is laid out

Each mod has its own Lua state. Mods register through strings in UE4SS shared variables, and `TrollheimRuntime` does the game work for all of them. In `Binaries/Win64/ue4ss/Mods/shared/TrollheimAPI`, `<feature>.lua` is what mods call and `<feature>_session.lua` runs in the runtime. C++ wrappers are in `Developer/native`, and guides are in `docs`.

A new `_session` module also needs a stub line in the tests that load the runtime. Search `tools` for `recipes_session`.

## What we learned about the game

- Lua can copy a data asset with `StaticConstructObject` and a template, but the copy isn't in the asset manager's list. Anything the game looks up by asset ID won't find it.
- Pass a copied or edited asset to `VallhundAssetManager:AddLoadedAsset`, or it can be unloaded.
- **Colors:** the gnome collection accepts new entries, and gnomes wear them correctly. The creation screen skips them, so the runtime adds its own buttons.
- **Recipes:** crafting uses asset IDs, so each custom recipe rewrites one of the 31 disabled `DEPRECATED_Recipe_*` assets. Another 76 recipes are disabled without that prefix. Leave them alone, because an update could bring them back.
- **Items:** backpacks are saved by the full path of each item's Blueprint class, so a class made at runtime would have nothing to load from. The runtime rewrites unused items instead. Unused means switched off with a display name starting with "DEPRECATED". Recipes alone don't show it: `Item_Staff` only has a deprecated recipe, but gnomes in the world carry it.
- `items_session.lua` and `buildings_session.lua` have no timer of their own. `recipes_session.lua` calls them first, because recipes can use what they add. They share `asset_parts.lua` (parts and icons) and `slot_file.lua` (the saved choices).
- To write an array of structs, copy an array of the right length from another asset, then change its entries in place. Building one from a Lua table is untested here.
- **Food and tools:** food settings are fields of the class `ConsumableItemDefinition`, so foods can only take over the five unused foods (`food-slots.txt`). What a tool does is all in its parts, so tools share the unused items with materials. The game works out the effect amounts itself: `ConsumableGE` stays empty on the item.
- Foods cooked on a fire have no recipe, so recipes alone don't show every item. `game_items.lua` lists where the others are. After a game update, rebuild it with `python tools/test_game_items.py --write`.
- **Clothes:** a garment is a plain item with an `InventoryFragment_Customization` part, which names a slot, a shape asset and a color asset. The gnome wears the color by name, so `gnome_colors.lua` also adds it to the gnome's collection. Having a color asset doesn't mean the shape uses it: `Item_ClothingTop03` has one, but stays brown. Cloaks have none. The warmer garments add an `InventoryFragment_EffectConfigurators` part.
- **Leftovers and sizes:** a backpack stores one entry for each square an item covers, and each names the top left square. If the item's size changes, dropping it clears the squares of the new size and leaves the rest stuck. This happened in the game when a 2x2 garment turned back into a 1x1 unused item. So the slot files keep each item's size (`mod/id Item_Name 2x1`), custom items never change size, and `items_session.lua` turns the saved slots of missing mods into a "Leftover Item" of the same size. This runs even when no mod adds items. `tools/BackpackRepair` clears stuck squares.
- **Building prices:** the game finds a building's price by looking for a recipe that makes it, and also finds switched-off ones. `Tile_Pantry` and `Tile_ZiplinePole` have such recipes, so copies in those slots said "Not Enough Resources" until `recipes_session.lua` gave the old recipes the ingredients of the new one.
- **Shapes:** a shape asset (`OL_ClothingPieceCustomizationAsset`) holds a skeletal mesh and `AttachSocketName`. The game's woven hat hangs from `headSocket` with its own animation. Hair, beards, clothes and the nightcap use `None` without one, follow the whole body and are modeled in place. A tool's model never sat right, whatever it hung from. New shapes go into `CustomizationMeshAssets` of the gnome's collection, by name, like colors. The shape's `OverrideMaterials` can replace the model's materials. On `headSocket`, the eyes are near height 5, the hair ends near 10 and the forehead is about 11 in front.
- **Own models:** `asset_models.lua` loads a GLB with Unreal's own importer: `InterchangeManager:ImportAsset` on the scripted manager. It finishes at once and makes a normal static mesh with light, picture, material and a `BodySetup`. It writes to a folder name of our choice under `/Game`, and the mesh is found there with `FindAllOf`. A static mesh has no `SetMaterial` in Lua. A building shows a mesh once `StructureData.MainMesh` refers to it. Only skeletal meshes can go into a shape asset, so `hats_session.lua` gives the copied shape four `M_Invisible` materials and hangs a `StaticMeshComponent` on `headSocket`. `ProceduralMeshComponent:CreateMeshSection_LinearColor` also showed picture and light. `BuildFromStaticMeshDescriptions` works but has flat light, and passing Lua tables to `AppendBuffersToMesh` failed.
- **Materials for own models:** most of the game's materials take only virtual textures, and a PNG loaded at runtime isn't one. The model then turns black, and the game's own log says `expects texture ... to be Virtual`. `/Game/Materials/Placeholder/M_Placeholder` takes normal ones in `BaseColor`, `Normal` and `Orm`, and showed the picture. `/Engine/BasicShapes/BasicShapeMaterial` takes a `Color` and shows it. The importer's own material takes normal textures too.
- **Tiles:** 204 of the 289 wall, floor and roof pieces have no active recipe, but most are in use. `TileDefinition.TileDefinitions` lists the variants a player can cycle to: the Basic Wall cycles to `Tile_T_F_Wall_Half` and `Tile_T_F_Wall_Quarter`, so never take those. The game's own houses contain others. Only nine tiles are neither, and `building_slots.lua` uses six of them. The others are `Tile_Stove` and two parts of the zipline. The six were in no save apart from our own test buildings in `World_195`. `buildings_session.lua` also skips a slot that another tile lists as a variant.
- Never enable `tools/GearProbe` or `tools/WearProbe` with custom items. They take `Item_BlackberryJam`, `Item_Cloth`, `Item_Brick` and `Item_CharredWood` without asking the runtime. `World_195` still holds some of those. The owner's slot files list them as `old-test/...`, so they become leftovers and no custom item takes their slots.
- **Icons:** the game shows a PNG loaded at runtime once the item's icon field refers to it. `KismetRenderingLibrary:ImportFileAsTexture2D` is in the game's program but not in `reference.json`, which only covers the game's own modules. Loaded textures have no smaller versions, so keep icons near the size they are drawn at.
- Example models are made by scripts in `Developer/design/models`, without a Blender window. The command is at the top of each script.
- The example pictures come from `Developer/design/*.figcraft`. Export one with `figcraft-cli export --scale 0.5 --out <png> <figcraft>`.
- **Dropped items:** the `Mesh` in `OL_InventoryFragment_WorldSettings` doesn't change what lies on the ground. `InventoryFragment_VisualRepresentation` refers to another object with a model in it (`Default.Visual`), and a copied part still shares that object with the game's item, so copy it before changing it. Its `Overrides` hide the item while it is worn. The game uses no physics for it and seems to place it level, so on a slope the downhill side of a wide model hangs in the air. A hat's origin is inside the head, so `asset_models.lua` imports a second copy with its lowest point at the origin.
- **Solid shapes:** the importer gives a model an empty `BodySetup`, so gnomes walk through it. `buildings_session.lua` gives it the `BodySetup` of the copied building instead. `tools/DropProbe` lists dropped clothes on F8.
- **Models with bones:** the game can't load them from a mod. Its program contains the messages "Cannot import skeletalMesh asset in runtime, this is an editor only feature" (the importer) and "CopyMeshToSkeletalMesh: Not currently supported at Runtime" (Geometry Script). Clothes that bend need files cooked with the Unreal Editor 5.7.4 (see below). The game's containers (`.pak`, `.utoc`, `.ucas`) are neither encrypted nor signed, and it mounts what is in `~mods`.
- **Stiff pieces:** `tools/BodyProbe` hung cylinders on `spine_04`, `Pelvis`, `upperarm_l/r` and `lowerarm_l/r`. In the game they sat in the right places on a standing gnome. The body faces +Y in its own space, which the bones share (`GetSocketTransform` with 2). The limb bones point along X: +X on the left arm and -X on the right. In the rest pose the upper arm is 18.6 cm long and the lower arm 14.9 cm. `CopyMeshFromSkeletalMesh` works at runtime and reads the points of the body and clothes.
- **Files from the Unreal Editor:** the game loads files cooked with the normal Unreal Editor 5.7.4, although it is the studio's own build. `Developer/design/unreal` has the steps, and `docs/custom-clothes.md` explains them: `smock.py` (Blender) makes a model with bones and its pictures, `import_garment.py` imports it, a cook follows, and `pack_garments.py` packs the result. Everything runs without a window. The first cook took 4 minutes. Import with `InterchangeManager`: `AssetImportTask` crashes there because it wants a window. Don't set `CanUseUnversionedPropertySerialization=False`: the editor crashes at the start. The `.pak`, `.ucas` and `.utoc` go to the game's `Content/Paks/~mods`. Added files are not in the game's asset registry, so UE4SS's `LoadAsset` doesn't find them. `AssetRegistryHelpers:GetAsset` with the package and asset name does.
- **Bending clothes:** `garments_session.lua` copies the shape of a game garment (`gnome_shapes.lua`), sets `SkeletalMesh` to the cooked model, and the game does the rest. The model's bones have the names of the gnome's. `gnome_pose.json` has the rest pose, measured with `GetAllBonesInfo`, and the idle pose from `tools/BodyProbe`. The body's skin follows up to 12 of 245 bones, and small ones such as `clavicle_pec`, `spine_04_latissimus` and `upperarm_fwd` push the chest and back out when the arms hang down. So `smock.py` copies the weights from the nearest skin and then moves the wool out where the body would come through in the idle pose, with reaching arms and in a step. `read_body.py` reads the weights from the owner's own game files. Never commit its output. Unreal's GLB importer reads only the first four bones of a point (`JOINTS_0`) and drops the rest without a message, so `smock.py` keeps four and finishes the fit with those. The pose of the model doesn't have to be the game's, as long as model and bones fit each other: the test tunic was built on a standing gnome. The game's clothing materials take only virtual textures, which no runtime importer makes, so the editor cooks the pictures too. The garment's material instance names `M_Vallhund_SkeletalMesh` (pictures `AlbedoTexture`, `NormalTexture`, `ORMTExture`) as its parent. The project has an empty stand-in for it that must never be packed. The game's material draws only the front of a surface, so clothes need a lining (`line` in `smock.py`). Hair and beards lie 1 to 3 cm from the body, so a garment much looser than 1 cm swallows them (`snug`), and a collar must be low at the back. `tools/ClothProbe` puts the smock on with F6 without an item, and logs its material and pictures.
- **Buildings:** a definition such as `Tile_Table_1x1_01` is an item with a `BaseType` (the actor) and `StructureData` (meshes and sockets). Plain furniture uses the shared `PlaceableProp` actor, so its look is all data. Saves store a placed one as the asset ID `PlaceableProp` / `Default__Tile_<name>_C`. The unused ones have no "DEPRECATED" name and most are still enabled, so only their switched-off recipes show that they are unused. Three pieces of furniture can be reused safely. The others (bombs, the boat, `Tile_DwellingHub`) use actors with code of their own.
- The owner closes the game with End Task, which skips the save on exit. Anything placed since the last autosave is then gone, and that isn't a mod bug. For a save test, ask for a normal exit from the menu.
- A building whose mod is gone turns back into the game's unused one. Four Camp Sails from the removed `ShapeProbe` became long wooden stairs in `World_195`, and `building-slots.txt` still keeps `shapeprobe/sail`.
- `tools/BuildingProbe` and the CampFurniture example both use `Tile_BirdsNest`. Never enable them together.
- A guest's gnome is in the world, and the HUD accepts notifications, while the creation screen still covers both. HUD notifications have one line and cut off long text.
- A guest only has the buildings near them in memory, so counts from `FindAllOf` differ between the host and a guest.
- UE4SS can return an array as a Lua table or as an array object. Handle both.
- UE4SS refuses a game function call with an extra value. `assert(x, "message")` returns both, so `f(assert(x, "message"))` passes two. Put brackets around it.
- `NotifyOnNewObject` also reports the hidden `Default__` templates of classes, which have no world. Skip them.
- `FindAllOf` took about 23 ms. Don't call it from a timer.

## Next

1. Camp Smock: ask whether skin still comes through the chest, back or skirt while standing, walking, crouching and using a tool. A leg may show a little in a big step. Also ask about taking it off.
2. Pick up and drop a "Leftover Item" that has its right size, and check that no squares stay behind. The owner said it worked, but the save from that session still shows the dropped `Item_CharredWood` with one square instead of four, so look again. Three older autosaves of `World_195` still have the stuck squares. The newest does not, and `tools/BackpackRepair` is switched off. In that repair the game refused to remove the squares (`RemoveItemByInstance` returned false), and emptying the entries worked.
3. Try CampGear and CampClothes with two players.
4. For the next two-player test, use `tools/LobbyTest/Lobby test.txt`. `python tools/package_lobby_test.py --round N` builds the guest's ZIP in `dist`. The host installs `tools/LobbyTest` with an added `host.txt`. Both PCs write `lobby-test.txt`. Still open: a guest's view of the host's colors, the notice after creating a gnome, and custom recipes other than the examples.
5. Build the C++ wrappers against the real UE4SS source.
