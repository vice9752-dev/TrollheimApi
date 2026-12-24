local api = require("TrollheimAPI")
local scope = api.scope()

-- Saves store these IDs with the gnome. Change a color freely, but never rename its ID.
local dyes = {
    {id="Magenta", color="#FF0099"},
    {id="SkyBlue", color="#3399FF"}
}
for _, slot in ipairs({"hat", "hair", "beard"}) do
    for _, dye in ipairs(dyes) do
        scope:defer(api.cosmetics.addColor({mod="GnomeDyes", id=dye.id, slot=slot, color=dye.color}))
    end
end
ModRef.OnUnload = function() scope:close() end
