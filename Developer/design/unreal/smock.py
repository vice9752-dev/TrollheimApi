"""Makes the Camp Smock, a garment with bones that bends with the gnome, with its pictures.

    blender -b --factory-startup --python-exit-code 1 --python smock.py -- BODY.json HEAD.txt OUTPUT

BODY.json holds the gnome's body and how it follows the bones, and read_body.py writes it. HEAD.txt has the points
of the head, one "x y z" per line, from tools/BodyProbe. The smock is fitted to the body and moves like the skin
under it. Its collar is fitted to the neck, which belongs to the head. The bones come from gnome_pose.json, the gnome's rest pose as
tools/ClothProbe measured it. OUTPUT gets smock.glb, smock_C.png, smock_N.png, smock_ORM.png and an icon.
import_garment.py takes it from there.
"""
import json
import math
import struct
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
from mathutils.kdtree import KDTree

BODY, HEAD, OUT = (Path(path) for path in sys.argv[sys.argv.index("--") + 1:][:3])
POSE = json.loads((Path(__file__).parent / "gnome_pose.json").read_text())
NAMES = list(POSE)
SIZE = 1024
# Rope and trim share two strips at the bottom of the picture. The rest has the area above them.
ROPE_STRIP, TRIM_STRIP, ABOVE, REPEAT = (0.004, 0.044), (0.056, 0.124), 0.14, 16
MAIN, TRIM, ROPE, CAP, DOT = 0.0, 0.25, 0.5, 0.75, 1.0
LEGS = 0.5  # How much the skirt follows the legs. The hips move the rest.
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
for setting in ("use_stamp", "use_stamp_filename", "use_stamp_date", "use_stamp_time"):
    if hasattr(scene.render, setting):
        setattr(scene.render, setting, False)


# Work in centimeters, with the front at -Y like any Blender model. The game's front is +Y.
def flip(v):
    return Vector((v[0], -v[1], v[2]))


def bone(name):
    return flip(POSE[name]["place"])


skin = json.loads(BODY.read_text())
skin["points"] = [flip(point) for point in skin["points"]]
head = [flip([float(n) for n in line.split()]) for line in HEAD.read_text().splitlines()]
body = skin["points"] + [point for point in head if point.z < 84 and point.y > -7]
near = KDTree(len(body))
for index, point in enumerate(body):
    near.insert(point, index)
near.balance()


def loft(bm, rings, sides=48):
    """Joins rings of (center, across, front, half width, half depth) into a closed tube."""
    loops = []
    for center, across, front, width, depth in rings:
        loops.append([bm.verts.new(center + across * math.cos(t) * width + front * math.sin(t) * depth)
                      for t in (2 * math.pi * i / sides for i in range(sides))])
    for a, b in zip(loops, loops[1:]):
        for i in range(sides):
            bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
    bm.faces.new(reversed(loops[0]))
    bm.faces.new(loops[-1])


def wool():
    bm = bmesh.new()
    # Height, middle (front is negative), half width and half depth.
    shape = [(22, -0.6, 19.0, 16.0), (30, -0.6, 17.4, 14.6), (38, -0.4, 15.2, 13.0), (45, -0.2, 13.4, 11.9), (50, -0.3, 12.2, 11.0),
             (55, 0.2, 12.2, 11.2), (61, 0.9, 13.0, 11.4), (67, 1.5, 13.6, 11.2), (72, 1.8, 13.0, 10.2), (76, 1.4, 9.4, 7.4),
             (80, -0.1, 6.7, 5.7), (86, -1.6, 6.3, 5.5)]
    loft(bm, [(Vector((0, y, z)), Vector((1, 0, 0)), Vector((0, 1, 0)), width, depth) for z, y, width, depth in shape])
    for side in "lr":
        neck, shoulder, elbow, hand = (bone(f"{name}_{side}") for name in ("clavicle", "upperarm", "lowerarm", "hand"))
        upper, lower = (elbow - shoulder).normalized(), (hand - elbow).normalized()
        across = upper.cross(Vector((0, 1, 0))).normalized()

        def ring(center, along, size):
            front = across.cross(along).normalized()
            return center, along.cross(front).normalized(), front, size, size * 1.04

        middle = (upper + lower).normalized()
        loft(bm, [ring(neck.lerp(shoulder, 0.45) - Vector((0, 0, 4.5)), upper, 5.6), ring(shoulder - Vector((0, 0, 1.2)), upper, 6.7),
                  ring(shoulder.lerp(elbow, 0.45), upper, 6.4), ring(shoulder.lerp(elbow, 0.85), (upper * 3 + lower).normalized(), 6.1),
                  ring(elbow, middle, 6.1), ring(elbow.lerp(hand, 0.2), (upper + lower * 3).normalized(), 6.2),
                  ring(elbow.lerp(hand, 0.5), lower, 6.8), ring(elbow.lerp(hand, 1.0), lower, 7.8)], 32)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("SK_CampSmock")
    bm.to_mesh(mesh)
    bm.free()
    thing = bpy.data.objects.new("SK_CampSmock", mesh)
    scene.collection.objects.link(thing)
    bpy.context.view_layer.objects.active = thing
    thing.select_set(True)
    remesh = thing.modifiers.new("one", "REMESH")
    remesh.mode, remesh.voxel_size = "VOXEL", 1.15
    bpy.ops.object.modifier_apply(modifier="one")
    return thing


def relax(bm, verts, rounds, amount=0.5):
    for _ in range(rounds):
        moved = {}
        for vert in verts:
            others = [edge.other_vert(vert).co for edge in vert.link_edges]
            moved[vert] = vert.co.lerp(sum(others, Vector()) / len(others), amount)
        for vert, place in moved.items():
            vert.co = place


def clear(bm, verts, gap):
    """Moves points out until they are at least gap away from the body."""
    for vert in verts:
        for _ in range(4):
            place, _, away = near.find(vert.co)
            outward = (vert.co - place).dot(vert.normal)
            if outward >= gap or away > gap * 2.5:
                break
            vert.co += vert.normal * (gap - outward) * 0.6


