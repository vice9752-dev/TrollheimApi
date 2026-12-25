# API coverage

The table lists helpers supplied by the Trollheim kit. UE4SS also exposes engine reflection to native DLLs, so a C++ mod can call game functions directly with the matching UE4SS SDK.

| Task | Lua | C++ |
| --- | --- | --- |
| Check the installed API version and reflected members | [`api.checkRequirements`](lua-api.md#check-runtime-requirements) | [`requirements::Client::check`](cpp.md#check-the-installed-api) |
| Wait for a playable gnome and detect travel or possession changes | `session`, `onPlayerReady`, `watchWorld`, `observe` | `Observer` with readiness and change flags, borrowed world/controller/pawn |
| Read local inventory, player names and positions, project the roster on the world map | Direct calls or an observer | Opt-in typed observer data, optional position and map coordinates |
| Track who appears on or disappears from the current roster | `partyChanges` for a change flag or `partyDeltas` for member details | `party_changes` or `party_deltas` with owned member snapshots. [Party changes](observing-gameplay.md) |
| Find named components | On any supplied actor | Requested components on the local playable pawn |
| Inspect host authority | Observer or game state | Optional authority flag on a ready frame |
| Read the replicated clock on host or client | `api.time.snapshot` or the observer's `timeOfDay` option | Optional `time_of_day` snapshot with the current day and fraction |
| Read the quest selected in the local journal | `api.quests.snapshot` or the observer's `quests` option | Opt-in tracked quest, localized title and replicated progress. [Tracked quests](quests.md) |
| Register, read and change your settings | Typed schema, settings handle and batch writes | Native page, typed apply callbacks, `get`, `set` and `set_many` |
| Display a message on the local player's HUD | `api.hud.notify` | `hud::Client::notify`. [HUD notifications](hud-notifications.md) |
| Discover and edit another mod's settings page | `api.settings.list/describe/read/write` | The native settings API operates on its DLL's own page. |
| Receive completed crafts, backpack edits, journal changes and local gnome deaths or revives | `api.events.onCrafted`, `onInventoryChanged`, `onTrackedQuestChanged`, `onLifeChanged` | `events::Subscriptions` with typed callbacks. [Gameplay events](gameplay-events.md) |
| Flag a mod that everyone in a lobby should have | `api.multiplayer.declare`, `issues`, `stay` and `leave` | `multiplayer::Declaration`. [Multiplayer mods](multiplayer-mods.md) |
| Add hat, hair and beard colors to the gnome creation screen | `api.cosmetics.addColor` and `colors` | `cosmetics::Color`. [Gnome colors](custom-cosmetics.md) |
| Add new materials, foods, tools and clothes | `api.items.add` and `list` | `items::Item`. [Items](custom-items.md) |
| Add furniture, seats, crafting stations, walls and floors to the building menu | `api.buildings.add` and `list` | `buildings::Building`. [Buildings](custom-buildings.md) |
| Add recipes for game items, custom items and custom buildings | `api.recipes.add` and `list` | `recipes::Recipe`. [Crafting recipes](custom-recipes.md) |
| Load mod data with a restored host world | `api.worldData.onReady` or `open`, with Lua values or JSON | `world_data::Client` with ready and leave callbacks and JSON values. [World data](world-data.md) |
| Find assets, arbitrary actor components or world subsystems | `resolve`, `assets.blueprintClass`, `component`, `worldSubsystem` | Generated names and UE4SS reflection |
| Inspect station crafting, building mode, NPC quest dialogue or Revel | Domain-specific helpers, including `quests.wouldTalkProgress` | Generated names and UE4SS reflection |
| Own timers and hooks across travel | `scope`, hook cancellation and player-ready cleanup | Observer lifetime and `stop()`. Own other UE4SS subscriptions in your mod. |

## Where each feature lives

- **Public API.** Lua mods load `TrollheimAPI`. Native mods include the headers in `Developer/native/include/trollheim`. Both use the same readiness rules for the local player.
- **Gameplay.** Shared Lua modules own the game class names and runtime checks. `TrollheimRuntime` delivers gameplay samples to registered native DLLs. Each mod chooses its interval and which fields it consumes.
- **Settings.** The shared registry owns validation and persistence. `TrollheimModSettings` presents those settings using the game's menu widgets.
- **Reference.** The generated names, editor definitions and offline reference describe a captured game build. Use them when you need a method outside the supported helpers.

[Guide contents](../README.md)
