# Use your own 3D models

A hat or a building can have a 3D model that you made, for example in Blender. Put it in your mod folder as a GLB file and name it in `model`. The game's own importer loads it, so players need nothing else.

```lua
scope:defer(api.items.add({
    mod = "CampClothes",
    id = "CampToadstool",
    name = "Camp Toadstool Hat",
    like = "Item_ClothingHatWoven01_Red",
    icon = "icons/toadstool-hat.png",
    model = "models/toadstool-hat.glb"
}))
scope:defer(api.buildings.add({
    mod = "CampFurniture",
    id = "CampStool",
    name = "Camp Stool",
    like = "Tile_Stool_01",
    icon = "icons/toadstool-stool.png",
    model = "models/toadstool-stool.glb"
}))
```

Everything except the look still comes from the building or hat in `like`. If the model can't be loaded, the copied look stays and `UE4SS.log` gives the reason.

In the game, a hat with its own model sat right on a gnome's head and showed its model when it was dropped. A stool with its own model could be placed and sat on, and gnomes bumped into it. Multiplayer hasn't been tested. Everyone in a lobby needs your mod to see its models.

## Make the file

- Join everything into **one mesh**, and apply its location, rotation and scale. A GLB with bones can't be used.
- Use one Principled BSDF material with a picture as its base color. 512x512 is plenty for a hat or a stool.
- Work in real sizes: 1 meter in Blender is 1 meter in the game. A gnome is about 80 cm tall.
- The front of the model faces -Y in Blender, which is the front view.
- Export as glTF Binary (`.glb`), without compression.
- The limits are 50,000 triangles and 16 MB. A few thousand triangles are enough for most things.

Restart the game after you change the file.

## Hats

`like` has to be a hat. The model hangs from a point inside the head, and that point is where the origin of your model goes. Measured from there:

| Part of the head | Position |
| --- | --- |
| Eyes | 5 cm up |
| Top of the hair | About 11 cm up |
| Forehead and back of the hair | About 10 cm to the front and 6 cm to the back |

So leave the origin where it is and build the hat around it. An opening about 19 cm wide, 7 cm up and 1.6 cm to the front fits the gnome we tried. The hat moves with the head and doesn't bend like cloth. Other clothes bend with the body, so they need [a different kind of file](custom-clothes.md).

A dropped hat rests on its lowest point and stays level, so a wide one sticks out on a slope. This only works if you applied its location, rotation and scale.

`color` doesn't change a hat that has its own model.

## Buildings

Give the model about the same size as the building you copy, with its origin at the same place. Snapping, sitting, the space it takes up and the solid shape that gnomes bump into are copied and don't follow your model. If two of your buildings use the same model file, they also share one solid shape. For a seat, the height matters most. On our first stool, which was 4 cm too low, the gnome sat in the air.

To see the sizes, copy `tools/ModelSizes` to the game's `Mods` folder and start the game. After a few seconds, `model-sizes.txt` in that folder lists the size, the lowest corner and the number of solid shapes of every building players can make. Gnomes walk through a building that has 0 solid shapes. Remove the tool afterwards.

## Examples

Both toadstools come from [one Blender script](../Developer/design/models/toadstool.py), which also makes the icons. The command to run it is at the top of the file.

[Guide contents](../README.md)