def snug(bm, gap):
    """Pulls the chest, back and neck in, so braids and beards lie on the wool instead of in it."""
    chosen = {}
    for vert in bm.verts:
        share = min(max((vert.co.z - 53) / 8, 0), 1) * min(max((11.5 - abs(vert.co.x)) / 3.5, 0), 1)
        share *= min(max((81 - vert.co.z) / 5, 0), 1)
        if share:
            chosen[vert] = share
    for _ in range(14):
        for vert, share in chosen.items():
            place, _, _ = near.find(vert.co)
            outward = (vert.co - place).dot(vert.normal)
            if outward > gap:
                vert.co -= vert.normal * min(outward - gap, 1.2) * 0.35 * share
        relax(bm, chosen, 1, 0.35)
        bm.normal_update()
    clear(bm, chosen, gap)


ARMS = {side: tuple(bone(f"{name}_{side}") for name in ("upperarm", "lowerarm", "hand")) for side in "lr"}


def cut(bm):
    def slice_off(at, normal, chosen):
        faces = [face for face in bm.faces if chosen(face.calc_center_median())]
        geometry = list({vert for face in faces for vert in face.verts} | {edge for face in faces for edge in face.edges}) + faces
        bmesh.ops.bisect_plane(bm, geom=geometry, plane_co=at, plane_no=normal, clear_outer=True)

    slice_off(Vector((0, 0.5, 78.2)), Vector((0, -0.1, 1)).normalized(), lambda c: abs(c.x) < 12 and c.z > 70)
    for _, elbow, hand in ARMS.values():
        along = (hand - elbow).normalized()
        slice_off(elbow.lerp(hand, 0.62), along, lambda c: c.x * elbow.x > 0 and (c - elbow).cross(along).length < 12 and (c - elbow).dot(along) > 2
                  and abs(c.x) > 16.5)
    slice_off(Vector((0, 0, 31)), Vector((0, 0, -1)), lambda c: c.z < 40)


def openings(bm):
    """The edges of the neck, hem and cuffs, each as a ring of points in order."""
    left, rings = {edge for edge in bm.edges if edge.is_boundary}, []
    while left:
        edge = left.pop()
        ring = [edge.verts[0], edge.verts[1]]
        while True:
            following = next((e for e in ring[-1].link_edges if e in left), None)
            if not following:
                break
            left.discard(following)
            ring.append(following.other_vert(ring[-1]))
        rings.append(ring[:-1] if ring[0] == ring[-1] else ring)
    return rings


def even(points, count):
    """Spreads count points evenly along a closed line."""
    closed = points + [points[0]]
    marks = [0.0]
    for a, b in zip(closed, closed[1:]):
        marks.append(marks[-1] + (b - a).length)
    result, at = [], 0
    for i in range(count):
        want = marks[-1] * i / count
        while marks[at + 1] < want:
            at += 1
        result.append(closed[at].lerp(closed[at + 1], (want - marks[at]) / max(marks[at + 1] - marks[at], 1e-6)))
    return result


def soften(points, rounds):
    for _ in range(rounds):
        points = [(points[i - 1] + points[i] * 2 + points[(i + 1) % len(points)]) / 4 for i in range(len(points))]
    return points


def tube(bm, line, size, part, sides=8, closed=True, taper=False):
    layer, rings, count = bm.faces.layers.float["part"], [], len(line)
    for i, place in enumerate(line):
        ahead = line[(i + 1) % count] if closed or i + 1 < count else place
        behind = line[i - 1] if closed or i else place
        along = (ahead - behind).normalized()
        out = Vector((place.x, place.y, 0)).normalized() if abs(along.z) < 0.8 else Vector((0, -1, 0))
        side = along.cross(out).normalized()
        out = side.cross(along).normalized()
        thick = size * (1.35 if taper and i == count - 1 else 1)
        rings.append([bm.verts.new(place + (out * math.cos(t) + side * math.sin(t)) * thick) for t in (2 * math.pi * k / sides for k in range(sides))])
    made, uv = [], bm.loops.layers.uv.active
    low, high = TRIM_STRIP if part == TRIM else ROPE_STRIP
    for i in range(count if closed else count - 1):
        a, b, u = rings[i], rings[(i + 1) % count], i % REPEAT / REPEAT
        for k in range(sides):
            face = bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
            for loop, (along, up) in zip(face.loops, ((0, k), (0, k + 1), (1, k + 1), (1, k))):
                loop[uv].uv = (u + along / REPEAT, low + (high - low) * up / sides)
            made.append(face)
    if not closed:
        for ring in (rings[0], rings[-1]):
            face = bm.faces.new(ring)
            for loop in face.loops:
                loop[uv].uv = (0.01, (low + high) / 2)
            made.append(face)
    for face in made:
        face[layer], face.smooth = part, True
    bmesh.ops.recalc_face_normals(bm, faces=made)


def around(tree, height, lift):
    """The outline of the smock at a height."""
    line = []
    for i in range(72):
        turn = 2 * math.pi * i / 72
        out = Vector((math.cos(turn), math.sin(turn), 0))
        hit = tree.ray_cast(Vector((0, 0, height)) + out * 40, -out)[0]
        while hit and abs(hit.x) > 15.5:
            hit = tree.ray_cast(hit - out * 0.5, -out)[0]
        line.append((hit or out * 12 + Vector((0, 0, height))) + out * lift)
    return soften(line, 3)


def button(bm, place, out, size):
    layer = bm.faces.layers.float["part"]
    turn = out.to_track_quat("Z", "Y").to_matrix().to_4x4()

    def dome(at, radius, high, part, rows, sides, facing):
        rings = []
        for row in range(rows):
            angle = math.pi / 2 * row / rows
            rings.append([bm.verts.new(at @ Vector((math.cos(t) * math.cos(angle) * radius, math.sin(t) * math.cos(angle) * radius,
                                                    math.sin(angle) * high))) for t in (2 * math.pi * k / sides for k in range(sides))])
        top = bm.verts.new(at @ Vector((0, 0, high)))
        faces = [bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k])) for a, b in zip(rings, rings[1:]) for k in range(sides)]
        faces += [bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], top)) for k in range(sides)]
        for face in faces:
            face[layer], face.smooth = part, True
            face.normal_update()
            if face.normal.dot(facing) < -0.3:
                face.normal_flip()

    base = Matrix.Translation(place) @ turn
    dome(base, size, size * 0.75, CAP, 4, 14, out)
    for angle, away in ((0.4, 0.55), (2.3, 0.6), (4.2, 0.5), (0, 0)):
        spot = Vector((math.cos(angle) * away * size, math.sin(angle) * away * size, 0.75 * size * math.sqrt(1 - away * away) - 0.08))
        facing = (turn.to_3x3() @ Vector((spot.x, spot.y, spot.z * 1.6))).normalized()
        dome(base @ Matrix.Translation(spot) @ (turn.inverted() @ facing.to_track_quat("Z", "Y").to_matrix().to_4x4()), size * 0.2, size * 0.1,
             DOT, 1, 7, facing)


