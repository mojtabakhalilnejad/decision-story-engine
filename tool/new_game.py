#!/usr/bin/env python3
"""Creates a new game from the prototype shell and one story pack.

    tool/new_game.py --name corner_shop --title "…" --app-id ir.example.corner_shop \\
        --pack ~/stories/my_pack --engine-ref <commit> --out ~/games/corner_shop

The game lives outside this repository and uses the engine at one fixed commit,
so an unpublished story never has to come near the public code.

The shell and the validator come from that commit, not from the working tree.
The pack is copied to a private folder first, checked there, and that copy is
the one that goes into the game. The game appears complete or not at all.
"""
import argparse
import hashlib
import io
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import unicodedata

REPO = pathlib.Path(__file__).resolve().parent.parent
URL = "https://github.com/mojtabakhalilnejad/decision-story-engine"
SHELL = "apps/prototype"
ENGINE = "packages/story_engine"
MARKER = "dse-game.json"

# The same numbers as packages/story_engine/lib/src/limits.dart; a test compares.
MANIFEST_BYTES = 64 * 1024
STORY_BYTES = 4 * 1024 * 1024
MEDIA_FILES = 200
MEDIA_FILE_BYTES = 300 * 1024
MEDIA_TOTAL_BYTES = 8 * 1024 * 1024
TITLE_CHARS = 60

MEDIA_NAME = re.compile(r"[a-z0-9_]{1,64}\.(png|webp)")
RESERVED = set(
    "abstract assert boolean break byte case catch char class const continue default "
    "do double else enum extends false final finally float for goto if implements "
    "import in instanceof int interface is long native new null package private "
    "protected public rethrow return short static strictfp super switch "
    "synchronized this throw throws transient true try var void volatile while with "
    "flutter flutter_lints flutter_test material_ui story_engine story_player".split()
)


def fail(message):
    sys.exit(f"new_game: {message}")


def git(*args, **options):
    environment = {**os.environ, "GIT_NO_REPLACE_OBJECTS": "1"}
    return subprocess.run(
        ["git", *args], cwd=REPO, env=environment, capture_output=True, **options
    )


# Arguments ------------------------------------------------------------------


def check_title(title):
    if not title.strip() or title != title.strip() or len(title) > TITLE_CHARS:
        fail(f"--title needs 1 to {TITLE_CHARS} characters and no outer spaces")
    for char in title:
        # Cc and Cf hold newlines, tabs and direction marks. Persian needs ZWNJ.
        hidden = unicodedata.category(char) in {"Cc", "Cf", "Cn", "Co", "Cs", "Zl", "Zp"}
        if (hidden and char != "\u200c") or char in "<>&\"'\\$`":
            fail("--title must be plain text on one line")
    if title[0] in "@?":
        fail("--title must not start with @ or ?, which Android reads as a reference")


def check_ref(ref):
    if not re.fullmatch(r"[0-9a-f]{40}", ref):
        fail("--engine-ref must be a full commit id")
    if git("cat-file", "-t", ref).stdout.strip() != b"commit":
        fail("--engine-ref is not a commit in this repository; run git fetch")
    if not git("branch", "-r", "--contains", ref, "--list", "origin/*").stdout.strip():
        print(
            "warning: no branch on origin has this commit, so pub get will fail "
            "until it is pushed",
            file=sys.stderr,
        )


def check_out(text):
    path = pathlib.Path(text).expanduser().absolute()
    if path.name in ("", "..") or not path.parent.is_dir():
        fail("--out must be a new folder inside a folder that exists")
    # The parent is resolved, so a link cannot hide a place in this repository.
    out = path.parent.resolve() / path.name
    listing = git("worktree", "list", "--porcelain", check=True, text=True).stdout
    roots = [REPO.resolve()] + [
        pathlib.Path(line[len("worktree "):]).resolve()
        for line in listing.splitlines()
        if line.startswith("worktree ")
    ]
    if any(root == out or root in out.parents for root in roots):
        fail("--out must be outside this public repository")
    if os.path.lexists(out):
        fail("--out already exists")
    return out


# Pack -----------------------------------------------------------------------


def read_file(folder, name, shown, limit):
    """Reads one regular file of an open folder, never through a link."""
    before = os.stat(name, dir_fd=folder, follow_symlinks=False)
    if not stat.S_ISREG(before.st_mode):
        fail(f"pack: {shown} is not a regular file")
    if before.st_size > limit:
        fail(f"pack: {shown} is larger than {limit} bytes")
    # Not blocking, in case the file was just replaced by a pipe.
    handle = os.open(
        name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder
    )
    with os.fdopen(handle, "rb") as file:
        if not stat.S_ISREG(os.fstat(handle).st_mode):
            fail(f"pack: {shown} is not a regular file")
        data = file.read(limit + 1)
    if len(data) > limit:
        fail(f"pack: {shown} is larger than {limit} bytes")
    return data


