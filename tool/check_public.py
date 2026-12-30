#!/usr/bin/env python3
"""Refuse unpublished stories and secrets in this public repository.

Checks every file tracked by git. Prints paths and rule names only, never file
content, so a failing public CI log leaks nothing further.

    python3 tool/check_public.py              check this repository
    python3 tool/check_public.py --self-test  prove that every rule fires
"""

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACK_ROOTS = (
    "apps/prototype/assets/packs/sample_package/",
    "apps/prototype/assets/packs/sample_tea/",
    "packages/story_engine/test/",
)
IMAGE_ROOTS = PACK_ROOTS + ("apps/prototype/android/app/src/main/res/",)
IMAGE_SUFFIXES = {
    ".png", ".webp", ".jpg", ".jpeg", ".gif", ".bmp", ".svg", ".avif",
    ".heic", ".psd", ".kra", ".xcf",
}
SECRET_NAME = re.compile(
    r"(^|/)(\.env[^/]*|key\.properties|google-services\.json|local\.properties)$"
    r"|\.(jks|keystore|p12|pfx|pem|key|dsesave|mmd|html)$",
    re.IGNORECASE,
)
PRIVATE_KEY = re.compile(rb"-----BEGIN [A-Z0-9 ]*PRIVATE KEY")
PACK_FORMAT = re.compile(rb'"format"\s*:\s*"dse\.(manifest|story|save)"')


def tracked_files(root):
    out = subprocess.run(
        ["git", "ls-files", "-z"], cwd=root, check=True, capture_output=True
    ).stdout
    return [name for name in out.decode("utf-8").split("\0") if name]


def check_file(root, name):
    """Return the names of the rules that `name` breaks."""
    broken = []
    path = Path(root, name)
    if path.is_symlink():
        return ["symlink"]
    data = path.read_bytes() if path.is_file() else b""
    base = path.name.lower()

    if SECRET_NAME.search(name):
        broken.append("secret-file")
    if PRIVATE_KEY.search(data):
        broken.append("private-key")
    if path.suffix.lower() in IMAGE_SUFFIXES and not name.startswith(IMAGE_ROOTS):
        broken.append("image-location")

    # Recognise pack files by name or, if renamed, by their format marker.
    marker = PACK_FORMAT.search(data) if path.suffix.lower() == ".json" else None
    kind = marker.group(1) if marker else b""
    is_manifest = base == "manifest.json" or kind == b"manifest"
    if kind == b"save":
        broken.append("save-file")
    if is_manifest or base == "story.json" or kind == b"story":
        if not name.startswith(PACK_ROOTS):
            broken.append("pack-location")
    if is_manifest:
        try:
            manifest = json.loads(data)
        except ValueError:
            manifest = None
        if (
            not isinstance(manifest, dict)
            or manifest.get("classification") != "synthetic"
        ):
            broken.append("not-synthetic")
    return broken


def check(root):
    return [(rule, name) for name in tracked_files(root)
            for rule in check_file(root, name)]


def self_test():
    synthetic = '{"format": "dse.manifest", "classification": "synthetic"}'
    private = '{"format": "dse.manifest", "classification": "private"}'
    good = PACK_ROOTS[0]
    # Split so that this script does not match its own rule.
    key_block = "-----BEGIN " + "PRIVATE KEY-----"
    cases = {
        good + "manifest.json": (synthetic, []),
        good + "story.json": ('{"format": "dse.story"}', []),
        good + "media/a.webp": ("x", []),
        "apps/prototype/android/app/src/main/res/a.png": ("x", []),
        "docs/note.md": ("text", []),
        PACK_ROOTS[1] + "manifest.json": (private, ["not-synthetic"]),
        PACK_ROOTS[2] + "a/manifest.json": ("{broken", ["not-synthetic"]),
        PACK_ROOTS[2] + "b/manifest.json": ("[]", ["not-synthetic"]),
        "apps/prototype/assets/packs/real/story.json": ("{}", ["pack-location"]),
        "docs/manifest.json": (synthetic, ["pack-location"]),
        "docs/renamed.json": ('{"format":"dse.story"}', ["pack-location"]),
        "docs/slot.json": ('{"format":"dse.save"}', ["save-file"]),
        "docs/cover.png": ("x", ["image-location"]),
        "a.jks": ("x", ["secret-file"]),
        "android/key.properties": ("x", ["secret-file"]),
        ".env.local": ("x", ["secret-file"]),
        "slot1.dsesave": ("x", ["secret-file"]),
        "docs/route.mmd": ("x", ["secret-file"]),
        "docs/preview.html": ("x", ["secret-file"]),
        "docs/readme.txt": (key_block, ["private-key"]),
    }
    with tempfile.TemporaryDirectory() as root:
        subprocess.run(["git", "init", "-q"], cwd=root, check=True)
        for name, (content, _) in cases.items():
            path = Path(root, name)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
        Path(root, "docs/link").symlink_to("note.md")
        subprocess.run(["git", "add", "-f", "-A"], cwd=root, check=True)
        found = sorted(check(root))
    expected = sorted(
        [(rule, name) for name, (_, rules) in cases.items() for rule in rules]
        + [("symlink", "docs/link")]
    )
    if found != expected:
        for rule, name in sorted(set(expected) ^ set(found)):
            print(f"self-test mismatch: {rule}: {name}")
        return 1
    print(f"self-test passed: {len(cases) + 1} files")
    return 0


def main():
    if sys.argv[1:] == ["--self-test"]:
        return self_test()
    if sys.argv[1:]:
        print(__doc__)
        return 2
    root = Path(__file__).resolve().parent.parent
    problems = check(root)
    for rule, name in problems:
        print(f"{rule}: {name}")
    print(f"{len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
