#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP_DIR"' EXIT
candidate="$TEST_TMP_DIR/qbtupd.sh"

make_candidate() {
    printf '#!/usr/bin/env bash\n# Optimized & Refactored Version v%s\nreadonly SCRIPT_VERSION="%s"\n' "$1" "$2" > "$candidate"
}

check_case() {
    local description="$1" tag="$2" expected="$3" actual=fail
    if bash "$ROOT_DIR/scripts/check-release-version.sh" "$tag" "$candidate" > "$TEST_TMP_DIR/log" 2>&1; then
        actual=pass
    fi
    if [[ "$actual" != "$expected" ]]; then
        printf 'FAIL: %s (expected %s, got %s)\n' "$description" "$expected" "$actual" >&2
        cat "$TEST_TMP_DIR/log" >&2
        exit 1
    fi
    printf 'PASS: %s\n' "$description"
}

make_candidate 2.4 2.4
check_case 'matching two-component release' v2.4 pass
make_candidate 2.4.1 2.4.1
check_case 'matching patch release' v2.4.1 pass
make_candidate 2.4 2.4
check_case 'tag disagrees with both versions' v2.5 fail
check_case 'missing tag' '' fail
check_case 'tag without v prefix' 2.4 fail
check_case 'prerelease tag' v2.4-rc1 fail
check_case 'incomplete tag' v2 fail
check_case 'tag with extra component' v2.4.0.1 fail
make_candidate 2.3 2.4
check_case 'header disagrees with tag' v2.4 fail
make_candidate 2.4 2.3
check_case 'constant disagrees with tag' v2.4 fail
make_candidate 2.4 2.4
sed -i '/^# Optimized/d' "$candidate"
check_case 'missing header' v2.4 fail
make_candidate 2.4 2.4
sed -i '/^readonly SCRIPT_VERSION=/d' "$candidate"
check_case 'missing constant' v2.4 fail
make_candidate 2.4 2.4
printf '# Optimized & Refactored Version v2.4\n' >> "$candidate"
check_case 'duplicate header' v2.4 fail
make_candidate 2.4 2.4
printf 'readonly SCRIPT_VERSION="2.4"\n' >> "$candidate"
check_case 'duplicate constant' v2.4 fail
make_candidate 2.4 2.4
printf 'readonly SCRIPT_VERSION="2.5"\n' >> "$candidate"
check_case 'conflicting constants' v2.4 fail
make_candidate 2.4 2.4
# The validator must inspect the file without executing any of it.
printf 'touch "%s"\n' "$TEST_TMP_DIR/executed" >> "$candidate"
check_case 'candidate is read without execution' v2.4 pass
[[ ! -e "$TEST_TMP_DIR/executed" ]] || { printf 'FAIL: candidate executed\n' >&2; exit 1; }
: > "$candidate"
check_case 'empty script' v2.4 fail
rm -- "$candidate"
check_case 'missing script' v2.4 fail