def build():
    thing = wool()
    bm = bmesh.new()
    bm.from_mesh(thing.data)
    relax(bm, bm.verts, 5)
    bm.normal_update()
    clear(bm, bm.verts, 1.5)
    relax(bm, bm.verts, 3)
    bm.normal_update()
    snug(bm, 1.0)
    # Folds in the skirt, deeper toward the hem, and creases at the elbows.
    for vert in bm.verts:
        drop = min(max((49 - vert.co.z) / 18, 0), 1) if abs(vert.co.x) < 18.5 else 0
        turn = math.atan2(vert.co.x, vert.co.y)
        out = Vector((vert.co.x, vert.co.y, 0)).normalized()
        vert.co += out * drop * (0.75 * math.sin(turn * 9 + 0.8 * math.sin(turn * 2)) + 0.3 * math.sin(turn * 15 + 1))
        for shoulder, elbow, hand in ARMS.values():
            along = (hand - shoulder).normalized()
            at = (vert.co - elbow).dot(along)
            if vert.co.x * elbow.x > 0 and abs(vert.co.x) > 13 and abs(at) < 7 and (vert.co - elbow).length < 11:
                vert.co += vert.normal * 0.28 * math.sin(at * 1.9) * (1 - abs(at) / 7)
    cut(bm)
    bmesh.ops.dissolve_degenerate(bm, dist=0.05, edges=bm.edges)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.12)
    pieces = [ring for ring in openings(bm)]
    spots = [(len(ring), *(round(sum(vert.co[k] for vert in ring) / len(ring), 1) for k in range(3))) for ring in pieces]
    assert len(pieces) == 4, f"expected a neck, a hem and two cuffs, but the openings are {spots}"
    layer = bm.faces.layers.float.new("part")
    bm.loops.layers.uv.new("UVMap")
    bm.normal_update()
    for face in bm.faces:
        face.smooth = True
    tree = BVHTree.FromBMesh(bm)
    lines = [[vert.co.copy() for vert in ring] for ring in pieces]

    for line in lines:
        high = sum((point.z for point in line), 0) / len(line)
        wide = abs(sum((point.x for point in line), 0) / len(line)) > 10
        size, count = (0.95, 40) if wide else (1.0, 56) if high > 60 else (0.6, 96)
        tube(bm, soften(even(line, count), 4), size, TRIM, 8)
    # Two strands around the waist, and their ends at the front.
    waist = around(tree, 49.5, 0.55)
    for strand in (0, math.pi):
        spots = even(waist, 160)
        twisted = []
        for i, point in enumerate(spots):
            turn = 2 * math.pi * 27 * i / 160 + strand
            out = Vector((point.x, point.y, 0)).normalized()
            twisted.append(point + out * math.cos(turn) * 0.42 + Vector((0, 0, math.sin(turn) * 0.42)))
        tube(bm, twisted, 0.5, ROPE, 5)
    front = min(waist, key=lambda point: point.y + abs(point.x + 3) * 2)
    for lean, length in ((-1.3, 11), (1.1, 8.5)):
        hang = []
        for i in range(10):
            height = front.z - length * i / 9
            place = Vector((front.x + lean * math.sin(i / 9 * 1.7), 0, height))
            hit = tree.ray_cast(Vector((place.x, -40, height)), Vector((0, 1, 0)))[0]
            hang.append(Vector((place.x, (hit.y if hit else front.y) - 0.75, height)))
        tube(bm, hang, 0.55, ROPE, 6, closed=False, taper=True)
    knot = [front + Vector((math.cos(t) * 0.9, -0.5, math.sin(t) * 0.7)) for t in (2 * math.pi * k / 10 for k in range(10))]
    tube(bm, knot, 0.65, ROPE, 6)
    for height in (57, 62.5, 68):
        hit, normal, *_ = tree.ray_cast(Vector((0, -40, height)), Vector((0, 1, 0)))
        button(bm, hit - normal * 0.1, normal, 1.45)
    bmesh.ops.triangulate(bm, faces=[face for face in bm.faces if len(face.verts) > 4])
    bm.normal_update()
    bm.to_mesh(thing.data)
    bm.free()
    return thing


def segments():
    follow = {"Pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "spine_04", "spine_04": "spine_05",
              "spine_05": "neck_01"}
    for side in "lr":
        follow.update({f"clavicle_{side}": f"upperarm_{side}", f"upperarm_{side}": f"lowerarm_{side}", f"lowerarm_{side}": f"hand_{side}",
                       f"thigh_{side}": f"calf_{side}"})
    result = {name: (bone(name), bone(end)) for name, end in follow.items()}
    result["neck_01"] = (bone("neck_01"), bone("neck_01") + Vector((0, 0, 3)))
    return result


