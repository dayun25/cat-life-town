"""Android release metadata, clean unsigned Godot export and signed APK verification (Python 3.11+)."""
import argparse
import base64
import binascii
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import zipfile

PACKAGE = "com.catlifetown.game"
ICONS = {"app_icon.png": 192, "app_foreground.png": 432, "app_background.png": 432}


def metadata(tag, run, attempt):
    if len(tag) > 80 or not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9]+(?:[.-][A-Za-z0-9]+)*)?", tag):
        raise ValueError("Expected v1.2.3 or v1.2.3-rc.1")
    # Keep versionCode monotone across both workflow runs and retries.
    code = run * 100 + attempt
    if run < 1 or not 1 <= attempt < 100 or code > 2_100_000_000:
        raise ValueError("Invalid Android version code")
    return {"tag": tag, "version": tag[1:], "code": code}


def render(template, meta):
    # Only the temporary export preset is unsigned. apksigner runs in a separate step.
    options = {"version/code": str(meta["code"]), "version/name": json.dumps(meta["version"]),
               "package/signed": "false", "export_path": '"build/unsigned.apk"'}
    android, rest = template.split("[preset.1]", 1)
    for key, value in options.items():
        android, count = re.subn(rf"(?m)^{re.escape(key)}=.*$", f"{key}={value}", android)
        if count != 1:
            raise ValueError(f"Missing or duplicate Android option: {key}")
    return android + "[preset.1]" + rest


