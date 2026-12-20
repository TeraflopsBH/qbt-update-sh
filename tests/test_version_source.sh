#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP_DIR"' EXIT

# Changing only the constant must update the banner, release validation, and
# version-dependent self-update tests, including patch-version releases.
mkdir -p "$TEST_TMP_DIR/scripts" "$TEST_TMP_DIR/tests"
cp "$ROOT_DIR/scripts/read-script-version.sh" "$ROOT_DIR/scripts/check-release-version.sh" "$TEST_TMP_DIR/scripts/"
cp "$ROOT_DIR/tests/test_self_update.sh" "$TEST_TMP_DIR/tests/"
sed 's/^readonly SCRIPT_VERSION=.*/readonly SCRIPT_VERSION="12.34.5"/' "$ROOT_DIR/qbtupd.sh" > "$TEST_TMP_DIR/qbtupd.sh"
bash "$TEST_TMP_DIR/scripts/check-release-version.sh" v12.34.5 "$TEST_TMP_DIR/qbtupd.sh"
bash "$TEST_TMP_DIR/tests/test_self_update.sh" > "$TEST_TMP_DIR/tests.log"
(
    # shellcheck source=qbtupd.sh
    source "$TEST_TMP_DIR/qbtupd.sh"
    clear() { :; }
    print_logo
) > "$TEST_TMP_DIR/banner" 2>&1
grep -q 'qBittorrent Updater v12.34.5' "$TEST_TMP_DIR/banner"
printf 'PASS: changing only SCRIPT_VERSION updates the banner, validator, and self-update tests\n'
