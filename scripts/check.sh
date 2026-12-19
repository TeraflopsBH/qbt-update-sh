#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd -- "$ROOT_DIR"

if ! command -v shellcheck >/dev/null 2>&1; then
    printf 'ShellCheck is required. On DietPi/Debian/Ubuntu: sudo apt-get install shellcheck\n' >&2
    exit 1
fi

shopt -s globstar nullglob
shell_files=(**/*.sh)
for script in "${shell_files[@]}"; do
    bash -n "$script"
done
shellcheck -x "${shell_files[@]}"

for test in tests/test_*.sh; do
    bash "$test"
done
