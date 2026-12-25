-- Clears broken squares from your own backpack. An item covers several squares, and each of them names the
-- square of its top left corner. If an item is dropped after its size changed, some squares can stay behind
-- and point to a corner that is gone. Players can't drop those.
-- F8 writes every square to backpack-repair.txt and clears only the broken ones. Use it as the host, after a backup.
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")

local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[BackpackRepair] " .. text .. "\n")
    local file = io.open(folder .. "/backpack-repair.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function live(object) return object and object:IsValid() and object or nil end

-- Returns every used square, and those whose corner no longer holds the same item.
local function read(bag)
    local squares, broken, valid = {}, {}, {}
    bag.InventoryList.Entries:ForEach(function(i, value)
        local entry = value:get()
        local instance = live(entry.Instance)
        if instance then
            squares[i - 1] = {index=i - 1, corner=entry.TopLeftIndex, count=entry.StackCount, instance=instance,
                address=instance:GetAddress(), name=instance.ItemDefinition:GetFName():ToString()}
        end
    end)
    for _, square in pairs(squares) do
        local corner = squares[square.corner]
        if corner and corner.address == square.address and corner.corner == corner.index then valid[square.address] = true
        else broken[#broken+1] = square end
    end
    table.sort(broken, function(a, b) return a.index < b.index end)
    return squares, broken, valid
end

local function show(title, bag)
    local squares, broken, valid = read(bag)
    local count = 0
    for _ in pairs(squares) do count = count + 1 end
    out("%s: %d used squares, %d broken", title, count, #broken)
    for _, square in ipairs(broken) do
        out("  square %d: %s x%d, corner %d", square.index, square.name, square.count, square.corner)
    end
    return broken, valid
end

local function repair()
    local player = live(FindFirstOf("PlayerController"))
    for _, controller in ipairs(FindAllOf("PlayerController") or {}) do
        if live(controller) and controller:IsLocalController() then player = controller end
    end
    local pawn = assert(player and live(player.Pawn), "you are not in a world")
    assert(pawn:HasAuthority(), "only the host can repair a backpack")
    local bag = assert(api.components.backpack(pawn), "found no backpack")
    local broken, valid = show("before", bag)
    if #broken == 0 then return end
    -- Ask the game first. Skip items that also have good squares, so nothing usable is removed.
    local asked = {}
    for _, square in ipairs(broken) do
        if not valid[square.address] and not asked[square.address] then
            asked[square.address] = true
            local ok, result = pcall(function() return bag:RemoveItemByInstance(square.instance, square.count) end)
            out("  game removed %s: %s", square.name, ok and tostring(result) or "error " .. tostring(result))
        end
    end
    broken = show("after asking the game", bag)
    if #broken == 0 then return end
    -- Otherwise write what the game keeps in an empty square.
    local empty = {}
    for _, square in ipairs(broken) do empty[square.index + 1] = true end
    bag.InventoryList.Entries:ForEach(function(i, value)
        if not empty[i] then return end
        local entry = value:get()
        entry.Instance, entry.StackCount, entry.TopLeftIndex = nil, -1, -1
    end)
    show("after emptying the squares", bag)
end

RegisterKeyBind(Key.F8, function()
    ExecuteInGameThread(function()
        local ok, reason = pcall(repair)
        if not ok then out("FAILED: %s", tostring(reason)) end
    end)
end)
out("--- %s started", os.date("%Y-%m-%d"))
