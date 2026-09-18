"""Local image cache and supervised Matugen runner. No shell evaluation."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import fcntl
import hashlib
import json
import os
from pathlib import Path
import signal
import selectors
import subprocess
import sys
import tempfile
import threading
import time
import warnings

from PIL import Image, ImageOps

FORMATS = {".jpg", ".jpeg", ".png", ".webp", ".gif"}
CACHE_VERSION = 2
warnings.simplefilter("error", Image.DecompressionBombWarning)


def oriented_size(source, path):
    """Read orientation without Pillow's PNG getexif() decoding the whole image."""
    if source.format == "PNG":
        exif = Image.Exif()
        with Path(path).open("rb") as stream:
            stream.seek(8)
            while header := stream.read(8):
                if len(header) != 8:
                    break
                size = int.from_bytes(header[:4], "big")
                if header[4:] == b"eXIf" and size <= 1024 * 1024:
                    exif.load(stream.read(size))
                    break
                if header[4:] == b"IEND":
                    break
                stream.seek(size + 4, 1)
    else:
        exif = source.getexif()
    width, height = source.size
    return (height, width) if exif.get(274) in (5, 6, 7, 8) else (width, height)


def cache_root():
    return Path(os.environ.get("HYPR_WALLPAPER_CACHE") or
                Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "hypr-wallpaper")


def atomic_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    name = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
            name = output.name
            json.dump(value, output, ensure_ascii=True)
        os.replace(name, path)
    finally:
        if name and os.path.exists(name):
            os.unlink(name)


class Library:
    def __init__(self, root, cache):
        self.root = Path(root).expanduser().resolve()
        self.cache = Path(cache)
        self.cache.mkdir(parents=True, exist_ok=True)
        digest = hashlib.sha256(os.fsencode(self.root)).hexdigest()
        self.manifest = self.cache / f"catalog-{digest}.json"

    def checked_path(self, path):
        try:
            image = Path(path).resolve(strict=True)
        except OSError as error:
            raise ValueError("原图不存在") from error
        if not image.is_relative_to(self.root) or not image.is_file():
            raise ValueError("图片不在壁纸目录内")
        return image

    def fingerprint(self, image):
        stat = image.stat()
        identity = f"{CACHE_VERSION}\0{image}\0{stat.st_mtime_ns}\0{stat.st_size}"
        return hashlib.sha256(identity.encode()).hexdigest()

    def scan(self):
        if not self.root.is_dir():
            raise ValueError("壁纸目录不存在")
        try:
            previous = json.loads(self.manifest.read_text())
        except (OSError, ValueError):
            previous = {}
        if not isinstance(previous, dict):
            previous = {}
        items = []
        seen = set()

        def walk_error(error):
            raise error

        for folder, dirs, files in os.walk(self.root, onerror=walk_error, followlinks=False):
            dirs.sort()
            for name in files:
                candidate = Path(folder) / name
                if candidate.suffix.lower() not in FORMATS:
                    continue
                try:
                    image = self.checked_path(candidate)
                    if str(image) in seen:
                        continue
                    seen.add(str(image))
                    key = self.fingerprint(image)
                except (OSError, ValueError):
                    continue  # A file removed during enumeration is not a catalog entry.
                old = previous.get(str(image), {})
                width, height, error = 16, 9, ""
                if isinstance(old, dict) and old.get("key") == key and all(isinstance(old.get(field), int) and old[field] > 0 for field in ("width", "height")):
                    width, height, error = old["width"], old["height"], old.get("error", "")
                else:
                    try:
                        with Image.open(image) as source:
                            width, height = oriented_size(source, image)
                    except (Image.DecompressionBombError, Image.DecompressionBombWarning):
                        error = "图片尺寸过大，无法生成预览"
                    except (OSError, ValueError, SyntaxError):
                        error = "图片无法读取"
                items.append(dict(path=str(image), name=str(candidate.relative_to(self.root)),
                                  key=key, width=width, height=height, error=error))
        items.sort(key=lambda item: (item["name"].casefold(), item["name"]))
        atomic_json(self.manifest, {item["path"]: item for item in items})
        return {"items": items}

    def render(self, path, key, kind):
        if kind not in ("thumb", "preview"):
            raise ValueError("未知图片类型")
        image = self.checked_path(path)
        if self.fingerprint(image) != key:
            raise ValueError("图片已变更，请刷新图片库")
        destination = self.cache / "images" / f"{key}-{kind}.webp"
        destination.parent.mkdir(parents=True, exist_ok=True)
        if not destination.is_file():
            temporary = None
            try:
                with Image.open(image) as source:
                    source.seek(0)  # GIF preview uses its first frame, applying keeps the original.
                    source.draft("RGB", (1920, 1440) if kind == "preview" else (960, 600))
                    picture = ImageOps.exif_transpose(source).convert("RGB")
                if kind == "thumb":
                    picture = ImageOps.fit(picture, (480, 300), method=Image.Resampling.LANCZOS)
                else:
                    picture.thumbnail((1920, 1440), Image.Resampling.LANCZOS)
                with tempfile.NamedTemporaryFile(dir=destination.parent, suffix=".webp", delete=False) as output:
                    temporary = output.name
                picture.save(temporary, "WEBP", quality=82 if kind == "thumb" else 88)
                if self.fingerprint(image) != key:
                    raise ValueError("图片已变更，请刷新图片库")
                os.replace(temporary, destination)
            finally:
                if temporary and os.path.exists(temporary):
                    os.unlink(temporary)
        return {"url": destination.as_uri()}


