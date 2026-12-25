# Add a C++ mod to Settings > Mods

**Native Trail Markers** is a small UE4SS mod you can run or use as a template. Its DLL registers four controls, reads their current values and applies presets through the same settings page.

## Run the example

1. [Install the TrollheimApi Runtime](installation.md).
2. From the Developer Kit, copy [NativeTrailMarkers](../Developer/examples/NativeTrailMarkers) to `Binaries/Win64/ue4ss/Mods`. It contains `enabled.txt` and `dlls/main.dll`.
3. Start the game and open **Settings > Mods > Native Trail Markers (NativeTrailMarkers)**. Change **Marker style** to **Dot** and adjust **Marker scale**.
4. In an enabled game console, enter `tg.trailpreset show` to read the current values. Enter `tg.trailpreset compact` to set the style to Dot, scale to 0.75 and range to 50 m with markers visible. The `wide` preset uses Compass, 1.5 and 250 m.
5. Check the page again or run `tg.trailpreset show`. The values persist across restarts. Search `Binaries/Win64/ue4ss/UE4SS.log` for `[NativeTrailMarkers]` to see the values the DLL applies.

![Trollheim Mods tab showing the four Native Trail Markers controls and the minimap section](images/settings-in-game.png)

## Register your DLL

For a settings-only mod, derive from `trollheim::settings::SettingsMod` and pass the installed folder name to its constructor. This registers your page when Trollheim starts its settings service. To attach a registration later, call `registration.attach(name, main)` on the game thread with the active TrollheimModSettings Lua state. Its page registers immediately. If a replacement fails to register or schedule updates, the previous page keeps its values, handlers and settings binding. Startup registrations wait for the settings service to initialize. Ship the usual `dlls/main.dll` and `enabled.txt`.

```cpp
#include <trollheim/settings_start.hpp>

class NativeTrailMarkers final : public trollheim::settings::SettingsMod {
public:
    NativeTrailMarkers() : SettingsMod("NativeTrailMarkers") {
        ModName = STR("NativeTrailMarkers");
    }
};

extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() {
    return new NativeTrailMarkers();
}

extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) {
    trollheim::settings::SettingsMod::uninstall(mod);
}
```

Use the supplied `uninstall` helper so the runtime stops delivering settings before your mod instance is destroyed. Close the game when adding, removing or replacing native DLLs.

To combine settings with world data, gameplay events or your own UE4SS callbacks, keep a `trollheim::settings::Registration` member in your existing mod class. Pass `name, main` to its `attach` and `detach` methods in your Lua start and stop callbacks. Each UE4SS event accepts a single registered callback, so call every service from that same callback. Stop the settings registration before deleting your mod. The [NativeTrailMarkers entry point](../Developer/native/trail_mod.cpp) shows the complete setup including its local console command.

## Define the rows and apply edits

Define `trollheim::settings::page()` in one source file. Each row has a stable key, a display label, a control and an optional unit suffix. Rows appear in declaration order. Here is a two-row version you can drop into the mod above.

```cpp
#include <trollheim/settings.hpp>

namespace trollheim::settings {
namespace {
bool visible = true;
double scale = 1.0;

void apply(const std::string& key, const Value& value) {
    if (key == "Visible") visible = std::get<bool>(value);
    else if (key == "Scale") scale = std::get<double>(value);
}
}

const Page& page() {
    static const Page p{"Native Trail Markers", {
        {"Visible", "Show markers", Toggle{true}},
        {"Scale", "Marker scale", Float{1.0, 0.5, 2.0, 0.05}, "x"}
    }, apply};
    return p;
}
}
```

| Control declaration | Value received by C++ | Menu control |
| --- | --- | --- |
| `Toggle{true}` | `bool` | Checkbox |
| `Choice{"Compass", {"Compass", "Dot", "Ring"}}` | `std::string` | Left/right selector |
| `Integer{100, 25, 500, 25}` | `std::int64_t` | Stepped slider |
| `Float{1.0, 0.5, 2.0, 0.05}` | `double` | Fractional slider |

Numeric arguments are **default, minimum, maximum, step**, in that order. The same [bounds, choice ID and persistence rules](settings.md) apply to Lua and C++. To reuse an existing INI in your mod folder, supply its basename as the fourth `Page` field after `apply`.

The third `Choice` field is an optional map from option ID to display label. The selector follows the order of the ID vector. Supply UTF-8 strings for labels. If your source contains accented characters, compile with `/utf-8` on MSVC. Here **Small dot** sends `"Dot"` to your callback, while **Ring** displays its ID.

```cpp
const trollheim::settings::Choice marker_style{
    "Compass", {"Compass", "Dot", "Ring"},
    {{"Compass", "Compass pointer"}, {"Dot", "Small dot"}}
};
```

The callback receives each initial value on the game thread, including `false` and values restored from disk. It then receives changes after a successful save from the menu, console or another mod. Edits within the same 100 ms update can arrive as one final value per key. Copy any value you need to keep. The initial callback can run in the main menu before a world or player exists.

Write the callback so it can apply the same value again. If it throws, the runtime retries that setting after two, four and eight update ticks. After the third retry it logs the failure and waits for the setting to change. Other settings continue to receive edits.

## Read and write from gameplay

Include [settings.hpp](../Developer/native/include/trollheim/settings.hpp) and call the following functions on the game thread once your page is registered. They operate on your DLL's own page. Use `std::get<T>` with the C++ type in the table above.

```cpp
namespace settings = trollheim::settings;

void toggleMarkers() {
    const bool visible = std::get<bool>(settings::get("Visible"));
    settings::set("Visible", !visible);
}

void useCompactMarkers() {
    settings::set_many({
        {"Visible", true},
        {"Scale", 0.75}
    });
}
```

`get` returns the current value from the shared settings page. `set` saves one change. `set_many` validates the whole batch, writes the INI once and publishes one revision when values change. Wrong types, duplicate or unknown keys, invalid choices, values outside the bounds and failed saves raise an exception. A failed batch preserves the previous values. Access on a worker thread or after the registration ends also raises an exception.

You can read or update settings inside `apply`. Edits become readable immediately and the normal update loop delivers changes without calling `apply` recursively. Guard changes you make in response to other settings so two callbacks cannot keep changing each other.

## Build and ship

The complete example has a [UE4SS entry point](../Developer/native/trail_mod.cpp) and a [four-control settings page](../Developer/native/trail_settings.cpp). Configure the kit's CMake project using the [C++ toolchain instructions](cpp.md). Then run these commands from `Developer/native`.

```shell
cmake --build build --config Game__Shipping__Win64 --target NativeTrailMarkers
cmake --install build --config Game__Shipping__Win64 --component TrailMarkers --prefix stage
```

For an existing UE4SS project, link your DLL to [Trollheim::Settings](cpp.md#link-the-kit-to-your-own-mod) and define `trollheim::settings::page()` once. Put your DLL in `Mods/YourMod/dlls/main.dll` and list the Trollheim API Runtime as a requirement.

[Guide contents](../README.md)
