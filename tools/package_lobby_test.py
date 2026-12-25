"""Package the runtime, the content examples and LobbyTest for the guest in a two-player test."""
import argparse
import hashlib
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MODS = "Binaries/Win64/ue4ss/Mods"
EXAMPLES = ("GnomeDyes", "CampRecipes", "CampItems", "CampGear", "CampClothes", "CampFurniture")


def files():
    mods, lobby = ROOT / MODS, ROOT / "tools/LobbyTest"
    for path in sorted(mods.rglob("*")):
        if path.suffix in {".lua", ".dll"} or path.name == "enabled.txt":
            yield f"{MODS}/{path.relative_to(mods).as_posix()}", path
    for folder in ("Content/Paks/~mods", "Mods/TrollheimApi"):
        for path in sorted((ROOT / folder).iterdir()):
            yield f"{folder}/{path.name}", path
    for name in EXAMPLES:
        folder = ROOT / "Developer/examples" / name
        for path in sorted(p for p in folder.rglob("*") if p.is_file()):
            yield f"{MODS}/{name}/{path.relative_to(folder).as_posix()}", path
    # Without host.txt the mod acts as the guest.
    for name in ("enabled.txt", "Scripts/main.lua"):
        yield f"{MODS}/LobbyTest/{name}", lobby / name
    yield f"{MODS}/shared/TrollheimAPI/LICENSE.txt", ROOT / "LICENSE"
    yield "Lobby test.txt", lobby / "Lobby test.txt"


if __name__ == "__main__":
    published = {line.split()[0] for line in (ROOT / "SHA256SUMS").read_text(encoding="utf-8").splitlines() if line}
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--round", type=int, default=1, help="number for the ZIP name, so testers don't mix them up")
    target = ROOT / f"dist/Trollheim-Lobby-Test-Guest-{parser.parse_args().round}.zip"
    target.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, path in files():
            data = path.read_bytes()
            if path.suffix == ".dll" and hashlib.sha256(data).hexdigest() not in published:
                raise ValueError(f"{path.name} differs from the published hashes")
            if path.suffix == ".txt" or path.name == "LICENSE":
                data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
            archive.writestr(name, data)
    print(target.name, target.stat().st_size, "bytes")
