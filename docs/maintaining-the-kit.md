# Maintain the kit

## Package a release

Set the release version in [version.lua](../Binaries/Win64/ue4ss/Mods/shared/TrollheimAPI/version.lua). After rebuilding any DLL or changing that version, run `python tools/package_release.py --sync-metadata` from the repository root. Review the README title and [SHA-256 manifest](../SHA256SUMS) alongside the binaries before committing. A normal packaging run checks both and fails if either is stale.

The runtime ZIP carries checksums for its four helpers. The Developer Kit and repository manifest also cover the five compiled example mods. The [CMake project](../Developer/native/CMakeLists.txt) lists each target and its sources. A matching hash identifies the bytes shipped in that release. It does not verify how a binary was built.

## Places for custom content

`Content/Paks/~mods/TrollheimSlots.*` and `Mods/TrollheimApi` are made by the scripts in [Developer/design/unreal/slots](../Developer/design/unreal/slots/make_slots.py). Saves depend on their names and on how many there are, so never change the lists. After a game update, run `check_slots.py` from that folder. It compares the blanks with the game's own files.

## Run the API tests

From the kit root, use Python 3.10 or newer to run the Lua 5.4, settings menu and reference checks.

```shell
python -m pip install lupa
python tools/test_kit.py
```

To check editor completion and Go to Definition, pass the path to your local Lua Language Server. The fixture opens the current kit and a separate mod workspace. Add `--kit path\to\Developer-Kit.zip` to check a release archive.

```bat
python tools/test_lua_editor.py C:\Tools\LuaLS\bin\lua-language-server.exe
```

To run the native checks on Windows, open a Visual Studio developer prompt and use the commands below. These targets build without the Unreal submodule.

```bat
cmake -S Developer/native -B build/native-checks -DTROLLHEIM_BUILD_MOD=OFF
cmake --build build/native-checks --config Release
ctest --test-dir build/native-checks -C Release --output-on-failure
```

## Measure diagnostics overhead

In a test install with the runtime enabled, copy [benchmark_diagnostics.lua](../tools/benchmark_diagnostics.lua) to `Mods/BenchProbe/Scripts/main.lua` and add an empty `Mods/BenchProbe/enabled.txt`. Launch the game with recording off. The probe starts its own capture. Look for `[BenchResult]` in `UE4SS.log`. Each time is the median of five batches calling the same empty Lua function directly, through an inactive wrapper, or while recording. A second measurement times a callback containing an API call and a cache hit. The immediate call count should be 50000, the number of calls completed before Stop. Remove BenchProbe after measuring.

## Check parameter order in the live game

Run this check after changing the reflection helper or updating Trollheim. It compares named fields against their expected call-frame offsets, checks the declared signature, then swaps two arguments and verifies that the API rejects them. It covers a native function with array and out parameters, an AngelScript function with two arguments of the same type, and a Blueprint function with a return value.

1. Close Trollheim and [install the runtime](installation.md) you want to check. Extract the Developer Kit to a work folder.
2. In `Binaries/Win64/ue4ss/Mods`, create a temporary mod named `SignatureCheck`. Give it an empty `enabled.txt` and a `Scripts/main.lua` containing the code below. Set `testFile` to the full path of [check_live_signatures.lua](../tools/check_live_signatures.lua) in your extracted kit.

   ```lua
   local testFile = "C:/TrollheimMods/Kit/tools/check_live_signatures.lua"

   RegisterKeyBind(Key.F8, function()
       ExecuteInGameThread(function()
           local ok, reason = pcall(dofile, testFile)
           if not ok then print("[SignatureCheck] " .. tostring(reason) .. "\n") end
       end)
   end)
   ```

3. Launch Trollheim, wait for the main menu, then press **F8** with the game focused. Open `Binaries/Win64/ue4ss/UE4SS.log` and look for `Native, AngelScript and Blueprint parameter order passed.`
4. On failure, search the log for `[SignatureCheck]`. The expected offsets come from Win64 build 27233514. If a game update changes a signature, inspect the named fields on the new build before changing the expected values. Close Trollheim and remove the temporary `SignatureCheck` folder when you're done.

## Rebuild the settings input helper

The runtime ships its Windows controller reader. If you're changing [menu_input.cpp](../Developer/native/menu_input.cpp), run the following from `Developer/native` in an x64 developer prompt and copy the resulting DLL to `Mods/TrollheimModSettings/Scripts`.

```shell
cl /nologo /O2 /MT /LD menu_input.cpp /link Xinput9_1_0.lib User32.lib /OUT:MenuInput.dll
```

[Guide contents](../README.md)
