-- For a two-player test of the multiplayer mod checks. It flags different made-up mods on the host and the
-- guest, so the guest should see one missing mod, one different version and one extra mod. F8 on both PCs
-- makes the lists match. F9 writes a snapshot. Everything goes to lobby-test.txt in this folder.
-- The host's copy has a file named host.txt next to enabled.txt.
local api = require("TrollheimAPI")
local folder = debug.getinfo(1, "S").source:sub(2):gsub("\\", "/"):match("^(.*)/Scripts/[^/]+$")
local marker = io.open(folder .. "/host.txt", "r")
if marker then marker:close() end
local role = marker and "host" or "guest"
local differing = {
    host={{id="LobbyTestMissing", version="1.0.0", label="Test A (guest lacks it)"},
        {id="LobbyTestVersion", version="2.0.0", label="Test B (other version)"}},
    guest={{id="LobbyTestVersion", version="1.0.0", label="Test B (other version)"},
        {id="LobbyTestExtra", version="1.0.0", label="Test C (host lacks it)"}}
}
local same = {{id="LobbyTestVersion", version="2.0.0", label="Test B (other version)"}}

local function out(text, ...)
    text = select("#", ...) > 0 and text:format(...) or text
    print("[LobbyTest] " .. text .. "\n")
    local file = io.open(folder .. "/lobby-test.txt", "a")
    if file then file:write(os.date("%H:%M:%S "), text, "\n"); file:close() end
end
local function guarded(title, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then out("FAILED %s: %s", title, tostring(result)) end
    return ok and result or nil
end
local function live(object) return object and object:IsValid() and object or nil end

local withdraw, matching = {}, true
local function switch()
    for _, undo in ipairs(withdraw) do undo() end
    withdraw, matching = {}, not matching
    for i, mod in ipairs(matching and same or differing[role]) do withdraw[i] = api.multiplayer.declare(mod) end
    out("The test mods now %s", matching and "MATCH" or "DIFFER")
end

-- No player names are written, so the file can be shared.
local function state()
    local world = api.world()
    local game = world and live(world.GameState)
    if not game then return "loading" end
    local issues, accepted = api.multiplayer.issues()
    local rows = {}
    for _, issue in ipairs(issues or {}) do rows[#rows+1] = issue.kind .. " " .. issue.id end
    return ("%s | %d players | %d differences%s%s"):format(game:HasAuthority() and "hosting or in the menu" or "guest",
        #game.PlayerArray, #rows, #rows > 0 and ": " .. table.concat(rows, ", ") or "", accepted and " | chose Stay" or "")
end

local function snapshot()
    out("Snapshot: %s", state())
    for _, mod in ipairs(api.multiplayer.mods()) do out("  flagged here: %s %s", mod.id, mod.version) end
    local counts = {}
    for _, prop in ipairs(FindAllOf("PlaceableProp") or {}) do
        local definition = live(prop) and live(prop.PlaceableDefinition)
        if definition and definition:GetFName():ToString():find("BirdsNest", 1, true) then
            local mesh = live(prop.MainMesh) and live(prop.MainMesh.StaticMesh)
            local name = ("'%s' with mesh %s"):format(definition.DisplayName:ToString(), mesh and mesh:GetFName():ToString() or "none")
            counts[name] = (counts[name] or 0) + 1
        end
    end
    if not next(counts) then out("  no Camp Tables nearby") end
    for name, count in pairs(counts) do out("  %d x %s", count, name) end
end

local last
local function watch()
    ExecuteInGameThreadWithDelay(1000, function()
        local now = guarded("watch", state)
        if now and now ~= last then last = now; out(now) end
        if now then watch() end
    end)
end
out("--- %s started as %s", os.date("%Y-%m-%d"), role)
switch()
RegisterKeyBind(Key.F8, function() ExecuteInGameThread(function() guarded("F8", switch) end) end)
RegisterKeyBind(Key.F9, function() ExecuteInGameThread(function() guarded("F9", snapshot) end) end)
watch()
ModRef.OnUnload = function() for _, undo in ipairs(withdraw) do undo() end end
