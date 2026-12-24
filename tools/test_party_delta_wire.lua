package.loaded["TrollheimAPI.multiplayer_session"] = function() return function() end end
package.loaded["TrollheimAPI.cosmetics_session"] = function() return function() end end
package.loaded["TrollheimAPI.recipes_session"] = function() return function() end end
package.path = "Binaries/Win64/ue4ss/Mods/shared/?.lua;"..package.path
-- Run from the kit root with Lua 5.4.
local runtime = "Binaries/Win64/ue4ss/Mods/TrollheimRuntime/Scripts/main.lua"
local options, sample, wire, stopped
local observer = {hud={}, scope=dofile("Binaries/Win64/ue4ss/Mods/shared/TrollheimAPI/scope.lua")}
function observer.observe(opts, callback)
    options, sample = opts, callback
    return function() stopped = true end
end
package.loaded.TrollheimAPI = observer
package.loaded["TrollheimAPI.world_data"] = {bridge={}}
TrollheimNativeObservers = {PartyTest=31}
ModRef = {}
local deltasRequested = true
package.loadlib = function(_, symbol)
    if symbol=="TrollheimObserveOptionsV1" then
        return function(generation)
            assert(generation==31)
            return 500,false,false,false,"",false,true,false,true,false,deltasRequested
        end
    end
    assert(symbol=="TrollheimObserveFrameV1")
    return function(generation, ...)
        assert(generation==31)
        wire=table.pack(...)
        return true
    end
end
local f={session={phase="ready"},worldChanged=false,playerChanged=false,partyChanged=true,
         players={{name="Existing",id=12,isLocal=true}}}
dofile(runtime)
assert(options.partyDeltas and options.partyChanges)
sample(f)
assert(wire.n==22 and wire[12]==1 and wire[13]==-1 and wire[14]==0 and wire[15]=="Existing")
f.partyChanged, f.partyDeltas = false, {joined={},left={}}
sample(f)
assert(wire.n==22 and wire[12]==0 and wire[13]==0 and wire[14]==0)
f.partyChanged=true
f.partyDeltas={joined={{name="Moss",isLocal=false},{name="Moss",id=0}},left={{name="Birch",id=31,isLocal=true}}}
sample(f)
assert(wire.n==31 and wire[13]==2 and wire[14]==1)
assert(wire[15]=="Moss" and wire[16]==-1 and wire[17]==0)
assert(wire[18]=="Moss" and wire[19]==0 and wire[20]==-1)
assert(wire[21]=="Birch" and wire[22]==31 and wire[23]==1 and wire[24]=="Existing")
ModRef.OnUnload()
assert(stopped)
deltasRequested=false
dofile(runtime)
sample(f)
assert(wire.n==20 and wire[13]=="Existing")
ModRef.OnUnload()
print("Native party delta encoding and opt-out frame shape passed")
