"""Backend regression checks; all images, executables and locks are isolated."""
import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
from urllib.parse import unquote, urlparse

from PIL import Image
from backend.wallpaper import Library, apply_image, cache_root


class BackendTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.base = Path(self.temp.name)
        self.root = self.base / "壁纸库"
        self.root.mkdir()
        Image.new("RGB", (32, 20), "#bee3d2").save(self.root / "a image.png")
        Image.new("RGB", (20, 32), "#f3cebf").save(self.root / "b.jpg")
        self.cache = self.base / "cache"
        self.library = Library(self.root, self.cache)
        runtime = self.base / "runtime"
        runtime.mkdir()
        self.environment = patch.dict(os.environ, {
            "XDG_RUNTIME_DIR": str(runtime), "HYPR_WALLPAPER_CACHE": str(self.cache),
            "HYPR_WALLPAPER_DIR": str(self.root),
        })
        self.environment.start()

    def tearDown(self):
        self.environment.stop()
        self.temp.cleanup()

    def test_cache_root_defaults_to_data_cache_and_honors_override(self):
        with patch.dict(os.environ, {"HYPR_WALLPAPER_CACHE": "", "XDG_CACHE_HOME": str(self.base / "xdg")}, clear=False):
            self.assertEqual(cache_root(), Path("/data/cache/hypr-wallpaper"))
        with patch.dict(os.environ, {"HYPR_WALLPAPER_CACHE": str(self.base / "custom-cache")}, clear=False):
            self.assertEqual(cache_root(), self.base / "custom-cache")

    def fake(self, body):
        executable = self.base / "fake matugen"
        executable.write_text(f"#!{sys.executable}\nimport os, sys, json, time, subprocess\n" + body)
        executable.chmod(0o700)
        os.environ["HYPR_WALLPAPER_MATUGEN"] = str(executable)
        return executable

    def test_scan_cache_invalidation_deletion_and_recovery(self):
        result = self.library.scan()
        self.assertEqual([item["name"] for item in result["items"]], ["a image.png", "b.jpg"])
        item = result["items"][0]
        rendered = self.library.render(item["path"], item["key"], "thumb")
        output = Path(unquote(urlparse(rendered["url"]).path))
        with Image.open(output) as source:
            self.assertEqual(source.size, (480, 300))
        mtime = output.stat().st_mtime_ns
        self.assertEqual(self.library.render(item["path"], item["key"], "thumb"), rendered)
        self.assertEqual(output.stat().st_mtime_ns, mtime)
        output.unlink()
        self.library.render(item["path"], item["key"], "thumb")
        self.assertTrue(output.exists())
        Image.new("RGB", (50, 60), "red").save(item["path"])
        replacement = self.library.scan()["items"][0]
        self.assertNotEqual(replacement["key"], item["key"])
        with self.assertRaises(ValueError):
            self.library.render(item["path"], item["key"], "thumb")
        Path(item["path"]).unlink()
        self.assertEqual(len(self.library.scan()["items"]), 1)
        self.library.manifest.write_text('{"invalid')
        self.assertEqual(len(self.library.scan()["items"]), 1)

    def test_nested_gif_corrupt_and_oriented_images(self):
        nested = self.root / "nested"
        nested.mkdir()
        frames = [Image.new("RGB", (60, 40), c) for c in ("red", "blue")]
        frames[0].save(nested / "movie.gif", save_all=True, append_images=frames[1:], duration=100)
        (nested / "broken.png").write_bytes(b"broken")
        (nested / "ignore.txt").write_text("ignored")
        exif = Image.Exif()
        exif[274] = 6
        for extension in ("jpg", "png"):
            frames[0].save(nested / f"rotated.{extension}", exif=exif)
        entries = {item["name"]: item for item in self.library.scan()["items"]}
        self.assertEqual(len(entries), 6)
        self.assertTrue(entries["nested/broken.png"]["error"])
        for extension in ("jpg", "png"):
            item = entries[f"nested/rotated.{extension}"]
            self.assertEqual((item["width"], item["height"]), (40, 60))
            output = self.library.render(item["path"], item["key"], "preview")
            with Image.open(unquote(urlparse(output["url"]).path)) as picture:
                self.assertEqual(picture.size, (40, 60))
        item = entries["nested/movie.gif"]
        output = self.library.render(item["path"], item["key"], "preview")
        with Image.open(unquote(urlparse(output["url"]).path)) as picture:
            self.assertGreater(picture.convert("RGB").getpixel((0, 0))[0], 240)

    def test_missing_outside_directory_and_unreadable(self):
        item = self.library.scan()["items"][0]
        outside = self.base / "outside.png"
        Image.new("RGB", (5, 5)).save(outside)
        (self.root / "outside-link.png").symlink_to(outside)
        self.assertEqual(len(self.library.scan()["items"]), 2)
        with self.assertRaises(ValueError):
            self.library.render(str(outside), item["key"], "thumb")
        with self.assertRaises(ValueError):
            self.library.render(str(self.base / "missing.png"), item["key"], "thumb")
        with self.assertRaises(ValueError):
            Library(self.base / "missing", self.cache).scan()
        self.root.chmod(0)
        try:
            with self.assertRaises(PermissionError):
                self.library.scan()
        finally:
            self.root.chmod(0o700)

    def test_apply_preserves_literal_path_and_handles_exit_errors(self):
        unusual = self.root / "中文 ' \" $(touch sentinel).png"
        Image.new("RGB", (8, 8)).save(unusual)
        arguments = self.base / "args.json"
        self.fake(f"open({str(arguments)!r}, 'w').write(json.dumps(sys.argv[1:]))\n")
        result = apply_image(unusual, self.cache)
        self.assertTrue(result["ok"])
        self.assertEqual(json.loads(arguments.read_text()), ["image", str(unusual)])
        self.fake("print('failure details', file=sys.stderr)\nsys.exit(7)\n")
        result = apply_image(unusual, self.cache)
        self.assertFalse(result["ok"])
        self.assertEqual(result["exitCode"], 7)
        self.assertIn("failure details", result["diagnostic"])
        os.environ["HYPR_WALLPAPER_MATUGEN"] = str(self.base / "missing")
        with self.assertRaises(FileNotFoundError):
            apply_image(unusual, self.cache)
        with self.assertRaises(FileNotFoundError):
            apply_image(self.root / "deleted.png", self.cache)
        outside = self.base / "outside-apply.png"
        Image.new("RGB", (4, 4)).save(outside)
        with self.assertRaises(ValueError):
            apply_image(outside, self.cache)

    def test_timeout_and_lock(self):
        self.fake("time.sleep(30)\n")
        start = time.monotonic()
        result = apply_image(self.root / "b.jpg", self.cache, timeout=0.15)
        self.assertFalse(result["ok"])
        self.assertIn("超时", result["error"])
        self.assertLess(time.monotonic() - start, 3)
        with (Path(os.environ["XDG_RUNTIME_DIR"]) / "hypr-wallpaper-apply.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertIn("正在运行", apply_image(self.root / "b.jpg", self.cache)["error"])

    def test_log_limit_and_background_pipe(self):
        self.fake("sys.stdout.write('a' * 200000 + 'THE END')\nsys.stdout.flush()\n")
        self.assertTrue(apply_image(self.root / "b.jpg", self.cache)["ok"])
        log = json.loads((self.cache / "last-apply.json").read_text())
        self.assertEqual(len(log["diagnostic"]), 8192)
        self.assertTrue(log["diagnostic"].endswith("THE END"))
        self.fake("subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(1)'])\n")
        start = time.monotonic()
        self.assertTrue(apply_image(self.root / "b.jpg", self.cache)["ok"])
        self.assertLess(time.monotonic() - start, 0.8)

    def test_json_protocol_and_request_identity(self):
        item = self.library.scan()["items"][0]
        requests = ["bad json", json.dumps({"id": 5, "op": "scan"}), json.dumps({
            "id": 7, "op": "render", "path": item["path"], "key": item["key"], "kind": "thumb"})]
        result = subprocess.run([sys.executable, "backend/wallpaper.py", "serve"],
                                input="\n".join(requests) + "\n", text=True, capture_output=True, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr)
        rows = [json.loads(row) for row in result.stdout.splitlines()]
        self.assertTrue(rows[0]["ready"])
        self.assertFalse(next(row for row in rows if "id" in row and row["id"] is None)["ok"])
        self.assertTrue(next(row for row in rows if row.get("id") == 5)["ok"])
        self.assertTrue(next(row for row in rows if row.get("id") == 7)["ok"])


if __name__ == "__main__":
    unittest.main()
