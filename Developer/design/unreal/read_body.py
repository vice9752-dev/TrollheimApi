"""Reads the gnome's body from your own copy of the game, so clothes can follow it.

    blender -b --factory-startup --python-exit-code 1 --python read_body.py -- BODY.uexp cloth-probe.txt BODY.json

UnrealPak writes BODY.uexp from the game's pakchunk0-Windows.utoc:

    UnrealPak.exe GAME.utoc -Extract FOLDER -Filter="*SK_SprygGnomeBody_M01*"

cloth-probe.txt comes from tools/ClothProbe and has the names of the bones. BODY.json gets the points, triangles
and bone weights. They belong to the game, so don't share that file or add it to a repository.
"""
import json
import struct
import sys

import numpy as np

SOURCE, PROBE, OUT = sys.argv[sys.argv.index("--") + 1:][:3]
data = open(SOURCE, "rb").read()


def number(at):
    return struct.unpack_from("<I", data, at)[0]


def array(at):
    """An array is stored as the size of an entry, the number of entries and the entries."""
    return number(at), number(at + 4), at + 8


# The points of the most detailed version come first: 12 bytes each, with their number written twice.
at = 0
while True:
    at = data.index(struct.pack("<I", 12), at)
    if 1000 < number(at + 4) < 500000 and number(at + 8) == 12 and number(at + 12) == number(at + 4):
        break
    at += 1
start, count = at, number(at + 4)
points = np.frombuffer(data, "<f4", count * 3, at + 16).reshape(-1, 3)

# The triangles end where the points begin.
for at in range(start - 8, 0, -1):
    size, entries, first = array(at)
    if size in (2, 4) and entries > 3000 and entries % 3 == 0 and first + size * entries == start:
        triangles = np.frombuffer(data, f"<u{size}", entries, first).reshape(-1, 3)
        break
else:
    raise SystemExit("found no triangles")

# After the points: directions and picture coordinates, then the weights. Each point has its own number of bones.
at = start + 16 + 12 * count + 18
for _ in range(2):
    size, entries, first = array(at)
    at = first + size * entries
varies, most, _, same, wide_bones, wide_weights = struct.unpack_from("<6I", data, at + 2)
if not varies or same != count or wide_bones or wide_weights:
    raise SystemExit("the weights are stored in another way than expected")
size, entries, first = array(at + 26)
weights, at = np.frombuffer(data, "u1", size * entries, first), first + size * entries
size, entries, first = array(at + 6)
places = np.frombuffer(data, "<u4", count, first)
if entries != count:
    raise SystemExit("the weights are incomplete")

# The weights number the bones of this model. A list before the triangles says which bones of the gnome those are.
names = [line[8:].split("|")[0].strip() for line in open(PROBE) if len(line.split("|")) == 4 and line.split("|")[1].strip().lstrip("-").isdigit()]
for at in range(start):
    length = number(at)
    if 2 <= length <= 1000 and at + 12 + 2 * length < start and number(at + 4 + 2 * length) == count and number(at + 8 + 2 * length) == most:
        bones = struct.unpack_from(f"<{length}H", data, at + 4)
        if max(bones) < len(names) and len(set(bones)) == length:
            break
else:
    raise SystemExit("found no list of bones")

shares = []
for place in places:
    at, length = int(place >> 8), int(place & 255)
    shares.append([[names[bones[bone]], int(share)] for bone, share in zip(weights[at:at + length], weights[at + length:at + 2 * length]) if share])
if any(sum(share for _, share in point) != 255 for point in shares):
    raise SystemExit("the weights don't add up")
with open(OUT, "w") as file:
    json.dump({"points": np.round(points, 4).astype(float).tolist(), "triangles": triangles.tolist(), "weights": shares}, file)
print(f"RESULT {count} points, {len(triangles)} triangles, up to {most} bones each")