def names_in(folder, limit):
    names = []
    with os.scandir(folder) as entries:
        for entry in entries:
            names.append(entry.name)
            if len(names) > limit:
                fail(f"pack: more than {limit} entries in one folder")
    return sorted(names)


def open_folder(name, shown, parent=None):
    if not stat.S_ISDIR(os.stat(name, dir_fd=parent, follow_symlinks=False).st_mode):
        fail(f"pack: {shown} is not a real folder")
    return os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)


def read_pack(path):
    """Returns pack-relative name to bytes. Accepts only what the contract does."""
    files = {}
    root = open_folder(path, "the pack")
    try:
        # A few more than allowed, so that a stray file is named in the message.
        names = names_in(root, 16)
        for name in names:
            if name not in ("manifest.json", "story.json", "media"):
                fail(f"pack: unexpected entry {ascii(name)}")
        for name, limit in (("manifest.json", MANIFEST_BYTES), ("story.json", STORY_BYTES)):
            if name not in names:
                fail(f"pack: {name} is missing")
            files[name] = read_file(root, name, name, limit)
        if "media" in names:
            media = open_folder("media", "media", root)
            try:
                images = names_in(media, MEDIA_FILES)
                total = 0
                for name in images:
                    if not MEDIA_NAME.fullmatch(name):
                        fail(f"pack: unexpected entry media/{ascii(name)}")
                    total += os.stat(name, dir_fd=media, follow_symlinks=False).st_size
                if total > MEDIA_TOTAL_BYTES:
                    fail(f"pack: media is larger than {MEDIA_TOTAL_BYTES} bytes")
                for name in images:
                    shown = f"media/{name}"
                    files[shown] = read_file(media, name, shown, MEDIA_FILE_BYTES)
            finally:
                os.close(media)
    except OSError as error:
        fail(f"pack: cannot be read ({error.strerror})")
    finally:
        os.close(root)
    return files


def write_files(folder, files):
    for name, data in files.items():
        target = folder / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)


def validate(engine, pack):
    dart = shutil.which("dart")
    if dart is None:
        fail("dart is not on PATH; it is in Flutter's bin folder")
    steps = (
        ("dart pub get", [dart, "pub", "get"]),
        ("the validator", [dart, "run", "story_engine:validate", str(pack)]),
    )
    for name, command in steps:
        result = subprocess.run(command, cwd=engine, capture_output=True, text=True)
        if result.returncode != 0:
            sys.stderr.write(result.stdout + result.stderr)
            fail(f"{name} failed; no game was written")


# Game -----------------------------------------------------------------------


def extract(ref, folder):
    archive = git("archive", "--format=tar", ref, SHELL, ENGINE)
    if archive.returncode != 0:
        fail("this commit has no prototype shell and story engine")
    with tarfile.open(fileobj=io.BytesIO(archive.stdout)) as tar:
        tar.extractall(folder, filter="data")


def rewrite(path, *pairs):
    """Replaces each text, which must be there exactly the given number of times."""
    try:
        text = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        fail(f"{path.name} is missing at this commit")
    for old, new, count in pairs:
        if text.count(old) != count:
            fail(f"{path.name} at this commit is not what new_game.py expects")
        text = text.replace(old, new)
    path.write_text(text, encoding="utf-8")


