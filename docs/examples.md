# Example mods

I included ten Lua mods and four prebuilt C++ mods in the Developer Kit. To run one, [install the runtime](installation.md), close Trollheim and copy the example's whole folder from `Developer/examples` to `Binaries/Win64/ue4ss/Mods`. Start the game and enter a world. For examples that print a message, open `Binaries/Win64/ue4ss/UE4SS.log` and search for the mod name in brackets.

## Lua

| Example and source | Try it |
| --- | --- |
| [PackReport](../Developer/examples/PackReport/Scripts/main.lua) | Press **F7** to print your inventory and party. Turn off **ShowParty** in Settings > Mods and run it again. [First Lua mod](first-mod.md) |
| [CraftObserver](../Developer/examples/CraftObserver/Scripts/main.lua) | Finish a craft in singleplayer or as host. The log names the station. [Craft events](gameplay-events.md#completed-crafts) |
| [PartyAlerts](../Developer/examples/PartyAlerts/Scripts/main.lua) | Have a friend join or leave while you're playing. A HUD notification shows who appeared on or disappeared from your roster. [HUD notifications](hud-notifications.md) |
| [GnomeDyes](../Developer/examples/GnomeDyes/Scripts/main.lua) | Create a world and look for magenta and sky blue on the Hair, Luva and Beard pages. [Gnome colors](custom-cosmetics.md) |
| [CampItems](../Developer/examples/CampItems/Scripts/main.lua) | Craft a Leaf Bundle from four Ground Elder Leaves (`Item_KirskalLeaf`), then unpack it. [Items](custom-items.md) |
| [CampGear](../Developer/examples/CampGear/Scripts/main.lua) | Craft a Camp Snack and a Camp Axe, each from two Ground Elder Leaves. Eat the snack and chop with the axe. [Items](custom-items.md#food) |
| [CampClothes](../Developer/examples/CampClothes/Scripts/main.lua) | Craft an amber hat and bottoms, a robe and a toadstool hat, each from two Ground Elder Leaves, and wear them. [Items](custom-items.md#clothes), [models](custom-models.md) |
| [CampFurniture](../Developer/examples/CampFurniture/Scripts/main.lua) | Open the building menu and place a Camp Table, Stool, Workbench or Wall for two Ground Elder Leaves each. [Buildings](custom-buildings.md) |
| [CampRecipes](../Developer/examples/CampRecipes/Scripts/main.lua) | Open crafting and look under **Ungrouped Recipes** for a Mossy Cloak and Twined String. [Crafting recipes](custom-recipes.md) |
| [CampJournal](../Developer/examples/CampJournal/Scripts/main.lua) | As host, finish a craft, save and reload. The log shows the restored count and last craft time. [Per-world data](world-data.md#working-examples) |

## C++

The folders under `Developer/examples` include the compiled DLLs. The links below open their C++ source in `Developer/native`.

| Example and source | Try it |
| --- | --- |
| [NativePartyReport](../Developer/native/party_report.cpp) | Enter a world and look for `Player ready` with your party size, inventory weight and local player state. [Gameplay observer](observing-gameplay.md) |
| [NativeEventLogger](../Developer/native/event_logger.cpp) | Change the selected quest or move an item in your backpack and check the log. Finish a craft as host to see the **Event Logger** HUD notification. [Gameplay events](gameplay-events.md) |
| [NativeTrailMarkers](../Developer/native/trail_settings.cpp) | Open **Settings > Mods > Native Trail Markers** and change the marker style or scale. [Settings page and screenshot](cpp-settings.md#run-the-example) |
| [NativeWorldNotes](../Developer/native/world_notes.cpp) | Load a host world, save and reload it. Look for the visit count increasing in the log. [Per-world data](world-data.md#working-examples) |
| [NativeCampSupplies](../Developer/native/camp_supplies.cpp) | Craft an Autumn Bundle from two Kirskal leaves and build a Bundle Wall with it. The gnome creation screen gets a Moss beard color. [C++ mods](cpp.md) |

Here's what CampJournal, NativePartyReport and NativeWorldNotes printed when I loaded a host world.

![UE4SS.log excerpt with the restored craft count, local party report and host visit count](images/example-output.png)

[Guide contents](../README.md)
