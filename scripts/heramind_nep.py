"""Inspect native ABI 3 packages produced by the HeraMind marketplace builder."""

import json
from pathlib import PurePosixPath
import re
from zipfile import ZipFile


PLATFORMS = {
    "darwin_aarch64": ("darwin-aarch64", "dylib"),
    "darwin_x86_64": ("darwin-x86_64", "dylib"),
    "linux_amd64": ("linux-x86_64", "so"),
    "linux_arm64": ("linux-aarch64", "so"),
    "windows_amd64": ("windows-x86_64", "dll"),
    "windows_arm64": ("windows-aarch64", "dll"),
}


def inspect_package(package):
    with ZipFile(package) as archive:
        manifest = json.loads(archive.read("manifest.json"))
        if (manifest.get("format") != "heramind-extension-package" or manifest.get("format_version") != "2.0"
                or manifest.get("abi_version") != 3 or manifest.get("type") != "native"):
            raise ValueError(f"{package.name}: expected a native HeraMind ABI 3 package")
        ext_id, version = manifest["id"], manifest["version"]
        if not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,127}", ext_id):
            raise ValueError(f"{package.name}: invalid extension ID")

        binaries = manifest["binaries"]
        if len(binaries) != 1 or next(iter(binaries)) not in PLATFORMS:
            raise ValueError(f"{package.name}: expected a single HeraMind platform in binaries")
        platform, binary = next(iter(binaries.items()))
        build_key, binary_suffix = PLATFORMS[platform]
        if (binary != f"binaries/{platform}/extension.{binary_suffix}"
                or archive.getinfo(binary).file_size == 0):
            raise ValueError(f"{package.name}: invalid or empty platform binary")

        stem = f"{ext_id}-{version}-{platform}"
        if package.name == f"{stem}-jetson.nep" and platform == "linux_arm64":
            build_key += "-jetson"
        elif package.name == f"{stem}-cuda.nep" and platform.startswith("linux_"):
            build_key += "-cuda"
        elif package.name != f"{stem}.nep":
            raise ValueError(f"{package.name}: filename does not match the package manifest")

        components = manifest.get("frontend", {}).get("components", [])
        entrypoints = set()
        for component in components:
            bundle = component["bundle_path"]
            if (not bundle.startswith("frontend/") or ".." in PurePosixPath(bundle).parts
                    or archive.getinfo(bundle).file_size == 0):
                raise ValueError(f"{package.name}: invalid or empty frontend bundle {bundle}")
            entrypoints.add(bundle.removeprefix("frontend/"))
        frontend = None
        if components:
            frontend = {"components": [component["export_name"] for component in components]}
            if len(entrypoints) == 1:
                frontend["entrypoint"] = entrypoints.pop()

        if bad := archive.testzip():
            raise ValueError(f"{package.name}: invalid ZIP checksum for {bad}")

    return manifest, build_key, frontend
