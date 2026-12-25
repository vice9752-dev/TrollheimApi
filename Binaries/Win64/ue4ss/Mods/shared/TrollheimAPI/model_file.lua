-- Reads a 3D model from an OBJ file, as Blender saves it with its default settings.
local model = {}
model.maxTriangles = 20000
local maxBytes = 8 * 1024 * 1024

local function subtract(a, b) return {a[1] - b[1], a[2] - b[2], a[3] - b[3]} end
-- Unreal's axes are left-handed, so this is the reverse of the usual order.
local function facing(a, b, c)
    local u, v = subtract(c, a), subtract(b, a)
    return {u[2] * v[3] - u[3] * v[2], u[3] * v[1] - u[1] * v[3], u[1] * v[2] - u[2] * v[1]}
end
local function unit(v)
    local length = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
    if length < 1e-12 then return {0, 0, 1} end
    return {v[1] / length, v[2] / length, v[3] / length}
end

local function numbers(text, least, line)
    local result = {}
    for word in text:gmatch("%S+") do
        local value = tonumber(word)
        assert(value and value == value and math.abs(value) < 1e6, "line " .. line .. " has a wrong number")
        result[#result+1] = value
    end
    assert(#result >= least, "line " .. line .. " has too few numbers")
    return result
end

-- Returns points {x, y, z} in centimeters, normals and UVs, one of each per corner, and triangles of three
-- corner numbers counted from 1.
function model.parse(text)
    assert(#text <= maxBytes, "the model file is too large")
    local places, textures, directions = {}, {}, {}
    local points, normals, uvs, triangles, known = {}, {}, {}, {}, {}
    -- The file has meters with Y up. The game has centimeters with Z up.
    local function swap(v, scale) return {v[1] * scale, v[3] * scale, v[2] * scale} end
    local function pick(list, word, line)
        local index = math.tointeger(tonumber(word))
        if index and index < 0 then index = #list + 1 + index end
        return assert(index and list[index], "line " .. line .. " uses a corner that doesn't exist"), index
    end
    local number = 0
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        number = number + 1
        local kind, rest = line:match("^%s*(%a+)%s+(.*)$")
        if kind == "v" then places[#places+1] = swap(numbers(rest, 3, number), 100)
        elseif kind == "vn" then directions[#directions+1] = unit(swap(numbers(rest, 3, number), 1))
        elseif kind == "vt" then
            local uv = numbers(rest, 2, number)
            -- Pictures start at the top in the game.
            textures[#textures+1] = {uv[1], 1 - uv[2]}
        elseif kind == "f" then
            local corners, flat = {}, nil
            for word in rest:gmatch("%S+") do
                local v, t, n = word:match("^(%-?%d+)/?(%-?%d*)/?(%-?%d*)$")
                assert(v, "line " .. number .. " has a wrong corner")
                corners[#corners+1] = {v=v, t=t, n=n}
            end
            assert(#corners >= 3, "line " .. number .. " has a face with fewer than three corners")
            for _, corner in ipairs(corners) do
                corner.point, corner.v = pick(places, corner.v, number)
                if corner.t ~= "" then corner.uv, corner.t = pick(textures, corner.t, number) end
                if corner.n ~= "" then corner.normal, corner.n = pick(directions, corner.n, number)
                else
                    flat = flat or unit(facing(corners[1].point, corners[2].point or pick(places, corners[2].v, number),
                        corners[3].point or pick(places, corners[3].v, number)))
                    corner.normal, corner.n = flat, "face" .. number
                end
                local key = corner.v .. "/" .. corner.t .. "/" .. corner.n
                if not known[key] then
                    points[#points+1], normals[#normals+1], uvs[#uvs+1] = corner.point, corner.normal, corner.uv or {0, 0}
                    known[key] = #points
                end
                corner.index = known[key]
            end
            for i = 3, #corners do
                triangles[#triangles+1] = {corners[1].index, corners[i-1].index, corners[i].index}
                assert(#triangles <= model.maxTriangles, "the model has more than " .. model.maxTriangles .. " triangles")
            end
        end
    end
    assert(#triangles > 0, "the model has no faces")
    return {points=points, normals=normals, uvs=uvs, triangles=triangles}
end

function model.load(path)
    local file = assert(io.open(path, "rb"), "cannot read the model file")
    local text = file:read("a")
    file:close()
    return model.parse(text)
end

model.facing = facing
return model
