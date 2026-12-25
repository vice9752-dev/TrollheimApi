package.path = "Binaries/Win64/ue4ss/Mods/shared/?.lua;" .. package.path
local model = require("TrollheimAPI.model_file")
local function near(a, b) return math.abs(a - b) < 1e-4 end
local function same(list, ...)
    for i, value in ipairs({...}) do if not near(list[i], value) then return false end end
    return #list == select("#", ...)
end
local function fails(text, reason)
    local ok, why = pcall(model.parse, text)
    assert(not ok and tostring(why):find(reason, 1, true), tostring(why))
end

-- A square on the ground that faces up, as Blender writes it (Y is up).
local square = "# Blender\r\no Square\r\nv 0 0 0\r\nv 1 0 0\r\nv 1 0 -2\r\nv 0 0.5 -2\r\nvt 0 0\r\nvt 1 0\r\nvt 1 1\r\nvt 0 1\r\nvn 0 1 0\r\ns 1\r\n"
local made = model.parse(square .. "f 1/1/1 2/2/1 3/3/1 4/4/1\r\n")
assert(#made.points == 4 and #made.triangles == 2, "a square is two triangles with shared corners")
assert(same(made.points[3], 100, -200, 0) and same(made.points[4], 0, -200, 50), "wrong axes or size")
assert(same(made.normals[1], 0, 0, 1) and same(made.uvs[1], 0, 1) and same(made.uvs[3], 1, 0), "wrong light or picture")
assert(same(made.triangles[2], 1, 3, 4))

-- Without normals, a face gets one from its corners. It must point the same way as Blender's.
local flat = model.parse("v 0 0 0\nv 1 0 0\nv 1 0 -1\nv 0 0 -1\nf 1 2 3 4\n")
assert(same(flat.normals[1], 0, 0, 1) and same(flat.uvs[1], 0, 0), "the face points down")
local relative = model.parse("v 0 0 0\nv 1 0 0\nv 1 0 -1\nvt 0 0\nf -3/-1 -2/-1 -1/-1\n")
assert(#relative.triangles == 1 and same(relative.points[2], 100, 0, 0))
assert(#model.parse(square .. "f 1//1 2//1 3//1\nf 1//1 3//1 4//1\n").points == 4, "shared corners were not reused")

fails("v 0 0 0\n", "no faces")
fails("v 0 0 0\nv 1 0 0\nf 1 2\n", "fewer than three")
fails("v 0 0 0\nv 1 0 0\nf 1 2 3\n", "doesn't exist")
fails("v 0 0 0\nf 1 0 1\n", "doesn't exist")
fails("v 0 0\n", "too few numbers")
fails("v 0 nan 0\n", "wrong number")
fails("v 0 1e9 0\n", "wrong number")
fails("v 0 0 0\nf a b c\n", "wrong corner")
fails(("x"):rep(9 * 1024 * 1024), "too large")
local many = {"v 0 0 0", "v 1 0 0", "v 1 0 -1"}
for _ = 1, model.maxTriangles + 1 do many[#many+1] = "f 1 2 3" end
fails(table.concat(many, "\n"), "more than 20000")

-- A real file from Blender: closed parts must point outwards.
local hat = model.load("tools/ShapeProbe/toadstool-hat.obj")
local agree, low, high = 0, {1e9, 1e9, 1e9}, {-1e9, -1e9, -1e9}
for _, triangle in ipairs(hat.triangles) do
    local a, b, c = triangle[1], triangle[2], triangle[3]
    local face, normal = model.facing(hat.points[a], hat.points[b], hat.points[c]), hat.normals[a]
    if face[1] * normal[1] + face[2] * normal[2] + face[3] * normal[3] > 0 then agree = agree + 1 end
end
for _, point in ipairs(hat.points) do
    for i = 1, 3 do low[i], high[i] = math.min(low[i], point[i]), math.max(high[i], point[i]) end
end
assert(agree >= 0.99 * #hat.triangles, agree .. " of " .. #hat.triangles .. " faces agree with their light")
assert(high[1] - low[1] > 40 and high[1] - low[1] < 50 and high[3] - low[3] > 18 and high[3] - low[3] < 24, "the hat has a wrong size")
print("Model files: " .. #hat.triangles .. " triangles, " .. #hat.points .. " corners")
