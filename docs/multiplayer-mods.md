# Flag mods for multiplayer

If your mod only works when everyone in the lobby has it, declare it. When a guest joins, the host sends its list of declared mods. The guest's game compares that list with its own and shows any missing mods or different versions. The guest can stay or leave.

This checks what players report about their own installs. It helps friends set up matching mods. It does not stop anyone from joining and is not cheat protection.

## Lua

Declare the mod when your script starts. Use the installed mod folder name as `id`.

```lua
local api = require("TrollheimAPI")

if api.multiplayer then
    ModRef.OnUnload = api.multiplayer.declare({
        id = "TrailMarkers",
        version = "1.2.0",
        label = "Trail Markers"
    })
end
```

`declare` returns a function that withdraws the declaration. If your mod already has an `OnUnload` callback, call it from there. `label` is optional and defaults to the ID. Text must be plain, single-line UTF-8 without `<` or `>`. Versions can use up to 32 bytes and labels up to 64. A lobby can declare up to 64 mods.

Versions match only when their text is identical. Change the version whenever players on the old and new releases shouldn't play together.

Leave client-only mods undeclared. A minimap or HUD change doesn't need to match.

| Call | Result |
| --- | --- |
| `api.multiplayer.declare(mod)` | Flags your mod and returns a function that withdraws it. |
| `api.multiplayer.mods()` | The mods declared on this PC. |
| `api.multiplayer.issues()` | A guest's differences from the host and whether the player chose to stay, or `nil` when there are none. Each row has `kind` (`missing`, `version` or `extra`), `id`, `label`, `host` and `mine`. |
| `api.multiplayer.stay()`, `api.multiplayer.leave()` | The choices from the Mods tab. Call `leave` on the game thread. It returns `nil, reason` for a host. |

## C++

Link your DLL to `Trollheim::Multiplayer`, include [multiplayer.hpp](../Developer/native/include/trollheim/multiplayer.hpp) and keep a declaration on your mod class. Forward UE4SS's Lua start callback.

```cpp
trollheim::multiplayer::Declaration multiplayer{"TrailMarkers", "1.2.0", "Trail Markers"};

// In your Lua start callback:
multiplayer.attach(name, main);
```

The declaration lasts until TrollheimRuntime unloads.

## What players see

A guest with differences gets a short HUD notification a few seconds after their gnome appears. A new guest sees it after creating their gnome. **Settings > Mods** lists each one at the top, followed by **Stay** and **Leave**. Leave asks for a second press. Staying hides the list until something changes or the guest joins another game.

### Places of custom items

Saves and other players refer to a custom item, building or recipe by the [place it took](custom-items.md#limits-saves-and-multiplayer). Two PCs with the same mods normally pick the same places. They can differ if the mods were installed in another order or with an older runtime, and then a guest could see one item as another. If all mods match but the places don't, the list says **Different version: Places of custom items**.

To fix it, first check that both PCs have the same runtime and the same mods, including ones that aren't declared. If the difference stays, the guest can close the game and replace their three `*-slots.txt` files in `Mods/TrollheimRuntime` with the host's. Keep a copy of the old ones, because the guest's own worlds need them.

Both the host and the guest need this version of the runtime. A guest without it isn't told anything. If the host doesn't have it, the guest sees no warning because there is no list to compare.

[Guide contents](../README.md)
