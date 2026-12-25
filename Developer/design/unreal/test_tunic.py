"""Makes a simple tunic that bends with the gnome, as a GLB with bones. It only tests whether the game
accepts clothes made with the Unreal Editor.

    python test_tunic.py OUTPUT.glb

The bones have the names of the gnome's. Their places come from gnome_pose.json, which tools/BodyProbe
measured on a standing gnome. Any pose works, as long as the model is built around the same one.
"""
import json
import math
import struct
import sys
from pathlib import Path

POSE = json.loads((Path(__file__).parent / "gnome_pose.json").read_text())
NAMES = list(POSE)
SIDES = 24


def place(name):
    return POSE[name]["place"]


def mix(a, b, t):
    return [x + (y - x) * t for x, y in zip(a, b)]


def sub(a, b):
    return [x - y for x, y in zip(a, b)]


def unit(v):
    size = math.sqrt(sum(x * x for x in v))
    return [x / size for x in v]


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


points, normals, uvs, weights, triangles = [], [], [], [], []


def tube(rings, strip):
    """Joins rings of (center, side axis, front axis, half width, half depth, function for the weights)."""
    first, length = len(points), 0
    for n, (center, side, front, width, depth, weigh) in enumerate(rings):
        if n:
            length += math.dist(center, rings[n - 1][0])
        for i in range(SIDES + 1):
            turn = 2 * math.pi * i / SIDES
            c, s = math.cos(turn), math.sin(turn)
            point = [center[k] + side[k] * c * width + front[k] * s * depth for k in range(3)]
            points.append(point)
            normals.append(unit([side[k] * c / width + front[k] * s / depth for k in range(3)]))
            uvs.append((strip + 0.3 * i / SIDES, min(length / 60, 1)))
            weights.append(weigh(point))
    for n in range(len(rings) - 1):
        for i in range(SIDES):
            a = first + n * (SIDES + 1) + i
            b = a + SIDES + 1
            for corner in ((a, b, a + 1), (a + 1, b, b + 1)):
                p, q, r = (points[k] for k in corner)
                face = cross(sub(q, p), sub(r, p))
                # The corners go counterclockwise in glTF, whose axes are a mirror image of the game's.
                outward = sum(x * y for x, y in zip(face, normals[corner[0]])) < 0
                triangles.append(corner if outward else (corner[0], corner[2], corner[1]))


def torso():
    def body(name_a, name_b, t):
        return lambda _: {name_a: 1 - t, name_b: t}

    def skirt(drop):
        # Lower down, each side follows its own leg.
        def weigh(point):
            left = min(max((point[0] - place("Pelvis")[0]) / 12 + 0.5, 0), 1)
            legs = 0.75 * drop
            return {"Pelvis": 1 - legs, "thigh_l": legs * left, "thigh_r": legs * (1 - left)}
        return weigh

    rings, hips = [], place("Pelvis")
    for n in range(8, 0, -1):
        drop = n / 8
        rings.append(([hips[0], hips[1] + 3 * drop, hips[2] - 19 * drop], [1, 0, 0], [0, 1, 0],
                      13.5 + 3.5 * drop, 12 + 3 * drop, skirt(drop)))
    spine = ["Pelvis", "spine_01", "spine_02", "spine_03", "spine_04", "spine_05"]
    widths = [13.5, 13.5, 13.6, 13.8, 14.0, 12.5]
    for n in range(len(spine) - 1):
        a, b = spine[n], spine[n + 1]
        steps = 4 if n == 4 else 1
        for step in range(steps):
            t = step / steps
            center = mix(place(a), place(b), t)
            up = unit(sub(place(b), place(a)))
            front = unit(sub([0, 1, 0], [up[1] * x for x in up]))
            rings.append((center, [1, 0, 0], front, widths[n] + (widths[n + 1] - widths[n]) * t, 12, body(a, b, t)))
    top, neck = place("spine_05"), place("neck_01")
    up = unit(sub(neck, top))
    front = unit(sub([0, 1, 0], [up[1] * x for x in up]))
    rings.append((top, [1, 0, 0], front, 12.5, 11, body("spine_05", "neck_01", 0)))
    rings.append((mix(top, neck, 0.8), [1, 0, 0], front, 9, 8, body("spine_05", "neck_01", 0.3)))
    tube(rings, 0.0)


