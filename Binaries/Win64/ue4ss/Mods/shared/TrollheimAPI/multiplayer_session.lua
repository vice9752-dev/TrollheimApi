-- One instance runs in TrollheimRuntime. Hosts send their list and guests compare it.
local core = require("TrollheimAPI.core")
local wire = require("TrollheimAPI.multiplayer_wire")
local diag = require("TrollheimAPI.diagnostics")
local schedule, cancel = diag.timers("multiplayer")
local live = core.live
local maxAttempts = 5
-- Travels with the mods, so an older runtime reports it as a missing mod.
local placesId, placesLabel = "TrollheimPlaces", "Places of custom items"

local function log(message) print("[TrollheimRuntime] Multiplayer mods: " .. tostring(message) .. "\n") end

-- The notification has one line and cuts off anything longer than about 50 characters.
local function summary(issues)
    return ("%d %s. See Settings > Mods."):format(#issues, #issues == 1 and "difference" or "differences")
end

-- A new guest's gnome is already in the world behind this screen, where a notification fades unseen.
local function creating()
    for _, screen in ipairs(FindAllOf("CharacterCustomizationScreenWidget_AS") or {}) do
        local ok, open = pcall(function() return live(screen) ~= nil and screen:IsActivated() end)
        if ok and open then return true end
    end
    return false
end

return function(api)
    local multiplayer = api.multiplayer
    local guests, token = {}, 0
    local receive, hostMods, compared, notified, lastError = wire.receiver(), nil, nil, nil, nil
    local settled, refused = 0, nil
    local stopped = false

    local function own()
        local list, code = multiplayer.mods(), multiplayer._places()
        if code and #list < wire.maxMods then list[#list+1] = {id=placesId, version=code, label=placesLabel} end
        return list
    end

    -- Different mods get different places, so those only matter once the mods are the same.
    local function differences()
        local mods, code = {}, nil
        for _, mod in ipairs(hostMods) do
            if mod.id == placesId then code = mod.version else mods[#mods+1] = mod end
        end
        local issues, mine = multiplayer.compare(mods, multiplayer.mods()), multiplayer._places()
        if #issues == 0 and code and code ~= mine then
            issues[1] = {kind="version", id=placesId, label=placesLabel, host=code, mine=mine or "none"}
        end
        return issues
    end

    local function send(controller, body)
        token = token + 1
        for _, message in ipairs(wire.messages(token, body)) do
            controller:ClientMessage(message, FName(wire.channel), 0.0)
        end
    end

    local function host(state)
        local body, seen
        state.PlayerArray:ForEach(function(_, entry)
            local player = live(entry:get())
            if not player or player.bIsABot then return end
            local controller = live(player:GetOwner())
            if not api.isA(controller, "/Script/Engine.PlayerController") or controller:IsLocalController() then return end
            body = body or wire.pack(own())
            seen = seen or {}
            local address = controller:GetAddress()
            local guest = guests[address]
            if not guest or not core.weakMatches(guest.ref, controller) then
                guest = {ref=core.weakObject(controller)}
                if not guest.ref then return end
            end
            seen[address] = guest
            if guest.body ~= body then guest.body, guest.sent, guest.attempts = body, false, 0 end
            if guest.sent or guest.attempts >= maxAttempts then return end
            guest.attempts = guest.attempts + 1
            local ok, reason = pcall(send, controller, body)
            guest.sent = ok
            if ok then log("sent the host's list to a guest") end
            if not ok then log("could not send the host's list: " .. tostring(reason)) end
        end)
        guests = seen or {}
    end

    local function guest()
        guests = {}
        if not hostMods then return end
        local key = wire.pack(own())
        if compared ~= key then
            compared = key
            multiplayer._publish(differences())
        end
        local issues, accepted = multiplayer.issues()
        if not issues then return end
        local differences = {}
        for i, issue in ipairs(issues) do differences[i] = multiplayer.describe(issue) end
        local current = table.concat(differences, "\n")
        if accepted or notified == current then return end
        -- Wait for the gnome, then until the creation screen stays closed for a few seconds. Looking for
        -- the screen is slow, so do it every third second.
        if api.session().phase ~= "ready" then settled = 0; return end
        settled = settled + 1
        if settled % 3 ~= 0 then return end
        if creating() then settled = 0; return end
        if settled < 6 then return end
        local shown, reason = api.hud.notify("Mods don't match", summary(issues))
        if shown then
            notified, refused = current, nil
            for _, text in ipairs(differences) do log(text) end
        elseif reason ~= refused then
            refused = reason
            log("could not show the notification yet: " .. tostring(reason))
        end
    end

    local function forget()
        receive, hostMods, compared, notified = wire.receiver(), nil, nil, nil
        settled, refused = 0, nil
        multiplayer._publish(nil)
    end
    forget()

    local timer = schedule(1000, function()
        if stopped then return end
        local ok, reason = pcall(function()
            local world = api.world()
            local state = world and live(world.GameState)
            -- Travel leaves a gap with no game state. Keep the current host's list through it.
            if not state then return end
            if state:HasAuthority() then
                if hostMods then forget() end
                host(state)
            else guest() end
        end)
        if not ok and reason ~= lastError then log(reason) end
        lastError = not ok and reason or nil
    end)

    local unhook, hookError = api.hook("/Script/Engine.PlayerController:ClientMessage", function(context, message, kind)
        if stopped or kind:get():ToString() ~= wire.channel then return end
        local controller = live(context:get())
        if not controller or controller:HasAuthority() then return end
        local body = receive(message:get():ToString())
        if not body then return end
        local ok, mods = pcall(wire.unpack, body)
        if ok then hostMods, compared = mods, nil
        else log("ignored an invalid list from the host: " .. tostring(mods)) end
    end)
    if not unhook then log("cannot receive a host's list: " .. tostring(hookError)) end

    return function()
        if stopped then return end
        stopped = true
        cancel(timer)
        if unhook then unhook() end
        forget()
    end
end
