-- Run from the kit root with Lua 5.4.
package.loaded["TrollheimAPI.multiplayer_session"] = function() return function() end end
package.loaded["TrollheimAPI.cosmetics_session"] = function() return function() end end
package.loaded["TrollheimAPI.recipes_session"] = function() return function() end end
local base = "Binaries/Win64/ue4ss/Mods/"
package.path = base .. "shared/?.lua;" .. package.path
local shared = base .. "shared/TrollheimAPI/"
local callbacks, cancelled = {}, {}
function LoopInGameThreadWithDelay(interval, callback)
    assert(interval == 500)
    callbacks[#callbacks+1] = callback
    return #callbacks
end
function CancelDelayedAction(id)
    assert(not cancelled[id])
    cancelled[id] = true
end

local slots = {}
local function object(id)
    local o = {GetAddress = function() return id end, IsValid = function(self) return not self.expired end}
    slots[id] = o
    return o
end
local kismet = object(-1)
function StaticFindObject(path)
    if path == "/Script/Engine.Default__KismetSystemLibrary" then return kismet end
end
function kismet:Conv_ObjectToSoftObjectReference(o)
    return {GetWeakPtr=function() return {Get=function()
        if slots[o:GetAddress()] == o then return o end
    end} end}
end
local world, controller, pawn, movement = object(1), object(2), object(3), object(4)
world.GameState = {IsValid=function() return true end, HasAuthority=function() return false end}
local session = {phase="awaiting_world"}
local pack, generated
local reads = {inventory=0, party=0, map=0, movement=0}
local api = {
    session = function() return session end,
    inventory = {summary=function(p)
        assert(p == session.pawn)
        reads.inventory = reads.inventory + 1
        return pack
    end},
    players = {list=function(w)
        assert(w == world)
        reads.party = reads.party + 1
        return {{name="Local", position={X=0,Y=1,Z=2}, id=0, isLocal=true}, {name="Remote", isLocal=false}}
    end},
    map = {manager=function(w, c)
        assert(w == world and c == controller)
        reads.map = reads.map + 1
        return {IsGenerated=function() return generated end,
            GetUVPositionFromWorldLocation=function(_, p) return {X=p.X,Y=p.Y} end}
    end},
    components = {movement=function(p)
        assert(p == session.pawn)
        reads.movement = reads.movement + 1
        return movement
    end}
}
package.loaded.UEHelpers = {}
package.loaded["TrollheimAPI.core"] = dofile(shared .. "core.lua")
package.loaded["TrollheimAPI.gameplay"] = api
package.loaded["TrollheimAPI.lifecycle"] = true
api.scope = dofile(shared .. "scope.lua")
api.observe = dofile(shared .. "observe.lua")
assert(not pcall(api.observe, {components={"unknown"}}, function() end))
assert(not pcall(api.observe, {intervalMs=0}, function() end))

local frame
local stop = api.observe({}, function(f) frame = f end)
callbacks[1]()
assert(frame.worldChanged and frame.playerChanged and frame.authority == nil)
callbacks[1]()
assert(not frame.worldChanged and not frame.playerChanged)
session = {world=world, controller=controller, pawn=pawn, phase="ready"}
callbacks[1]()
assert(frame.worldChanged and frame.playerChanged and frame.authority == false)
assert(not frame.players and not frame.inventory and not frame.components)
for _, n in pairs(reads) do assert(n == 0) end
session.pawn = object(5)
callbacks[1]()
assert(not frame.worldChanged and frame.playerChanged)
-- The previous raw wrapper still reports valid when a pawn reuses its address.
session.pawn = object(5)
callbacks[1]()
assert(not frame.worldChanged and frame.playerChanged)
world = object(1)
world.GameState = {IsValid=function() return true end, HasAuthority=function() return false end}
session.world = world
callbacks[1]()
assert(frame.worldChanged and frame.playerChanged)
callbacks[1]()
assert(not frame.worldChanged and not frame.playerChanged)
stop()
stop()
assert(cancelled[1])

-- Exercise the complete Lua side of the native host with a simulated DLL.
package.loaded.TrollheimAPI = api
api.hud = {notify=function() end}
package.loaded["TrollheimAPI.world_data"] = {bridge={call=function() end}}
ModRef = {}
TrollheimNativeObservers = {PartyTest=true}
local args, accept, requestAlive, requestTime, requestParty, requestQuests = {}, true, false, false, false, false
package.loadlib = function(path, name)
    assert(path:match("/PartyTest/dlls/main.dll$"))
    if name == "TrollheimObserveOptionsV1" then
        return function()
            if requestAlive then return 500, true, false, true, "movement", true, true, requestTime, requestParty, requestQuests end
            return 500, true, false, true, "movement"
        end
    end
    assert(name == "TrollheimObserveFrameV1")
    return function(...) args = table.pack(...); return accept end
end
dofile(base .. "TrollheimRuntime/Scripts/main.lua")
callbacks[2]()
assert(args.n == 24 and args[7] == 0 and args[8] == false and args[12] == 4)
assert(args[13] == "Local" and args[14] == 0 and args[17] == false)
assert(args[19] == "Remote" and args[20] == false and args[24] == false)
pack, generated = {count=0, weight=12, full=false}, true
callbacks[2]()
assert(args[8] and args[9] == 0 and args[10] == 12 and args[11] == false)
assert(args[17] == 0 and args[18] == 1 and args[23] == false)
session = {phase="awaiting_world"}
callbacks[2]()
assert(args.n == 12 and args[2] and args[3] and args[4] == 0 and args[7] == -1)
for _, n in pairs(reads) do assert(n == 2) end
accept = false
callbacks[2]()
assert(cancelled[2])
ModRef.OnUnload()

local steady = 0
local stopSteady = api.observe({}, function() steady = steady + 1 end)
api.observe({}, function() error("fixture callback") end)
callbacks[4]()
callbacks[3]()
assert(cancelled[4] and not cancelled[3] and steady == 1)
stopSteady()

local dead, checks = false, 0
function pawn:GetIsDead()
    checks = checks + 1
    return dead
end
session = {world=world, controller=controller, pawn=pawn, phase="ready"}
local stopDefault = api.observe({}, function(f) assert(f.alive == nil) end)
callbacks[5]()
stopDefault()
assert(checks == 0)

accept, requestAlive = true, true
dofile(base .. "TrollheimRuntime/Scripts/main.lua")
callbacks[6]()
assert(args.n == 29 and args[12] == 1 and args[13] == 4 and args[14] == "Local")
assert(args[20] == 0 and args[21] == 1 and args[22] == "Remote" and args[28] == -1 and args[29] == 0)
dead = true
callbacks[6]()
assert(args[12] == 0 and not args[3])
dead = false
callbacks[6]()
assert(args[12] == 1 and not args[3] and checks == 3)
session = {phase="awaiting_world"}
callbacks[6]()
assert(args.n == 13 and args[12] == -1 and args[13] == 0 and checks == 3)
ModRef.OnUnload()
assert(cancelled[6])

local timeCalls, time = 0, nil
api.time = {snapshot=function(w) assert(w == world); timeCalls = timeCalls + 1; return time end}
requestTime = true
dofile(base .. "TrollheimRuntime/Scripts/main.lua")
callbacks[7]()
assert(args[13] == -1 and args.n == 16 and timeCalls == 0)
session = {world=world, controller=controller, pawn=pawn, phase="ready"}
callbacks[7]()
assert(args[13] == -1 and args[16] == 4 and args[17] == "Local")
time = {fraction=0, daysPassed=3, dayLengthSeconds=1800}
callbacks[7]()
assert(args.n == 32 and args[13] == 0 and args[14] == 3 and args[15] == 1800 and timeCalls == 2)
ModRef.OnUnload()

local changed = true
package.loaded["TrollheimAPI.party_changes"] = function()
    return function(w)
        if w then return {{name="Moss", id=9}}, changed end
    end
end
requestParty = true
dofile(base .. "TrollheimRuntime/Scripts/main.lua")
callbacks[8]()
assert(args.n==25 and args[16]==1 and args[17]==4 and args[18]=="Moss" and args[24]==9)
changed=false; callbacks[8](); assert(args[16]==0)
session={phase="awaiting_world"}
callbacks[8](); assert(args.n==17 and args[16]==-1)
ModRef.OnUnload()

local questReads, quest = 0, nil
api.quests = {snapshot=function(w)
    assert(w == world)
    questReads = questReads + 1
    return quest
end}
requestQuests = true
dofile(base .. "TrollheimRuntime/Scripts/main.lua")
callbacks[9]()
assert(args.n == 23 and args[17] == false and args[18] == "" and args[20] == -1 and questReads == 0)
session = {phase="ready", world=world, controller=controller, pawn=pawn}
callbacks[9]()
assert(args.n == 31 and args[17] == false and args[23] == 4 and args[24] == "Moss")
quest = {}
callbacks[9]()
assert(args[17] and args[18] == "" and args[19] == "" and args[22] == -1)
quest.tracked = {tag="Quest.Camp", title="Make camp", active=true, completed=false}
callbacks[9]()
assert(args[17] and args[18] == "Quest.Camp" and args[19] == "Make camp")
assert(args[20] == 1 and args[21] == 0 and args[22] == -1 and questReads == 3)
ModRef.OnUnload()
requestQuests = false
dofile(base .. "TrollheimRuntime/Scripts/main.lua")
callbacks[10]()
assert(questReads == 3 and args.n == 25)
ModRef.OnUnload()

local originalSummary = api.inventory.summary
api.inventory.summary = function() error("temporary inventory failure") end
local deliveries = 0
api.observe({inventory=true}, function(f)
    deliveries = deliveries + 1
    assert(f.worldChanged)
    error("stop this observer")
end)
local id = #callbacks
callbacks[id]()
assert(deliveries == 0 and not cancelled[id])
api.inventory.summary = originalSummary
callbacks[id]()
assert(deliveries == 1 and cancelled[id])

local order, scope = {}, api.scope()
scope:defer(function() table.insert(order, 1) end)
scope:defer(function() table.insert(order, 2); error("fixture cleanup") end)
scope:defer(function() table.insert(order, 3) end)
scope:close()
scope:close()
scope:defer(function() table.insert(order, 4) end)
assert(table.concat(order) == "3214")
print("Gameplay observer and native host fixtures passed")
