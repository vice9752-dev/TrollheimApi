# Install TrollheimApi

1. Close Trollheim and download the game-specific UE4SS 4.0.0 package. [UE4SS for TROLLHEIM GNOMES on Nexus Mods](https://www.nexusmods.com/trollheimgnomes/mods/3)
2. In Steam, right-click Trollheim and choose **Manage > Browse local files**.
3. Open the inner `TrollheimGnomes` folder, where you see `Binaries` and `Content`.
4. Extract the UE4SS ZIP here if you have not already installed it. The inner game folder should now contain `Binaries/Win64/dwmapi.dll` and `Binaries/Win64/ue4ss/UE4SS.dll`.
5. Extract the **TrollheimApi Runtime** ZIP into the same inner game folder and merge the `Binaries` and `Content` folders. If you're using the Developer Kit, copy its `Binaries`, `Content` and `Mods` folders here instead.

Under `Binaries/Win64/ue4ss/Mods`, check for these files after extraction.

| Folder | Files |
| --- | --- |
| `shared/TrollheimAPI` | `TrollheimAPI.lua` |
| `TrollheimRuntime` | `enabled.txt` |
| `TrollheimRuntime/Scripts` | `CraftEvents.dll`, `ReflectedTypes.dll`, `WorldData.dll` |
| `TrollheimModSettings` | `enabled.txt` |
| `TrollheimModSettings/Scripts` | `MenuInput.dll` |

The runtime adds these three folders under `Binaries/Win64/ue4ss/Mods`. UE4SS and any other mods you installed can add more folders here.

![File Explorer showing shared, TrollheimModSettings and TrollheimRuntime in Mods](images/installed-folders.png)

The runtime also adds these files to the inner game folder. They give custom items, buildings and recipes their places in the game. Install or remove them together.

| Folder | Files |
| --- | --- |
| `Content/Paks/~mods` | `TrollheimSlots.pak`, `TrollheimSlots.ucas`, `TrollheimSlots.utoc` |
| `Mods/TrollheimApi` | `TrollheimApi.uplugin` |

Without them only a few custom items and buildings fit, and the log says `the new places are missing`.

## Verify a DLL

Each ZIP includes a `SHA256SUMS` file. From the extracted folder, run `Get-FileHash -Algorithm SHA256 .\Binaries\Win64\ue4ss\Mods\TrollheimRuntime\Scripts\WorldData.dll` in PowerShell and compare the result with the entry for that exact path in the repository's release commit. Each example DLL is named `main.dll`, so include its mod folder when looking up its hash.

## Mod trust

Install mods from authors you trust. UE4SS mods run inside the game with access to files your account can read or write. A mod ID selects a world-data file or settings page. Other installed mods can use that same ID to read or change it. Keep credentials and other secrets outside world data and mod settings.

## Change a mod's settings

Open **Settings > Mods**. Choose **Performance diagnostics** at the top to record API activity. Each section shows the mod's title and its internal ID in parentheses. Click a checkbox, click the arrows beside a choice, or drag a slider. Edits save automatically on this PC.

With an XInput controller, press **View** (Back on Xbox 360) while Settings is open to switch to Mods. Use the D-pad or left stick up and down to select a setting, and left and right to change it. **A** toggles a checkbox. **B** or **View** returns to the previous tab.

## Troubleshooting and removal

If the tab is missing, check that TrollheimModSettings is enabled. Look in `Binaries/Win64/ue4ss/UE4SS.log` for `TrollheimModSettings` and any startup errors. If you see `module 'TrollheimAPI' not found`, check that you extracted the runtime into the inner `TrollheimGnomes` folder.

To update, close the game and extract the new ZIP over the old files. Keep the `item-slots.txt`, `food-slots.txt` and `building-slots.txt` files in `Mods/TrollheimRuntime`. The runtime writes them when a mod adds items or buildings, and your saves depend on them. If you delete them, items in a backpack can turn into other items. Version 1.1.0 and older can't read these files once a mod uses a new place, so back them up before you go back to one.

Before you uninstall, get rid of custom items in your backpack and chests, and remove custom buildings. Without the runtime they turn into unfinished game items and buildings. Copy the three slot files to a safe place if you may come back to the same world.

To uninstall, close the game and remove `Mods/TrollheimRuntime`, `Mods/TrollheimModSettings` and `Mods/shared/TrollheimAPI` from the UE4SS folder. Also remove the `Mods/TrollheimApi` folder and the three `TrollheimSlots` files from the inner game folder. Mods that require the API also need to be removed or disabled. Each mod keeps its own saved settings in its mod folder.

### Steam library paths with non-ASCII characters

If `UE4SS.log` reports `module 'TrollheimAPI.gameplay' not found` even though the file is installed, check the full path to `Mods`. UE4SS 4.0.0 can have trouble loading Lua modules and DLLs from paths containing accented letters or other non-ASCII characters. You can give the existing folder a second path using a Windows directory junction.

1. Close the game and open PowerShell in `Binaries\Win64\ue4ss`, beside the `Mods` folder.
2. Create the junction. Choose an unused name in a writable directory. The entire new path should use ASCII characters. Spaces are fine.

   ```powershell
   New-Item -ItemType Junction -Path 'C:\Users\Public\Documents\TrollheimMods' -Target (Get-Item -LiteralPath '.\Mods').FullName
   ```

3. Open `UE4SS-settings.ini` in the same `ue4ss` folder. Under `[Overrides]`, set the existing `ModsFolderPath` entry to the junction you created.

   ```ini
   ModsFolderPath = C:/Users/Public/Documents/TrollheimMods
   ```

4. Start the game and check the `mods directories` entry in `UE4SS.log` for the new path. Keep installing mods in the original `Mods` folder. Both paths lead to the same files.
