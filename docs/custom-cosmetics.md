# Add gnome colors

Your mod can add hat, hair and beard colors to the gnome creation screen. Players pick them next to the game's own colors. The game's colors stay unchanged.

To add clothes that players craft and wear, see [Add items](custom-items.md#clothes). Those hats can have [their own 3D model](custom-models.md).

## Lua

Add your colors when your script starts. The runtime adds them once the game has loaded its gnome data.

```lua
local api = require("TrollheimAPI")

if api.cosmetics then
    ModRef.OnUnload = api.cosmetics.addColor({
        mod = "GnomeDyes",
        id = "Magenta",
        slot = "hat",
        color = "#FF0099"
    })
end
```

| Field | Value |
| --- | --- |
| `mod` | Your installed mod folder name. |
| `id` | Up to 32 letters and digits, starting with a letter. |
| `slot` | `hat`, `hair` or `beard`. Add a color once for each slot you want it in. |
| `color` | An sRGB hex color such as `#FF0099`. |

`addColor` returns a function that removes the color from screens opened later. A gnome already wearing it keeps it until the game restarts. All mods together can add up to 64 colors. `api.cosmetics.colors()` lists the colors added on this PC.

The [GnomeDyes example](../Developer/examples/GnomeDyes/Scripts/main.lua) adds two colors to all three slots.

## C++

Link your DLL to `Trollheim::Cosmetics`, include [cosmetics.hpp](../Developer/native/include/trollheim/cosmetics.hpp) and keep each color on your mod class. Forward UE4SS's Lua start callback.

```cpp
trollheim::cosmetics::Color magenta{"GnomeDyes", "Magenta", trollheim::cosmetics::Slot::Hat, 0xFF0099};

// In your Lua start callback:
magenta.attach(name, main);
```

## Saves and multiplayer

The game identifies a gnome's color by a name built from `mod`, `slot` and `id`. Don't rename them after release. You can change the color itself at any time.

A PC without your mod doesn't have the color to show. If everyone in a lobby should see it, also [flag your mod for multiplayer](multiplayer-mods.md).

[Guide contents](../README.md)
