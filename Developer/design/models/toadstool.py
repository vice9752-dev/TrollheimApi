"""Builds the toadstool hat or the toadstool stool in Blender, without a window.

blender -b --factory-startup --python-exit-code 1 --python toadstool.py -- hat OUTPUT_FOLDER
blender -b --factory-startup --python-exit-code 1 --python toadstool.py -- stool OUTPUT_FOLDER

Makes a .glb for the game, the .png inside it, a .blend and an icon.
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

kind, out = sys.argv[sys.argv.index("--") + 1:]
HAT = {"hat": True, "stool": False}[kind]
FILE, TITLE = "toadstool-" + kind, "Toadstool" + kind.capitalize()
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
print("objects before building:", [o.name for o in bpy.data.objects])
random.seed(7)
CM, SIDES, SIZE = 0.01, 40, 512
# The game hangs a hat from a point inside the head, a little behind its middle. The model holds its own
# distance from there: this far forward and up, in cm.
FORWARD, UP = (1.6, 6.2) if HAT else (0, 0)

# Regions of the picture: center and radius in UV space.
CAP, UNDER, WART, INSIDE = (0.32, 0.68, 0.31), (0.82, 0.82, 0.17), (0.82, 0.50, 0.10), (0.82, 0.26, 0.05)
WOOD = (0.03, 0.03, 0.60, 0.29)  # left, bottom, width, height
OUTER = [(0, 19.0), (3.6, 18.6), (7.2, 17.2), (10.2, 14.8), (12.6, 11.6), (14.6, 8.4), (17.0, 6.0), (19.6, 4.5),
         (21.6, 3.3), (22.6, 2.0), (22.6, 0.8), (21.7, 0.0)]
if not HAT:
    # A seat as wide and high as the game's stool.
    OUTER = [(0, 30.0), (4.0, 30.0), (8.0, 29.8), (11.6, 29.2), (14.2, 28.1), (15.6, 26.8), (16.0, 25.6), (15.6, 24.7),
             (14.7, 24.2)]
WIDE = max(r for r, _ in OUTER)
# The picture follows the distance along the surface, so it isn't stretched on the steep part.
ALONG = [0.0]
for (r1, z1), (r2, z2) in zip(OUTER, OUTER[1:]):
    ALONG.append(ALONG[-1] + math.hypot(r2 - r1, z2 - z1))
verts, faces, uvs, regions = [], [], [], []


def wave(angle, r):
    """The rim is not a perfect circle, the top is."""
    k = max(0.0, (r / WIDE - 0.44) / 0.56) * (1 if HAT else 0.7)
    return (1 + k * (0.022 * math.sin(3 * angle + 0.6) + 0.012 * math.sin(5 * angle)),
            k * k * WIDE / 22.6 * (0.8 * math.sin(3 * angle + 1.1) + 0.45 * math.sin(5 * angle + 2)))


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
rim, hole = rings[-1], ring(*((9.4, 0.9) if HAT else (5.2, 24.4)), SIDES)
deep = []
for i in range(SIDES):
    angle = 2 * math.pi * (i + 0.5) / SIDES
    deep.append((len(verts), angle))
    verts.append(point(angle, *((15.6, 3.0) if HAT else (10.0, 25.6))))
for i in range(SIDES):
    j, (d, middle) = (i + 1) % SIDES, deep[i]
    s, e = 2 * math.pi * i / SIDES, 2 * math.pi * (i + 1) / SIDES
    o1, o2, h1, h2 = polar(UNDER, s, 1), polar(UNDER, e, 1), polar(UNDER, s, 0.62), polar(UNDER, e, 0.62)
    m = polar(UNDER, middle, 0.81)
    for corners, coords in (((rim[j], rim[i], d), (o2, o1, m)), ((rim[i], hole[i], d), (o1, h1, m)),
                            ((hole[i], hole[j], d), (h1, h2, m)), ((hole[j], rim[j], d), (h2, o2, m))):
        face(list(corners), list(coords), UNDER)

if HAT:
    # The inside follows the head and is hardly ever seen.
    inner = [hole, ring(9.2, 5.0, SIDES), ring(6.5, 10.5, SIDES)]
    band(inner[1], inner[0], 0.8, 1.0, INSIDE, False)
    band(inner[2], inner[1], 0.5, 0.8, INSIDE, False)
    verts.append((0, 0, 12.6))
    close(len(verts) - 1, inner[2], 0.5, INSIDE, False)
else:
    # The stem is cut off short, and three branches carry the cap.
    cut = ring(4.7, 21.8, SIDES)
    band(cut, hole, 0.55, 0.62, UNDER, False)
    verts.append((0, 0, 21.8))
    close(len(verts) - 1, cut, 0.55, UNDER, False)

    def branch(start, end, thick, thin, strip, low, high, bow):
        """A round piece of wood between two points, bent a little outward."""
        start, end = np.array(start, float), np.array(end, float)
        axis = (end - start) / np.linalg.norm(end - start)
        side = np.cross(axis, (0.3, 0.2, 1) if abs(axis[2]) < 0.7 else (1, 0.2, 0))
        side /= np.linalg.norm(side)
        other, loops, steps, sides = np.cross(axis, side), [], 5, 9
        out_ = np.array((start[0] + end[0], start[1] + end[1], 0.0))
        out_ /= np.linalg.norm(out_)
        for n in range(steps + 1):
            share = n / steps
            size = (thick + (thin - thick) * share) * (1 + 0.07 * math.sin(n * 2.4 + strip * 2))
            at, first = start + (end - start) * share + out_ * bow * math.sin(math.pi * share), len(verts)
            verts.extend(tuple(at + (side * math.cos(2 * math.pi * i / sides) + other * math.sin(2 * math.pi * i / sides)) * size)
                         for i in range(sides))
            loops.append([first + i for i in range(sides)])
        for n in range(steps):
            bottom, top = (WOOD[1] + WOOD[3] * (low + (high - low) * m / steps) for m in (n, n + 1))
            for i in range(sides):
                j = (i + 1) % sides
                left, right = (WOOD[0] + WOOD[2] * (strip + m / sides) / 3 for m in (i, i + 1))
                face([loops[n][i], loops[n][j], loops[n + 1][j], loops[n + 1][i]],
                     [(left, bottom), (right, bottom), (right, top), (left, top)], WOOD)
        for loop, at, up in ((loops[0], start, False), (loops[-1], end, True)):
            verts.append(tuple(at))
            close(len(verts) - 1, loop, 1.0, INSIDE, up)

    legs = [math.radians(90 + 120 * n) for n in range(3)]
    for n, angle in enumerate(legs):
        foot, top = ((r * math.cos(angle), r * math.sin(angle), z) for r, z in ((14.6, -0.8), (7.4, 26.0)))
        branch(foot, top, 1.75, 2.0, n, 0.0, 1.0, 0.7)
    # The crossbars go through the legs and stick out a little.
    for n in range(3):
        z = 9.5 + 1.6 * n
        reach = 14.6 - 7.2 * (z + 0.8) / 26.8 + 0.5
        a, b = (np.array((reach * math.cos(legs[m]), reach * math.sin(legs[m]), z)) for m in (n, (n + 1) % 3))
        past = (b - a) / np.linalg.norm(b - a) * 2.9
        branch(a - past, b + past, 1.0, 0.9, n, 0.3, 0.9, 0.0)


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


# Nobody wants to sit on a wart, so the seat has them around the edge.
warts = [(1.2, 0.4, 2.3)] if HAT else []
for count, r, size, shift in ((5, 7.4, 2.0, 0.5), (7, 13.2, 1.8, 0.15), (10, 18.6, 1.35, 0.42)) if HAT else ((9, 13.5, 1.4, 0.3),):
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

mesh = bpy.data.meshes.new(f"SM_{TITLE}_Mesh")
mesh.from_pydata([(x * CM, (y - FORWARD) * CM, (z + UP) * CM) for x, y, z in verts], [], faces)
layer = mesh.uv_layers.new(name="UVMap")
for polygon, coords in zip(mesh.polygons, uvs):
    for loop, uv in zip(polygon.loop_indices, coords):
        layer.data[loop].uv = uv
mesh.update()
assert not mesh.validate(verbose=True), "the mesh had errors"
model = bpy.data.objects.new(f"SM_{TITLE}", mesh)
bpy.context.scene.collection.objects.link(model)
bpy.context.view_layer.objects.active = model
model.select_set(True)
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
cap = cap * (0.92 + 0.16 * fine)[..., None]
# Faint streaks run down from the top.
cap = mix(cap, hexed("7E1815"), np.clip(np.sin(a * 23 + soft * 5) - 0.35, 0, 1) * np.clip(d - 0.3, 0, 1) * 0.5)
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
if not HAT:
    # Peeled branches: grain along them, gray where the bark was, damp earth on the feet. Each branch
    # uses a third of the width and meets itself there, so the noise repeats three times.
    across, high = (u - WOOD[0]) / WOOD[2], (v - WOOD[1]) / WOOD[3]
    waves = sum(np.sin(2 * math.pi * (n * across + m * high) + p) for n, m, p in ((3, 1.3, 0), (6, -2.1, 1), (9, 3.4, 4))) / 6 + 0.5
    grain = 0.5 + 0.5 * np.sin(2 * math.pi * (across * 36 + 0.8 * waves))
    wood = mix(hexed("9A7549"), hexed("6E4F30"), grain * 0.6 + (fine - 0.5) * 0.5)
    wood = mix(wood, hexed("5A4A3A"), (waves - 0.55) * 1.6)
    wood = mix(wood, hexed("4A3322"), np.clip((high - 0.9) / 0.1, 0, 1) * 0.7)
    dirt = np.sin(2 * math.pi * 3 * across + 1) * 0.02 + np.sin(2 * math.pi * 12 * across) * 0.012
    wood = mix(wood, hexed("33241A"), (0.09 + dirt - high + (fine - 0.5) * 0.08) / 0.05)
    inside = (across > -0.03) & (across < 1.03) & (high > -0.05) & (high < 1.05)
    image = np.where(inside[..., None], wood, image)

picture = bpy.data.images.new(f"T_{TITLE}", SIZE, SIZE)
picture.pixels = np.dstack([image, np.ones((SIZE, SIZE))]).astype(np.float32).ravel()
picture.filepath_raw, picture.file_format = os.path.join(out, FILE + ".png"), "PNG"
picture.save()

material = bpy.data.materials.new(f"M_{TITLE}")
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
shader.inputs["Roughness"].default_value = 0.7
texture = nodes.new("ShaderNodeTexImage")
texture.image = picture
links.new(texture.outputs["Color"], shader.inputs["Base Color"])
mesh.materials.append(material)

world = [model.matrix_world @ v.co for v in mesh.vertices]
size = [round((max(c[i] for c in world) - min(c[i] for c in world)) * 100, 1) for i in range(3)]
mesh.calc_loop_triangles()
edges = {}
for polygon in mesh.polygons:
    for key in polygon.edge_keys:
        edges[key] = edges.get(key, 0) + 1
print("size in cm:", size, "lowest", round(min(c[2] for c in world) * 100, 2), "triangles:", len(mesh.loop_triangles),
      "open edges:", sum(n == 1 for n in edges.values()), "bad edges:", sum(n > 2 for n in edges.values()))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, FILE + ".blend"))
bpy.ops.export_scene.gltf(filepath=os.path.join(out, FILE + ".glb"), export_format="GLB", use_selection=True, export_apply=False)

# The icon, on a transparent background.
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
# Blender would write the path of the .blend and more into the icon.
for setting in dir(scene.render):
    if setting.startswith("use_stamp"):
        setattr(scene.render, setting, False)
scene.render.resolution_x = scene.render.resolution_y = 256
scene.view_settings.view_transform = "Standard"
scene.world = bpy.data.worlds.new("World")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.42, 0.45, 1)
for turn, energy in (((0.8, 0.1, 0.6), 3.2), ((1.1, 0, -2.2), 0.8)):
    light = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    light.rotation_euler, light.data.energy = turn, energy
    scene.collection.objects.link(light)
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
camera.data.type = "ORTHO"
middle = Vector([(max(c[i] for c in world) + min(c[i] for c in world)) / 2 for i in range(3)])
camera.data.ortho_scale = max(size) / 100 * 1.16
direction = Vector((0.35, -1, 0.42 if HAT else 0.3)).normalized()
camera.location = middle + direction
camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
scene.render.filepath = os.path.join(out, FILE + "-icon.png")
bpy.ops.render.render(write_still=True)
