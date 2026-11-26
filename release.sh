#!/usr/bin/env bash
set -e

root=$(dirname -- "${BASH_SOURCE[0]}")
exec python3 "$root/scripts/generate-heramind-market.py" "$@"
