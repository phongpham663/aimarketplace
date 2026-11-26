#!/usr/bin/env python3
"""Stage a HeraMind marketplace from explicitly selected .nep builds."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
from urllib.parse import quote, urlsplit
from zipfile import BadZipFile

from heramind_nep import inspect_package


ROOT = Path(__file__).resolve().parents[1]
GENERATED_FIELDS = {"builds", "metadata_url", "metadata_path", "package_url", "package_sha256", "readme_url"}


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def stage_market(inputs, output, base_url, version):
    if output.exists() or output.is_symlink():
        raise ValueError(f"output already exists: {output}; choose a new snapshot directory")
    output.parent.mkdir(parents=True, exist_ok=True)
    # Don't expose a catalog until its metadata and packages are all present.
    with tempfile.TemporaryDirectory(prefix=".heramind-market-", dir=output.parent) as scratch:
        snapshot = Path(scratch) / "market"
        packages = snapshot / "main" / "packages"
        packages.mkdir(parents=True)
        extensions = snapshot / "main" / "extensions"
        details = {}

        for source in sorted(inputs):
            if not source.is_file() or source.suffix != ".nep":
                raise ValueError(f"expected a .nep file: {source}")
            package = packages / source.name
            if package.exists():
                raise ValueError(f"duplicate package filename: {package.name}")
            shutil.copyfile(source, package)
            manifest, build_key, frontend = inspect_package(package)
            ext_id = manifest["id"]
            if ext_id not in details:
                source_dir = ROOT / "extensions" / ext_id
                metadata = json.loads((source_dir / "metadata.json").read_text(encoding="utf-8"))
                if metadata.get("id") != ext_id or metadata.get("type") != "native":
                    raise ValueError(f"{source_dir}: expected native source metadata for {ext_id}")
                if fields := GENERATED_FIELDS.intersection(metadata):
                    raise ValueError(f"{source_dir}: remove generated fields: {', '.join(sorted(fields))}")
                for field in ("name", "description", "version", "license"):
                    if not isinstance(metadata.get(field), str) or not metadata[field].strip():
                        raise ValueError(f"{source_dir}: expected a nonempty {field} in metadata")
                expected = metadata.pop("frontend", {}).get("components", [])
                actual = frontend["components"] if frontend else []
                if expected != actual:
                    raise ValueError(f"{package.name}: dashboard components differ from source metadata")
                metadata.update(builds={}, abi_version=manifest["abi_version"],
                                metadata_url=f"{base_url}/main/extensions/{ext_id}/metadata.json")
                if "sdk_version" in manifest:
                    metadata["sdk_version"] = manifest["sdk_version"]
                if frontend is not None:
                    metadata["frontend"] = frontend
                details[ext_id] = metadata

            metadata = details[ext_id]
            if metadata["version"] != manifest["version"]:
                raise ValueError(f"{package.name}: package version does not match source metadata")
            if metadata.get("frontend") != frontend:
                raise ValueError(f"{package.name}: frontend differs between platform builds")
            if build_key in metadata["builds"]:
                raise ValueError(f"{package.name}: duplicate build for {ext_id}/{build_key}")

            sha256 = hashlib.sha256()
            with package.open("rb") as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    sha256.update(chunk)
            metadata["builds"][build_key] = {
                "url": f"{base_url}/main/packages/{quote(package.name)}",
                "sha256": sha256.hexdigest(),
                "size": package.stat().st_size,
            }

        index = []
        for ext_id, metadata in sorted(details.items()):
            dest = extensions / ext_id
            dest.mkdir(parents=True)
            readme = ROOT / "extensions" / ext_id / "README.md"
            if readme.is_file():
                shutil.copyfile(readme, dest / "README.md")
                metadata["readme_url"] = f"{base_url}/main/extensions/{ext_id}/README.md"
            write_json(dest / "metadata.json", metadata)
            index.append({key: metadata[key] for key in (
                "id", "name", "description", "version", "author", "license", "categories",
                "homepage", "frontend", "builds", "metadata_url",
            ) if key in metadata})
        write_json(extensions / "index.json", {"version": version, "extensions": index})
        snapshot.rename(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", required=True, help="HTTP(S) URL serving the snapshot root")
    parser.add_argument("--output", type=Path, default=ROOT / "dist/heramind/market",
                        help="New snapshot directory (default: dist/heramind/market)")
    parser.add_argument("--version", help="Catalog version (default: repository VERSION)")
    parser.add_argument("packages", type=Path, nargs="+", help="Packages built with ./build.sh")
    args = parser.parse_args()

    try:
        base_url = args.base_url.strip().rstrip("/")
        url = urlsplit(base_url)
        if (url.scheme not in ("http", "https") or not url.hostname or url.username is not None
                or "?" in base_url or "#" in base_url or any(c.isspace() for c in base_url)):
            raise ValueError("--base-url must be an HTTP(S) URL without credentials, query, or fragment")
        version = args.version or (ROOT / "VERSION").read_text(encoding="utf-8").strip()
        stage_market(args.packages, args.output, base_url, version)
    except (AttributeError, BadZipFile, KeyError, OSError, RuntimeError, TypeError, ValueError) as error:
        parser.error(str(error))
    print(f"HeraMind marketplace staged at {args.output}")


if __name__ == "__main__":
    main()