def follow_skin(places):
    """How much the skin under each place follows each bone. The gnome has bones of their own for the muscles of the
    chest, back and armpits. Without them, skin comes through the wool as soon as the arms hang down."""
    known = {name: n for n, name in enumerate(NAMES)}
    table = np.zeros((len(skin["points"]), len(NAMES)))
    for index, point in enumerate(skin["weights"]):
        for name, share in point:
            if name in known:
                table[index, known[name]] = share
    table /= np.maximum(table.sum(1, keepdims=True), 1)
    # Hands and feet have bones that clothes don't need. Leave their skin out.
    whole = table.sum(1) > 0
    corners = [corner for corner in skin["triangles"] if whole[corner].all()]
    tree = BVHTree.FromPolygons(skin["points"], corners)
    skin["table"], skin["whole"] = table / np.maximum(table.sum(1, keepdims=True), 1e-9), [whole[corner].all() for corner in skin["triangles"]]
    result = np.zeros((len(places), len(NAMES)))
    for index, place in enumerate(places):
        spot, _, face, _ = tree.find_nearest(place)
        a, b, c = corners[face]
        part = barycentric_transform(spot, *(skin["points"][n] for n in (a, b, c)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        result[index] = table[a] * part.x + table[b] * part.y + table[c] * part.z
    return np.clip(result, 0, None)


def wool_under(mesh):
    """The nearest points of the wool for each point of the rope, trim and buttons, which move exactly like it."""
    places, values = [vert.co for vert in mesh.vertices], mesh.attributes["part"].data
    wool = {vert for face in mesh.polygons if values[face.index].value == MAIN for vert in face.vertices}
    tree = KDTree(len(wool))
    for index in wool:
        tree.insert(places[index], index)
    tree.balance()
    return {index: [found for _, found, _ in tree.find_n(place, 6)] for index, place in enumerate(places) if index not in wool}


def shares(thing):
    """How much each point follows each bone. The skirt and belt follow the nearest of the main bones, since they
    hang free. The rest follows the skin under it."""
    mesh, lines = thing.data, segments()
    names = list(lines)
    places = np.array([vert.co for vert in mesh.vertices])
    away = np.zeros((len(places), len(names)))
    for n, (a, b) in enumerate(lines.values()):
        a, along = np.array(a), np.array(b - a)
        t = np.clip(((places - a) @ along) / (along @ along), 0, 1)
        away[:, n] = np.linalg.norm(places - (a + t[:, None] * along), axis=1)
        # A sleeve hangs next to the hip, and each side has its own leg.
        side = {"l": 1, "r": -1}.get(names[n].rsplit("_", 1)[-1], 0)
        if side:
            away[:, n] += np.clip(3 - side * places[:, 0], 0, None) * (0.5 if "thigh" in names[n] else 1.2)
    arm = np.zeros(len(places), bool)
    for shoulder, elbow, hand in ARMS.values():
        a, b = np.array(shoulder.lerp(elbow, 0.45)), np.array(hand)
        t = np.clip(((places - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
        close = np.linalg.norm(places - (a + t[:, None] * (b - a)), axis=1)
        arm |= (close < 9.2) & (t > 0) & (np.abs(places[:, 0]) > 15.2) & (places[:, 0] * elbow.x > 0)
    limbs = np.array([name[:5] in ("upper", "lower") for name in names])
    away[np.ix_(arm, ~limbs)] += 40
    lower = np.array([name.startswith("lower") for name in names])
    away[np.ix_(~arm, lower)] += 40
    amount = 1 / np.maximum(away, 0.5) ** 5
    amount /= amount.sum(1, keepdims=True)
    # The belt stays on the hips and the collar on the neck. The legs and shoulders take over gradually.
    height = places[:, 2]
    for side in "lr":
        for limb, stays, share in (("thigh", "Pelvis", np.clip((49 - height) / 14, 0, 1)),
                                   ("clavicle", "spine_05", np.clip((81 - height) / 7, 0, 1))):
            limb = names.index(f"{limb}_{side}")
            moved = amount[:, limb] * (1 - share)
            amount[:, limb] -= moved
            amount[:, names.index(stays)] += moved
    # The middle of the skirt follows both legs, and all of it follows the hips a little. The gnome stands with its
    # feet turned out, which would squeeze the front of the hem into one tight fold.
    left, right = names.index("thigh_l"), names.index("thigh_r")
    both, turn = amount[:, left] + amount[:, right], np.clip(places[:, 0] / 26 + 0.5, 0, 1)
    turn = turn * turn * (3 - 2 * turn)
    amount[:, left], amount[:, right] = both * turn * LEGS, both * (1 - turn) * LEGS
    amount[:, names.index("Pelvis")] += both * (1 - LEGS)
    free = np.zeros((len(places), len(NAMES)))
    free[:, [NAMES.index(name) for name in names]] = amount
    names, amount = NAMES, free
    edges = np.array([edge.vertices for edge in mesh.edges])
    count = np.bincount(edges.ravel(), minlength=len(places))[:, None]
    close = np.where(arm, 1, np.clip((height - 47) / 7, 0, 1))[:, None]
    for turn in range(24):
        if turn == 20:
            bound = follow_skin(places)
            amount = amount * (1 - close) + bound / np.maximum(bound.sum(1, keepdims=True), 1e-9) * close
        total = np.zeros_like(amount)
        np.add.at(total, edges[:, 0], amount[edges[:, 1]])
        np.add.at(total, edges[:, 1], amount[edges[:, 0]])
        amount = amount * 0.5 + total / np.maximum(count, 1) * 0.5
    for index, below in wool_under(mesh).items():
        amount[index] = amount[below].mean(0)
    return names, amount


def strongest(amount, count=4):
    """Keeps the strongest bones of each point. Unreal's GLB importer reads only four."""
    amount = np.where(amount >= np.sort(amount, axis=1)[:, -count][:, None], amount, 0)
    return amount / amount.sum(1, keepdims=True)


MIRROR = Matrix.Diagonal((1, -1, 1, 1))


def poses():
    """How each bone moves from the rest pose to others: standing idle, two with the arms reaching forward and two steps."""
    ends = {kind: {name: Matrix.Translation(POSE[name][kind + "place"]) @ Quaternion((w, x, y, z)).normalized().to_matrix().to_4x4()
                   for name, (x, y, z, w) in ((name, POSE[name][kind + "turn"]) for name in NAMES)} for kind in ("", "idle_")}
    for turns in ({}, {"upperarm_l": 30, "upperarm_r": 30}, {"upperarm_l": 60, "upperarm_r": 60},
                  {"thigh_l": 30, "thigh_r": -22}, {"thigh_l": -22, "thigh_r": 30}):
        moves = []
        for name in NAMES:
            now, above = ends["idle_"][name], name
            while above and above not in turns:
                above = POSE[above]["parent"]
            if above:
                at = Matrix.Translation(ends["idle_"][above].translation)
                now = at @ Matrix.Rotation(math.radians(turns[above]), 4, "X") @ at.inverted() @ now
            moves.append(MIRROR @ now @ ends[""][name].inverted() @ MIRROR)
        yield "thigh_l" in turns, np.array(moves)


def bend(places, amount, moves):
    """Moves places the way the game does. Returns the places and how each one turned."""
    mixed = np.einsum("pb,bij->pij", amount, moves)
    return np.einsum("pij,pj->pi", mixed, np.c_[places, np.ones(len(places))])[:, :3], mixed[:, :3, :3]


def fit_poses(thing, amount, rounds, gap=0.7):
    """Moves the wool out where the body would come through it in one of the poses."""
    mesh, points = thing.data, np.array(skin["points"])
    corners = [corner for corner, whole in zip(skin["triangles"], skin["whole"]) if whole]
    a, b, c = (points[[corner[n] for corner in corners]] for n in range(3))
    outward = np.sign(np.einsum("ij,ij->i", np.cross(b - a, c - a), (a + b + c) / 3 - (0, 0, 60))[np.abs(a[:, 2] - 62) < 6].sum())
    # The hands only brush against the skirt.
    legs = np.array([name.startswith(("thigh", "calf", "Pelvis", "spine")) for name in NAMES])
    legs = [corner for corner in corners if skin["table"][corner][:, legs].sum() > 2.5]
    edges = np.array([edge.vertices for edge in mesh.edges])
    count = np.maximum(np.bincount(edges.ravel(), minlength=len(mesh.vertices)), 1)[:, None]
    stages = [(skirt, moves, BVHTree.FromPolygons(bend(points, skin["table"], moves)[0].tolist(), legs if skirt else corners)) for skirt, moves in poses()]
    loose = wool_under(mesh)
    for turn in range(rounds):
        skirt, moves, tree = stages[turn % len(stages)]
        places = np.array([vert.co for vert in mesh.vertices])
        posed, turned = bend(places, amount, moves)
        push, height = np.zeros_like(places), places[:, 2]
        # The skin the tree knows ends at the collar.
        share = np.clip((50 - height) / 5, 0, 1) if skirt else np.clip((height - 48) / 6, 0, 1) * np.clip((76 - height) / 3, 0, 1)
        for index in np.flatnonzero(share):
            spot, normal, _, away = tree.find_nearest(posed[index], 9 if skirt else 5)
            if spot:
                inside = -away if (Vector(posed[index]) - spot).dot(normal) * outward < 0 else away
                if inside < gap:
                    way = np.array(Vector((*places[index][:2], 0)).normalized()) if skirt else np.linalg.solve(turned[index], np.array(normal) * outward)
                    push[index] = way * (gap - inside) * 0.6 * share[index]
        for _ in range(40 if skirt else 3):
            total = np.zeros_like(push)
            np.add.at(total, edges[:, 0], push[edges[:, 1]])
            np.add.at(total, edges[:, 1], push[edges[:, 0]])
            push = push * 0.5 + total / count * 0.5
        for index, below in loose.items():
            push[index] = push[below].mean(0)
        for vert, step in zip(mesh.vertices, push):
            vert.co += Vector(step)
    mesh.update()


def unwrap(thing):
    mesh = thing.data
    part = mesh.attributes["part"].data
    strips = [min(abs(part[face.index].value - kind) for kind in (ROPE, TRIM)) < 0.1 for face in mesh.polygons]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for face, strip in zip(mesh.polygons, strips):
        face.select = not strip
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    uvs = mesh.uv_layers.active.data
    for face, strip in zip(mesh.polygons, strips):
        for corner in face.loop_indices if not strip else ():
            uvs[corner].uv.y = ABOVE + uvs[corner].uv.y * (1 - ABOVE)


def bake(thing):
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.render.bake.margin = 6
    material = bpy.data.materials.new("Smock")
    material.use_nodes = True
    thing.data.materials.clear()
    thing.data.materials.append(material)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    end, glow, target = nodes.new("ShaderNodeOutputMaterial"), nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeTexImage")
    links.new(glow.outputs[0], end.inputs[0])

    def picture(name, kind, source=None):
        image = bpy.data.images.new(name, SIZE, SIZE, float_buffer=True, is_data=True)
        target.image = image
        nodes.active = target
        if source:
            links.new(source, glow.inputs[0])
        bpy.ops.object.bake(type=kind)
        pixels = np.empty(SIZE * SIZE * 4, np.float32)
        image.pixels.foreach_get(pixels)
        return pixels.reshape(SIZE, SIZE, 4)

    where = nodes.new("ShaderNodeNewGeometry")
    part = nodes.new("ShaderNodeAttribute")
    part.attribute_name = "part"
    place = picture("place", "EMIT", where.outputs["Position"])
    kind = picture("kind", "EMIT", part.outputs["Fac"])[..., 0]
    scene.cycles.samples = 24
    shade = picture("shade", "AO")[..., 0]
    shade[:int(SIZE * 0.132)] = 0.9
    color, height, rough = paint(place, kind, shade)

    def image(name, pixels, data):
        made = bpy.data.images.new(name, SIZE, SIZE, is_data=data)
        flat = np.ones((SIZE, SIZE, 4), np.float32)
        flat[..., :3] = np.clip(pixels, 0, 1)
        made.pixels.foreach_set(flat.ravel())
        made.filepath_raw, made.file_format = str(OUT / f"smock_{name}.png"), "PNG"
        made.save()
        return made

    image("C", color, False)
    image("ORM", np.stack([shade * 0.6 + 0.4, rough, np.zeros_like(rough)], -1), True)
    relief = bpy.data.images.new("relief", SIZE, SIZE, float_buffer=True, is_data=True)
    flat = np.ones((SIZE, SIZE, 4), np.float32)
    flat[..., :3] = height[..., None]
    relief.pixels.foreach_set(flat.ravel())
    source, bump, surface = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeBump"), nodes.new("ShaderNodeBsdfDiffuse")
    source.image = relief
    bump.inputs["Distance"].default_value = 1
    links.new(source.outputs[0], bump.inputs["Height"])
    links.new(bump.outputs[0], surface.inputs["Normal"])
    links.new(surface.outputs[0], end.inputs[0])
    scene.cycles.samples = 1
    normal = picture("normal", "NORMAL")
    image("N", normal[..., :3], True)


def noise(x, y, z, seed):
    """Smooth random values from 0 to 1."""
    rng = np.random.default_rng(seed)
    table = rng.random((32, 32, 32))
    spots = [np.floor(v).astype(int) for v in (x, y, z)]
    rest = [v - s for v, s in zip((x, y, z), spots)]
    rest = [t * t * (3 - 2 * t) for t in rest]
    total = 0
    for i in range(8):
        bits = (i & 1, i >> 1 & 1, i >> 2 & 1)
        weight = 1
        for t, bit in zip(rest, bits):
            weight = weight * (t if bit else 1 - t)
        total = total + weight * table[tuple((s + bit) % 32 for s, bit in zip(spots, bits))]
    return total


def paint(place, kind, shade):
    x, y, z = place[..., 0], place[..., 1], place[..., 2]
    # Coordinates on the cloth: around it and along it, in centimeters.
    around_cloth, along_cloth = np.arctan2(x, -y) * 13, z.copy()
    sleeve = np.zeros(x.shape, bool)
    for shoulder, elbow, hand in ARMS.values():
        axis = np.array((hand - shoulder).normalized())
        offset = np.stack([x - shoulder.x, y - shoulder.y, z - shoulder.z], -1)
        along = offset @ axis
        side = np.cross(axis, (0, 1, 0))
        side /= np.linalg.norm(side)
        rest = offset - along[..., None] * axis
        mine = (x * elbow.x > 0) & (np.abs(x) > 12.8) & (np.linalg.norm(rest, axis=-1) < 11) & (along > 2)
        sleeve |= mine
        around_cloth = np.where(mine, np.arctan2(rest @ side, -rest[..., 1]) * 6.4, around_cloth)
        along_cloth = np.where(mine, along, along_cloth)
    speckle, cloud = noise(x * 2.6, y * 2.6, z * 2.6, 1), noise(x / 7, y / 7, z / 7, 2)

    def knit(u, v, wide, tall):
        column = u / wide
        inside = np.abs(column - np.round(column)) * 2
        row = v / tall + inside * 0.8
        stitch = np.abs(np.sin(np.pi * row)) ** 0.6 * np.sqrt(np.clip(1 - (inside * 1.02 - 0.5) ** 2 * 3.6, 0, 1))
        return stitch

    def mix(a, b, t):
        return a * (1 - t[..., None]) + np.array(b) * t[..., None]

    wool_relief = knit(around_cloth, along_cloth, 1.25, 0.8)
    color = np.ones(x.shape + (3,)) * (0.29, 0.36, 0.17)
    color = mix(color, (0.21, 0.28, 0.13), np.clip(cloud * 1.6 - 0.4, 0, 1))
    color = mix(color, (0.42, 0.45, 0.24), np.clip(speckle * 3 - 2.1, 0, 1) * 0.7)
    height, rough = wool_relief * 0.075, np.full(x.shape, 0.93)

    # A band with small toadstool-colored zigzags above the hem.
    skirt = ~sleeve & (z < 45)
    zigzag = np.abs(((around_cloth / 3.4) % 1) - 0.5) * 2
    band = skirt & (z > 32.6) & (z < 38.4)
    line = np.abs(z - 34.2 - zigzag * 2.5)
    color = mix(color, (0.74, 0.62, 0.38), (band & (line < 0.62)).astype(float))
    color = mix(color, (0.60, 0.16, 0.09), (band & (np.abs(z - 34.2 - zigzag * 2.5 + 1.5) < 0.4) & (zigzag > 0.25)).astype(float))
    for level in (32.9, 38.2):
        color = mix(color, (0.60, 0.16, 0.09), (skirt & (np.abs(z - level) < 0.42)).astype(float))

    # Patches with stitches: center on the cloth, half size and lean.
    for on_sleeve, left, u, v, wide, tall, lean, tone in ((False, None, 8.5, 42.8, 3.4, 2.7, 0.12, (0.47, 0.33, 0.19)),
                                                          (False, None, -33.0, 60.0, 3.8, 3.4, -0.2, (0.30, 0.25, 0.34)),
                                                          (True, True, 19.0, 18.5, 2.9, 3.4, 0.1, (0.47, 0.33, 0.19))):
        du = (around_cloth - u + 41) % 82 - 41 if not on_sleeve else (around_cloth - u + 20) % 40 - 20
        dv = along_cloth - v
        du, dv = du * math.cos(lean) + dv * math.sin(lean), dv * math.cos(lean) - du * math.sin(lean)
        edge = np.maximum(np.abs(du) - wide, np.abs(dv) - tall) + 0.16 * np.sin(du * 3) * np.sin(dv * 2.7)
        chosen = (sleeve & (x > 0)) if on_sleeve else ~sleeve
        inside = chosen & (edge < 0)
        weave = 0.5 + 0.5 * np.sin(du * 9) * np.sin(dv * 9)
        color = mix(color, tone, inside.astype(float))
        color = np.where(inside[..., None], color * (0.86 + 0.2 * weave + 0.12 * (cloud - 0.5))[..., None], color)
        height = np.where(inside, 0.12 + weave * 0.02, height)
        height = np.where(chosen & (edge >= 0) & (edge < 0.25), 0.01, height)
        run = np.where(np.abs(du) / wide > np.abs(dv) / tall, dv, du)
        stitch = chosen & (np.abs(edge) < 0.5) & (((run / 1.15) % 1) < 0.34)
        color = mix(color, (0.80, 0.72, 0.52), stitch.astype(float))
        height = np.where(stitch, 0.17, height)
    color *= (0.72 + 0.4 * wool_relief)[..., None]

    cap, dot = (np.abs(kind - value) < 0.1 for value in (CAP, DOT))
    for chosen, tone, gloss in ((cap, (0.62, 0.09, 0.05), 0.45), (dot, (0.90, 0.86, 0.75), 0.6)):
        tint = np.array(tone) * (0.95 + 0.22 * (cloud - 0.5) + 0.12 * (speckle - 0.5))[..., None]
        color = np.where(chosen[..., None], tint, color)
        height, rough = np.where(chosen, speckle * 0.02, height), np.where(chosen, gloss, rough)
    grime = np.clip((36 - z) / 6, 0, 1) * cloud * ~sleeve
    color = mix(color, (0.17, 0.13, 0.08), grime * 0.55)
    color *= (0.55 + 0.45 * np.clip(shade, 0, 1))[..., None]

    # The strips: u runs along the tube and v around it.
    u, v = np.meshgrid((np.arange(SIZE) + 0.5) / SIZE, (np.arange(SIZE) + 0.5) / SIZE)
    grain = noise(u * 32 * 6, v * 90, u * 0, 3)
    ribs = np.abs(np.sin(np.pi * u * REPEAT * 2)) ** 0.7
    strands = np.abs(np.sin(np.pi * (u * REPEAT * 2 + v / (ROPE_STRIP[1] - ROPE_STRIP[0]) * 3))) ** 0.7
    for (low, high), tone, relief in ((TRIM_STRIP, (0.60, 0.47, 0.27), ribs), (ROPE_STRIP, (0.50, 0.38, 0.22), strands)):
        mine = (v > low - 0.006) & (v < high + 0.006)
        color = np.where(mine[..., None], np.array(tone) * (0.55 + 0.45 * relief + 0.2 * (grain - 0.5))[..., None], color)
        height, rough = np.where(mine, relief * 0.09 + grain * 0.015, height), np.where(mine, 0.93, rough)
    return color, height, rough


def line(thing, amount):
    """Gives the wool an inside, since the game only draws the front of a surface. It shares the picture of the
    outside, so it has to come after the pictures. Returns how much each point follows each bone."""
    bm = bmesh.new()
    bm.from_mesh(thing.data)
    layer, uv = bm.faces.layers.float["part"], bm.loops.layers.uv.active
    bm.verts.index_update()
    bm.normal_update()
    copies, rows = {}, []
    for face in [face for face in bm.faces if face[layer] == MAIN]:
        for vert in face.verts:
            if vert not in copies:
                copies[vert] = bm.verts.new(vert.co - vert.normal * 0.4)
                rows.append(vert.index)
        made = bm.faces.new([copies[vert] for vert in reversed(face.verts)])
        made.smooth, made[layer] = True, MAIN
        places = {loop.vert: loop[uv].uv.copy() for loop in face.loops}
        for vert, loop in zip(reversed(face.verts), made.loops):
            loop[uv].uv = places[vert]
    bm.to_mesh(thing.data)
    bm.free()
    return np.vstack((amount, amount[rows]))


def undershirt(thing, amount, lift=0.4):
    """Adds a thin layer of the same wool right on the skin. A wide smock can't clear the armpits in every movement,
    so where the body does come through, this shows instead of skin. Returns how much each point follows each bone."""
    corners = [corner for corner, whole in zip(skin["triangles"], skin["whole"]) if whole]
    bm = bmesh.new()
    verts = [bm.verts.new(point) for point in skin["points"]]
    for corner in corners:
        if len(set(corner)) == 3 and not bm.faces.get([verts[n] for n in corner]):
            bm.faces.new([verts[n] for n in corner])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.delete(bm, geom=[vert for vert in bm.verts if not vert.link_faces], context="VERTS")
    bmesh.ops.holes_fill(bm, edges=bm.edges, sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    solid = bpy.data.objects.new("Undershirt", bpy.data.meshes.new("Undershirt"))
    bm.to_mesh(solid.data)
    bm.free()
    scene.collection.objects.link(solid)
    even = solid.modifiers.new("Even", "REMESH")
    even.mode, even.voxel_size = "VOXEL", 0.8
    mesh = bpy.data.meshes.new_from_object(solid.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    # Lay the even points back on the skin, and keep what the smock hides.
    tree, places, keep = BVHTree.FromPolygons(skin["points"], corners), [], []
    for vert in mesh.vertices:
        spot, _, _, away = tree.find_nearest(vert.co)
        places.append(spot + vert.normal * lift)
        keep.append(away < 1 and 47 < spot.z < 75 and abs(spot.x) < 21)
    bm = bmesh.new()
    bm.from_mesh(thing.data)
    layer, uv = bm.faces.layers.float["part"], bm.loops.layers.uv.active
    bm.faces.ensure_lookup_table()
    wool = [face for face in bm.faces if face[layer] == MAIN][:sum(face[layer] == MAIN for face in bm.faces) // 2]
    parts = [tuple(loops) for face in wool for loops in ((face.loops[0], face.loops[n], face.loops[n + 1]) for n in range(1, len(face.loops) - 1))]
    outside = BVHTree.FromPolygons([vert.co for vert in bm.verts], [[loop.vert.index for loop in part] for part in parts])
    made, used = {}, []
    for face in mesh.polygons:
        if not all(keep[n] for n in face.vertices):
            continue
        for n in face.vertices:
            if n not in made:
                made[n] = bm.verts.new(places[n])
                used.append(n)
        new = bm.faces.new([made[n] for n in face.vertices])
        new.smooth, new[layer] = True, MAIN
        # It continues the picture of the wool in front of it.
        part = parts[outside.find_nearest(sum((places[n] for n in face.vertices), Vector()) / len(face.vertices))[2]]
        for loop in new.loops:
            where = barycentric_transform(loop.vert.co, *(other.vert.co for other in part), *(Vector((*other[uv].uv, 0)) for other in part))
            loop[uv].uv = where.xy
    bm.to_mesh(thing.data)
    bm.free()
    bpy.data.objects.remove(solid)
    return np.vstack((amount, strongest(follow_skin([places[n] for n in used]))))


# The game's axes to glTF's: Y is up, and centimeters become meters. The smock itself is in Blender's.
def matrix(name):
    x, y, z, w = POSE[name]["turn"]
    turn, at = Quaternion((w, x, y, z)).normalized().to_matrix(), POSE[name]["place"]
    order = (0, 2, 1)
    result = Matrix.Identity(4)
    for r in range(3):
        for c in range(3):
            result[r][c] = turn[order[r]][order[c]]
        result[r][3] = at[order[r]] / 100
    return result


def columns(m):
    return [m[r][c] for c in range(4) for r in range(4)]


def export(thing, names, amount):
    mesh = thing.data
    mesh.calc_loop_triangles()
    uvs = mesh.uv_layers.active.data
    normals = mesh.corner_normals
    points, seen, faces = [], {}, []
    for triangle in mesh.loop_triangles:
        for corner in triangle.loops:
            vert = mesh.loops[corner].vertex_index
            uv, normal = uvs[corner].uv, normals[corner].vector
            key = (vert, round(uv.x, 5), round(uv.y, 5), round(normal.x, 2), round(normal.y, 2), round(normal.z, 2))
            if key not in seen:
                seen[key] = len(points)
                points.append((mesh.vertices[vert].co, normal, uv, vert))
            faces.append((seen[key],))
    world = {name: matrix(name) for name in NAMES}
    nodes = []
    for name in NAMES:
        parent = POSE[name]["parent"]
        node = {"name": name, "matrix": columns(world[parent].inverted() @ world[name] if parent else world[name])}
        children = [NAMES.index(other) for other in NAMES if POSE[other]["parent"] == name]
        if children:
            node["children"] = children
        nodes.append(node)
    nodes.append({"name": "SK_CampSmock", "mesh": 0, "skin": 0})
    joints, weights = [], []
    for _, _, _, vert in points:
        best = np.argsort(amount[vert])[::-1][:4]
        total = amount[vert][best].sum()
        joints.append([NAMES.index(names[i]) if amount[vert][i] else 0 for i in best])
        weights.append([float(amount[vert][i] / total) for i in best])
    data, views, accessors = bytearray(), [], []

    def add(rows, code, shape, component, **extra):
        flat = [value for row in rows for value in row]
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": struct.calcsize(f"<{len(flat)}{code}")})
        data.extend(struct.pack(f"<{len(flat)}{code}", *flat))
        data.extend(b"\0" * (-len(data) % 4))
        accessors.append({"bufferView": len(views) - 1, "componentType": component, "count": len(rows), "type": shape, **extra})
        return len(accessors) - 1

    spots = [(p.x / 100, p.z / 100, -p.y / 100) for p, _, _, _ in points]
    attributes = {
        "POSITION": add(spots, "f", "VEC3", 5126, min=[min(c) for c in zip(*spots)], max=[max(c) for c in zip(*spots)]),
        "NORMAL": add([(n.x, n.z, -n.y) for _, n, _, _ in points], "f", "VEC3", 5126),
        "TEXCOORD_0": add([(uv.x, 1 - uv.y) for _, _, uv, _ in points], "f", "VEC2", 5126),
        "JOINTS_0": add(joints, "H", "VEC4", 5123), "WEIGHTS_0": add(weights, "f", "VEC4", 5126)}
    indices = add(faces, "I", "SCALAR", 5125)
    binds = add([columns(world[name].inverted()) for name in NAMES], "f", "MAT4", 5126)
    file = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0, len(nodes) - 1]}], "nodes": nodes,
            "meshes": [{"name": "SK_CampSmock", "primitives": [{"attributes": attributes, "indices": indices, "material": 0}]}],
            "materials": [{"name": "MI_CampSmock"}],
            "skins": [{"name": "Gnome", "joints": list(range(len(NAMES))), "skeleton": 0, "inverseBindMatrices": binds}],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(data)}]}
    text = json.dumps(file, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    (OUT / "smock.glb").write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)) + struct.pack("<I4s", len(text), b"JSON")
                                    + text + struct.pack("<I4s", len(data), b"BIN\0") + data)
    print(f"RESULT {len(points)} points, {len(faces) // 3} triangles")


