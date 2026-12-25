"""Builds the toadstool hat: python in Blender, no window.

blender -b --factory-startup --python-exit-code 1 --python toadstool-hat.py -- OUTPUT_FOLDER
"""
import math
import os
import random
import sys

import bpy
import numpy as np

out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
print("objects before building:", [o.name for o in bpy.data.objects])
random.seed(7)
CM, SIDES, SIZE = 0.01, 40, 512

# Regions of the picture: center and radius in UV space.
CAP, UNDER, WART, INSIDE = (0.32, 0.68, 0.31), (0.82, 0.82, 0.17), (0.82, 0.50, 0.10), (0.82, 0.26, 0.05)
OUTER = [(0, 19.0), (3.6, 18.6), (7.2, 17.2), (10.2, 14.8), (12.6, 11.6), (14.6, 8.4), (17.0, 6.0), (19.6, 4.5),
         (21.6, 3.3), (22.6, 2.0), (22.6, 0.8), (21.7, 0.0)]
# The picture follows the distance along the surface, so it isn't stretched on the steep part.
ALONG = [0.0]
for (r1, z1), (r2, z2) in zip(OUTER, OUTER[1:]):
    ALONG.append(ALONG[-1] + math.hypot(r2 - r1, z2 - z1))
verts, faces, uvs, regions = [], [], [], []


def wave(angle, r):
    """The rim is not a perfect circle, the top is."""
    k = max(0.0, (r - 10) / 12.6)
    return (1 + k * (0.022 * math.sin(3 * angle + 0.6) + 0.012 * math.sin(5 * angle)),
            k * k * (0.8 * math.sin(3 * angle + 1.1) + 0.45 * math.sin(5 * angle + 2)))


def point(angle, r, z):
    grow, lift = wave(angle, r)
    return (r * grow * math.cos(angle), r * grow * math.sin(angle), z + lift)


def ring(r, z, sides):
    first = len(verts)
    verts.extend(point(2 * math.pi * i / sides, r, z) for i in range(sides))
    return [first + i for i in range(sides)]


def face(corners, coords, region):
    faces.append(corners)
    uvs.append(coords)
    regions.append(region)


def polar(region, angle, share):
    return (region[0] + region[2] * share * math.cos(angle), region[1] + region[2] * share * math.sin(angle))


def band(a, b, share_a, share_b, region, up):
    sides = len(a)
    for i in range(sides):
        j = (i + 1) % sides
        s, e = 2 * math.pi * i / sides, 2 * math.pi * (i + 1) / sides
        corners = [a[i], a[j], b[j], b[i]]
        coords = [polar(region, s, share_a), polar(region, e, share_a), polar(region, e, share_b), polar(region, s, share_b)]
        if not up:
            corners.reverse(), coords.reverse()
        face(corners, coords, region)


def close(center, a, share, region, up):
    sides = len(a)
    for i in range(sides):
        j = (i + 1) % sides
        s, e = 2 * math.pi * i / sides, 2 * math.pi * (i + 1) / sides
        corners, coords = [center, a[i], a[j]], [region[:2], polar(region, s, share), polar(region, e, share)]
        if not up:
            corners.reverse(), coords.reverse()
        face(corners, coords, region)


# The cap, from the tip to the rolled rim.
verts.append((0, 0, OUTER[0][1]))
rings = [ring(r, z, SIDES) for r, z in OUTER[1:]]
shares = [a / ALONG[-1] for a in ALONG[1:]]
close(0, rings[0], shares[0], CAP, True)
for n in range(len(rings) - 1):
    band(rings[n + 1], rings[n], shares[n + 1], shares[n], CAP, True)

# Gills: ridges between the rim and the opening for the head.
rim, hole = rings[-1], ring(12.8, 3.4, SIDES)
deep = []
for i in range(SIDES):
    angle = 2 * math.pi * (i + 0.5) / SIDES
    deep.append((len(verts), angle))
    verts.append(point(angle, 17.2, 3.4))
