# Look up game types

Open [Reference.html](../Developer/Reference.html) locally from the Developer Kit to search types, methods, properties and enums. The [JSON reference](../Developer/reference.json), editor definitions and C++ names include declarations from the main menu and a running world on Steam build **27233514**, Unreal Engine **5.7.4**. In Lua, `api.version` is the installed API version and `api.referenceBuild` identifies the game build used for the reference.

## Find the method you need

Try searching for `GetItemCountById`. The declaring type is `OL_InventoryComponent` and the method takes a `PrimaryAssetId`. Get the inventory with `api.components.inventory(actor)` and pass the game's item ID to `inventory:GetItemCountById(itemId)`. For completed crafts, subscribe through `api.crafting.onCrafted`. Trollheim dispatches `OnItemCrafted` through AngelScript. A reflected function can appear in this reference even when UE4SS cannot attach a direct function hook.

![Offline reference showing the inventory component and its methods](images/kit-reference.png)

The reference lists members declared by each type. Look under the base type for inherited methods. The capture includes selected game script modules and Blueprints loaded at capture time. Some base types, defaults and parameter directions are absent. Blueprint frame fields can include local variables as well as parameters.

## Follow an inherited type in Unreal Editor

For engine classes, open any blank Unreal project and choose **Tools > Class Viewer**. These screenshots show Unreal Editor 5.4. The kit runs against Trollheim itself, and its game-specific classes are in the offline reference.

![Tools menu in Unreal Editor with Class Viewer under Tools](images/editor-tools.png)

Search for **Character**. The tree shows that a Character is a Pawn, and a Pawn is an Actor. This matters when choosing an object for a call. An actor location is available on the gnome through its base class. Trollheim inventory methods belong to an inventory component.

![Unreal Editor Class Viewer filtered to Character, with Actor and Pawn as its parents](images/editor-character.png)

## Set up Lua completion

Open the extracted kit root in an editor with Lua Language Server. The included `.luarc.json` resolves `require("TrollheimAPI")` and loads the captured game types. Go to Definition on a high-level helper opens its Lua implementation. Go to Definition on a reflected method opens its declaration under `Developer/editor`.

If your mod already has its own workspace, add these entries to the `.luarc.json` beside your mod project. Replace `C:/TrollheimMods/Kit` with your extracted kit path. Use the API modules and game definitions from the same kit.

```json
{
  "runtime.version": "Lua 5.4",
  "runtime.path": ["?.lua", "?/init.lua", "?/?.lua"],
  "workspace.library": [
    "C:/TrollheimMods/Kit/Developer/editor",
    "C:/TrollheimMods/Kit/Binaries/Win64/ue4ss/Mods/shared"
  ]
}
```

For a quick check, type `backpack:` inside this callback. The suggestions include the inventory methods inherited by the gnome's backpack.

```lua
local api = require("TrollheimAPI")
ModRef.OnUnload = api.onPlayerReady(function(session)
    local backpack = api.components.backpack(session.pawn)
    if backpack then print(backpack:GetTotalWeight()) end
end)
```

![VS Code suggesting GetCellCount, GetItemCountById and other methods after backpack:Get](images/lua-completion.png)

Callback parameters carry their own types. Inside an observer, `frame.quests.tracked` has the quest tag, title and status flags when present. Party roster entries offer identity and position, and `frame.partyDeltas.left` contains the identity from the last complete roster. Inside `api.worldData.onReady`, type `store:` for the read and write operations. Values returned by `store:read` follow the data format your mod saved.

For completion of UE4SS globals such as `Key.F7` and `ExecuteInGameThread`, save the matching loader's `Types.lua` in an editor library folder and add that folder to `workspace.library`. [UE4SS 4.0.0 Lua declarations](https://github.com/UE4SS-RE/RE-UE4SS/blob/v4.0.0/assets/Mods/shared/Types.lua)

Native values keep their UE4SS representation. Use `FText:ToString()` for display text and `TArray:ForEach(...)` to visit a native array property.

## Compare a game update

Enter a world and load the screens or assets your mod uses. Run **Dump Objects & Properties** in UE4SS, or call `DumpAllObjects()` from a development mod. From the kit root, use Python 3.10 or newer to generate a fresh reference and compare it with the bundled one. Replace `YOUR_BUILD_ID` with Steam's numeric build ID.

```shell
python tools/build_reference.py UE4SS_ObjectDump.txt --build YOUR_BUILD_ID --out Captures/new
python tools/compare_builds.py Developer/reference.json Captures/new/reference.json
```

For a mod that uses both the main menu and a loaded world, save each dump in `Captures` before taking the next one. Pass both captures to the generator, for example `python tools/build_reference.py Captures/menu.txt Captures/world.txt --build YOUR_BUILD_ID --out Captures/new`. It combines declarations by game path and flags conflicting definitions.

When comparing two game builds, visit the same screens and world states in each build. A Blueprint missing from one capture may simply have been unloaded.

For UE4SS's Lua bindings, see the [UE4SS documentation](https://docs.ue4ss.com/release/).

[Guide contents](../README.md)
