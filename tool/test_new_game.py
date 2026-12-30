#!/usr/bin/env python3
"""Tests for new_game.py. Needs git and dart; run from any folder.

Everything happens in a temporary clone of HEAD, so the repository itself is
never written to.
"""
import contextlib
import hashlib
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
import new_game  # noqa: E402

SOURCE = pathlib.Path(__file__).resolve().parent.parent


def run(*command, cwd):
    return subprocess.run(
        command, cwd=cwd, check=True, capture_output=True, text=True
    ).stdout.strip()


def snapshot(folder):
    out = {}
    for path in sorted(folder.rglob("*")):
        name = path.relative_to(folder).as_posix()
        if path.is_symlink():
            out[name] = f"link {os.readlink(path)}"
        elif path.is_file():
            out[name] = hashlib.sha256(path.read_bytes()).hexdigest()
        else:
            out[name] = "other"
    return out


class NewGameTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._base = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls._base.cleanup)
        cls.base = pathlib.Path(cls._base.name).resolve()
        cls.repo = cls.base / "repo"
        run("git", "clone", "-q", str(SOURCE), str(cls.repo), cwd=cls.base)
        cls.head = run("git", "rev-parse", "HEAD", cwd=SOURCE)
        run("git", "checkout", "-q", "--detach", cls.head, cwd=cls.repo)
        previous = new_game.REPO
        new_game.REPO = cls.repo
        cls.addClassCleanup(setattr, new_game, "REPO", previous)

    def setUp(self):
        self.root = pathlib.Path(tempfile.mkdtemp(dir=self.base))
        self.games = self.root / "games"
        self.scratch = self.root / "scratch"
        self.games.mkdir()
        self.scratch.mkdir()
        self.pack = self.root / "pack"
        shutil.copytree(
            self.repo / "apps/prototype/assets/packs/sample_tea", self.pack
        )
        self.addCleanup(setattr, tempfile, "tempdir", tempfile.tempdir)
        tempfile.tempdir = str(self.scratch)

    def make(self, **changes):
        options = {
            "name": "tea_house",
            "title": "چای‌خانه",
            "app-id": "ir.example.tea_house",
            "pack": self.pack,
            "engine-ref": self.head,
            "out": self.games / "tea",
            **changes,
        }
        self.output = io.StringIO()
        with contextlib.redirect_stdout(self.output), contextlib.redirect_stderr(
            self.output
        ):
            # The = form, so a value starting with - is still a value.
            new_game.main([f"--{key}={value}" for key, value in options.items()])
        return pathlib.Path(options["out"])

    def refuses(self, message, **changes):
        before = snapshot(self.root)
        with self.assertRaises(SystemExit) as caught:
            self.make(**changes)
        self.assertIn(message, str(caught.exception))
        self.assertEqual(snapshot(self.root), before, "something was left behind")

    # What a good run gives

    def test_game_matches_its_marker_and_is_deterministic(self):
        before = snapshot(self.pack)
        game = self.make()
        self.assertEqual(snapshot(self.pack), before)
        self.assertEqual([p.name for p in self.games.iterdir()], ["tea"])
        self.assertEqual(game.stat().st_mode & 0o777, 0o700)
        self.assertEqual(list(self.scratch.iterdir()), [])

        marker = json.loads((game / "dse-game.json").read_text(encoding="utf-8"))
        tree = run("git", "rev-parse", f"{self.head}:apps/prototype", cwd=self.repo)
        self.assertEqual(
            marker["engine"],
            {"url": new_game.URL, "commit": self.head, "shellTree": tree},
        )
        self.assertEqual(marker["pack"]["id"], "sample_tea")
        self.assertEqual(marker["pack"]["classification"], "synthetic")
        copied = snapshot(game / "assets/packs/sample_tea")
        self.assertEqual(
            {k: v for k, v in copied.items() if v != "other"}, marker["pack"]["files"]
        )
        self.assertEqual([p.name for p in (game / "assets/packs").iterdir()], ["sample_tea"])

        pubspec = (game / "pubspec.yaml").read_text(encoding="utf-8")
        self.assertIn("name: tea_house\n", pubspec)
        self.assertEqual(pubspec.count(f"ref: {self.head}\n"), 2)
        self.assertNotIn("path: ../", pubspec)
        text = "".join(
            p.read_text(encoding="utf-8")
            for p in game.rglob("*")
            if p.suffix in (".dart", ".yaml", ".json") or p.name == "AndroidManifest.xml"
        )
        for gone in ("sample_package", "package:dse_prototype/", "پشت در", str(self.root)):
            self.assertNotIn(gone, text)
        manifest = game / "android/app/src/main/AndroidManifest.xml"
        self.assertIn('android:label="چای‌خانه"', manifest.read_text(encoding="utf-8"))

        again = self.make(out=self.games / "again")
        self.assertEqual(snapshot(again), snapshot(game))

    def test_working_tree_changes_do_not_leak(self):
        app = self.repo / "apps/prototype/lib/src/app.dart"
        stray = self.repo / "apps/prototype/lib/stray.dart"
        original = app.read_bytes()
        self.addCleanup(app.write_bytes, original)
        self.addCleanup(stray.unlink)
        app.write_bytes(original + b"// LEAKED\n")
        stray.write_text("// LEAKED\n")
        run("git", "add", "-A", cwd=self.repo)
        self.addCleanup(run, "git", "reset", "-q", cwd=self.repo)
        game = self.make()
        self.assertFalse((game / "lib/stray.dart").exists())
        self.assertNotIn(b"LEAKED", (game / "lib/src/app.dart").read_bytes())

    def test_limits_match_the_engine(self):
        dart = (SOURCE / "packages/story_engine/lib/src/limits.dart").read_text()
        for name, value in {
            "manifestBytes": new_game.MANIFEST_BYTES,
            "storyBytes": new_game.STORY_BYTES,
            "mediaFiles": new_game.MEDIA_FILES,
            "mediaFileBytes": new_game.MEDIA_FILE_BYTES,
            "mediaTotalBytes": new_game.MEDIA_TOTAL_BYTES,
            "titleChars": new_game.TITLE_CHARS,
        }.items():
            product = re.search(rf"const {name} = ([\d *]+);", dart)[1]
            expected = 1
            for factor in product.split("*"):
                expected *= int(factor)
            self.assertEqual(value, expected, name)

    # Arguments

    def test_refuses_titles(self):
        for title in (
            "یک\nدو", "یک\rدو", "یک\tدو", "یک\u2028دو", "یک\u2029دو", "یک\u0085دو",
            "یک\u202eدو", "یک\u200fدو", "یک\0دو", "it's", 'a"b', "a<b", "a>b", "a&b",
            "a$b", "a\\b", "@string/app_name", "?attr/x", "", " ", " a", "ا" * 61,
        ):
            with self.subTest(ascii(title)):
                self.refuses("--title", title=title)

    def test_refuses_names(self):
        for name in ("Tea", "tea-house", "../tea", "class", "flutter", "a\n"):
            with self.subTest(name):
                self.refuses("--name", name=name)
        for app_id in ("tea", "ir.Example", "ir.example.new", 'ir.a"', "ir..a", "ir.a\n"):
            with self.subTest(app_id):
                self.refuses("--app-id", **{"app-id": app_id})

    def test_refuses_refs(self):
        tree = run("git", "rev-parse", "HEAD^{tree}", cwd=self.repo)
        for ref in (self.head[:12], "HEAD", "0" * 40, tree, "--output=x"):
            with self.subTest(ref):
                self.refuses("--engine-ref", **{"engine-ref": ref})

    def test_refuses_output_places(self):
        existing = self.games / "existing"
        existing.mkdir()
        self.refuses("already exists", out=existing)
        dangling = self.games / "dangling"
        dangling.symlink_to(self.root / "nowhere")
        self.refuses("already exists", out=dangling)
        self.refuses("a folder that exists", out=self.games / "no/tea")

        self.refuses("outside this public repository", out=self.repo / "tea")
        self.refuses("outside this public repository", out=self.repo / ".git/tea")
        link = self.games / "link"
        link.symlink_to(self.repo)
        self.refuses("outside this public repository", out=link / "tea")
        worktree = self.root / "worktree"
        run("git", "worktree", "add", "-q", "--detach", str(worktree), cwd=self.repo)
        self.refuses("outside this public repository", out=worktree / "tea")
        self.assertEqual(run("git", "status", "--porcelain", cwd=self.repo), "")

    # Packs

    def test_refuses_links_in_a_pack(self):
        story = self.pack / "story.json"
        story.rename(self.root / "story.json")
        story.symlink_to(self.root / "story.json")
        self.refuses("not a regular file")

    def test_refuses_a_linked_image(self):
        image = next((self.pack / "media").iterdir())
        image.rename(self.root / "image")
        image.symlink_to(self.root / "image")
        self.refuses("not a regular file")

    def test_refuses_a_linked_media_folder(self):
        (self.pack / "media").rename(self.root / "media")
        (self.pack / "media").symlink_to(self.root / "media")
        self.refuses("not a real folder")

    def test_refuses_a_linked_pack(self):
        link = self.root / "link"
        link.symlink_to(self.pack)
        self.refuses("not a real folder", pack=link)

    def test_refuses_a_pipe_without_hanging(self):
        (self.pack / "story.json").unlink()
        os.mkfifo(self.pack / "story.json")
        self.refuses("not a regular file")

    def test_refuses_unexpected_entries(self):
        for name in ("notes.txt", ".DS_Store", "media/run.sh", "media/A.png", "media/.x.png"):
            with self.subTest(name):
                extra = self.pack / name
                extra.write_text("x")
                self.refuses("unexpected entry")
                extra.unlink()
        (self.pack / "media/sub.png").mkdir()
        self.refuses("not a regular file")

    def test_refuses_missing_parts(self):
        self.refuses("cannot be read", pack=self.root / "none")
        (self.pack / "story.json").unlink()
        self.refuses("story.json is missing")

    def test_refuses_too_much(self):
        def sparse(name, size):
            with open(self.pack / name, "wb") as file:
                file.truncate(size)

        sparse("media/big.png", new_game.MEDIA_FILE_BYTES + 1)
        self.refuses("media/big.png is larger")
        (self.pack / "media/big.png").unlink()

        for i in range(28):
            sparse(f"media/part_{i}.png", new_game.MEDIA_FILE_BYTES)
        self.refuses("media is larger")
        for i in range(28):
            (self.pack / f"media/part_{i}.png").unlink()

        for i in range(new_game.MEDIA_FILES):
            sparse(f"media/many_{i}.png", 1)
        self.refuses("more than 200 entries")
        for i in range(new_game.MEDIA_FILES):
            (self.pack / f"media/many_{i}.png").unlink()

        for name, limit in (
            ("manifest.json", new_game.MANIFEST_BYTES),
            ("story.json", new_game.STORY_BYTES),
        ):
            original = (self.pack / name).read_bytes()
            sparse(name, limit + 1)
            self.refuses(f"{name} is larger")
            (self.pack / name).write_bytes(original)

    def test_refuses_a_wrong_hash(self):
        story = self.pack / "story.json"
        story.write_bytes(story.read_bytes() + b" ")
        self.refuses("the validator failed")
        self.assertIn("E_HASH", self.output.getvalue())

    def test_refuses_an_unlisted_image(self):
        image = next((self.pack / "media").iterdir())
        shutil.copy(image, self.pack / "media/unlisted.webp")
        self.refuses("the validator failed")
        self.assertIn("E_EXTRA_FILE", self.output.getvalue())

    def test_refuses_a_story_the_validator_rejects(self):
        story = self.pack / "story.json"
        data = json.loads(story.read_text(encoding="utf-8"))
        data["start"] = "nowhere"
        body = json.dumps(data, ensure_ascii=False).encode()
        story.write_bytes(body)
        path = self.pack / "manifest.json"
        manifest = json.loads(path.read_text(encoding="utf-8"))
        manifest["story"] = {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}
        path.write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
        self.refuses("the validator failed")
        self.assertIn("E_REFERENCE", self.output.getvalue())

    # Failures while building

    def test_a_late_failure_leaves_nothing(self):
        def patch(name, value):
            self.addCleanup(setattr, new_game, name, getattr(new_game, name))
            setattr(new_game, name, value)

        patch("validate", lambda engine, pack: None)
        real = new_game.write_files

        def damaged(folder, files):
            real(folder, files)
            if folder.name == "sample_tea":
                (folder / "story.json").write_bytes(b"{}")

        patch("write_files", damaged)
        self.refuses("differs from the checked one")

        new_game.write_files = real
        shell = self.repo / "apps/prototype/lib/src/app.dart"
        text = shell.read_text(encoding="utf-8")
        shell.write_text(text.replace("'پشت در – نمونه'", "'دیگر'"), encoding="utf-8")
        run(
            "git", "-c", "user.name=t", "-c", "user.email=t@example.invalid",
            "commit", "-qam", "x", cwd=self.repo,
        )
        self.addCleanup(run, "git", "reset", "-q", "--hard", self.head, cwd=self.repo)
        changed = run("git", "rev-parse", "HEAD", cwd=self.repo)
        self.refuses("not what new_game.py expects", **{"engine-ref": changed})


if __name__ == "__main__":
    unittest.main()