for i in range(SIDES):
    j, (d, middle) = (i + 1) % SIDES, deep[i]
    s, e = 2 * math.pi * i / SIDES, 2 * math.pi * (i + 1) / SIDES
    o1, o2, h1, h2 = polar(UNDER, s, 1), polar(UNDER, e, 1), polar(UNDER, s, 0.62), polar(UNDER, e, 0.62)
    m = polar(UNDER, middle, 0.81)
    for corners, coords in (((rim[j], rim[i], d), (o2, o1, m)), ((rim[i], hole[i], d), (o1, h1, m)),
                            ((hole[i], hole[j], d), (h1, h2, m)), ((hole[j], rim[j], d), (h2, o2, m))):
        face(list(corners), list(coords), UNDER)

# The inside follows the head and is hardly ever seen.
inner = [hole, ring(12.0, 8.0, SIDES), ring(8.0, 13.6, SIDES)]
band(inner[1], inner[0], 0.8, 1.0, INSIDE, False)
band(inner[2], inner[1], 0.5, 0.8, INSIDE, False)
verts.append((0, 0, 15.6))
close(len(verts) - 1, inner[2], 0.5, INSIDE, False)


# Warts sit on the cap and enter it a little.
def surface(r):
    for (r1, z1), (r2, z2) in zip(OUTER, OUTER[1:]):
        if r1 <= r <= r2:
            part = (r - r1) / (r2 - r1)
            return z1 + (z2 - z1) * part, math.atan2(z1 - z2, r2 - r1)


def share_at(r):
    for i, ((r1, _), (r2, _)) in enumerate(zip(OUTER, OUTER[1:])):
        if r1 <= r <= r2:
            return (ALONG[i] + (ALONG[i + 1] - ALONG[i]) * (r - r1) / (r2 - r1)) / ALONG[-1]


warts = [(1.2, 0.4, 2.3)]
for count, r, size, shift in ((5, 7.4, 2.0, 0.5), (7, 13.2, 1.8, 0.15), (10, 18.6, 1.35, 0.42)):
    for i in range(count):
        warts.append((r + random.uniform(-0.7, 0.7), 2 * math.pi * (i + shift) / count + random.uniform(-0.12, 0.12),
                      size * random.uniform(0.75, 1.2)))
for r, angle, size in warts:
    z, slope = surface(r)
    base = np.array(point(angle, r, z))
    normal = np.array((math.sin(slope) * math.cos(angle), math.sin(slope) * math.sin(angle), math.cos(slope)))
    side = np.cross(normal, (-math.sin(angle), math.cos(angle), 0))
    other = np.cross(normal, side)
    turn, loops = random.uniform(0, 6), []
    for share, height in ((1.0, -0.4), (0.9, 0.32), (0.55, 0.72)):
        first = len(verts)
        for i in range(8):
            a = 2 * math.pi * i / 8
            wobble = size * share * (1 + 0.13 * math.sin(2 * a + turn) + 0.07 * math.sin(3 * a))
            verts.append(tuple(base + side * wobble * math.cos(a) + other * wobble * math.sin(a) + normal * height * size * 0.62))
        loops.append([first + i for i in range(8)])
    band(loops[0], loops[1], 1.0, 0.8, WART, True)
    band(loops[1], loops[2], 0.8, 0.4, WART, True)
    verts.append(tuple(base + normal * 0.86 * size * 0.62))
    close(len(verts) - 1, loops[2], 0.4, WART, True)

mesh = bpy.data.meshes.new("SM_ToadstoolHat_Mesh")
mesh.from_pydata([tuple(c * CM for c in v) for v in verts], [], faces)
layer = mesh.uv_layers.new(name="UVMap")
for polygon, coords in zip(mesh.polygons, uvs):
    for loop, uv in zip(polygon.loop_indices, coords):
        layer.data[loop].uv = uv
mesh.update()
assert not mesh.validate(verbose=True), "the mesh had errors"
hat = bpy.data.objects.new("SM_ToadstoolHat", mesh)
bpy.context.scene.collection.objects.link(hat)
bpy.context.view_layer.objects.active = hat
hat.select_set(True)
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(65), keep_sharp_edges=False)

# The picture. Each region is painted from its distance and angle to its center.
y, x = np.mgrid[0:SIZE, 0:SIZE]
u, v = (x + 0.5) / SIZE, (y + 0.5) / SIZE
rng = np.random.default_rng(3)


