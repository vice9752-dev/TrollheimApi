-- Remembers which unused game asset each custom item or building took over. Saves refer to the asset, so
-- the choices are written to a file and outlive the mod.
local source = debug.getinfo(1, "S").source:gsub("\\", "/")
local mods = source:match("^@(.*/)[^/]+/TrollheimAPI/slot_file%.lua$")

---@param name string File name in the runtime's folder.
---@param names string[] Never reorder or remove a name. The position decides where a new entry goes first.
---@param paths table<string, string> Asset path by name.
return function(name, names, paths)
    local slots = {names=names, paths=paths, mods=mods, path=mods and mods .. "TrollheimRuntime/" .. name}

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

    -- Every PC tries the slots in the same order, so the same mods usually get the same slots.
    function slots.order(key)
        local hash, result = 0, {}
        for i = 1, #key do hash = (hash * 31 + key:byte(i)) % 2147483647 end
        for i = 0, #slots.names - 1 do result[#result+1] = slots.names[(hash + i) % #slots.names + 1] end
        return result
    end

    return slots
end
