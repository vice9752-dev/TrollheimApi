-- Checks the path of a file in a mod's folder, such as "icons/bundle.png". The path is joined to that
-- folder, so it must not lead out of it.
return function(value, ending)
    if type(value) ~= "string" or #value > 96 or value:lower():sub(-#ending) ~= ending then return false end
    for name in (value .. "/"):gmatch("(.-)/") do
        if not name:find("^[%w_][%w_%-%.]*$") then return false end
    end
    return true
end
