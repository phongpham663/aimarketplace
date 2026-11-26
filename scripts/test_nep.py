#!/usr/bin/env python3
"""Check a .nep built by the HeraMind marketplace."""

import argparse
from pathlib import Path
from zipfile import BadZipFile

from heramind_nep import inspect_package


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    args = parser.parse_args()
    try:
        manifest, platform, _ = inspect_package(args.package)
    except (AttributeError, BadZipFile, KeyError, OSError, RuntimeError, TypeError, ValueError) as error:
        parser.error(str(error))
    print(f"Valid HeraMind ABI {manifest['abi_version']} package: {manifest['id']} {manifest['version']} ({platform})")


if __name__ == "__main__":
    main()
