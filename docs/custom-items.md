# Add items

Your mod can add new materials, foods, tools and clothes with their own name, icon, text, weight and stack size. Players can craft them, carry them, drop them and use them in recipes.

An item copies its look and behavior from a game item, and you can give it your own icon. A copy of a food can be eaten, a copy of an axe chops, and a copy of a hat can be worn. A hat can have [your own 3D model](custom-models.md), and so can [other clothes](custom-clothes.md). Everything else keeps the copied one.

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
    icon = "icons/leaf-bundle.png",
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
| `like` | The game material, food, tool or garment to copy. |
| `icon` | Optional PNG inside your mod folder. See [Icons](#icons). Defaults to the copied item's icon. |
| `model` | Optional GLB inside your mod folder, only for hats. See [Use your own 3D models](custom-models.md). |
| `garment` | Optional cooked model that bends, only for clothes. See [Make clothes that bend](custom-clothes.md). |
| `weight` | From 0 to 999. Defaults to the copied item's. |
| `stack` | How many fit in one stack, from 1 to 999. Defaults to the copied item's. |
| `food` | Optional effects of a food. See [Food](#food). |
| `color` | Optional color of a garment, as an sRGB hex color such as `#FFB000`. See [Clothes](#clothes). |

Recipes refer to your item as `mod/id`, both as an output and as an input. `add` returns a function that removes the item, and `api.items.list()` lists the items added on this PC.

If an item can't be added, `UE4SS.log` gives the reason. The [CampItems example](../Developer/examples/CampItems/Scripts/main.lua) adds an item with recipes to pack and unpack it. The [CampGear example](../Developer/examples/CampGear/Scripts/main.lua) adds a food and a tool, and the [CampClothes example](../Developer/examples/CampClothes/Scripts/main.lua) adds clothes.

## Food

Copy a food to make a food. `food` changes how strong its effects are, from 0 (none) to 7 (strongest). Effects you leave out stay as in the copied food.

```lua
scope:defer(api.items.add({
    mod = "CampGear",
    id = "CampSnack",
    name = "Camp Snack",
    like = "Item_Blueberry_Grilled",
    food = {hunger=7, warmth=4}
}))
```

| Effect | What it does |
| --- | --- |
| `hunger` | Lowers hunger. |
| `nourished` | Adds to nourished. |
| `warmth` | Adds warmth. |
| `cold`, `burn`, `trauma` | Lowers that condition. |

The number is a level, not an amount. The game turns it into an amount for the tooltip, and also counts the tier of the copied food. A hunger level of 7 on a grilled blueberry shows as -35 Hunger. Changing `hunger` and `warmth` has been tested in the game.

What happens when a player cooks your food is copied too.

## Tools

Copy a tool to make a tool that does the same work. Its strength is copied and can't be changed yet. Only a copy of the Flint Axe (`Item_FlintAxe`) has been tested in the game.

## Clothes

Copy a garment to make one with the same shape and effects, such as cold resistance. `color` dyes it. Without `color`, it keeps the copied garment's color.

```lua
scope:defer(api.items.add({
    mod = "CampClothes",
    id = "CampLuva",
    name = "Camp Luva",
    like = "Item_ClothingHatWoven01_Red",
    color = "#FFB000"
}))
```

| Garment | Shapes to copy |
| --- | --- |
| Hats | `Item_ClothingHat01_BarkBrown`, `Item_ClothingHatWoven01_Red` (long), `Item_ClothingHatWoven02_Red` (short), `Item_ClothingHatWoven03_Red` (firm), and the same three ending in `_Tomteluva` |
| Tops | `Item_ClothingTop01_Blue` (leafy), `Item_ClothingTop02` (woven), `Item_ClothingTop03` (robe) |
| Bottoms | `Item_ClothingBottom01_Blue` (leafy), `Item_ClothingBottom02` and `Item_ClothingBottom03` (woven) |
| Cloaks | `Item_MossCloak`, `Item_RenlavMossCloak`, `Item_GromildrMossCloak`. They have no color to change. |

The color mixes with the garment's own texture, so it looks different on wool than on leaves. It only changes the garment on the gnome. The backpack still shows the copied picture unless you add an [icon](#icons).

The game stores the color on a gnome by a name built from `mod` and `id`. Other players need your mod to see it.

Not every garment takes a dye. In the game, `color` works on the long woven hat and the leafy top. The robe stays brown whatever color you give it. The other garments haven't been checked, so look at yours in the game before you release it.

## What can't be copied

Some items have parts that haven't been tested, such as bows, instruments, stews and gliders. The runtime doesn't add a copy of those, and `UE4SS.log` names the part.

## Icons

Put the PNG in your mod folder and give its path from there, such as `icons/leaf-bundle.png`. Use letters, digits, `_`, `-` and `.` in names, and `/` between folders.

- Use a square picture with a transparent background. 256x256 suits the backpack and the crafting screen. The limit is 1024x1024 and 4 MB.
- The game draws its own paper background behind the picture.
- Restart the game after you change the file.

If the icon can't be loaded, the item keeps the copied icon and `UE4SS.log` gives the reason.

## C++

Link your DLL to `Trollheim::Items`, include [items.hpp](../Developer/native/include/trollheim/items.hpp) and keep each item on your mod class. Forward UE4SS's Lua start callback.

```cpp
trollheim::items::Item bundle{{
    .mod_id = "CampItems", .id = "LeafBundle", .name = "Leaf Bundle",
    .like = "Item_TwinedRope", .icon = "icons/leaf-bundle.png", .weight = 1, .stack = 10}};

// In your Lua start callback:
bundle.attach(name, main);
```

## Limits, saves and multiplayer

Saves store an item as the path of a game asset, and mods can't add assets. The runtime brings blank items for this, and each custom item takes over one. All mods together can add about 400 materials, tools and clothes, and about 100 foods. If the runtime's `Content` and `Mods` folders are missing, only 28 items and five foods that the developers switched off are free. A removed mod keeps its places, because saves may still hold its items.

The runtime writes each choice and the item's size to `item-slots.txt` or `food-slots.txt` in `Mods/TrollheimRuntime`, and an item keeps its asset from then on, even while its mod is uninstalled. **Keep both files when you update or reinstall the runtime.** Without them, items in a backpack could turn into other custom items. If one is damaged, the runtime adds no custom items until you fix it.

When a player removes your mod but keeps the runtime, saved stacks of its items turn into a "Leftover Item" that players can drop. They become yours again when the mod returns. Tell players to get rid of custom items before they remove the runtime itself. Without it, the items turn into unfinished game items of another size, and dropping one can leave stuck squares in the backpack.

An item keeps the backpack size it had when it was first added, because saves list the squares it covers. If an update copies a game item of another size, players keep the old size. Use a new `id` for a new size. Never rename `mod` or `id` after release.

Two PCs with different mods, or that installed them in a different order, can give the same item different assets. With the same mods on both PCs, a guest could pick up an item the host dropped. [Flag your mod for multiplayer](multiplayer-mods.md) so guests are told when theirs differ.

[Guide contents](../README.md)
