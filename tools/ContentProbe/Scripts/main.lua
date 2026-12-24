-- Report how the running game stores and finds items, recipes, buildings and cosmetics.
-- The read runs by itself 15 seconds after the first gnome spawns. F8 repeats it.
-- F9 clones one recipe in memory. Use F9 only in a world you can afford to lose. Results go to content-probe.txt in this mod's folder.
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")
-- Write each line at once so a crash keeps everything before it.
local function save(text)
    local file, reason = io.open(folder .. "/content-probe.txt", "a")
    if not file then print("[ContentProbe] " .. tostring(reason) .. "\n"); return end
    file:write(text, "\n")
    file:close()
end
local function out(format, ...)
    local text = select("#", ...) > 0 and format:format(...) or format
    save(text)
    print("[ContentProbe] " .. text .. "\n")
end
local function live(o) if o and o:IsValid() then return o end end
local function name(o) return live(o) and o:GetFullName() or "none" end
local function section(title, fn)
    out("== " .. title)
    local ok, reason = pcall(fn)
    if not ok then out("FAILED: " .. tostring(reason)) end
end
local function assetId(o)
    local ok, text = pcall(function()
        local id = o:GetPrimaryAssetId()
        return id.PrimaryAssetType.Name:ToString() .. ":" .. id.PrimaryAssetName:ToString()
    end)
    return ok and text or "unavailable (" .. tostring(text) .. ")"
end
local function each(class, limit, fn)
    local all = FindAllOf(class) or {}
    out("%s loaded: %d", class, #all)
    for i = 1, math.min(limit, #all) do fn(all[i]) end
    return all
end
local function functions(o, pattern)
    local class = live(o) and o:GetClass()
    while live(class) do
        class:ForEachFunction(function(fn)
            local id = fn:GetFName():ToString()
            if not pattern or id:find(pattern) then out("  %s:%s", class:GetFName():ToString(), id) end
        end)
        class = class:GetSuperStruct()
    end
end

-- The list the game itself uses to find recipes.
local function listedRecipes()
    local library = assert(live(StaticFindObject("/Script/VallhundGame.Default__OL_AssetManagerFunctionLibrary")))
    local result, names = {}, {}
    library:GetPrimaryAssetObjectList({Name=FName("CraftingRecipe")}, result)
    for _, entry in ipairs(result) do
        local recipe = type(entry) == "userdata" and entry.get and entry:get() or entry
        names[#names+1] = name(recipe)
    end
    return names
end

local function read()
    section("Session", function()
        local world = api.world()
        out("API %s, reference build %s, world %s", api.version, tostring(api.referenceBuild), name(world))
        out("Host: %s", tostring(world and live(world.GameState) and world.GameState:HasAuthority()))
    end)
    section("Recipes and items", function()
        each("CraftingRecipe", 8, function(recipe)
            local item = recipe.OutPutItem
            out("%s | id %s | makes %s", name(recipe), assetId(recipe), name(item))
            local defaults = live(item) and live(item:GetCDO())
            if not defaults then return end
            out("  item id %s | parent %s", assetId(defaults), name(item:GetSuperStruct()))
            defaults.Fragments:ForEach(function(_, entry) out("  fragment %s", name(entry:get())) end)
        end)
    end)
    section("Recipe groups", function()
        each("CraftingRecipeGroup", 40, function(group)
            out("%s | %d recipes", name(group), #group.OrderedRecipes)
        end)
    end)
    section("Item and building classes", function()
        -- Items and buildings are Blueprint classes, so their data lives on the class default object.
        local shown, totals = {}, {}
        for _, class in ipairs(FindAllOf("BlueprintGeneratedClass") or {}) do
            local parent = live(class) and live(class:GetSuperStruct())
            local kind = parent and parent:GetFName():ToString()
            if kind == "PlaceablePropDefinition" or kind == "OL_InventoryItemDefinition"
                or kind == "ConsumableItemDefinition" then
                totals[kind] = (totals[kind] or 0) + 1
                shown[kind] = (shown[kind] or 0) + 1
                if shown[kind] <= 4 then
                    local defaults = live(class:GetCDO())
                    out("%s | %s | id %s", kind, name(class), defaults and assetId(defaults) or "no defaults")
                    if defaults then
                        out("  name '%s' | enabled %s", defaults.DisplayName:ToString(), tostring(defaults.bIsEnabled))
                        defaults.Fragments:ForEach(function(_, entry) out("  fragment %s", name(entry:get())) end)
                        if kind == "PlaceablePropDefinition" then out("  places %s", name(defaults.BaseType)) end
                    end
                end
            end
        end
        for kind, count in pairs(totals) do out("%s classes loaded: %d", kind, count) end
    end)
    section("Asset manager recipe list", function() out("recipes listed: %d", #listedRecipes()) end)
    section("Cosmetics", function()
        each("OL_CharacterCustomizationCollection", 10, function(collection)
            out("%s | mesh slots %d | parameter slots %d", name(collection),
                #collection.CustomizationMeshAssets, #collection.CustomizationParameterAssets)
        end)
        each("OL_ClothingPieceCustomizationAsset", 6, function(piece) out("%s | id %s", name(piece), assetId(piece)) end)
    end)
    section("Registration functions", function()
        local manager = FindFirstOf("AssetManager")
        out(name(manager))
        functions(manager)
        functions(FindFirstOf("CraftingRecipeGroupsSubsystem"))
        functions(FindFirstOf("OL_CharacterCustomizationSubsystem"))
    end)
end

local function clone()
    section("Clone CraftingRecipe", function()
        local original = assert(live(FindFirstOf("CraftingRecipe")), "none loaded")
        local copy = StaticConstructObject(original:GetClass(), original:GetOuter(),
            FName("ContentProbe_CraftingRecipe"), 0, 0, false, false, original)
        assert(live(copy), "the game did not create a copy")
        out("%s -> %s", name(original), name(copy))
        out("id %s -> %s", assetId(original), assetId(copy))
        out("output kept: %s", tostring(name(original.OutPutItem) == name(copy.OutPutItem)))
        out("inputs %d -> %d", #original.InputItems, #copy.InputItems)
        local found = false
        for _, listed in ipairs(listedRecipes()) do found = found or listed == name(copy) end
        out("copy in the asset manager's list: %s", tostring(found))
    end)
end

local function run(title, fn)
    save("\n" .. os.date("%Y-%m-%d %H:%M:%S") .. " " .. title)
    fn()
    print("[ContentProbe] Finished " .. title .. "\n")
end
RegisterKeyBind(Key.F8, function() ExecuteInGameThread(function() run("read", read) end) end)
RegisterKeyBind(Key.F9, function() ExecuteInGameThread(function() run("clone", clone) end) end)
local started = false
ModRef.OnUnload = api.onPlayerReady(function()
    if started then return end
    started = true
    ExecuteInGameThreadWithDelay(15000, function() run("read", read) end)
end)
print("[ContentProbe] Ready. The read starts 15 seconds after your gnome spawns.\n")
