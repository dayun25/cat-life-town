"""Provision the pinned editor on ephemeral GitHub runners, optionally with export templates."""
import hashlib
import os
from pathlib import Path
import platform
import subprocess
import sys
import zipfile

# https://api.github.com/repos/godotengine/godot/releases/tags/4.8-stable
DIGESTS = {
    "linux.x86_64.zip": "df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893",
    "win64.exe.zip": "a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001",
    "macos.arm64.zip": "dfeed8673bc0795672fd895cec7ec0b0a7fe11185b1bff75cfe9883af6f1868a",
    "macos.x86_64.zip": "257f25b6b488a922db01ada7bb417284d77b8655cde27bb7f52a2835db39fdde",
    "export_templates.tpz": "b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78",
}


def fetch(folder, suffix):
    name = "Godot_v4.8-stable_" + suffix
    target = folder / name
    url = "https://github.com/godotengine/godot/releases/download/4.8-stable/" + name
    subprocess.run(["curl", "-fsSL", "--retry", "3", "--output", target, url], check=True)
    with target.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != DIGESTS[suffix]:
            raise SystemExit(f"Bad digest for {name}")
    return target


def main():
    folder = Path(os.environ["RUNNER_TEMP"]) / "godot-4.8"
    folder.mkdir()
    if sys.platform == "win32":
        suffix = "win64.exe.zip"
        data = Path(os.environ["APPDATA"]) / "Godot"
    elif sys.platform == "darwin":
        suffix = f"macos.{platform.machine()}.zip"
        data = Path.home() / "Library/Application Support/Godot"
    else:
        suffix = "linux.x86_64.zip"
        data = Path.home() / ".local/share/godot"
    editor = fetch(folder, suffix)
    if sys.platform == "darwin":
        subprocess.run(["ditto", "-xk", editor, folder], check=True)
        binary, = folder.glob("*.app/Contents/MacOS/Godot")
    else:
        with zipfile.ZipFile(editor) as archive:
            archive.extractall(folder)
        binary = editor.with_suffix("")
        if sys.platform == "win32":
            binary = binary.with_name(binary.stem + "_console.exe")
        binary.chmod(0o755)
    subprocess.run([binary, "--version"], check=True)
    if "--templates" in sys.argv:
        target = data / "export_templates/4.8.stable"
        target.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(fetch(folder, "export_templates.tpz")) as archive:
            for name in ("android_debug.apk", "android_release.apk"):
                (target / name).write_bytes(archive.read("templates/" + name))
    with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8") as output:
        print(f"GODOT={binary}", file=output)


if __name__ == "__main__":
    main()
