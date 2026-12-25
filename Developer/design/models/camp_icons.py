"""Draws the icons of the Camp Axe and the Camp Snack in Blender, without a window.

blender -b --factory-startup --python-exit-code 1 --python camp_icons.py -- axe OUTPUT_FOLDER
blender -b --factory-startup --python-exit-code 1 --python camp_icons.py -- snack OUTPUT_FOLDER
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector, noise

kind, out = sys.argv[sys.argv.index("--") + 1:]
assert kind in ("axe", "snack")
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
random.seed(4)


def material(name, dark, light, scale, rough=0.7, stretch=(1, 1, 1), bump=0.0):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = rough
    where, place, grain, ramp = (nodes.new("ShaderNode" + n) for n in ("TexCoord", "Mapping", "TexNoise", "ValToRGB"))
    place.inputs["Scale"].default_value, grain.inputs["Scale"].default_value = stretch, scale
    grain.inputs["Detail"].default_value = 5
    links.new(where.outputs["Object"], place.inputs["Vector"])
    links.new(place.outputs["Vector"], grain.inputs["Vector"])
    links.new(grain.outputs["Fac"], ramp.inputs["Fac"])
    for spot, at, text in zip(ramp.color_ramp.elements, (0.35, 0.65), (dark, light)):
        rgb = [(int(text[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)]
        spot.position, spot.color = at, (*rgb, 1)
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    if bump:
        relief = nodes.new("ShaderNodeBump")
        relief.inputs["Strength"].default_value = bump
        links.new(grain.outputs["Fac"], relief.inputs["Height"])
        links.new(relief.outputs["Normal"], shader.inputs["Normal"])
    return made


def tube(points, sizes, look, closed=False):
    """A round bar through the points."""
    curve = bpy.data.curves.new("Bar", "CURVE")
    curve.dimensions, curve.bevel_depth, curve.bevel_resolution, curve.use_fill_caps = "3D", 1.0, 5, True
    line = curve.splines.new("NURBS")
    line.points.add(len(points) - 1)
    for spot, at, size in zip(line.points, points, sizes):
        spot.co, spot.radius = (*at, 1), size
    line.use_endpoint_u, line.use_cyclic_u, line.order_u = not closed, closed, 4
    bar = bpy.data.objects.new("Bar", curve)
    curve.materials.append(look)
    scene.collection.objects.link(bar)
    return bar


def ball(at, size, look, bumps=0.0, smooth=True, detail=4):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=1, location=at)
    thing = bpy.context.object
    for vertex in thing.data.vertices:
        spot = vertex.co.copy()
        vertex.co = Vector(a * b for a, b in zip(spot, size)) * (1 + bumps * noise.noise(spot * 2.2 + Vector(at)))
    for polygon in thing.data.polygons:
        polygon.use_smooth = smooth
    thing.data.materials.append(look)
    return thing


if kind == "axe":
    wood = material("Wood", "5E4128", "A67C4E", 5, stretch=(6, 6, 0.7), bump=0.25)
    cut = material("Cut", "B8925F", "D9B983", 9)
    flint = material("Flint", "3C4246", "7E878C", 2.2, 0.38, bump=0.15)
    twine = material("Twine", "4E6B2C", "87A54A", 30, 0.9, bump=0.4)
    handle = [(0.10, 0, -5.2), (0.32, 0, -3.4), (0.05, 0, -1), (-0.12, 0, 1.4), (0, 0, 3.2), (0.1, 0, 4.6)]
    tube(handle, (0.44, 0.40, 0.37, 0.38, 0.43, 0.42), wood)
    ball((0.1, 0, 4.6), (0.40, 0.40, 0.1), cut, detail=3)
    # The head is flaked on both sides and thin at the edge.
    head = ball((0, 0, 0), (1, 1, 1), flint, smooth=False, detail=4)
    for vertex in head.data.vertices:
        x, y, z = vertex.co
        wide = 1.15 + 0.75 * max(0, -x)
        flakes = noise.cell(Vector((x * 3.1, y * 2, z * 3.4 + 9))) - 0.5
        vertex.co = (x * 2.25 - 0.75 + 0.10 * noise.noise(Vector((z * 5, 1, 2))), y * (0.62 - 0.30 * max(0, -x)) * (1 + 0.25 * flakes),
                     z * wide * (1 + 0.05 * noise.noise(Vector((x * 6, 3, 1)))) + 3.1)
    modifier = head.modifiers.new("Flakes", "DECIMATE")
    modifier.ratio = 0.16
    # Twine around head and handle, crossed at the front, and a grip further down.
    for tilt, shift in ((0.62, 0.0), (0.62, 0.24), (0.62, -0.24), (-0.62, 0.0), (-0.62, 0.24), (-0.62, -0.24)):
        ring = []
        for n in range(14):
            a = 2 * math.pi * n / 14
            ring.append((0.86 * math.cos(a), 0.80 * math.sin(a), 3.1 + shift + math.cos(a) * tilt * 1.5))
        tube(ring, [0.13] * 14, twine, True)
    for n in range(7):
        z = -3.6 + n * 0.235
        tube([(0.27 + 0.46 * math.cos(2 * math.pi * k / 10), 0.46 * math.sin(2 * math.pi * k / 10), z + 0.03 * k / 10) for k in range(10)],
             [0.125] * 10, twine, True)
    lean = 0.62
else:
    berry = material("Berry", "28315F", "46569B", 1.2, 0.3)
    crown = material("Crown", "141833", "2A3163", 6, 0.6)
    honey = material("Honey", "CF7A17", "EDA535", 0.5, 0.12)
    twig = material("Twig", "5E4128", "A67C4E", 5, stretch=(6, 6, 0.7), bump=0.25)
    leaf = material("Leaf", "3F6424", "7BA043", 3, 0.6)
    tube([(0.05, 0, -5.0), (-0.05, 0, -2), (0.06, 0, 2), (0, 0, 5.1)], (0.17, 0.2, 0.18, 0.08), twig)
    for n, (x, z, size) in enumerate(((0.05, -1.75, 1.5), (-0.1, 0.85, 1.42), (0.05, 3.2, 1.25))):
        ball((x, 0, z), (size, size, size * 0.93), berry, 0.05)
        # Honey lies on top and runs down in drops.
        cap = ball((x, 0, z), (size,) * 3, honey, detail=6)
        for vertex in cap.data.vertices:
            spot = vertex.co.normalized()
            a = math.atan2(spot.y, spot.x)
            edge = 0.30 + 0.24 * math.sin(a * 3 + n * 2.1) + 0.12 * math.sin(a * 5 + n)
            # Thickest just above the edge, and gone below it.
            over = max(0.0, min(1.0, (spot.z - edge) / 0.16 + 0.5))
            over = over * over * (3 - 2 * over)
            vertex.co = spot * size * (0.90 + 0.17 * over + 0.03 * over * noise.noise(spot * 1.5 + Vector((n, 0, 0))))
        # The little crown every blueberry has, turned to the viewer.
        for k in range(5):
            a = 2 * math.pi * k / 5 + n
            spot = Vector((x + 0.5 * size * (1 if n % 2 else -1) + 0.2 * math.cos(a), -size * 0.80, z - size * 0.32 + 0.2 * math.sin(a)))
            ball(spot, (0.13, 0.13, 0.13), crown, detail=2)
    # A leaf holds the skewer.
    for side, turn in ((-1, 0.5), (1, 0.35)):
        rows, across, points, faces = 14, 6, [], []
        for i in range(rows + 1):
            t = i / rows
            wide = 1.15 * math.sin(math.pi * t ** 0.8) ** 0.9
            for j in range(across + 1):
                s = j / across * 2 - 1
                points.append((side * (0.1 + 3.0 * t) + s * wide * turn * 0.4, -0.35 - 0.5 * math.sin(t * 2.2) + 0.28 * abs(s) * wide,
                               -3.55 + 1.5 * math.sin(t * 1.9) * turn * 1.7 + s * wide))
        for i in range(rows):
            for j in range(across):
                a = i * (across + 1) + j
                faces.append((a, a + 1, a + across + 2, a + across + 1))
        mesh = bpy.data.meshes.new("Leaf")
        mesh.from_pydata(points, [], faces)
        mesh.materials.append(leaf)
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        blade = bpy.data.objects.new("Leaf", mesh)
        blade.modifiers.new("Thick", "SOLIDIFY").thickness = 0.08
        scene.collection.objects.link(blade)
        tube([points[i * (across + 1) + across // 2] for i in range(0, rows + 1, 2)], [0.09 - 0.01 * i for i in range(8)], twig)
    lean = 0.42

# Lean everything the way tools lie in the game's icons.
base = bpy.data.objects.new("Base", None)
scene.collection.objects.link(base)
for thing in list(scene.objects):
    if thing is not base:
        thing.parent = base
base.rotation_euler = (0, lean, 0)
bpy.context.view_layer.update()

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
camera.data.type, camera.data.clip_end = "ORTHO", 200
graph = bpy.context.evaluated_depsgraph_get()
corners = []
for thing in scene.objects:
    if thing.type in ("MESH", "CURVE"):
        ready = thing.evaluated_get(graph)
        shape = ready.to_mesh()
        corners += [ready.matrix_world @ v.co for v in shape.vertices]
        ready.to_mesh_clear()
direction = Vector((0.25, -1, 0.22)).normalized()
camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
flat = camera.rotation_euler.to_matrix().inverted()
seen = [flat @ c for c in corners]
low, high = (Vector([pick(c[i] for c in seen) for i in range(3)]) for pick in (min, max))
camera.location = flat.inverted() @ Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, high.z + 20))
camera.data.ortho_scale = max(high.x - low.x, high.y - low.y) * 1.08
scene.render.filepath = os.path.join(out, f"camp-{kind}.png")
bpy.ops.render.render(write_still=True)