def check_icons():
    for name, size in ICONS.items():
        data = (Path("assets/ui") / name).read_bytes()
        if data[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", data[16:24]) != (size, size):
            raise ValueError(f"Expected {size}x{size} icon: {name}")


def export(meta):
    check_icons()
    template = Path("export_presets.template.cfg").read_text(encoding="utf-8")
    with Path("export_presets.cfg").open("x", encoding="utf-8") as f:
        f.write(render(template, meta))
    settings = Path.home() / ".config/godot/editor_settings-4.8.tres"
    settings.parent.mkdir(parents=True, exist_ok=True)
    with settings.open("x", encoding="utf-8") as f:
        f.write('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n')
        for option, key in (("android_sdk_path", "ANDROID_HOME"), ("java_sdk_path", "JAVA_HOME")):
            f.write(f"export/android/{option} = {json.dumps(os.environ[key])}\n")
    target = Path(os.environ["RUNNER_TEMP"]) / "unsigned.apk"
    for command in (["--import"], ["--export-release", "Android", str(target)]):
        process = subprocess.run([os.environ["GODOT"], "--headless", "--path", ".", *command],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        log = process.stdout.decode("utf-8", errors="replace")
        print(log)
        if process.returncode or re.search(r"ERROR:|FATAL:|SCRIPT ERROR:|Export failed", log, re.I):
            raise RuntimeError("Android export failed")
    if not zipfile.is_zipfile(target):
        raise RuntimeError("Missing or invalid Android export")


def tool(name):
    home = os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT")
    if not home:
        raise ValueError("Set ANDROID_HOME to an Android SDK with Build Tools >= 35")
    folders = [p for p in (Path(home) / "build-tools").iterdir() if re.fullmatch(r"\d+\.\d+\.\d+", p.name)]
    if not folders:
        raise ValueError("Android Build Tools not found")
    version = Path(home) / "build-tools/36.1.0"
    if not version.is_dir():
        version = max(folders, key=lambda p: tuple(map(int, p.name.split("."))))
    if int(version.name.split(".")[0]) < 35:
        raise ValueError("Android Build Tools >= 35 required")
    if sys.platform == "win32":
        name += ".bat" if name == "apksigner" else ".exe"
    return str(version / name)


def run_private(command, what):
    # Signing tool diagnostics can contain alias, certificate details or invocation arguments.
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if result.returncode:
        raise SystemExit(f"{what} failed (exit {result.returncode})")
    return result.stdout.decode("utf-8", errors="replace")


def sign(meta):
    keys = ("ANDROID_KEYSTORE_BASE64", "ANDROID_KEYSTORE_USER", "ANDROID_KEYSTORE_PASSWORD")
    if not all(os.getenv(key, "").strip() for key in keys) or os.environ[keys[1]].lower() == "androiddebugkey":
        raise SystemExit("Missing release credentials or debug alias supplied")
    try:
        raw = base64.b64decode("".join(os.environ.pop(keys[0]).split()), validate=True)
    except binascii.Error:
        raise SystemExit("Invalid keystore encoding") from None
    stage = Path(os.environ["RUNNER_TEMP"])
    with tempfile.TemporaryDirectory(dir=stage) as tmp:
        keystore = Path(tmp) / "release.keystore"
        keystore.write_bytes(raw)
        keystore.chmod(0o600)
        aligned = Path(tmp) / "aligned.apk"
        run_private([tool("zipalign"), "-P", "16", "-f", "4", stage / "unsigned.apk", aligned], "Alignment")
        apk = Path("dist") / f"CatLifeTown-{meta['tag']}-Android.apk"
        apk.parent.mkdir(exist_ok=True)
        run_private([tool("apksigner"), "sign", "--ks", keystore, "--ks-key-alias", os.environ[keys[1]],
                     "--ks-pass", "env:ANDROID_KEYSTORE_PASSWORD", "--key-pass", "env:ANDROID_KEYSTORE_PASSWORD",
                     "--v4-signing-enabled", "false", "--out", apk, aligned], "Release signing")


def inspect_apk(apk, expected_cert="", meta=None, allow_debug=False):
    with zipfile.ZipFile(apk) as archive:
        entries = set(archive.namelist())
        if archive.testzip() is not None or not {"AndroidManifest.xml", "classes.dex"} <= entries:
            raise ValueError("Incomplete APK")
        if any(name.startswith("assets/tests/") for name in entries):
            raise ValueError("Test scenes are present in the APK")
        if meta:
            required = {"assets/assets/fonts/OFL.txt", "res/mipmap-anydpi-v26/icon.xml",
                        "lib/arm64-v8a/libgodot_android.so", "lib/armeabi-v7a/libgodot_android.so"}
            if not required <= entries:
                raise ValueError("Missing font license, launcher icon or native Android library")
    run_private([tool("zipalign"), "-c", "-P", "16", "4", apk], "APK alignment")
    certs = run_private([tool("apksigner"), "verify", "--print-certs", apk], "APK signature verification")
    matches = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([0-9a-fA-F]{64})\s*$", certs, re.M)
    if len(matches) != 1:
        raise ValueError("Expected exactly one APK signer")
    fingerprint = matches[0].lower()
    if expected_cert and expected_cert.replace(":", "").strip().lower() != fingerprint:
        raise ValueError("Unexpected APK signer")
    badging = run_private([tool("aapt"), "dump", "badging", apk], "Package metadata check")
    if not allow_debug and ("application-debuggable" in badging or "cn=android debug" in certs.lower()):
        raise ValueError("Debug APK or certificate refused")
    package = re.search(r"package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", badging)
    accepted = (PACKAGE, PACKAGE + ".preview") if allow_debug else (PACKAGE,)
    if not package or package[1] not in accepted or "application-icon-" not in badging:
        raise ValueError("Unexpected package name, version or icon")
    if meta and (int(package[2]) != meta["code"] or package[3] != meta["version"]):
        raise ValueError("APK version does not match workflow metadata")
    with apk.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    return {"name": apk.name, "package": package[1], "version": package[3], "version_code": int(package[2]),
            "size": apk.stat().st_size, "sha256": digest, "signer_sha256": fingerprint}


def manifest(dist, meta, commit, package):
    if not re.fullmatch("[0-9a-f]{40}", commit):
        raise ValueError("Missing commit SHA")
    info = {"tag": meta["tag"], "commit": commit, "godot": "4.8.stable",
            "channels": ["github-release", "github-pages"], "android": package}
    output = dist / "release-manifest.json"
    output.write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")
    with (dist / "SHA256SUMS.txt").open("w", encoding="utf-8", newline="\n") as f:
        print(package["sha256"], package["name"], sep="  ", file=f)
        print(hashlib.sha256(output.read_bytes()).hexdigest(), output.name, sep="  ", file=f)


def verify_manifest(path, package):
    expected = json.loads(path.read_text(encoding="utf-8"))["android"]
    for key in ("sha256", "signer_sha256", "package", "version", "version_code", "size"):
        if package[key] != expected[key]:
            raise ValueError(f"APK does not match release manifest: {key}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task", choices=["meta", "export", "sign", "manifest", "verify"])
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--manifest", type=Path, help="Compare the downloaded APK with release-manifest.json")
    parser.add_argument("--expected-cert", default=os.getenv("ANDROID_SIGNER_SHA256", ""))
    parser.add_argument("--allow-debug", action="store_true", help="Local verify only, including .preview")
    args = parser.parse_args()
    if args.task == "verify":
        if not args.apk:
            parser.error("verify requires --apk")
        package = inspect_apk(args.apk, args.expected_cert, allow_debug=args.allow_debug)
        if args.manifest:
            verify_manifest(args.manifest, package)
        print(json.dumps(package, indent=2))
        sys.exit(0)
    meta = metadata(os.environ["TAG"], int(os.environ["GITHUB_RUN_NUMBER"]), int(os.environ["GITHUB_RUN_ATTEMPT"]))
    if args.task == "meta":
        for key, value in meta.items():
            print(f"{key}={value}")
    elif args.task == "manifest":
        if not args.expected_cert.strip():
            sys.exit("Missing ANDROID_SIGNER_SHA256")
        package = inspect_apk(Path("dist") / f"CatLifeTown-{meta['tag']}-Android.apk", args.expected_cert, meta)
        manifest(Path("dist"), meta, os.environ["GITHUB_SHA"], package)
    elif os.getenv("GITHUB_ACTIONS") != "true" or not os.environ.get("RUNNER_TEMP"):
        sys.exit("Export and signing require an isolated GitHub-hosted runner.")
    elif args.task == "export":
        export(meta)
    else:
        sign(meta)
