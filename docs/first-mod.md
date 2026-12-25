# Write your first Lua mod

Follow the [Developer Quickstart](developer-quickstart.md) to set up your workspace.

[PackReport](../Developer/examples/PackReport/Scripts/main.lua) is a good starting point. It prints the local gnome's inventory and the players in the world. Its **ShowParty** checkbox lets you turn the party listing off.

1. [Install the runtime](installation.md). Copy `Developer/examples/PackReport` from the Developer Kit into `Binaries/Win64/ue4ss/Mods`.
2. Enter a world and press **F7**. Search `Binaries/Win64/ue4ss/UE4SS.log` for `[PackReport]`.
3. Open **Settings > Mods**, clear **ShowParty**, then press **F7** in the world again. The next report prints only your inventory.

## Start your own mod

Create an empty `enabled.txt` and a `Scripts/main.lua` inside `Mods/BackpackWeight`. This example logs your backpack weight each time a playable gnome becomes available.

```lua
local api = require("TrollheimAPI")

local stop = api.onPlayerReady(function(session)
    local pack = api.components.backpack(session.pawn)
    if pack then
        print(string.format("[BackpackWeight] Weight: %d\n", pack:GetTotalWeight()))
    end
end)

ModRef.OnUnload = stop
```

The startup script registers the callback once. The API calls it on the game thread after a spawn or world change. When using a UE4SS keybind to read game objects, wrap that work in `ExecuteInGameThread` as PackReport does.

## Package it for players

Put these paths at the root of your ZIP so players can extract it into the inner `TrollheimGnomes` folder.

```text
Binaries/Win64/ue4ss/Mods/BackpackWeight/enabled.txt
Binaries/Win64/ue4ss/Mods/BackpackWeight/Scripts/main.lua
```

List the Trollheim UE4SS package and the TrollheimApi Runtime as requirements. Ship your mod's own files. To give players a settings page, [register a settings schema](settings.md).

[Guide contents](../README.md)