def icon(thing):
    material = bpy.data.materials.new("Icon")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    end, surface = nodes.new("ShaderNodeOutputMaterial"), nodes.new("ShaderNodeBsdfPrincipled")
    color, relief, turn = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeNormalMap")
    color.image = bpy.data.images.load(str(OUT / "smock_C.png"))
    relief.image = bpy.data.images.load(str(OUT / "smock_N.png"))
    relief.image.colorspace_settings.name = "Non-Color"
    surface.inputs["Roughness"].default_value = 0.9
    links.new(color.outputs[0], surface.inputs["Base Color"])
    links.new(relief.outputs[0], turn.inputs["Color"])
    links.new(turn.outputs[0], surface.inputs["Normal"])
    links.new(surface.outputs[0], end.inputs[0])
    thing.data.materials.clear()
    thing.data.materials.append(material)
    scene.world = bpy.data.worlds.new("Icon")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.58, 0.62, 1)
    for power, lean in ((3.2, (0.8, 0.0, 0.6)), (1.2, (1.1, 0.0, -2.2))):
        sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
        sun.data.energy, sun.rotation_euler = power, lean
        scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    camera.data.type, camera.data.ortho_scale, camera.data.clip_end = "ORTHO", 70, 1000
    middle = Vector((0, 0, 57.5))
    camera.location = middle + Vector((90, -260, 70))
    camera.rotation_euler = (middle - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera, scene.view_settings.view_transform = camera, "Standard"
    scene.render.engine, scene.cycles.samples, scene.render.film_transparent = "CYCLES", 48, True
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = str(OUT / "smock-icon.png")
    bpy.ops.render.render(write_still=True)


OUT.mkdir(parents=True, exist_ok=True)
smock = build()
unwrap(smock)
names, amount = shares(smock)
# Dropping the weaker bones first would leave uneven weights and dent the wool, so it comes in between.
fit_poses(smock, amount, 40, 0.95)
amount = strongest(amount)
fit_poses(smock, amount, 5, 0.5)
bake(smock)
amount = undershirt(smock, line(smock, amount))
export(smock, names, amount)
gaps = [(near.find(vert.co)[2], tuple(round(n, 1) for n in vert.co)) for vert in smock.data.vertices]
icon(smock)
print(f"RESULT the closest point is {min(gaps)[0]:.2f} cm from the gnome, at {min(gaps)[1]}")
