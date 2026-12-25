"""Packs the cooked blanks and the list that tells the game about them.

    python pack_slots.py ENGINE PROJECT.uproject OUTPUT

ENGINE is the Unreal Engine 5.7.4 folder. The project has to be built and cooked for Windows first. OUTPUT
gets the files as they belong in the game's TrollheimGnomes folder. The game reads the list only from a .pak,
and only for a mod that has a .uplugin.
"""
import json
import subprocess
import sys
from pathlib import Path

NAME, MOD = "TrollheimSlots", "TrollheimApi"
engine, project, output = Path(sys.argv[1]), Path(sys.argv[2]).resolve(), Path(sys.argv[3]).resolve()
cooked = project.parent / "Saved" / "Cooked" / "Windows"
content = cooked / project.stem / "Content"
# The packer finds each .uexp through its .uasset, and warns when it is listed too.
files = sorted(path for path in (content / "Data").rglob(f"{MOD}/*") if path.is_file() and path.suffix != ".uexp")
if not files:
    sys.exit("No blanks are cooked.")
paks, mod, work = output / "Content" / "Paks" / "~mods", output / "Mods" / MOD, project.parent / "Saved" / "Pack"
for folder in (paks, mod, work):
    folder.mkdir(parents=True, exist_ok=True)
tools = engine / "Engine" / "Binaries" / "Win64"

entries = work / "AssetRegistry.bin"
entries.unlink(missing_ok=True)
subprocess.run([tools / "UnrealEditor-Cmd.exe", project, "-run=SlotList", f"-In={cooked / project.stem / 'AssetRegistry.bin'}",
                f"-Out={entries}", "-unattended", "-nullrhi", "-nosplash"], check=True, stdout=subprocess.DEVNULL)

(work / "content.txt").write_text("".join(
    f'"{path}" "../../../TrollheimGnomes/Content/{path.relative_to(content).as_posix()}"\n' for path in files))
(work / "commands.txt").write_text(f'-Output="{paks / NAME}.utoc" -ContainerName={NAME} -ResponseFile="{work / "content.txt"}"\n')
metadata = cooked / project.stem / "Metadata"
subprocess.run([tools / "UnrealPak.exe", project, f"-CreateGlobalContainer={work / 'global.utoc'}", f"-CookedDirectory={cooked}",
                f"-PackageStoreManifest={metadata / 'packagestore.manifest'}", f"-ScriptObjects={metadata / 'scriptobjects.bin'}",
                f"-Commands={work / 'commands.txt'}", "-unattended"], check=True)
(work / "pak.txt").write_text(f'"{entries}" "../../../TrollheimGnomes/Mods/{MOD}/AssetRegistry.bin"\n')
subprocess.run([tools / "UnrealPak.exe", paks / f"{NAME}.pak", f"-Create={work / 'pak.txt'}"], check=True)
(mod / f"{MOD}.uplugin").write_text(json.dumps({"FileVersion": 3, "Version": 1, "VersionName": "1.0", "FriendlyName": MOD,
    "Description": "Places for custom items, buildings and recipes.", "CanContainContent": True}, indent=4) + "\n")
print(len(files), "blanks")
for path in sorted(path for path in output.rglob("*") if path.is_file()):
    print(path.relative_to(output).as_posix(), path.stat().st_size)
