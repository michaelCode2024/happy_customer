"""Run flutter test from an isolated ASCII path on Windows (Python 3.13+)."""
import _winapi
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    project = Path(__file__).resolve().parent.parent
    flutter = shutil.which("flutter")
    if not flutter:
        raise SystemExit("Flutter is missing from PATH")
    sdk = Path(flutter).resolve().parent.parent
    with tempfile.TemporaryDirectory(prefix="FlutterTest") as tmp:
        root = Path(tmp)
        if not tmp.isascii():
            raise SystemExit("Set TEMP to a writable ASCII path for this process")
        link = root / "sdk"
        _winapi.CreateJunction(str(sdk), str(link))
        try:
            app = root / "app"
            app.mkdir()
            for name in ("lib", "test", "assets", "web", "integration_test"):
                if (project / name).is_dir():
                    shutil.copytree(project / name, app / name)
            for name in ("pubspec.yaml", "pubspec.lock", ".metadata",
                         ".flutter-plugins-dependencies", ".dart_tool/package_graph.json"):
                if (project / name).exists():
                    (app / name).parent.mkdir(exist_ok=True)
                    shutil.copy2(project / name, app / name)
            config = Path(".dart_tool/package_config.json")
            data = json.loads((project / config).read_text(encoding="utf8"))
            for package in data["packages"]:
                uri = package["rootUri"]
                name = package["name"]
                if not uri.startswith("file:"):
                    continue
                candidate = link / "packages" / name
                if name == "sky_engine":
                    candidate = link / "bin/cache/pkg/sky_engine"
                if candidate.is_dir() and ("/packages/" in uri or name == "sky_engine"):
                    package["rootUri"] = candidate.as_uri()
                elif not Path.from_uri(uri).exists():
                    raise SystemExit(f"Missing cached package {name}. Restore dependencies first.")
            (app / config).parent.mkdir(exist_ok=True)
            (app / config).write_text(json.dumps(data), encoding="utf8")
            return subprocess.call([str(link / "bin/flutter.bat"), "test", "--no-pub",
                                    *sys.argv[1:]], cwd=app)
        finally:
            link.rmdir()


if __name__ == "__main__":
    sys.exit(main())
