-- Run in Lua 5.4 from the kit root. Fixtures model UE4SS objects for a host and a guest PC.
local shared = "Binaries/Win64/ue4ss/Mods/shared/"
package.path = shared .. "?.lua;" .. shared .. "?/?.lua;" .. package.path
package.loaded.UEHelpers = {}
local values = {}
ModRef = {GetSharedVariable=function(_, k) return values[k] end,
    SetSharedVariable=function(_, k, v) assert(type(v) == "string"); values[k] = v end}
function FName(s) return {ToString=function() return s end} end
function FText(s) return s end
function IsInGameThread() return true end
local printed = {}
local realPrint = print
function print(s) printed[#printed+1] = s end

local slots, classes = {}, {}
local function object(address, fields)
    local value = fields or {}
    slots[address] = value
    function value:GetAddress() return address end
    function value:IsValid() return slots[address] == value end
    return value
end
function StaticFindObject(path) return classes[path] end
classes["/Script/Engine.Default__KismetSystemLibrary"] = object(1, {
    Conv_ObjectToSoftObjectReference=function(_, value)
        return {GetWeakPtr=function() return {Get=function()
            if slots[value:GetAddress()] == value then return value end
        end} end}
    end})
classes["/Script/Engine.PlayerController"] = object(2)

local wire = require("TrollheimAPI.multiplayer_wire")
local multiplayer = require("TrollheimAPI.multiplayer")
local function fails(fn, why)
    local ok, reason = pcall(fn)
    assert(not ok and tostring(reason):find(why, 1, true), tostring(reason))
end

-- Declarations
fails(function() multiplayer.declare({id="../x", version="1"}) end, "folder name")
fails(function() multiplayer.declare({id="Camp", version=""}) end, "version")
fails(function() multiplayer.declare({id="Camp", version="1\n2"}) end, "version")
fails(function() multiplayer.declare({id="Camp", version="1", label="<img>"}) end, "label")
fails(function() multiplayer.declare({id="Camp", version="1", label="a\226\128\174b"}) end, "label")
fails(function() multiplayer.declare({id="Camp", version="1", url="x"}) end, "unknown declaration field")
assert(#multiplayer.mods() == 0)
local old = multiplayer.declare({id="Camp", version="1.0.0"})
local current = multiplayer.declare({id="camp", version="1.1.0", label="Camp"})
old()
assert(#multiplayer.mods() == 1 and multiplayer.mods()[1].version == "1.1.0", "a stale withdraw removed its replacement")
current(); current()
assert(#multiplayer.mods() == 0)
local all = {}
for i = 1, wire.maxMods do all[i] = multiplayer.declare({id="Mod"..i, version=("9"):rep(32), label=("\195\164"):rep(32)}) end
fails(function() multiplayer.declare({id="OneMore", version="1"}) end, "too many")
local full = multiplayer.mods()
for _, withdraw in ipairs(all) do withdraw() end

-- A worst-case list must stay well below Unreal's 256 pending reliable messages.
local function carry(body)
    local receive, result = wire.receiver(), nil
    local messages = wire.messages(1, body)
    for i, message in ipairs(messages) do
        assert(not message:find("[^\32-\126]"))
        result = receive(message)
        assert((result ~= nil) == (i == #messages))
    end
    return result, #messages
end
local body, count = carry(wire.pack(full))
assert(count > 1 and count <= 32)
local back = wire.unpack(body)
assert(#back == wire.maxMods and back[1].label == ("\195\164"):rep(32))
assert(#wire.unpack(carry(wire.pack({}))) == 0)
local odd = wire.unpack(carry(wire.pack({{id="A", version="100%E9 %", label="50%25"}})))
assert(odd[1].version == "100%E9 %" and odd[1].label == "50%25")

-- Hostile or damaged input
for _, bad in ipairs({"{}", "[1]", '[["A","1"]]', '[["A","1","x"],["a","1","x"]]', '[["../A","1","x"]]',
    '[["A","1","<b>x</b>"]]', "nonsense"}) do
    assert(not pcall(wire.unpack, bad), bad)
end
local receive = wire.receiver()
for _, bad in ipairs({"", "2 1 1 1 []", "1 1 1 0 []", "1 1 1 33 []", "1 1 2 2 []", ("x"):rep(5000)}) do
    assert(receive(bad) == nil)
end
assert(receive("1 7 1 3 a") == nil and receive("1 7 3 3 c") == nil and receive("1 7 2 3 b") == nil)
assert(receive("1 8 1 2 a") == nil and receive("1 9 2 2 b") == nil)
assert(receive("1 10 1 2 a") == nil and receive("1 10 2 2 b") == "ab")

-- Comparison
local issues = multiplayer.compare(
    {{id="Same",version="1",label="Same"},{id="Old",version="2",label="Old"},{id="Gone",version="3",label="Gone"}},
    {{id="same",version="1",label="Same"},{id="Old",version="1",label="Old"},{id="Mine",version="4",label="Mine"}})
assert(#issues == 3 and issues[1].kind == "missing" and issues[1].id == "Gone" and issues[1].host == "3")
assert(issues[2].kind == "version" and issues[2].host == "2" and issues[2].mine == "1")
assert(issues[3].kind == "extra" and issues[3].id == "Mine")

-- Session: the same fixture acts as the host first, then as a guest.
local world, tick, hook, cancelled, unhooked, phase, hud = nil, nil, nil, 0, 0, "awaiting_player", {}
function LoopInGameThreadWithDelay(ms, fn) assert(ms == 1000); tick = fn; return 9 end
function CancelDelayedAction(id) assert(id == 9); cancelled = cancelled + 1 end
local core = require("TrollheimAPI.core")
core.api.world = function() return world end
local localController
core.api.controller = function() return localController end
local hudReady = true
local api = {multiplayer=multiplayer, world=core.api.world,
    isA=function(o) return o ~= nil and o:IsValid() and o.isController == true end,
    session=function() return {phase=phase} end,
    hud={notify=function(title, text) if not hudReady then return nil, "busy" end; hud[#hud+1] = {title, text}; return true end},
    hook=function(path, fn) assert(path == "/Script/Engine.PlayerController:ClientMessage"); hook = fn
        return function() unhooked = unhooked + 1 end end}
local stop = require("TrollheimAPI.multiplayer_session")(api)
tick()

local sent = {}
local function controller(address, isLocal, authority)
    return object(address, {isController=true, IsLocalController=function() return isLocal end,
        HasAuthority=function() return authority end,
        ClientMessage=function(self, text, kind, life)
            assert(not isLocal, "messaged the host's own controller")
            if self.broken then error("channel closed") end
            assert(kind:ToString() == "TrollheimAPI" and math.type(life) == "float")
            sent[#sent+1] = text
        end})
end
local function gameState(address, authority, players)
    return object(address, {HasAuthority=function() return authority end,
        PlayerArray={ForEach=function(_, fn) for i, p in ipairs(players) do fn(i, {get=function() return p end}) end end}})
end
local function player(address, owner) return object(address, {bIsABot=false, GetOwner=function() return owner end}) end
local withdrawHost = multiplayer.declare({id="Trail", version="2.0.0", label="Trail Markers"})
local players = {player(20, controller(30, true, true))}
world = object(10, {GameState=gameState(11, true, players)})
tick(); assert(#sent == 0, "singleplayer sent a list")
local remote = controller(31, false, true)
players[2] = player(21, remote)
remote.broken = true; tick(); assert(#sent == 0)
remote.broken = nil; tick(); assert(#sent == 1)
tick(); tick(); assert(#sent == 1, "resent an unchanged list")
-- A reconnecting guest can reuse the old controller's address.
players[2] = player(21, controller(31, false, true)); tick(); assert(#sent == 2)
local addLater = multiplayer.declare({id="Extra", version="1", label="Extra"})
tick(); assert(#sent == 3, "did not send an updated list")
addLater()
players[2].GetOwner = function() return nil end; tick(); assert(#sent == 3)
local broken = controller(32, false, true); broken.broken = true
players[2] = player(22, broken)
local before = #printed
for _ = 1, 10 do tick() end
assert(#printed == before + 5, "kept retrying a failed guest")
local hostMessages = {sent[1]}
withdrawHost()

-- Host side must ignore the channel even if a hook sees its own call.
local function deliver(target, text, kind)
    hook({get=function() return target end}, {get=function() return FName(text) end},
        {get=function() return FName(kind or "TrollheimAPI") end})
end
deliver(remote, hostMessages[1]); tick(); assert(multiplayer.issues() == nil)

localController = controller(40, true, false)
world = object(12, {GameState=gameState(13, false, {})})
tick(); assert(multiplayer.issues() == nil, "a host without the API caused a warning")
deliver(localController, hostMessages[1], "Event"); tick(); assert(multiplayer.issues() == nil)
deliver(localController, "1 1 1 1 [[]]"); tick(); assert(multiplayer.issues() == nil)
deliver(localController, hostMessages[1])
phase = "awaiting_player"; tick()
local found, accepted = multiplayer.issues()
assert(#found == 1 and found[1].kind == "missing" and not accepted and #hud == 0)
local function seconds(count) for _ = 1, count do tick() end end
-- The gnome exists while the player still creates it. A closed screen can stay in memory.
local open, closed = true, {IsValid=function() return true end, IsActivated=function() return false end}
function FindAllOf(name)
    assert(name == "CharacterCustomizationScreenWidget_AS")
    return {closed, {IsValid=function() return true end, IsActivated=function() return open end}}
end
phase = "ready"; seconds(30); assert(#hud == 0, "notified behind the creation screen")
open = false; seconds(5); assert(#hud == 0, "did not wait for the screen to clear")
hudReady = false; before = #printed; seconds(9)
assert(#hud == 0 and #printed == before + 1 and printed[#printed]:find("busy", 1, true), "did not log one reason")
hudReady = true; seconds(9)
assert(#hud == 1 and hud[1][2] == "1 difference. See Settings > Mods.")
assert(table.concat(printed):find("Missing: Trail Markers 2.0.0", 1, true))
FindAllOf = function() end
local gs = world.GameState
world.GameState = nil; tick(); assert(multiplayer.issues(), "travel cleared the host's list")
world.GameState = gs
multiplayer.stay(); deliver(localController, hostMessages[1]); tick()
found, accepted = multiplayer.issues()
assert(accepted and #hud == 1, "asked again after the player stayed")
local withdrawMine = multiplayer.declare({id="Trail", version="1.0.0", label="Trail Markers"})
seconds(6)
found, accepted = multiplayer.issues()
assert(found[1].kind == "version" and not accepted and #hud == 2, "a new difference was not shown")
withdrawMine()
multiplayer.declare({id="Trail", version="2.0.0", label="Trail Markers"})
tick(); assert(multiplayer.issues() == nil, "matching mods still warned")

-- With the same mods, other places for custom items count as a difference. The host sends its code.
local function hosted(code)
    local own = world
    multiplayer._places(code)
    world = object(16, {GameState=gameState(17, true, {player(20, controller(30, true, true)), player(23, controller(33, false, true))})})
    local at = #sent
    tick(); assert(#sent == at + 1)
    world = own
    return sent[#sent]
end
local list = hosted("0000beef")
assert(wire.unpack(wire.receiver()(list))[2].id == "TrollheimPlaces")
multiplayer._places("0000beef"); deliver(localController, list); tick()
assert(multiplayer.issues() == nil, "the same places caused a warning")
multiplayer._places("0000cafe"); tick()
found = multiplayer.issues()
assert(#found == 1 and multiplayer.describe(found[1]) == "Different version: Places of custom items (host 0000beef, yours 0000cafe)")
withdrawMine = multiplayer.declare({id="Other", version="1"}); tick()
found = multiplayer.issues()
assert(#found == 1 and found[1].id == "Other", "different mods also reported their places")
withdrawMine(); list = hosted(false)
deliver(localController, list); multiplayer._places("0000cafe"); tick()
assert(multiplayer.issues() == nil, "a host without custom items caused a warning")
multiplayer._places(false)

local left
function localController:ClientReturnToMainMenuWithTextReason(text) left = text end
assert(multiplayer.leave() and left:find("mismatch", 1, true))
withdrawMine = multiplayer.declare({id="Other", version="1"})
tick(); assert(multiplayer.issues()); multiplayer.stay()
world = object(14, {GameState=gameState(15, true, {})}); left = nil
tick(); assert(multiplayer.issues() == nil, "returning to the menu kept the old result")
local ok, reason = multiplayer.leave()
assert(not ok and reason:find("guest", 1, true) and not left)
stop(); stop(); tick()
deliver(localController, hostMessages[1])
assert(cancelled == 1 and unhooked == 1 and multiplayer.issues() == nil)
-- Native mods can declare before or after the runtime script starts.
package.loaded["TrollheimAPI.multiplayer_session"] = function() return function() end end
package.loaded["TrollheimAPI.cosmetics_session"] = function() return function() end end
package.loaded["TrollheimAPI.recipes_session"] = function() return function() end end
package.loaded["TrollheimAPI.world_data"] = {bridge={}}
package.loaded["TrollheimAPI"] = {multiplayer=multiplayer, hud=api.hud, scope=require("TrollheimAPI.scope")}
local known = #multiplayer.mods()
TrollheimNativeMods = {Early={version="1", label="Early"}}
dofile("Binaries/Win64/ue4ss/Mods/TrollheimRuntime/Scripts/main.lua")
TrollheimDeclareModV1("Late", "2", "Late")
TrollheimDeclareModV1("Bad", "", "Bad")
assert(#multiplayer.mods() == known + 2 and TrollheimNativeMods == nil)
assert(printed[#printed]:find("Bad", 1, true))
ModRef.OnUnload()
assert(#multiplayer.mods() == known and TrollheimDeclareModV1 == nil)
realPrint("Declarations, list transfer, damaged input, host delivery and the guest's choice passed")
