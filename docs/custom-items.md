# Add items

Your mod can add new materials with their own name, text, weight and stack size. Players can craft them, carry them, drop them and use them in recipes.

An item copies its look from a game material. Your own icons and models, and new tools, clothes and food, aren't supported yet.

## Lua

Add your items when your script starts. Add a [recipe](custom-recipes.md) as well, or players have no way to get the item.

```lua
local api = require("TrollheimAPI")
local scope = api.scope()

scope:defer(api.items.add({
    mod = "CampItems",
    id = "LeafBundle",
    name = "Leaf Bundle",
    flavor = "A tidy bundle of leaves, tied for the road.",
    like = "Item_TwinedRope",
    weight = 1,
    stack = 10
}))
scope:defer(api.recipes.add({
    mod = "CampItems",
    id = "PackLeaves",
    output = "CampItems/LeafBundle",
    inputs = {Item_KirskalLeaf=4},
    like = "Recipe_ImprovisedBandage"
}))
ModRef.OnUnload = function() scope:close() end
```

| Field | Value |
| --- | --- |
| `mod` | Your installed mod folder name. |
| `id` | Up to 32 letters and digits, starting with a letter. |
| `name` | Up to 48 bytes. |
| `description`, `flavor` | Optional text of up to 240 bytes each. The game shows the flavor in italics below the description. |
| `like` | The game material whose icon, model, size and tags to copy. A game recipe must use it. |
| `weight` | From 0 to 999. Defaults to the copied material's. |
| `stack` | How many fit in one stack, from 1 to 999. Defaults to the copied material's. |

Recipes refer to your item as `mod/id`, both as an output and as an input. `add` returns a function that removes the item, and `api.items.list()` lists the items added on this PC.

If an item can't be added, `UE4SS.log` gives the reason. The [CampItems example](../Developer/examples/CampItems/Scripts/main.lua) adds an item with recipes to pack and unpack it.

## C++

Link your DLL to `Trollheim::Items`, include [items.hpp](../Developer/native/include/trollheim/items.hpp) and keep each item on your mod class. Forward UE4SS's Lua start callback.

```cpp
trollheim::items::Item bundle{{
    .mod_id = "CampItems", .id = "LeafBundle", .name = "Leaf Bundle",
    .like = "Item_TwinedRope", .weight = 1, .stack = 10}};

// In your Lua start callback:
bundle.attach(name, main);
```

## Limits, saves and multiplayer

Saves store an item as the path of a game asset, and mods can't add assets. Each custom item takes over one of 28 items that the developers switched off and marked as deprecated. All mods together share those 28.

The runtime writes each choice to `Mods/TrollheimRuntime/item-slots.txt`, and an item keeps its asset from then on, even while its mod is uninstalled. **Keep this file when you update or reinstall the runtime.** Without it, items in a backpack could turn into other custom items. If the file is damaged, the runtime adds no custom items until you fix it.

When a player removes your mod, saved stacks of its items stay in the world as an unfinished game item. They become yours again when the mod returns. Never rename `mod` or `id` after release.

Two PCs with different mods, or that installed them in a different order, can give the same item different assets. Custom items haven't been tested in multiplayer.

[Guide contents](../README.md)