def sleeve(side, strip):
    shoulder, elbow, hand = (place(f"{name}_{side}") for name in ("upperarm", "lowerarm", "hand"))
    upper, lower, rings = unit(sub(elbow, shoulder)), unit(sub(hand, elbow)), []
    across = unit(cross(upper, [0, 1, 0]))

    def ring(center, along, size, share):
        front = unit(cross(across, along))
        flat = unit(cross(along, front))
        # share: 0 is all upper arm, 1 is all lower arm.
        inner = max(0.0, 0.5 - math.dist(center, shoulder) / 8) if share == 0 else 0
        rings.append((center, flat, front, size, size, lambda _: {
            f"clavicle_{side}": inner, f"upperarm_{side}": (1 - inner) * (1 - share), f"lowerarm_{side}": share}))

    ring(mix(shoulder, elbow, 0.0), upper, 7.0, 0)
    for t in (0.2, 0.4, 0.6, 0.75):
        ring(mix(shoulder, elbow, t), upper, 6.8 - 0.8 * t, 0)
    ring(mix(shoulder, elbow, 0.88), unit(mix(upper, lower, 0.25)), 6.0, 0.25)
    ring(elbow, unit(mix(upper, lower, 0.5)), 6.0, 0.5)
    ring(mix(elbow, hand, 0.14), unit(mix(upper, lower, 0.75)), 6.0, 0.75)
    for t in (0.35, 0.6, 0.85):
        ring(mix(elbow, hand, t), lower, 6.0 + 0.8 * t, 1)
    tube(rings, strip)


# The game's axes to glTF's: Y is up, and centimeters become meters.
def axes(v):
    return [v[0], v[2], v[1]]


def matrix(turn, at):
    x, y, z, w = turn
    size = math.sqrt(x * x + y * y + z * z + w * w)
    x, y, z, w = (n / size for n in turn)
    rows = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    order = (0, 2, 1)
    result = [[rows[order[r]][order[c]] for c in range(3)] for r in range(3)]
    return [row + [value / 100] for row, value in zip(result, axes(at))] + [[0, 0, 0, 1]]


def inverse(m):
    turn = [[m[c][r] for c in range(3)] for r in range(3)]
    return [turn[r] + [-sum(turn[r][k] * m[k][3] for k in range(3))] for r in range(3)] + [[0, 0, 0, 1]]


def times(a, b):
    return [[sum(a[r][k] * b[k][c] for k in range(4)) for c in range(4)] for r in range(4)]


def columns(m):
    return [m[r][c] for c in range(4) for r in range(4)]


def main(path):
    torso()
    sleeve("l", 0.34)
    sleeve("r", 0.67)
    world = {name: matrix(POSE[name]["turn"], POSE[name]["place"]) for name in NAMES}
    nodes = []
    for name in NAMES:
        parent = POSE[name]["parent"]
        local = times(inverse(world[parent]), world[name]) if parent else world[name]
        node = {"name": name, "matrix": columns(local)}
        children = [NAMES.index(other) for other in NAMES if POSE[other]["parent"] == name]
        if children:
            node["children"] = children
        nodes.append(node)
    nodes.append({"name": "SK_CampTunic", "mesh": 0, "skin": 0})

    joints, shares = [], []
    for entry in weights:
        best = sorted(((share, NAMES.index(name)) for name, share in entry.items() if share > 0), reverse=True)[:4]
        total = sum(share for share, _ in best)
        best += [(0, 0)] * (4 - len(best))
        joints.append([index for _, index in best])
        shares.append([share / total for share, _ in best])

    data, views, accessors = bytearray(), [], []

    def add(rows, code, kind, component, **extra):
        flat = [value for row in rows for value in row]
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": struct.calcsize(f"<{len(flat)}{code}")})
        data.extend(struct.pack(f"<{len(flat)}{code}", *flat))
        data.extend(b"\0" * (-len(data) % 4))
        accessors.append({"bufferView": len(views) - 1, "componentType": component, "count": len(rows), "type": kind, **extra})
        return len(accessors) - 1

    spots = [[value / 100 for value in axes(point)] for point in points]
    attributes = {
        "POSITION": add(spots, "f", "VEC3", 5126, min=[min(c) for c in zip(*spots)], max=[max(c) for c in zip(*spots)]),
        "NORMAL": add([axes(normal) for normal in normals], "f", "VEC3", 5126),
        "TEXCOORD_0": add(uvs, "f", "VEC2", 5126),
        "JOINTS_0": add(joints, "H", "VEC4", 5123),
        "WEIGHTS_0": add(shares, "f", "VEC4", 5126)}
    faces = add([[corner] for triangle in triangles for corner in triangle], "H", "SCALAR", 5123)
    binds = add([columns(inverse(world[name])) for name in NAMES], "f", "MAT4", 5126)
    file = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0, len(nodes) - 1]}], "nodes": nodes,
            "meshes": [{"name": "SK_CampTunic", "primitives": [{"attributes": attributes, "indices": faces, "material": 0}]}],
            "materials": [{"name": "M_CampTunic", "doubleSided": True, "pbrMetallicRoughness": {"metallicFactor": 0}}],
            "skins": [{"name": "Gnome", "joints": list(range(len(NAMES))), "skeleton": 0, "inverseBindMatrices": binds}],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(data)}]}
    text = json.dumps(file, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)) + struct.pack("<I4s", len(text), b"JSON")
                           + text + struct.pack("<I4s", len(data), b"BIN\0") + data)
    print(f"{len(points)} points, {len(triangles)} triangles, {len(NAMES)} bones")


main(sys.argv[1])
