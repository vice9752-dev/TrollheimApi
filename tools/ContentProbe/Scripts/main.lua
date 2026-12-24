-- Report how the running game stores and finds items, recipes, buildings and cosmetics.
-- F8 only reads. F9 clones one recipe and one building in memory without registering them.
-- Load a world you can afford to lose first. Results go to content-probe.txt in this mod's folder.
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")
local lines
local function out(format, ...)
    local text = select("#", ...) > 0 and format:format(...) or format
    lines[#lines+1] = text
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
    section("Buildings", function()
        for _, class in ipairs({"PlaceablePropDefinition", "PlaceableStructureDefinition"}) do
            each(class, 6, function(def) out("%s | id %s", name(def), assetId(def)) end)
        end
    end)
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
    for _, class in ipairs({"CraftingRecipe", "PlaceablePropDefinition"}) do
        section("Clone " .. class, function()
            local original = assert(live(FindFirstOf(class)), "none loaded")
            local copy = StaticConstructObject(original:GetClass(), original:GetOuter(),
                FName("ContentProbe_" .. class), 0, 0, false, false, original)
            assert(live(copy), "the game did not create a copy")
            out("%s -> %s", name(original), name(copy))
            out("id %s -> %s", assetId(original), assetId(copy))
            if class == "CraftingRecipe" then
                out("output kept: %s", tostring(name(original.OutPutItem) == name(copy.OutPutItem)))
                out("inputs %d -> %d", #original.InputItems, #copy.InputItems)
            end
            local listed = 0
            for _, other in ipairs(FindAllOf(class) or {}) do
                if other:GetAddress() == copy:GetAddress() then listed = listed + 1 end
            end
            out("copy found among loaded objects: %d", listed)
        end)
    end
end

local function run(fn)
    return function()
        ExecuteInGameThread(function()
            lines = {}
            fn()
            local file, reason = io.open(folder .. "/content-probe.txt", "a")
            if not file then print("[ContentProbe] " .. tostring(reason) .. "\n"); return end
            file:write(os.date("%Y-%m-%d %H:%M:%S"), "\n", table.concat(lines, "\n"), "\n\n")
            file:close()
        end)
    end
end
RegisterKeyBind(Key.F8, run(read))
RegisterKeyBind(Key.F9, run(clone))
print("[ContentProbe] Ready. F8 reads, F9 tests cloning.\n")
