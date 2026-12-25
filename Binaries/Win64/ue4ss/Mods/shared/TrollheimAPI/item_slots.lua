-- Saves store an item as the path of its game asset. Lua cannot add assets, so each custom item takes
-- over one that the developers switched off and renamed to "DEPRECATED". An item must keep its asset for
-- as long as a save may hold it, so the choices are written to a file and outlive the mod.
local slots = {}
local source = debug.getinfo(1, "S").source:gsub("\\", "/")
local mods = source:match("^@(.*/)[^/]+/TrollheimAPI/item_slots%.lua$")
slots.mods = mods
slots.path = mods and mods .. "TrollheimRuntime/item-slots.txt"

local folders = {
    Refined={"Brick", "CharredWood", "Cloth", "CoarseNettleFiber", "CuredFirTwig", "FineNettleFiber",
        "MooseFur_Cloth", "StrippedFiber", "StrongRope", "Wood", "Yarn"},
    Boiled={"WoodAshLye"},
    Crafted={"PinePitchGlue"},
    Ammo={"PureWaterArrow", "SleepArrow", "SlowingArrow", "SmokeArrow", "SoundArrow"},
    ["Wielded/Throwable"]={"DazzleCharge", "DozeCharge", "PureWaterCharge", "SlowingCharge", "SmokeCharge"},
    ["Wielded/Instrument"]={"HandWhistle"},
    Wielded={"Bucket", "FlintShard", "KrisSword", "OffensiveShield"}
}
-- Never reorder or remove a name. The position decides where a new item goes first.
slots.names, slots.paths = {}, {}
for folder, names in pairs(folders) do
    for _, short in ipairs(names) do
        local name = "Item_" .. short
        slots.names[#slots.names+1] = name
        slots.paths[name] = "/Game/Data/Item/" .. folder .. "/" .. name .. "." .. name
    end
end
table.sort(slots.names)

---@return table<string, string> saved Slot name by item key.
function slots.load()
    local file, reason, code = io.open(assert(slots.path, "cannot locate the runtime folder"), "r")
    if not file and code == 2 then file, reason, code = io.open(slots.path .. ".bak", "r") end
    if not file then
        assert(code == 2, reason)
        return {}
    end
    local text = file:read("a")
    file:close()
    local saved, used = {}, {}
    for line in assert(text, "cannot read item-slots.txt"):gmatch("[^\r\n]+") do
        local key, name = line:match("^(%S+) (%S+)$")
        -- Guessing would turn saved items into other items.
        assert(key and slots.paths[name] and not saved[key] and not used[name], "item-slots.txt is damaged: " .. line)
        saved[key], used[name] = name, true
    end
    return saved
end

function slots.save(saved)
    local lines = {}
    for key, name in pairs(saved) do lines[#lines+1] = key .. " " .. name end
    table.sort(lines)
    local temp, backup = slots.path .. ".tmp", slots.path .. ".bak"
    local file = assert(io.open(temp, "w"))
    local ok, reason = file:write(table.concat(lines, "\n"), "\n")
    local closed, why = file:close()
    assert(ok and closed, reason or why)
    os.remove(backup)
    os.rename(slots.path, backup)
    assert(os.rename(temp, slots.path))
end

-- Every PC tries the slots in the same order, so the same mods usually get the same slots.
function slots.order(key)
    local hash, result = 0, {}
    for i = 1, #key do hash = (hash * 31 + key:byte(i)) % 2147483647 end
    for i = 0, #slots.names - 1 do result[#result+1] = slots.names[(hash + i) % #slots.names + 1] end
    return result
end

return slots
