-- One instance runs in TrollheimRuntime. Hosts send their list and guests compare it.
local core = require("TrollheimAPI.core")
local wire = require("TrollheimAPI.multiplayer_wire")
local diag = require("TrollheimAPI.diagnostics")
local schedule, cancel = diag.timers("multiplayer")
local live = core.live
local maxAttempts = 5

local function log(message) print("[TrollheimRuntime] Multiplayer mods: " .. tostring(message) .. "\n") end

local function summary(issues)
    local names = {missing={}, version={}, extra={}}
    for _, issue in ipairs(issues) do table.insert(names[issue.kind], issue.label) end
    local parts = {}
    for _, row in ipairs({{"missing", "You're missing "}, {"version", "Different version of "},
        {"extra", "The host doesn't have "}}) do
        local list = names[row[1]]
        if #list > 0 then
            local text = table.concat(list, ", ", 1, math.min(2, #list))
            if #list > 2 then text = text .. " and " .. (#list - 2) .. " more" end
            parts[#parts+1] = row[2] .. text .. "."
        end
    end
    parts[#parts+1] = "Open Settings > Mods to stay or leave."
    return table.concat(parts, " ")
end

return function(api)
    local multiplayer = api.multiplayer
    local guests, token = {}, 0
    local receive, hostMods, compared, notified, lastError = wire.receiver(), nil, nil, nil, nil
    local stopped = false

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
            body = body or wire.pack(multiplayer.mods())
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
            if not ok then log("could not send the host's list: " .. tostring(reason)) end
        end)
        guests = seen or {}
    end

    local function guest()
        guests = {}
        if not hostMods then return end
        local mine = multiplayer.mods()
        local key = wire.pack(mine)
        if compared ~= key then
            compared = key
            multiplayer._publish(multiplayer.compare(hostMods, mine))
        end
        local issues, accepted = multiplayer.issues()
        if not issues then return end
        local text = summary(issues)
        if accepted or notified == text then return end
        -- The HUD is unavailable until the gnome spawns. Keep trying until it accepts the message.
        if api.session().phase == "ready" and api.hud.notify("Mods don't match", text) then
            notified = text
            for _, issue in ipairs(issues) do log(multiplayer.describe(issue)) end
        end
    end

    local function forget()
        receive, hostMods, compared, notified = wire.receiver(), nil, nil, nil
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
