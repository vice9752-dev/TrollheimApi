-- Encode a host's mod list for PlayerController:ClientMessage and validate what a guest receives.
local json = require("TrollheimAPI.world_json")
local wire = {channel="TrollheimAPI", maxMods=64}
local protocol = "1"
-- A burst of reliable calls can overflow Unreal's channel buffer and drop the guest,
-- so a full list has to fit in far fewer than 256 messages.
local chunkSize, maxChunks = 1000, 32

function wire.validId(value)
    return type(value) == "string" and #value <= 64 and value:match("^[A-Za-z][A-Za-z0-9_%-]*$") ~= nil
end

-- These strings reach rich text widgets on another player's screen.
function wire.validText(value, limit)
    return type(value) == "string" and #value <= limit and value:find("%S") ~= nil and utf8.len(value) ~= nil
        and not value:find("[%c<>]") and not value:find("\194[\128-\159]") and not value:find("\226\128[\168-\174]")
end

function wire.validMod(mod)
    return type(mod) == "table" and wire.validId(mod.id) and wire.validText(mod.version, 32)
        and wire.validText(mod.label, 64)
end

function wire.pack(mods)
    local rows = json.array()
    for i, mod in ipairs(mods) do rows[i] = {mod.id, mod.version, mod.label} end
    -- Printable ASCII survives string conversion and can be split at any byte.
    return (json.encode(rows):gsub("[^\32-\36\38-\126]", function(c) return ("%%%02X"):format(c:byte()) end))
end

function wire.unpack(body)
    local rows = json.decode((body:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)))
    assert(type(rows) == "table" and not json.isObject(rows) and #rows <= wire.maxMods, "invalid mod list")
    local mods, seen = {}, {}
    for i, row in ipairs(rows) do
        assert(type(row) == "table", "invalid mod entry")
        local mod = {id=row[1], version=row[2], label=row[3]}
        assert(wire.validMod(mod), "invalid mod entry")
        assert(not seen[mod.id:lower()], "duplicate mod entry")
        seen[mod.id:lower()] = true
        mods[i] = mod
    end
    return mods
end

function wire.messages(token, body)
    local count = math.max(1, math.ceil(#body / chunkSize))
    assert(count <= maxChunks, "mod list is too large to send")
    local result = {}
    for i = 1, count do
        result[i] = ("%s %d %d %d %s"):format(protocol, token, i, count, body:sub((i-1)*chunkSize+1, i*chunkSize))
    end
    return result
end

-- Returns a function that accepts each message and yields the body once complete.
function wire.receiver()
    local token, count, parts
    return function(message)
        if type(message) ~= "string" or #message > chunkSize + 64 then token = nil; return end
        local version, id, index, total, chunk = message:match("^(%d+) (%d+) (%d+) (%d+) (.*)$")
        index, total = math.tointeger(tonumber(index)), math.tointeger(tonumber(total))
        if version ~= protocol or not index or not total or total < 1 or total > maxChunks then token = nil; return end
        if index == 1 then token, count, parts = id, total, {} end
        -- Reliable calls arrive in order. Anything else is a damaged list.
        if id ~= token or total ~= count or index ~= #parts + 1 then token = nil; return end
        parts[index] = chunk
        if index < total then return end
        token = nil
        return table.concat(parts)
    end
end

return wire
