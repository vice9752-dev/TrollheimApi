# Local HUD notifications

Use the game's existing notification queue to show a short title and message to the person playing on this PC. The HUD handles placement, styling and fade-out. A host's notification stays on the host's screen. A guest can show a notification on their own screen.

![Camp Journal checkpoint notification on the Trollheim HUD](images/hud-notification.jpg)

## Lua

Call `api.hud.notify(title, message)` on the game thread after the local gnome and gameplay HUD are ready. A checkpoint mod can send this message after saving successfully.

```lua
local api = require("TrollheimAPI")

local ok, reason = api.hud.notify("Camp Journal", "Your camp checkpoint has been saved.")
if not ok then print("[CampJournal] " .. reason .. "\n") end
```

The call returns `true` when it submits the notification, or `nil, reason` when it cannot. Without an active gameplay HUD, including at the title screen or during travel, there is no pending message to appear in the next world. Native queue order and HUD visibility determine when the player sees an accepted message. Supply plain UTF-8 text, including a nonempty title and body. The API accepts up to 4,096 UTF-8 bytes total. The game shows the message on one line and cuts off long ones, so keep it under about 50 characters.

## C++

Link your DLL to [Trollheim::HUD](cpp.md#link-the-kit-to-your-own-mod) and include [hud.hpp](../Developer/native/include/trollheim/hud.hpp). Keep a `trollheim::hud::Client` for the life of your mod. Forward UE4SS's Lua start and stop callbacks to `hud.attach(name, main)` and `hud.detach(name, main)`. Use the `main` Lua instance from each callback.

```cpp
std::string reason;
bool submitted = hud.notify("Camp Journal", "Your camp checkpoint has been saved.", reason);
```

The call returns `false` and fills `reason` when the game thread or HUD is unavailable, including before the first game tick. [NativeEventLogger](../Developer/native/event_logger.cpp) owns its HUD client and calls it from a craft subscription. To try it, install the Runtime ZIP, copy [NativeEventLogger](../Developer/examples/NativeEventLogger) into `ue4ss/Mods`, enter a world and finish a craft. The HUD displays **Event Logger** followed by **A craft has finished.** [Add a notification checkbox](gameplay-events.md#put-craft-notifications-behind-a-checkbox)

Copy [PartyAlerts](../Developer/examples/PartyAlerts) into `ue4ss/Mods` for a working party notification. The host sees when a player joins or leaves. Guests see when someone appears on or disappears from their own roster. A guest can receive roster entries for people who were already playing when they connected. The initial roster is quiet.

[Guide contents](../README.md)
