-- Remembers which asset each custom item or building took over, a new place or an unused one of the game.
-- Saves refer to the asset, so the choices are written to a file and outlive the mod.
local live = require("TrollheimAPI.core").live
local places = require("TrollheimAPI.new_places")
local source = debug.getinfo(1, "S").source:gsub("\\", "/")
local mods = source:match("^@(.*/)[^/]+/TrollheimAPI/slot_file%.lua$")

---@param name string File name in the runtime's folder.
---@param names string[] Never reorder or remove a name. The position decides where a new entry goes first.
---@param paths table<string, string> Asset path by name.
---@param new table<string, table> The list in new_places.lua for each kind of asset.
return function(name, names, paths, new)
    -- old: the game's unused assets. names: all of them. fresh: tells the new places apart.
    local slots = {old=names, names={table.unpack(names)}, paths=paths, fresh={}, mods=mods,
        path=mods and mods .. "TrollheimRuntime/" .. name}
    for _, list in pairs(new) do
        for _, place in ipairs(list.names) do
            slots.names[#slots.names+1], slots.fresh[place], paths[place] = place, true, list.paths[place]
        end
    end

    -- Saves list every backpack square an item covers, so an item's size is kept with its slot.
    ---@return table<string, string> saved Slot name by "mod/id" key.
    ---@return table<string, string> sizes Size such as "2x1" by key, where it is known.
    function slots.load()
        local file, reason, code = io.open(assert(slots.path, "cannot locate the runtime folder"), "r")
        if not file and code == 2 then file, reason, code = io.open(slots.path .. ".bak", "r") end
        if not file then
            assert(code == 2, reason)
            return {}, {}
        end
        local text = file:read("a")
        file:close()
        local saved, sizes, used = {}, {}, {}
        for line in assert(text, "cannot read " .. name):gmatch("[^\r\n]+") do
            local key, slot, size = line:match("^(%S+) (%S+) ?(%S*)$")
            -- Guessing would turn saved things into others.
            assert(key and slots.paths[slot] and not saved[key] and not used[slot]
                and (size == "" or size:find("^[1-9]%d?x[1-9]%d?$")), name .. " is damaged: " .. line)
            saved[key], used[slot] = slot, true
            if size ~= "" then sizes[key] = size end
        end
        return saved, sizes
    end

    function slots.save(saved, sizes)
        local lines = {}
        for key, slot in pairs(saved) do
            local size = sizes and sizes[key]
            lines[#lines+1] = key .. " " .. slot .. (size and " " .. size or "")
        end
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

    -- Every PC tries the slots in the same order, so the same mods usually get the same slots. The new
    -- places come first: there are more of them, and no game update takes them back.
    ---@param kind string Key in new.
    ---@param installed boolean Whether the game has the new places.
    function slots.order(key, kind, installed)
        local hash, result = places.hash(key), {}
        for _, list in ipairs({installed and new[kind].names or {}, names}) do
            for i = 0, #list - 1 do result[#result+1] = list[(hash + i) % #list + 1] end
        end
        return result
    end

    -- The new places come as files of their own, which can be missing.
    function slots.installed(api, kind)
        return live(api.assets.blueprintClass(paths[new[kind].names[1]])) ~= nil
    end

    -- Tells whether saves may hold something from this file, even if no mod adds it now.
    ---@param fresh? boolean Only look for new places.
    function slots.remembers(fresh)
        local ok, saved = pcall(slots.load)
        for _, slot in pairs(ok and saved or {}) do
            if not fresh or slots.fresh[slot] then return true end
        end
        return false
    end

    return slots
end
