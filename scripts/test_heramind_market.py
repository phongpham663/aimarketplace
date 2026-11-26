import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
EXTENSION = ROOT / "extensions/weather-forecast"
VERSION = json.loads((EXTENSION / "metadata.json").read_text(encoding="utf-8"))["version"]


class HeraMindMarketplaceTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.directory = Path(scratch.name)
        self.output = self.directory / "output"

    def package(self, platform="darwin_aarch64", variant="", version=VERSION, abi=3, bundle=True,
                export_name="WeatherCard"):
        suffix = "dylib" if platform.startswith("darwin_") else "so"
        binary = f"binaries/{platform}/extension.{suffix}"
        frontend = "frontend/weather-forecast-components.umd.cjs"
        package = self.directory / f"weather-forecast-{version}-{platform}{variant}.nep"
        with ZipFile(package, "w") as archive:
            archive.writestr("manifest.json", json.dumps({
                "format": "heramind-extension-package", "format_version": "2.0",
                "type": "native", "abi_version": abi,
                "id": "weather-forecast", "version": version, "binaries": {platform: binary},
                "frontend": {"components": [{"export_name": export_name, "bundle_path": frontend}]},
            }))
            archive.writestr(binary, b"native binary fixture")
            if bundle:
                archive.writestr(frontend, b"dashboard bundle fixture")
        return package

    def generate(self, *packages):
        return subprocess.run([
            sys.executable, str(ROOT / "scripts/generate-heramind-market.py"),
            "--output", str(self.output), "--base-url", "https://extensions.example.com/catalog/",
            "--version", "9.0.0", *(str(package) for package in packages),
        ], capture_output=True, text=True)

    def test_selected_builds_and_checksums_are_staged(self):
        sources = {
            "darwin-aarch64": self.package(),
            "linux-aarch64-jetson": self.package(platform="linux_arm64", variant="-jetson"),
            "linux-x86_64-cuda": self.package(platform="linux_amd64", variant="-cuda"),
        }
        result = self.generate(*sources.values())
        self.assertEqual(result.returncode, 0, result.stderr)
        tree = self.output / "main"
        index = json.loads((tree / "extensions/index.json").read_text(encoding="utf-8"))
        detail = json.loads((tree / "extensions/weather-forecast/metadata.json").read_text(encoding="utf-8"))
        self.assertEqual(index["version"], "9.0.0")
        self.assertEqual([entry["id"] for entry in index["extensions"]], ["weather-forecast"])
        self.assertEqual(detail["version"], VERSION)
        self.assertEqual(detail["author"], "NeoMind Team")
        self.assertEqual(detail["license"], "Apache-2.0")
        self.assertEqual(index["extensions"][0]["builds"], detail["builds"])
        self.assertEqual(set(detail["builds"]), set(sources))
        self.assertEqual(detail["frontend"]["components"], ["WeatherCard"])
        self.assertEqual(detail["metadata_url"],
                         "https://extensions.example.com/catalog/main/extensions/weather-forecast/metadata.json")
        self.assertTrue((tree / "extensions/weather-forecast/README.md").is_file())
        for platform, src in sources.items():
            deployed = (tree / "packages" / src.name).read_bytes()
            self.assertEqual(deployed, src.read_bytes())
            self.assertEqual(detail["builds"][platform], {
                "url": f"https://extensions.example.com/catalog/main/packages/{src.name}",
                "size": len(deployed), "sha256": hashlib.sha256(deployed).hexdigest(),
            })

    def test_incompatible_or_incomplete_builds_leave_no_snapshot(self):
        for overrides, message in (
            ({"abi": 4}, "ABI 3"),
            ({"version": "0.0.0"}, "version does not match"),
            ({"bundle": False}, "weather-forecast-components.umd.cjs"),
            ({"variant": "-jetson"}, "filename does not match"),
            ({"export_name": "WrongCard"}, "dashboard components differ"),
        ):
            with self.subTest(overrides=overrides):
                result = self.generate(self.package(**overrides))
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stderr)
                self.assertFalse(self.output.exists())

    def test_existing_snapshot_is_not_replaced(self):
        package = self.package()
        result = self.generate(package)
        self.assertEqual(result.returncode, 0, result.stderr)
        index = self.output / "main/extensions/index.json"
        contents = index.read_bytes()
        result = self.generate(package)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("output already exists", result.stderr)
        self.assertEqual(index.read_bytes(), contents)

    def test_duplicate_packages_leave_no_snapshot(self):
        package = self.package()
        result = self.generate(package, package)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("duplicate package filename", result.stderr)
        self.assertFalse(self.output.exists())

    def test_corrupted_package_is_rejected_by_catalog_and_validator(self):
        package = self.package()
        original = package.read_bytes()
        corrupt = original.replace(b"native binary fixture", b"Native binary fixture")
        self.assertNotEqual(original, corrupt)
        package.write_bytes(corrupt)

        result = self.generate(package)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("invalid ZIP checksum", result.stderr)
        self.assertFalse(self.output.exists())
        result = subprocess.run([
            sys.executable, str(ROOT / "scripts/test_nep.py"), str(package),
        ], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("invalid ZIP checksum", result.stderr)

    def test_source_metadata_has_no_published_paths(self):
        files = list((ROOT / "extensions").glob("*/metadata.json"))
        self.assertTrue(files)
        for file in files:
            with self.subTest(extension=file.parent.name):
                data = json.loads(file.read_text(encoding="utf-8"))
                self.assertEqual(data["id"], file.parent.name)
                self.assertTrue(data["categories"])
                for field in ("builds", "package_url", "package_sha256", "metadata_url", "metadata_path", "readme_url"):
                    self.assertNotIn(field, data)

    def test_release_cli_does_not_publish(self):
        package = self.package()
        for flag in ("--publish", "--commit"):
            with self.subTest(flag=flag):
                result = subprocess.run([
                    "bash", str(ROOT / "release.sh"), "--base-url", "http://localhost:8765",
                    "--output", str(self.output), str(package), flag,
                ], capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(f"unrecognized arguments: {flag}", result.stderr)
                self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
