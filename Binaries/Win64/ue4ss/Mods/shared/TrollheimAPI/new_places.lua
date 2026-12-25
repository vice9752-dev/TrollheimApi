-- Blank assets that TrollheimApi adds to the game for custom content (Developer/design/unreal/slots).
-- Saves refer to these names, and their number decides which one a mod gets. Never change a list.
-- The first few of each kind belong to tools/SlotProbe.
local function list(prefix, folder, first, last)
    local names, paths = {}, {}
    for number = first, last do
        local name = ("%s%03d"):format(prefix, number)
        names[#names+1] = name
        paths[name] = ("/Game/Data/%s/TrollheimApi/%s.%s"):format(folder, name, name)
    end
    return {names=names, paths=paths}
end

local places = {
    items=list("Item_Mod", "Item", 2, 400), foods=list("Item_ModFood", "Item", 2, 100),
    furniture=list("Tile_ModProp", "Construction", 2, 200), tiles=list("Tile_ModTile", "Construction", 2, 100),
    recipes=list("Recipe_Mod", "Crafting", 5, 300)
}

-- Every PC has to get the same number, so never change this either.
function places.hash(text)
    local hash = 0
    for i = 1, #text do hash = (hash * 31 + text:byte(i)) % 2147483647 end
    return hash
end

return places
