# Add buildings

Your mod can add new furniture, seats, crafting stations, walls and floors to the building menu with its own name, icon, text and cost.

A building copies a game building, such as a table or a wall, with its look, size and what it does. You can give it [your own 3D model](custom-models.md). Buildings with a program of their own can't be copied yet, such as beds, chests, storage shelves, fireplaces, anvils and cooking pots. Seats, stations and walls are new here. In the game, a gnome could sit on a copied stool, and a copied workbench and wall could be placed. Crafting at the copied workbench works too. Floors haven't been tried.

## Lua

Add your buildings when your script starts. Add a [recipe](custom-recipes.md) as well, or players have no way to build it.

```lua
local api = require("TrollheimAPI")
local scope = api.scope()

scope:defer(api.buildings.add({
    mod = "CampFurniture",
    id = "CampTable",
    name = "Camp Table",
    description = "A long table for the whole camp.",
    like = "Tile_Table_1x1_01",
    icon = "icons/camp-table.png"
}))
scope:defer(api.recipes.add({
    mod = "CampFurniture",
    id = "CampTable",
    output = "CampFurniture/CampTable",
    inputs = {Item_KirskalLeaf=2},
    like = "Recipe_T_Fireplace"
}))
ModRef.OnUnload = function() scope:close() end
```

| Field | Value |
| --- | --- |
| `mod` | Your installed mod folder name. |
| `id` | Up to 32 letters and digits, starting with a letter. Don't use the ID of one of your items. |
| `name` | Up to 48 bytes. |
| `description`, `flavor` | Optional text of up to 240 bytes each. |
| `like` | The game building whose icon, model, size, placement rules and behavior to copy, such as `Tile_Table_1x1_01`, `Tile_Stool_01`, `Tile_Workbench` or `Tile_T_F_Wall`. |
| `icon` | Optional PNG inside your mod folder. The rules for [item icons](custom-items.md#icons) apply. Defaults to the copied building's icon. |
| `model` | Optional GLB inside your mod folder. See [Use your own 3D models](custom-models.md). Defaults to the copied building's model. |

In the recipe, `output` is your building as `mod/id` and `like` is a game recipe that makes a building. Yours appears in the same menu category and needs the same hammer. `Recipe_T_Fireplace` needs no hammer. `amount` has to stay 1.

`add` returns a function that removes the building, and `api.buildings.list()` lists the buildings added on this PC. If a building can't be added, `UE4SS.log` gives the reason. The [CampFurniture example](../Developer/examples/CampFurniture/Scripts/main.lua) adds a table, a workbench, a wall and a stool with its own model.

## C++

Link your DLL to `Trollheim::Buildings`, include [buildings.hpp](../Developer/native/include/trollheim/buildings.hpp) and keep each building on your mod class. Forward UE4SS's Lua start callback.

```cpp
trollheim::buildings::Building table{{
    .mod_id = "CampFurniture", .id = "CampTable", .name = "Camp Table",
    .like = "Tile_Table_1x1_01", .icon = "icons/camp-table.png"}};

// In your Lua start callback:
table.attach(name, main);
```

## Limits, saves and multiplayer

Saves store a building as the ID of a game asset, and mods can't add IDs. The runtime brings blank buildings for this, and each custom building takes over one. **All mods together can add about 200 pieces of furniture, seats and stations, and about 100 walls and floors.** If the runtime's `Content` and `Mods` folders are missing, only three pieces of furniture and six walls or floors of the game are free. Each building also uses one of the shared [recipes](custom-recipes.md#limits-saves-and-multiplayer).

The runtime writes each choice to `Mods/TrollheimRuntime/building-slots.txt`, and a building keeps its asset from then on, even while its mod is uninstalled. **Keep this file when you update or reinstall the runtime.** Without it, placed buildings could turn into other custom buildings.

If the log says that no unused building is left, uninstalled mods may still hold some. Close the game and delete the line of a mod you no longer use. Do this only if none of its buildings stand in any of your worlds.

When a player removes your mod, its placed buildings become a plain table or wall named "Leftover Building". This is tested offline only. Buildings from TrollheimApi 1.1.0 or older turn into the unused game building behind them. In our test, four custom walls became long wooden stairs. Ask players to remove your buildings first. Never rename `mod` or `id` after release.

Two PCs with different mods can give the same building different assets. With the same mods on both PCs, two players could place, see and remove them. [Flag your mod for multiplayer](multiplayer-mods.md) so guests are told when theirs differ.

[Guide contents](../README.md)
