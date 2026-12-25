# TrollheimApi 1.1.0

TrollheimApi is a modding API for Trollheim: Gnomes. Mods can add items, food, tools, clothes, buildings, colors, 3D models and recipes, and check that everyone in a lobby has matching mods. Lua and C++ mods can follow the local gnome across travel and respawn, read the party and backpack, react to crafts and journal changes, and add controls to Settings > Mods. Mods can save their own data with the host's world. Loading an older backup brings back the mod data from that save.

![Lua and C++ mods use TrollheimAPI to access Trollheim: Gnomes through UE4SS reflection and native helpers.](images/trollheim-api.svg)

TrollheimApi started from [Sniccup's Trollheim Modding API](https://github.com/hiccup444/TrollheimGnomesAPI) and is developed separately. [Credits](#credits)

If you're installing someone else's mod, get the **Runtime** ZIP. If you're writing one, get the **Developer Kit** ZIP. It includes the runtime, the [example mods](docs/examples.md) and the [C++ project](Developer/native).

[Camp Pack](https://github.com/vice9752-dev/TrollheimApi/tree/multiplayer-compat/CampPack) is a complete mod made with this API. It adds a snack, an axe, two pieces of clothing and a stool.

You can verify each prebuilt DLL against the [SHA-256 checksums](SHA256SUMS).

## Why should I use this?

Without a shared API, every mod developer may implement their own polling, reflection lookups, player tracking, inventory monitoring and event hooks. Individually, those implementations might be inexpensive, but the overhead would accumulate as players install more mods.

![Four mods each connect to Trollheim through a separate hook and cache.](images/independent-hooks.svg)

Each mod independently installs a hook and processes game data

Crafting is one place where the API shares that work across mods. If four mods subscribe to craft completions, one native hook records each completion in a shared buffer. Each subscriber can then use it for its own counter, notification or journal entry.

![Four mods subscribe through TrollheimAPI to one native craft hook and event buffer.](images/shared-craft-hook.svg)

The native service captures an event once and distributes it to interested subscribers.

UE4SS mods can run in separate Lua states. Inventory, life and tracked quest listeners share a sampler within each state. Two mods in separate states still sample independently. [Gameplay event delivery](docs/gameplay-events.md#event-delivery)

Each call to `api.observe()`, `api.onPlayerReady()` or `api.watchWorld()` also starts its own timer. If ten mods each sample the party every 500 milliseconds, that can still mean 20 party reads per second. Within your mod, you can take one party snapshot per update and reuse it wherever you need it. [Gameplay observers](docs/observing-gameplay.md)

## Table of contents

### Getting started

| Guide | What you'll find |
| --- | --- |
| [Install the runtime](docs/installation.md) | Where to extract the runtime and how to use Settings > Mods. |
| [Find an expensive mod](docs/diagnostics.md) | Capture API and callback timings in Settings > Mods and export a report for a bug report. |
| [Developer Quickstart](docs/developer-quickstart.md) | Set up the game and editor for Lua or the C++ toolchain, private submodule and build. |
| [Example mods](docs/examples.md) | Pick a Lua or C++ example, find its source and see what to look for in game. |
| [Write your first Lua mod](docs/first-mod.md) | Run PackReport, read a gnome's backpack and package your own mod. |

### Feature guides

| Guide | What you'll find |
| --- | --- |
| [Add settings to the Mods tab](docs/settings.md) | Register checkboxes, choice selectors and sliders. Set labels, bounds, units and steps. |
| [Observe gameplay in Lua or C++](docs/observing-gameplay.md) | Follow travel and possession, update a HUD and sample inventory or party positions. |
| [Listen for gameplay events](docs/gameplay-events.md) | React to crafts, backpack edits, journal changes and your gnome dying or reviving from either language. |
| [Read the tracked quest](docs/quests.md) | Read the quest tag, journal title and progress, or listen for changes. |
| [Show a HUD notification](docs/hud-notifications.md) | Display a title and message in the local player's notification queue. |
| [Flag mods for multiplayer](docs/multiplayer-mods.md) | Declare a mod that everyone in a lobby should have. Guests see missing mods and version mismatches. |
| [Add gnome colors](docs/custom-cosmetics.md) | Add hat, hair and beard colors to the gnome creation screen. |
| [Add items](docs/custom-items.md) | Add new materials, foods, tools and clothes with their own name, icon, text, weight and stack size. |
| [Add buildings](docs/custom-buildings.md) | Add new furniture, seats, stations and walls with their own name, icon, text and cost. |
| [Use your own 3D models](docs/custom-models.md) | Give a hat or a building a model that you made. |
| [Make clothes that bend](docs/custom-clothes.md) | Make a garment with bones in the Unreal Editor and add it as an item. |
| [Add crafting recipes](docs/custom-recipes.md) | Add recipes for game items, custom items and custom buildings. |
| [Save data with a world](docs/world-data.md) | Store data under your mod ID and restore it with the selected world save. |

### API and development reference

| Guide | What you'll find |
| --- | --- |
| [API coverage by language](docs/capabilities.md) | Check which helpers exist and where each part of the runtime lives. |
| [Use the Lua API](docs/lua-api.md) | Find the player, follow world changes, work with other players and hook crafting events. |
| [Register settings from C++](docs/cpp-settings.md) | Declare a page, receive player edits, and read or change your settings from gameplay. |
| [Build a C++ mod](docs/cpp.md) | Compile and install a native DLL using the game's reflected names. |
| [Look up game types](docs/reference.md) | Browse the offline reference, set up editor completion and compare game builds. |

### Maintainers

| Guide | What you'll find |
| --- | --- |
| [Maintain the kit](docs/maintaining-the-kit.md) | Run the API tests or rebuild the settings input helper when changing the kit itself. |

## Known limits

- Custom items and buildings take over blank ones that the runtime adds to the game, because saves can't store ones made while it runs. All mods together can add about 400 materials, tools and clothes, 100 foods, 200 pieces of furniture and 100 walls or floors. [Items](docs/custom-items.md#limits-saves-and-multiplayer)
- Keep the three `*-slots.txt` files in `Mods/TrollheimRuntime` when you update or reinstall. They record which place each custom item uses in your saves.
- Custom foods, tools and clothes were tested in singleplayer. Materials, furniture and the multiplayer check were also tested with two players.
- Everything was tested on game build 27576488. A game update can break it.

## Credits

[Sniccup](https://github.com/hiccup444) made the [original API](https://github.com/hiccup444/TrollheimGnomesAPI). The runtime, settings menu, gameplay observers, events, HUD messages, world data, C++ base, game reference and much of the guide come from it. TrollheimApi adds custom content and the multiplayer mod check.

Mods still load `TrollheimAPI`, so mods made for version 1.0.0 of the original should work with this runtime. Both use the same folders, so install only one of them.

TrollheimApi is a fan project. It isn't made or endorsed by the developers of Trollheim: Gnomes.

## License

TrollheimApi is available under the [MIT License](LICENSE). Bundled third-party code retains its own notices.
