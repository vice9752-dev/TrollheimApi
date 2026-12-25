local api = require("TrollheimAPI.gameplay")
api.version = require("TrollheimAPI.version")
api.referenceBuild = 27233514
api.checkRequirements = require("TrollheimAPI.requirements")(api)
api.settings = require("TrollheimAPI.settings")
api.events = require("TrollheimAPI.events")
api.hud = require("TrollheimAPI.hud")
api.multiplayer = require("TrollheimAPI.multiplayer")
api.cosmetics = require("TrollheimAPI.cosmetics")
api.items = require("TrollheimAPI.items")
api.buildings = require("TrollheimAPI.buildings")
api.recipes = require("TrollheimAPI.recipes")
api.worldData = require("TrollheimAPI.world_data").api
api.scope = require("TrollheimAPI.scope")
api.observe = require("TrollheimAPI.observe")
api.try = require("TrollheimAPI.try")
-- Wrap public operations once, leaving data objects and metatables intact.
local diag = require("TrollheimAPI.diagnostics")
for _, service in ipairs({"inventory","players","components","time","map","quests","crafting","construction",
    "revel","assets","events","worldData","hud","settings","multiplayer","cosmetics","items","buildings","recipes"}) do
    for name, fn in pairs(api[service] or {}) do
        if type(fn) == "function" then api[service][name] = diag.wrap(service.."."..name,fn) end
    end
end
for name, fn in pairs(api) do
    if type(fn) == "function" and name ~= "try" then api[name] = diag.wrap(name,fn) end
end
return api
