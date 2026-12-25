"""Compares the blanks with the game's own definitions.

    python check_slots.py ENGINE GAME WORK [OUTPUT of pack_slots.py]

Reads both with Unreal's own packer into the empty folder WORK. It checks that the fields which switch
things off are where the game has them, that each blank stores nothing else, and that it is made from the
same type. Run it after a game update, even without OUTPUT. Never commit what it extracts.
"""
import struct
import subprocess
import sys
from collections import Counter
from pathlib import Path

engine, game, work = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
packer = engine / "Engine" / "Binaries" / "Win64" / "UnrealPak.exe"
CLASS_DEFAULTS = 0x10


def extract(container, folder, pattern):
    subprocess.run([packer, container, "-Extract", folder, f"-Filter={pattern}"], stdout=subprocess.DEVNULL)
    return sorted(folder.rglob("*.uexp"))


def fields(data, at):
    """Returns the numbers of the stored fields, and whether each is stored as zero (off)."""
    number, zeros, runs = 0, 0, []
    while True:
        bits, = struct.unpack_from("<H", data, at)
        at += 2
        number += bits & 127
        count, zero = bits >> 9, bits >> 7 & 1
        runs.append((number, count, zero))
        number += count
        zeros += count * zero
        if bits >> 8 & 1:
            break
    mask = int.from_bytes(data[at:at + (1 if zeros <= 8 else 2 if zeros <= 16 else (zeros + 31) // 32 * 4)], "little") if zeros else 0
    result, seen = {}, 0
    for first, count, zero in runs:
        for offset in range(count):
            result[first + offset] = bool(zero and mask >> seen & 1)
            seen += zero
    return result


def read(path):
    """Returns the type an asset is made from (as the game's own number for it) and its stored fields."""
    head, data = path.with_suffix(".uheader").read_bytes(), path.read_bytes()
    first, last = struct.unpack_from("<2i", head, 32)
    exports = [struct.unpack_from("<QQII4QQI", head, at) for at in range(first, last, 72)]
    parent = next((export[6] for export in exports if export[6] != 2 ** 64 - 1), exports[0][5])
    defaults = next((export for export in exports if export[9] & CLASS_DEFAULTS), exports[0])
    return parent, fields(data, defaults[0])


# A blank's name, a game folder with that type, and the fields that must be off
CHECKS = {"Item_Mod0": ("Item_Brick", {0, 1}), "Item_ModFood": ("Item_ForestJam", {17, 18}), "Tile_ModProp": ("Tile_BirdsNest", {23, 24}),
          "Tile_ModTile": ("Tile_ZiplineRope", {20, 21}), "Recipe_Mod": ("DEPRECATED_Recipe_DazzleArrow", {7})}
theirs = {}
for index, container in enumerate(sorted((game / "Content" / "Paks").glob("pakchunk0_s2-Windows.utoc"))):
    for part, pattern in enumerate(("*/Data/Item/*", "*/Data/Construction/Definitions/*", "*/Data/Crafting/*")):
        theirs.update((path.stem, path) for path in extract(container, work / f"game{index}{part}", pattern))
kinds, off = {}, {}
for path in theirs.values():
    if path.stem.startswith(("Item_", "Tile_", "Recipe_", "DEPRECATED_Recipe_")):
        parent, stored = read(path)
        kinds[path.stem] = parent
        off.setdefault(parent, Counter()).update(number for number, zero in stored.items() if zero)
bad = 0
for name, (model, switches) in CHECKS.items():
    if model not in kinds:
        print("MISSING the game has no", model)
        bad += 1
        continue
    seen = off[kinds[model]]
    # The second switch of buildings is rarely off in the game.
    if not seen[min(switches)]:
        print("MOVED the game never switches off field", min(switches), "of things like", model)
        bad += 1
    print(f"{model}: the game's own off fields are", dict(sorted(seen.items())))
if len(sys.argv) > 4:
    paks = Path(sys.argv[4]) / "Content" / "Paks" / "~mods"
    blanks = extract(paks / "TrollheimSlots.utoc", work / "blanks", "*")
    total = Counter()
    for path in blanks:
        name = next(name for name in CHECKS if path.stem.startswith(name) or name == "Item_Mod0" and path.stem == "Item_Mod100")
        model, switches = CHECKS[name]
        parent, stored = read(path)
        if parent != kinds[model] or set(stored) != switches or not all(stored.values()):
            print("BAD", path.stem, f"{parent:x}", f"{kinds[model]:x}", stored)
            bad += 1
        total[name] += 1
    print("blanks:", dict(total))
print("problems:", bad)
sys.exit(bad > 0)
