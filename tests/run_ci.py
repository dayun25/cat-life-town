"""Run Godot regressions in disposable project copies. Python 3.10+; no dependencies."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[1]
ERROR = re.compile(r"(?:SCRIPT ERROR|ERROR|FATAL|CRASH):|Godot Engine crash|"
                   r"Leaked instance:|ObjectDB instances were leaked|resources still in use at exit", re.I)
ANSI = re.compile(r"\x1b\[[0-9;]*m")
PROBE = "EXPECTED_CI_LOG_FAILURE"


def run(command, log, env, timeout, marker=None):
    print(f"Running {log.stem}", flush=True)
    with log.open("wb") as output:
        try:
            status = subprocess.run(command, stdout=output, stderr=subprocess.STDOUT,
                                    timeout=timeout, env=env, check=False).returncode
        except subprocess.TimeoutExpired:
            print(f"Timeout after {timeout}s: {log}", file=sys.stderr)
            return False
    text = ANSI.sub("", log.read_text(encoding="utf-8", errors="replace"))
    if status or ERROR.search(text) or (marker and marker not in text):
        print(f"Failed {log.name} (Godot exit {status})\n{text[-6000:]}", file=sys.stderr)
        return False
    if not log.stem.endswith("-import"):
        print(text[-500:].strip())
    return True


def prepare(dest):
    # Never copy local presets, editor caches, docs, builds or signing material.
    for part in ("assets", "core", "data", "minigames", "packs", "tests", "ui", "world", "locale", "translations"):
        if not (ROOT / part).is_dir():
            continue
        shutil.copytree(ROOT / part, dest / part,
                        ignore=shutil.ignore_patterns("__pycache__", "*.log", "*.keystore", "*.jks", "*.p12", "*.pfx"))
    for icon in ROOT.glob("icon.svg*"):
        shutil.copy2(icon, dest)
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    if re.search(r"(?m)^\s*config/use_custom_user_dir\s*=\s*true", project):
        raise RuntimeError("Refusing a custom user directory")
    name = "CatLifeSaveTest_" + uuid.uuid4().hex
    project, count = re.subn(r'(?m)^config/name=.*$', f'config/name="{name}"', project)
    if count != 1:
        raise RuntimeError("Could not isolate config/name")
    (dest / "project.godot").write_text(project, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--log-dir", type=Path)
    parser.add_argument("--scene", help="e.g. town_regression.tscn")
    parser.add_argument("--inject-failure", action="store_true",
                        help="Deliberately emit a Godot error with exit 0 in a disposable copy")
    args = parser.parse_args()
    logs = args.log_dir or Path(tempfile.mkdtemp(prefix="catlife-logs-"))
    logs.mkdir(parents=True, exist_ok=True)
    print("Logs:", logs.resolve(), flush=True)
    scenes = sorted((ROOT / "tests").rglob("*_regression.tscn"))
    if not any(p.name == "save_regression.tscn" for p in scenes):
        parser.error("Missing save_regression.tscn")
    if args.scene:
        scenes = [p for p in scenes if p.name == args.scene]
    if not scenes:
        parser.error("No regression scenes matched")
    env = {k: v for k, v in os.environ.items() if not k.startswith(
        ("ANDROID_KEYSTORE_", "MACOS_", "WINDOWS_CERT_", "GODOT_ANDROID_KEYSTORE_"))}
    godot = shutil.which(args.godot)
    if not godot:
        parser.error("Cannot locate Godot 4.8, use --godot PATH")
    version = subprocess.check_output([godot, "--version"], env=env, text=True, timeout=30).strip()
    if not version.startswith("4.8."):
        parser.error(f"Expected Godot 4.8, got {version}")
    print("Godot", version)
    failures = []
    for scene in scenes:
        relative = scene.relative_to(ROOT)
        label = "-".join(relative.with_suffix("").parts[1:])
        with tempfile.TemporaryDirectory(prefix="catlife-ci-") as folder:
            project = Path(folder)
            prepare(project)
            for key in ("XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                env[key] = str(project / ".isolated" / key)
            command = [godot, "--headless", "--language", "en", "--path", str(project)]
            if not run(command + ["--import"], logs / f"{label}-import.log", env, 240):
                failures.append(label)
                continue
            if args.inject_failure:
                (project / "tests/probe.gd").write_text(
                    f'extends Node\nfunc _ready():\n\tpush_error("{PROBE}")\n\tget_tree().quit(0)\n',
                    encoding="utf-8")
                (project / relative).write_text(
                    '[gd_scene format=3]\n[ext_resource type="Script" path="res://tests/probe.gd" id="1"]\n'
                    '[node name="Probe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
            marker = "SAVE_REGRESSION_OK" if scene.name == "save_regression.tscn" and not args.inject_failure else None
            if not run(command + ["res://" + relative.as_posix()], logs / f"{label}.log", env, 180, marker):
                failures.append(label)
    if failures:
        print("Failed:", ", ".join(failures), file=sys.stderr)
        return 1
    print(f"Passed {len(scenes)} regression scene(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
