#!/usr/bin/env python3
"""Creates a new game from the prototype shell and one story pack.

    tool/new_game.py --name corner_shop --title "…" --app-id ir.example.corner_shop \\
        --pack ~/stories/my_pack --engine-ref <commit> --out ~/games/corner_shop

The game lives outside this repository and uses the engine at one fixed commit,
so an unpublished story never has to come near the public code.
"""
import argparse
import json
import pathlib
import re
import shutil
import subprocess
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
URL = "https://github.com/mojtabakhalilnejad/decision-story-engine"


def replace(path, *pairs):
    text = path.read_text(encoding="utf-8")
    for old, new in pairs:
        if old not in text:
            sys.exit(f"{path.name}: expected text is missing; update new_game.py")
        text = text.replace(old, new)
    path.write_text(text, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    for name in ("name", "title", "app-id", "pack", "engine-ref", "out"):
        parser.add_argument(f"--{name}", required=True)
    args = parser.parse_args()

    out = pathlib.Path(args.out).expanduser().resolve()
    pack = pathlib.Path(args.pack).expanduser().resolve()
    if not re.fullmatch(r"[a-z][a-z0-9_]{1,40}", args.name):
        sys.exit("--name must look like corner_shop")
    if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", args.app_id):
        sys.exit("--app-id must look like ir.example.corner_shop")
    if not re.fullmatch(r"[0-9a-f]{40}", args.engine_ref):
        sys.exit("--engine-ref must be a full commit id")
    if not args.title.strip() or re.search(r"[<>&\"'\\$]", args.title):
        sys.exit("--title must be plain text")
    if out == REPO or REPO in out.parents:
        sys.exit("--out must be outside this public repository")
    if out.exists():
        sys.exit("--out already exists")
    pack_id = json.loads((pack / "manifest.json").read_text(encoding="utf-8"))["packId"]
    if not re.fullmatch(r"[a-z][a-z0-9_]{1,47}", pack_id):
        sys.exit("the pack has an invalid packId")

    # Only tracked files, so no build output or local settings come along.
    shell = REPO / "apps/prototype"
    tracked = subprocess.run(
        ["git", "ls-files", "-z"], cwd=shell, check=True, capture_output=True, text=True
    ).stdout.split("\0")
    for name in filter(None, tracked):
        if name.startswith("assets/packs/") or name in ("pubspec.lock", "README.md"):
            continue
        target = out / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(shell / name, target)
    shutil.copytree(pack, out / "assets/packs" / pack_id)

    pubspec = out / "pubspec.yaml"
    text = pubspec.read_text(encoding="utf-8")
    text = text.replace("name: dse_prototype", f"name: {args.name}", 1)
    text = re.sub(r"description: .*", f"description: {args.name}", text, count=1)
    source = "    git:\n      url: {}\n      ref: {}\n      path: packages/{}\n"
    for package in ("story_engine", "story_player"):
        text = text.replace(
            f"    path: ../../packages/{package}\n",
            source.format(URL, args.engine_ref, package),
        )
    text = re.sub(r"    - assets/packs/.*\n", "", text)
    text += f"    - assets/packs/{pack_id}/\n    - assets/packs/{pack_id}/media/\n"
    pubspec.write_text(text, encoding="utf-8")

    replace(out / "lib/src/app.dart", ("پشت در – نمونه", args.title), ("'پشت در'", f"'{args.title}'"),
            ("      const Text('داستان‌های این نسخه آزمایشی و ساختگی‌اند.'),\n", ""))
    replace(out / "android/app/src/main/AndroidManifest.xml", ("پشت در – نمونه", args.title))
    replace(out / "android/app/build.gradle.kts",
            ('applicationId = "ir.example.dse_prototype"', f'applicationId = "{args.app_id}"'))
    for test in (out / "test").glob("*.dart"):
        test.write_text(
            test.read_text(encoding="utf-8")
            .replace("package:dse_prototype/", f"package:{args.name}/")
            .replace("['sample_package', 'sample_tea']", f"['{pack_id}']"),
            encoding="utf-8",
        )
    print(f"{out}\nnext: flutter pub get && flutter test && flutter build apk")


if __name__ == "__main__":
    main()
