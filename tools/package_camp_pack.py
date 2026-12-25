"""Package Camp Pack for players. The ZIP unpacks into the game's TrollheimGnomes folder."""
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "CampPack"
MOD = "Binaries/Win64/ue4ss/Mods/CampPack"
VERSION = re.search(r'id="CampPack", version="(\d+\.\d+\.\d+)"', (PACK / "Scripts/main.lua").read_text(encoding="utf-8"))[1]


def files():
    yield "Camp Pack - read me.txt", PACK / "README.txt"
    for name in ("enabled.txt", "Scripts/main.lua"):
        yield f"{MOD}/{name}", PACK / name
    for folder in ("icons", "models"):
        for path in sorted((PACK / folder).iterdir()):
            yield f"{MOD}/{folder}/{path.name}", path
    yield f"{MOD}/LICENSE.txt", ROOT / "LICENSE"
    for kind in ("pak", "ucas", "utoc"):
        yield f"Content/Paks/~mods/CampPack.{kind}", PACK / f"paks/CampPack.{kind}"


if __name__ == "__main__":
    if not (PACK / "README.txt").read_text(encoding="utf-8").startswith(f"CAMP PACK {VERSION}\n"):
        raise ValueError("README.txt names another version than Scripts/main.lua")
    target = ROOT / f"dist/CampPack-{VERSION}.zip"
    target.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(target, "w") as archive:
        for name, path in files():
            data = path.read_bytes()
            if name.endswith(".txt"):
                data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
            entry = zipfile.ZipInfo(name)
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    print(target.name, target.stat().st_size, "bytes")
