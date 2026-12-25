-- Run in Lua 5.4 from the kit root. Checks what the LobbyTest mod flags on each PC.
package.path = "Binaries/Win64/ue4ss/Mods/shared/?.lua;" .. package.path
package.loaded.UEHelpers = {}
local realOpen, realPrint, loaded = io.open, print, package.loaded.TrollheimAPI
print = function() end
local function start(role)
    local values, keys, lines, timers = {}, {}, {}, {}
    ModRef = {GetSharedVariable=function(_, k) return values[k] end, SetSharedVariable=function(_, k, v) values[k] = v end}
    package.loaded["TrollheimAPI.multiplayer"] = nil
    local multiplayer = require("TrollheimAPI.multiplayer")
    local game = {IsValid=function() return true end, HasAuthority=function() return role == "host" end, PlayerArray={1, 2}}
    package.loaded.TrollheimAPI = {multiplayer=multiplayer, world=function() return {GameState=game} end}
    Key = {F8="F8", F9="F9"}
    function RegisterKeyBind(key, fn) keys[key] = fn end
    function ExecuteInGameThread(fn) fn() end
    function ExecuteInGameThreadWithDelay(_, fn) timers[#timers+1] = fn end
    local function named(text) return {IsValid=function() return true end, GetFName=function() return {ToString=function() return text end} end} end
    function FindAllOf()
        local definition = named("Default__Tile_BirdsNest_C")
        definition.DisplayName = {ToString=function() return "Camp Table" end}
        local prop = named("Prop")
        prop.PlaceableDefinition, prop.MainMesh = definition, named("Mesh")
        prop.MainMesh.StaticMesh = named("SM_Table_1x1_01")
        return {prop, prop}
    end
    io.open = function(path, mode)
        if path:find("host.txt", 1, true) then return role == "host" and {close=function() end} or nil end
        if not path:find("lobby-test.txt", 1, true) then return realOpen(path, mode) end
        return {write=function(_, ...) lines[#lines+1] = table.concat({...}) end, close=function() end}
    end
    dofile("tools/LobbyTest/Scripts/main.lua")
    return {multiplayer=multiplayer, keys=keys, mods=multiplayer.mods, lines=lines,
        tick=function() table.remove(timers)() end, text=function() return table.concat(lines) end}
end
local host = start("host")
local hostMods = host.mods()
host.keys.F8()
local hostMatching = host.mods()
local guest = start("guest")
local function kinds(list)
    local names = {}
    for _, issue in ipairs(guest.multiplayer.compare(list, guest.mods())) do names[#names+1] = issue.kind end
    return table.concat(names, " ")
end
assert(kinds(hostMods) == "missing version extra", kinds(hostMods))
guest.multiplayer._publish(guest.multiplayer.compare(hostMods, guest.mods()))
guest.tick()
assert(guest.text():find("guest | 2 players | 3 differences: missing LobbyTestMissing", 1, true), guest.text())
guest.multiplayer.stay(); guest.tick()
assert(guest.text():find("chose Stay", 1, true))
guest.keys.F9()
assert(guest.text():find("2 x 'Camp Table' with mesh SM_Table_1x1_01", 1, true) and not guest.text():find("FAILED"), guest.text())
guest.keys.F8()
assert(kinds(hostMatching) == "", "the lists still differ after F8")
guest.keys.F8()
assert(kinds(hostMods) == "missing version extra")
ModRef.OnUnload()
assert(#guest.mods() == 0)
print, io.open, package.loaded.TrollheimAPI = realPrint, realOpen, loaded
package.loaded["TrollheimAPI.multiplayer"] = nil