def build(game, shell, args, pack_id, marker, files):
    def skip(folder, names):
        top = pathlib.Path(folder) == shell
        return [
            n for n in names
            if (top and n in ("pubspec.lock", "README.md"))
            or pathlib.Path(folder) / n == shell / "assets/packs"
        ]

    shutil.copytree(shell, game, ignore=skip, dirs_exist_ok=True)
    # copytree gave the folder the shell's mode. The story is private, so close
    # it again before the pack goes in, and leave it closed.
    game.chmod(0o700)
    folder = game / "assets/packs" / pack_id
    write_files(folder, files)

    pubspec = game / "pubspec.yaml"
    source = "    git:\n      url: {}\n      ref: {}\n      path: packages/{}\n"
    samples = "".join(
        f"    - assets/packs/{name}/\n    - assets/packs/{name}/media/\n"
        for name in ("sample_package", "sample_tea")
    )
    assets = f"    - assets/packs/{pack_id}/\n"
    if any(name.startswith("media/") for name in files):
        assets += f"    - assets/packs/{pack_id}/media/\n"
    rewrite(
        pubspec,
        ("name: dse_prototype\n", f"name: {args.name}\n", 1),
        ("description: Prototype shell that plays the synthetic sample packs.\n",
         f"description: {args.name}\n", 1),
        (samples, assets, 1),
        *((f"    path: ../../packages/{package}\n",
           source.format(URL, args.engine_ref, package), 1)
          for package in ("story_engine", "story_player")),
    )
    rewrite(
        game / "lib/src/app.dart",
        ("'پشت در – نمونه'", f"'{args.title}'", 1),
        ("          'پشت در',\n", f"          '{args.title}',\n", 1),
        ("      const Text('داستان‌های این نسخه آزمایشی و ساختگی‌اند.'),\n", "", 1),
    )
    rewrite(
        game / "android/app/src/main/AndroidManifest.xml",
        ('android:label="پشت در – نمونه"', f'android:label="{args.title}"', 1),
    )
    rewrite(
        game / "android/app/build.gradle.kts",
        ('applicationId = "ir.example.dse_prototype"',
         f'applicationId = "{args.app_id}"', 1),
    )
    rewrite(
        game / "test/bundled_packs_test.dart",
        ("['sample_package', 'sample_tea']", f"['{pack_id}']", 1),
    )
    renamed = 0
    for path in sorted(game.rglob("*.dart")):
        text = path.read_text(encoding="utf-8")
        renamed += text.count("package:dse_prototype/")
        path.write_text(
            text.replace("package:dse_prototype/", f"package:{args.name}/"),
            encoding="utf-8",
        )
    if renamed == 0:
        fail("the tests at this commit are not what new_game.py expects")

    (game / MARKER).write_text(
        json.dumps(marker, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    check_copy(folder, marker["pack"]["files"])


def check_copy(folder, expected):
    found = {
        path.relative_to(folder).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in folder.rglob("*")
        if not path.is_dir()
    }
    if found != expected:
        fail("the copied pack differs from the checked one")


def main(argv=None):
    parser = argparse.ArgumentParser()
    for name in ("name", "title", "app-id", "pack", "engine-ref", "out"):
        parser.add_argument(f"--{name}", required=True)
    args = parser.parse_args(argv)
    if not hasattr(os, "O_NOFOLLOW") or os.open not in os.supports_dir_fd:
        fail("needs Linux or macOS")

    if not re.fullmatch(r"[a-z][a-z0-9_]{1,40}", args.name) or args.name in RESERVED:
        fail("--name must look like corner_shop")
    if (
        len(args.app_id) > 100
        or not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", args.app_id)
        or RESERVED & set(args.app_id.split("."))
    ):
        fail("--app-id must look like ir.example.corner_shop")
    check_title(args.title)
    check_ref(args.engine_ref)
    out = check_out(args.out)
    try:
        files = read_pack(pathlib.Path(args.pack).expanduser().absolute())
    except OSError as error:
        fail(f"pack: cannot be read ({error.strerror})")

    # Both folders are private to this user and go away on every failure.
    with tempfile.TemporaryDirectory(prefix="new_game_") as work_name:
        work = pathlib.Path(work_name)
        extract(args.engine_ref, work / "source")
        staged = work / "pack"
        write_files(staged, files)
        validate(work / "source" / ENGINE, staged)

        # Safe to read only now: the validator has accepted these exact bytes.
        manifest = json.loads(files["manifest.json"])
        tree = git("rev-parse", f"{args.engine_ref}:{SHELL}", check=True, text=True)
        marker = {
            "format": "dse.game",
            "formatVersion": 1,
            "engine": {
                "url": URL,
                "commit": args.engine_ref,
                "shellTree": tree.stdout.strip(),
            },
            "pack": {
                "id": manifest["packId"],
                "version": manifest["packVersion"],
                "classification": manifest["classification"],
                "files": {
                    name: hashlib.sha256(files[name]).hexdigest() for name in sorted(files)
                },
            },
        }
        check_copy(staged, marker["pack"]["files"])

        game = pathlib.Path(tempfile.mkdtemp(prefix=f".{out.name}.", dir=out.parent))
        try:
            build(game, work / "source" / SHELL, args, manifest["packId"], marker, files)
            if os.path.lexists(out):
                fail("--out already exists")
            os.rename(game, out)
        finally:
            shutil.rmtree(game, ignore_errors=True)
    print(f"{out}\nnext: flutter pub get && flutter test && flutter build apk")


if __name__ == "__main__":
    main()
