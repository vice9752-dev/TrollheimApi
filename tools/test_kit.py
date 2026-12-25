"""Run the kit's offline Lua, settings menu and reference checks."""
import argparse
import os
from pathlib import Path
import subprocess
import sys

from lupa.lua54 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--minimap", type=Path, help="also exercise the Minimap's preferences.lua")
    args = parser.parse_args()
    menu_args = ["--minimap", str(args.minimap.resolve())] if args.minimap else []
    os.chdir(ROOT)
    for fixture in sorted((ROOT / "tools").glob("test_*.lua")):
        print(fixture.name, flush=True)
        LuaRuntime(unpack_returned_tuples=True).eval("dofile")(fixture.relative_to(ROOT).as_posix())
    for name, options in (("test_settings.py", []), ("test_menu.py", menu_args), ("test_reference.py", []), ("test_game_items.py", [])):
        print(name, flush=True)
        subprocess.run([sys.executable, str(ROOT / "tools" / name), *options], check=True)


if __name__ == "__main__":
    main()