def noise(cells):
    grid = rng.random((cells + 1, cells + 1))
    gx, gy = u * cells, v * cells
    ix, iy = gx.astype(int), gy.astype(int)
    fx, fy = gx - ix, gy - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    return ((grid[iy, ix] * (1 - fx) + grid[iy, ix + 1] * fx) * (1 - fy)
            + (grid[iy + 1, ix] * (1 - fx) + grid[iy + 1, ix + 1] * fx) * fy)


def hexed(text):
    return np.array([int(text[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return a * (1 - t) + b * t


def place(region):
    dx, dy = u - region[0], v - region[1]
    return np.hypot(dx, dy) / region[2], np.arctan2(dy, dx)


soft, fine = noise(6) * 0.7 + noise(14) * 0.3, noise(90)
image = np.broadcast_to(hexed("9E1F19"), (SIZE, SIZE, 3)).copy()
d, a = place(CAP)
cap = mix(hexed("C93023"), hexed("8E1A17"), (d - 0.25) / 0.8 + (soft - 0.5) * 0.5)
cap = mix(cap, hexed("D9552F"), np.clip(0.34 - d, 0, 1) * 1.3)
cap = mix(cap, hexed("6E1413"), np.clip((d - 0.93) / 0.07, 0, 1) * 0.55)
cap = cap * (0.95 + 0.1 * fine)[..., None]
# A darker ring where each wart enters the cap.
for r, angle, size in warts:
    along, around = d - share_at(r), (a - angle + math.pi) % (2 * math.pi) - math.pi
    away = np.hypot(along * ALONG[-1], around * r) / size
    cap = mix(cap, hexed("7A1614"), np.clip((1.55 - away) / 0.5, 0, 1) * 0.6)
image = np.where((d < 1.06)[..., None], cap, image)
d, a = place(UNDER)
ridge = np.abs(((a / (2 * math.pi) * SIDES * 3) % 1) - 0.5) * 2
under = mix(hexed("A98452"), hexed("E9D3A2"), ridge * 0.9 + (soft - 0.5) * 0.4)
under = mix(under, hexed("7D5A35"), np.clip((0.7 - d) / 0.12, 0, 1) * 0.6)
image = np.where((d < 1.07)[..., None], under, image)
d, a = place(WART)
wart = mix(hexed("F4EACD"), hexed("CDB98C"), (d - 0.55) / 0.6 + (fine - 0.5) * 0.45)
image = np.where((d < 1.15)[..., None], wart, image)
d, a = place(INSIDE)
image = np.where((d < 1.3)[..., None], mix(hexed("4A2F1F"), hexed("2E1C12"), 1 - d), image)

picture = bpy.data.images.new("T_ToadstoolHat", SIZE, SIZE)
picture.pixels = np.dstack([image, np.ones((SIZE, SIZE))]).astype(np.float32).ravel()
picture.filepath_raw, picture.file_format = os.path.join(out, "toadstool-hat.png"), "PNG"
picture.save()

material = bpy.data.materials.new("M_ToadstoolHat")
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
shader.inputs["Roughness"].default_value = 0.55
texture = nodes.new("ShaderNodeTexImage")
texture.image = picture
links.new(texture.outputs["Color"], shader.inputs["Base Color"])
mesh.materials.append(material)

world = [hat.matrix_world @ v.co for v in mesh.vertices]
size = [round((max(c[i] for c in world) - min(c[i] for c in world)) * 100, 1) for i in range(3)]
mesh.calc_loop_triangles()
edges = {}
for polygon in mesh.polygons:
    for key in polygon.edge_keys:
        edges[key] = edges.get(key, 0) + 1
print("size in cm:", size, "lowest", round(min(c[2] for c in world) * 100, 2), "triangles:", len(mesh.loop_triangles),
      "open edges:", sum(n == 1 for n in edges.values()), "bad edges:", sum(n > 2 for n in edges.values()))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "toadstool-hat.blend"))
bpy.ops.wm.obj_export(filepath=os.path.join(out, "toadstool-hat.obj"), export_selected_objects=True, export_materials=False,
                      export_triangulated_mesh=True, export_normals=True, export_uv=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "toadstool-hat.glb"), export_format="GLB", use_selection=True, export_apply=False)
