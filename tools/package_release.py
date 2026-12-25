"""Package the shared runtime and offline developer kit."""
import argparse
import hashlib
from pathlib import Path
import re
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION_MODULE = ROOT / "Binaries/Win64/ue4ss/Mods/shared/TrollheimAPI/version.lua"
VERSION = re.fullmatch(r'return "(\d+\.\d+\.\d+)"\s*', VERSION_MODULE.read_text(encoding="utf-8"))[1]


def checksums(paths, base):
    return "".join(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(base).as_posix()}\n"
                   for path in sorted(paths, key=lambda p: p.as_posix()) if path.suffix.lower() == ".dll")


TEXT = {".cmake", ".cpp", ".hpp", ".html", ".json", ".lua", ".md", ".py", ".txt"}


def guide_files(readme):
    links = re.findall(r"\]\((docs/[\w-]+\.md)(?:#[\w-]+)?\)", readme.read_text(encoding="utf-8"))
    pages = {ROOT / link for link in links}
    if ROOT / "docs/installation.md" not in pages:
        raise ValueError("The guide index must link the runtime installation instructions")
    images = set()
    for page in pages:
        for image in re.findall(r"!\[[^\]]*\]\((images/[\w.-]+)\)", page.read_text(encoding="utf-8")):
            images.add(page.parent / image)
    return pages | images


def package(label, paths, readme, base=ROOT):
    target = ROOT / "dist" / f"TrollheimApi-{label}-{VERSION}.zip"
    target.parent.mkdir(exist_ok=True)
    entries = [("README.md", readme)]
    for image in re.findall(r"!\[[^\]]*\]\((images/[\w.-]+)\)", readme.read_text(encoding="utf-8")):
        entries.append((image, readme.parent / image))
    entries.extend(sorted((path.relative_to(base).as_posix(), path) for path in paths))
    with tempfile.NamedTemporaryFile(dir=target.parent, suffix=".tmp", delete=False) as handle:
        temp = Path(handle.name)
    try:
        with zipfile.ZipFile(temp, "w") as archive:
            for name, path in entries:
                data = path.read_bytes()
                if path.suffix in TEXT or path.name == "LICENSE":
                    data = data.replace(b"\r\n", b"\n")
                entry = zipfile.ZipInfo(name)
                entry.create_system = 3
                entry.external_attr = 0o100644 << 16
                archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
            manifest = zipfile.ZipInfo("SHA256SUMS")
            manifest.create_system = 3
            manifest.external_attr = 0o100644 << 16
            archive.writestr(manifest, checksums(paths, base).encode("utf-8"))
        with zipfile.ZipFile(temp) as archive:
            published = (ROOT / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
            packed = [f"{hashlib.sha256(archive.read(name)).hexdigest()}  {name}"
                      for name in sorted(archive.namelist()) if name.lower().endswith(".dll")]
            if packed != archive.read("SHA256SUMS").decode("utf-8").splitlines() or not set(packed) <= set(published):
                raise ValueError("Packaged DLLs differ from the published hashes")
            if archive.testzip() is not None:
                raise RuntimeError("Archive integrity check failed")
        temp.replace(target)
    finally:
        temp.unlink(missing_ok=True)
    print(target.name, target.stat().st_size, "bytes")


if __name__ == "__main__":
    mods = ROOT / "Binaries/Win64/ue4ss/Mods"
    runtime = [
        ROOT / "LICENSE",
        *mods.rglob("*.lua"),
        *mods.rglob("enabled.txt"),
        mods / "TrollheimModSettings/Scripts/MenuInput.dll",
        mods / "TrollheimRuntime/Scripts/CraftEvents.dll",
        mods / "TrollheimRuntime/Scripts/ReflectedTypes.dll",
        mods / "TrollheimRuntime/Scripts/WorldData.dll",
    ]
    # The places for custom content belong beside Binaries in the game's folder.
    runtime += [ROOT / "Content/Paks/~mods" / f"TrollheimSlots.{kind}" for kind in ("pak", "ucas", "utoc")]
    runtime.append(ROOT / "Mods/TrollheimApi/TrollheimApi.uplugin")
    kit = ROOT / "Developer"
    developer = [kit / name for name in ("API.txt", "reference.json", "Reference.html")]
    for pattern in ("examples/**/main.lua", "examples/**/enabled.txt", "examples/*/icons/*.png", "examples/*/models/*.glb", "examples/*/paks/*", "examples/*/dlls/main.dll", "editor/*.lua",
                    "native/include/**/*.hpp", "native/tests/*.cpp", "native/*.cpp", "native/*.hpp", "design/**/*.py", "design/**/*.json", "design/**/*.figcraft",
                    "design/unreal/slots/**/*.uproject", "design/unreal/slots/**/*.ini", "design/unreal/slots/**/*.cs", "design/unreal/slots/**/*.h", "design/unreal/slots/**/*.cpp"):
        developer.extend(kit.glob(pattern))
    developer.extend(kit / "native" / name for name in ("CMakeLists.txt", "TrollheimAPI.cmake", "README.txt", "enabled.txt"))
    tools = [p for p in (ROOT / "tools").iterdir() if p.suffix in {".py", ".lua", ".html"} and p.is_file()]
    # The guides and tests use these mods.
    for name in ("BodyProbe", "LobbyTest", "ModelSizes", "RecipeProbe"):
        tools.extend(p for p in (ROOT / "tools" / name).rglob("*") if p.is_file() and p.name != "host.txt")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sync-metadata", action="store_true", help="refresh the README version and tracked DLL checksums")
    args = parser.parse_args()
    readme = ROOT / "README.md"
    current = readme.read_text(encoding="utf-8")
    heading = "# TrollheimApi "
    if not current.startswith(heading):
        raise ValueError("Missing release heading in README.md")
    updated = heading + VERSION + "\n" + current.partition("\n")[2]
    manifest = ROOT / "SHA256SUMS"
    hashes = checksums(runtime + developer, ROOT)
    if args.sync_metadata:
        readme.write_bytes(updated.encode("utf-8"))
        manifest.write_bytes(hashes.encode("utf-8"))
    elif updated != current or not manifest.exists() or manifest.read_text(encoding="utf-8") != hashes:
        raise ValueError("Release metadata is stale. Run with --sync-metadata and review the changes.")
    package("Runtime", runtime, ROOT / "docs/installation.md")
    package("Developer-Kit", [*runtime, ROOT / ".luarc.json", *developer, *tools, *guide_files(readme)], readme)
