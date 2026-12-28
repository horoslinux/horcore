#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

python -m pytest tests

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$ROOT"/tests/*.sh
else
  echo "shellcheck not found; skipping shellcheck" >&2
fi
