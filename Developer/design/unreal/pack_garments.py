"""Packs cooked content into one mod for the game: NAME.pak, NAME.ucas and NAME.utoc.

    python pack_garments.py ENGINE PROJECT.uproject NAME OUTPUT

ENGINE is the Unreal Engine 5.7.4 folder. The project has to be cooked for Windows first. Only files
under Content/TrollheimMods are packed, so the editor's own basics never replace the game's.
"""
import subprocess
import sys
from pathlib import Path

engine, project, name, output = Path(sys.argv[1]), Path(sys.argv[2]).resolve(), sys.argv[3], Path(sys.argv[4]).resolve()
cooked = project.parent / "Saved" / "Cooked" / "Windows"
content = cooked / project.stem / "Content"
# The packer finds each .uexp through its .uasset, and warns when it is listed too.
files = sorted(path for path in (content / "TrollheimMods").rglob("*") if path.is_file() and path.suffix != ".uexp")
if not files:
    sys.exit("Nothing is cooked under Content/TrollheimMods.")
output.mkdir(parents=True, exist_ok=True)
work = project.parent / "Saved" / "Pack"
work.mkdir(parents=True, exist_ok=True)
tool = engine / "Engine" / "Binaries" / "Win64" / "UnrealPak.exe"


def lines(paths):
    return "".join(f'"{path}" "../../../TrollheimGnomes/Content/{path.relative_to(content).as_posix()}"\n' for path in paths)


(work / "content.txt").write_text(lines(files))
(work / "commands.txt").write_text(
    f'-Output="{output / name}.utoc" -ContainerName={name} -ResponseFile="{work / "content.txt"}"\n')
metadata = cooked / project.stem / "Metadata"
subprocess.run([tool, project, f"-CreateGlobalContainer={work / 'global.utoc'}", f"-CookedDirectory={cooked}",
                f"-PackageStoreManifest={metadata / 'packagestore.manifest'}", f"-ScriptObjects={metadata / 'scriptobjects.bin'}",
                f"-Commands={work / 'commands.txt'}", "-unattended"], check=True)
# The game looks for .pak files and opens the .utoc next to each, so the pak only holds a note.
(work / "note.txt").write_text(name)
(work / "pak.txt").write_text(f'"{work / "note.txt"}" "../../../TrollheimGnomes/Content/TrollheimMods/{name}.txt"\n')
subprocess.run([tool, output / f"{name}.pak", f"-Create={work / 'pak.txt'}"], check=True)
for path in sorted(output.glob(f"{name}.*")):
    print(path.name, path.stat().st_size)