def serve(root, cache):
    library = Library(root, cache)
    output_lock = threading.Lock()

    def emit(value):
        with output_lock:
            print(json.dumps(value, ensure_ascii=True), flush=True)

    def execute(request):
        try:
            if request["op"] == "scan":
                result = library.scan()
            elif request["op"] == "render":
                result = library.render(request["path"], request["key"], request["kind"])
            else:
                raise ValueError("未知请求")
            emit({"id": request["id"], "ok": True, **result})
        except Exception as error:
            emit({"id": request.get("id"), "ok": False, "error": str(error)[:500]})

    with ThreadPoolExecutor(max_workers=1) as scanner, ThreadPoolExecutor(max_workers=2) as renderer:
        emit({"ready": True})
        for line in sys.stdin:
            try:
                request = json.loads(line)
                if not isinstance(request, dict) or "id" not in request or "op" not in request:
                    raise ValueError("无效请求")
            except (ValueError, TypeError):
                emit({"id": None, "ok": False, "error": "无效请求"})
                continue
            (scanner if request["op"] == "scan" else renderer).submit(execute, request)


def apply_image(path, cache, timeout=120):
    """Hold a user-level lock and retain only the tail of Matugen diagnostics."""
    cache = Path(cache)
    cache.mkdir(parents=True, exist_ok=True)
    # Cache overrides used by catalogs must not create independent application locks.
    lock_dir = Path(os.environ.get("XDG_RUNTIME_DIR") or
                    Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "hypr-wallpaper")
    lock_dir.mkdir(parents=True, exist_ok=True)
    with (lock_dir / "hypr-wallpaper-apply.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return {"ok": False, "error": "已有壁纸应用任务正在运行"}
        image = Path(path).resolve(strict=True)
        if not image.is_file():
            raise ValueError("原图不存在")
        wallpaper_root = Path(os.environ.get("HYPR_WALLPAPER_DIR", "/data/Wallpapers")).expanduser().resolve()
        if not image.is_relative_to(wallpaper_root):
            raise ValueError("图片不在壁纸目录内")
        with image.open("rb") as source:
            source.read(1)
        executable = os.environ.get("HYPR_WALLPAPER_MATUGEN", "matugen")
        error = ""
        tail = bytearray()
        process = subprocess.Popen([executable, "image", str(image)], stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, start_new_session=True)

        def terminate_group():
            try:
                os.killpg(process.pid, signal.SIGTERM)
            except ProcessLookupError:
                return
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                pass
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait()

        def interrupted(signum, frame):
            terminate_group()
            raise SystemExit(128 + signum)

        previous_handlers = {}
        if threading.current_thread() is threading.main_thread():
            for sig in (signal.SIGTERM, signal.SIGINT):
                previous_handlers[sig] = signal.signal(sig, interrupted)
        try:
            os.set_blocking(process.stdout.fileno(), False)
            deadline = time.monotonic() + timeout
            with selectors.DefaultSelector() as selector:
                selector.register(process.stdout, selectors.EVENT_READ)
                while True:
                    for event, _ in selector.select(0.05):
                        block = os.read(event.fd, 65536)
                        if block:
                            tail = (tail + block)[-8192:]
                        else:
                            selector.unregister(event.fileobj)
                    if process.poll() is not None:
                        # Drain available bytes, without waiting for background hooks
                        # that inherited stdout to exit or close their pipe.
                        while True:
                            try:
                                block = os.read(process.stdout.fileno(), 65536)
                            except BlockingIOError:
                                break
                            if not block:
                                break
                            tail = (tail + block)[-8192:]
                        break
                    if time.monotonic() >= deadline:
                        terminate_group()
                        error = "应用超时，部分主题可能已更新，请重试"
                        break
        finally:
            process.stdout.close()
            for sig, handler in previous_handlers.items():
                signal.signal(sig, handler)
        diagnostic = tail[-8192:].decode("utf-8", errors="replace")
        atomic_json(cache / "last-apply.json", {"path": str(image), "exitCode": process.returncode,
                                              "error": error, "diagnostic": diagnostic})
        if error or process.returncode != 0:
            return {"ok": False, "exitCode": process.returncode,
                    "error": error or f"应用失败（退出码 {process.returncode}），部分主题可能已更新",
                    "diagnostic": diagnostic}
        return {"ok": True, "path": str(image), "exitCode": 0}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["serve", "apply"])
    parser.add_argument("path", nargs="?")
    args = parser.parse_args()
    try:
        if args.mode == "serve":
            serve(os.environ.get("HYPR_WALLPAPER_DIR", "/data/Wallpapers"), cache_root())
            return 0
        if not args.path:
            parser.error("apply requires an image path")
        result = apply_image(args.path, cache_root())
    except Exception as error:
        result = {"ok": False, "error": str(error)[:500]}
    print(json.dumps(result, ensure_ascii=True), flush=True)
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
