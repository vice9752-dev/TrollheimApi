"""Check that game_items.lua lists the items in reference.json. Run with --write to rebuild its list."""
import json
from collections import defaultdict
from pathlib import Path
import re
import sys
import textwrap

ROOT = Path(__file__).resolve().parents[1]
API = ROOT / "Binaries/Win64/ue4ss/Mods/shared/TrollheimAPI"
START, END = "local folders = {\n", "}\n-- End of the list"


def listing():
    slots = set()
    for name in ("item_slots.lua", "food_slots.lua"):
        slots.update(re.findall(r'"(\w+)"', (API / name).read_text(encoding="utf-8")))
    folders = defaultdict(set)
    for entry in json.loads((ROOT / "Developer/reference.json").read_text(encoding="utf-8"))["types"]:
        match = re.fullmatch(r"/Game/Data/Item/(?:(.+)/)?Item_(\w+)\.Item_\2_C", entry["path"])
        # Custom items own the unused ones.
        if match and match[1] != "Recipe" and match[2] not in slots:
            folders[match[1] or ""].add(match[2])
    lines = []
    for folder, names in sorted(folders.items()):
        text = textwrap.fill(" ".join(sorted(names)), 108, break_long_words=False)
        lines.append(f'    ["{folder}"]=[[\n{text}]],\n')
    return "".join(lines)


def main():
    path = API / "game_items.lua"
    text = path.read_text(encoding="utf-8")
    before, rest = text.split(START)
    current, after = rest.split(END)
    expected = listing()
    if "--write" in sys.argv:
        path.write_text(before + START + expected + END + after, encoding="utf-8", newline="\n")
    else:
        assert current == expected, "game_items.lua is outdated. Run tools/test_game_items.py --write"
    print(f"{len(expected.split())} words in the game item list")


if __name__ == "__main__":
    main()
