package.loaded["TrollheimAPI.multiplayer_session"] = function() return function() end end
package.loaded["TrollheimAPI.cosmetics_session"] = function() return function() end end
package.loaded["TrollheimAPI.recipes_session"] = function() return function() end end
package.path = "Binaries/Win64/ue4ss/Mods/shared/?.lua;"..package.path
-- Run from the kit root with Lua 5.4.
local script = "Binaries/Win64/ue4ss/Mods/TrollheimRuntime/Scripts/main.lua"
local timers, delivered = {}, {}
local api = {hud={}}
function api.scope()
    local cleanups = {}
    return {
        defer=function(_, cleanup) cleanups[#cleanups+1] = cleanup end,
        close=function() for _, cleanup in ipairs(cleanups) do cleanup() end end
    }
end
function api.observe(options, sample)
    local timer = {options=options, sample=sample}
    timers[#timers+1] = timer
    return function() timer.stopped = true end
end
package.loaded.TrollheimAPI = api
package.loaded["TrollheimAPI.world_data"] = {bridge={}}
ModRef = {}
local id, owner, during = "TestObserver", 13, nil
TrollheimNativeObservers = {[id]=owner}
package.loadlib = function(path, symbol)
    assert(path:match("/TestObserver/dlls/main.dll$"))
    if symbol == "TrollheimObserveOptionsV1" then
        return function(generation)
            if generation ~= owner then return false end
            return 200 + generation, false, false, false, "", generation % 2 == 0
        end
    end
    assert(symbol == "TrollheimObserveFrameV1")
    return function(generation, ...)
        if generation ~= owner then return false end
        assert(select("#", ...) == (generation % 2 == 0 and 12 or 11))
        delivered[#delivered+1] = generation
        if during then during() end
        return generation == owner
    end
end
local frame = {session={phase="awaiting_world"}, worldChanged=true, playerChanged=true}
dofile(script)
local old = timers[1]
old.sample(frame)
owner = 14
old.sample(frame)
assert(old.stopped and #delivered == 1)
TrollheimRegisterObserverV1(id, owner)
TrollheimRegisterObserverV1(id, owner)
TrollheimRegisterObserverV1(id, 13)
assert(#timers == 2 and timers[2].options.alive)
old.sample(frame)
assert(#delivered == 1)
timers[2].sample(frame)

-- Replacement can happen inside the callback that still owns the old frame.
during = function()
    during, owner = nil, 15
    TrollheimRegisterObserverV1(id, owner)
end
timers[2].sample(frame)
assert(timers[2].stopped and #timers == 3 and not timers[3].stopped)
timers[2].sample(frame)
timers[3].sample(frame)
assert(table.concat(delivered, ",") == "13,14,14,15")

local retiredRegister, retiredUnload = TrollheimRegisterObserverV1, ModRef.OnUnload
owner = 16
TrollheimNativeObservers[id] = owner
dofile(script)
retiredUnload()
retiredRegister(id, owner)
assert(#timers == 4 and timers[3].stopped and not timers[4].stopped)
assert(TrollheimRegisterObserverV1 ~= nil)
timers[3].sample(frame)
timers[4].sample(frame)
assert(table.concat(delivered, ",") == "13,14,14,15,16")
ModRef.OnUnload()
assert(timers[4].stopped and TrollheimRegisterObserverV1 == nil)
print("Native observer replacement and runtime reload fixtures passed")
