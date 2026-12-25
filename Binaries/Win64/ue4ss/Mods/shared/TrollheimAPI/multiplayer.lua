local wire = require("TrollheimAPI.multiplayer_wire")
local json = require("TrollheimAPI.world_json")
local core = require("TrollheimAPI.core")
local multiplayer = {}
local storage = "TrollheimAPI/1/multiplayer/"

-- Shared variables stay strings for their lifetime. An empty string retires a slot.
local function put(key, value) ModRef:SetSharedVariable(storage .. key, value) end
local function get(key)
    local value = ModRef:GetSharedVariable(storage .. key)
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

---@class TrollheimMultiplayerMod
---@field id string Installed mod folder name.
---@field version string
---@field label? string Name shown to players. Defaults to the ID.

---@class TrollheimModIssue
---@field kind 'missing'|'version'|'extra'
---@field id string
---@field label string
---@field host? string Version on the host.
---@field mine? string Version on this PC.

local function ids()
    local result = {}
    for id in (get("index") or ""):gmatch("%S+") do result[#result+1] = id end
    return result
end

local function writeIndex(list)
    table.sort(list)
    put("index", table.concat(list, " "))
end

-- Declare a mod that everyone in a lobby should have. Declaring an ID again replaces it.
---@param mod TrollheimMultiplayerMod
---@return fun() withdraw
function multiplayer.declare(mod)
    assert(type(mod) == "table", "expected a mod declaration")
    for key in pairs(mod) do
        assert(key == "id" or key == "version" or key == "label", "unknown declaration field: " .. tostring(key))
    end
    local entry = {id=mod.id, version=mod.version, label=mod.label == nil and mod.id or mod.label}
    assert(wire.validId(entry.id), "expected the installed mod folder name as id")
    assert(wire.validText(entry.version, 32), "expected a single-line version of up to 32 bytes")
    assert(wire.validText(entry.label, 64), "expected a single-line label of up to 64 bytes")
    local key = entry.id:lower()
    local list, known = ids(), false
    for _, id in ipairs(list) do known = known or id == key end
    assert(known or #list < wire.maxMods, "too many multiplayer mods declared")
    -- The serial tells a reloaded mod's declaration apart from the one it replaced.
    local serial = (tonumber(get("serial")) or 0) + 1
    put("serial", tostring(serial))
    entry.serial = serial
    put("mod/" .. key, json.encode(entry))
    if not known then list[#list+1] = key; writeIndex(list) end
    return function()
        local current = get("mod/" .. key)
        if not current or json.decode(current).serial ~= serial then return end
        local rest = {}
        for _, id in ipairs(ids()) do if id ~= key then rest[#rest+1] = id end end
        writeIndex(rest)
        put("mod/" .. key, "")
    end
end

---@return TrollheimMultiplayerMod[] mods Declarations on this PC, ordered by ID.
function multiplayer.mods()
    local result = {}
    for _, id in ipairs(ids()) do
        local entry = get("mod/" .. id)
        if entry then
            entry = json.decode(entry)
            result[#result+1] = {id=entry.id, version=entry.version, label=entry.label}
        end
    end
    return result
end

-- Versions match only when their text is identical.
---@param host TrollheimMultiplayerMod[]
---@param mine TrollheimMultiplayerMod[]
---@return TrollheimModIssue[]
function multiplayer.compare(host, mine)
    local installed, result = {}, {missing={}, version={}, extra={}}
    for _, mod in ipairs(mine) do installed[mod.id:lower()] = mod end
    local function add(kind, mod, hostVersion, myVersion)
        local list = result[kind]
        list[#list+1] = {kind=kind, id=mod.id, label=mod.label or mod.id, host=hostVersion, mine=myVersion}
    end
    for _, mod in ipairs(host) do
        local key = mod.id:lower()
        local own = installed[key]
        installed[key] = nil
        if not own then add("missing", mod, mod.version)
        elseif own.version ~= mod.version then add("version", mod, mod.version, own.version) end
    end
    for _, mod in pairs(installed) do add("extra", mod, nil, mod.version) end
    local issues = {}
    for _, kind in ipairs({"missing", "version", "extra"}) do
        table.sort(result[kind], function(a, b) return a.id:lower() < b.id:lower() end)
        for _, issue in ipairs(result[kind]) do issues[#issues+1] = issue end
    end
    return issues
end

-- The runtime publishes a guest's result here for the settings menu and other mods.
function multiplayer._publish(issues)
    if not issues or #issues == 0 then
        if get("issues") then put("issues", "") end
        if not issues and get("accepted") then put("accepted", "") end
        return
    end
    local body = json.encode(issues)
    if get("issues") ~= body then put("issues", body) end
    return body
end
function multiplayer._accepted(body) return get("accepted") == body end

-- Differences from the current host. Nil when there are none or this PC is hosting.
---@return TrollheimModIssue[]?
---@return boolean? accepted Whether the player chose to stay.
function multiplayer.issues()
    local body = get("issues")
    if not body then return nil end
    return json.decode(body), get("accepted") == body
end

-- The runtime keeps a code for the places its custom content took. Saves refer to those, so two PCs with
-- the same mods can still show each other's items as something else.
local code
---@param value? string|false False when there is no custom content.
function multiplayer._places(value)
    if value ~= nil then code = value or nil end
    return code
end

function multiplayer.stay()
    local body = get("issues")
    if body then put("accepted", body) end
end

-- Disconnect a guest and return to the main menu. Hosts keep their world.
---@return boolean? accepted
---@return string? error
function multiplayer.leave()
    if not IsInGameThread() then return nil, "Leaving requires the game thread" end
    local ok, result, reason = pcall(function()
        local world = core.api.world()
        local state = world and core.live(world.GameState)
        local controller = world and core.api.controller(world)
        if not state or not controller then return nil, "No multiplayer game to leave" end
        if state:HasAuthority() then return nil, "Only a guest can leave this way" end
        controller:ClientReturnToMainMenuWithTextReason(FText("You left because of a mod mismatch."))
        return true
    end)
    if not ok then return nil, tostring(result) end
    return result, reason
end

function multiplayer.describe(issue)
    if issue.kind == "missing" then return ("Missing: %s %s"):format(issue.label, issue.host) end
    if issue.kind == "version" then
        return ("Different version: %s (host %s, yours %s)"):format(issue.label, issue.host, issue.mine)
    end
    return ("Host doesn't have: %s %s"):format(issue.label, issue.mine)
end

return multiplayer
