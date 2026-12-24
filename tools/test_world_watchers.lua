-- Run from the kit root with Lua 5.4.
package.loaded["TrollheimAPI.multiplayer_session"] = function() return function() end end
package.loaded["TrollheimAPI.cosmetics_session"] = function() return function() end end
package.loaded["TrollheimAPI.recipes_session"] = function() return function() end end
local mods = "Binaries/Win64/ue4ss/Mods/"
package.path = mods .. "shared/?.lua;" .. package.path
local script = mods .. "TrollheimRuntime/Scripts/main.lua"
local api = {hud={}, scope=dofile(mods .. "shared/TrollheimAPI/scope.lua")}
package.loaded.TrollheimAPI = api
ModRef = {}

local active, listeners, delivered, loads = {}, {}, {}, 0
local bridge = {}
package.loaded["TrollheimAPI.world_data"] = {bridge=bridge}
function bridge.watch(id, callback)
    local entry = {id=id, callback=callback}
    listeners[#listeners+1] = entry
    function entry.close()
        if entry.closed then return end
        entry.closed = true
        if entry.entered then callback("leave") end
    end
    function entry.enter()
        if not callback("active") then entry.close(); return end
        if not entry.entered then
            entry.entered = true
            if not callback("enter", "test-world") then entry.close() end
        end
    end
    return entry.close
end

local replacing
package.loadlib = function(path, export)
    local id = assert(path:match("/([%w_]+)/dlls/main.dll$"))
    assert(export == "TrollheimWorldDataWatchV1")
    loads = loads + 1
    return function(generation, op, token)
        if active[id] ~= generation then return false end
        if op == "active" then return true end
        if op == "enter" then assert(token == "test-world") end
        delivered[#delivered+1] = id .. generation .. op
        if replacing and op == "enter" then replacing() end
        return active[id] == generation
    end
end

dofile(script)
assert(loads == 0 and #listeners == 0)
active.Late = 1
TrollheimRegisterWorldDataV1("Late", 1)
TrollheimRegisterWorldDataV1("Late", 1)
assert(loads == 1 and #listeners == 1)
listeners[1].enter()
active.Late = 2
TrollheimRegisterWorldDataV1("Late", 2)
TrollheimRegisterWorldDataV1("Late", 1)
assert(listeners[1].closed and #listeners == 2)
replacing = function()
    replacing, active.Late = nil, 3
    TrollheimRegisterWorldDataV1("Late", 3)
end
listeners[2].enter()
assert(listeners[2].closed and #listeners == 3 and not listeners[3].closed)
listeners[3].enter()
assert(table.concat(delivered, ",") == "Late1enter,Late2enter,Late3enter")
active.Late = nil
listeners[3].enter()
assert(listeners[3].closed)

local retired, unload = TrollheimRegisterWorldDataV1, ModRef.OnUnload
active.Startup = 7
TrollheimNativeWorldData = {Startup=7, Gone=5}
dofile(script)
assert(TrollheimNativeWorldData == nil and #listeners == 4)
unload()
retired("Startup", 7)
assert(TrollheimRegisterWorldDataV1 ~= retired and not listeners[4].closed)
listeners[4].enter()
ModRef.OnUnload()
assert(listeners[4].closed and TrollheimRegisterWorldDataV1 == nil)
assert(delivered[#delivered] == "Startup7leave")
print("Late native world-data watcher registration, replacement, retirement and reload passed")
