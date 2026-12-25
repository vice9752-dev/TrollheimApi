# Add crafting recipes

Your mod can add recipes that make items already in the game or [items](custom-items.md) and [buildings](custom-buildings.md) added by mods. You choose the ingredients, the result and the amount, and name a game recipe whose crafting stations to use. The game's own recipes stay unchanged.

Recipes for the game's own buildings aren't supported.

## Lua

Add your recipes when your script starts.

```lua
local api = require("TrollheimAPI")

if api.recipes then
    ModRef.OnUnload = api.recipes.add({
        mod = "CampRecipes",
        id = "NeedleRope",
        output = "Item_TwinedRope",
        amount = 2,
        inputs = {Item_KirskalLeaf=1, Item_FirNeedle=5},
        like = "Recipe_ImprovisedBandage"
    })
end
```

| Field | Value |
| --- | --- |
| `mod` | Your installed mod folder name. |
| `id` | Up to 32 letters and digits, starting with a letter. |
| `output` | The item to make. Write a custom item or building as `mod/id`. |
| `amount` | How many to make, from 1 to 999. Defaults to 1, and stays 1 for a building. |
| `inputs` | One to five items and their amounts, from 1 to 999. |
| `like` | A game recipe. Yours appears at the same stations and takes as long to craft. For a building, name a recipe that makes a building. |
| `unlock` | `start` makes the recipe known from the beginning. `ingredients` uses the game's rule for discovering a recipe by finding all its ingredients. Defaults to `start`. |

`add` returns a function that removes the recipe. `api.recipes.list()` lists the recipes added on this PC. Your recipes appear under **Ungrouped Recipes**.

Game items must be used by at least one of the game's recipes. To see every recipe and item name, copy `tools/RecipeProbe` to your `Mods` folder, start the game and open `recipe-probe.txt` in that folder. Remove the probe afterwards because it adds a test recipe of its own. These names can differ from the ones players see: `Item_KirskalLeaf` is called Ground Elder Leaf in the game.

If a recipe can't be added, `UE4SS.log` gives the reason. The [CampRecipes example](../Developer/examples/CampRecipes/Scripts/main.lua) adds two recipes.

## C++

Link your DLL to `Trollheim::Recipes`, include [recipes.hpp](../Developer/native/include/trollheim/recipes.hpp) and keep each recipe on your mod class. Forward UE4SS's Lua start callback.

```cpp
trollheim::recipes::Recipe rope{{
    "CampRecipes", "NeedleRope", "Item_TwinedRope",
    {{"Item_KirskalLeaf", 1}, {"Item_FirNeedle", 5}},
    "Recipe_ImprovisedBandage", 2}};

// In your Lua start callback:
rope.attach(name, main);
```

## Limits, saves and multiplayer

The game crafts by recipe ID, and mods can't create new IDs. Custom recipes first take over the 31 recipes that the developers marked as deprecated and switched off, and then the blank ones that the runtime brings. All mods together can add up to 300 recipes, or 31 if the runtime's `Content` and `Mods` folders are missing.

A world save remembers which of those recipes are unlocked. The runtime picks them from `mod` and `id`, so don't rename either after release. Installing or removing other recipe mods can move a recipe to a different one. A recipe with `unlock = "ingredients"` may then need to be discovered again, or may already be known.

Everyone in a lobby needs the same recipe mods. Otherwise the same ID can mean a different recipe on each PC. [Flag your mod for multiplayer](multiplayer-mods.md) so guests are told. With the same mods on both PCs, a guest could use a recipe for a custom building.

[Guide contents](../README.md)
