#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP_DIR"' EXIT

CURRENT_VERSION="$(bash "$ROOT_DIR/scripts/read-script-version.sh" "$ROOT_DIR/qbtupd.sh")"
IFS=. read -r version_major version_minor _ <<< "$CURRENT_VERSION"
NEWER_VERSION="$version_major.$((10#$version_minor + 1))"
MISMATCHED_VERSION="$version_major.$((10#$version_minor + 2))"

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

run_case() {
    local case_mode="$1" expected="$2" case_dir="$TEST_TMP_DIR/$1"
    mkdir -p "$case_dir/downloads"
    printf 'original updater\n' > "$case_dir/current.sh"
    export SELF_TEST_CASE_DIR="$case_dir"

    # Every network request and confirmation is controlled. A successful exec
    # runs only the harmless fixture below, in a separate process.
    (
        # shellcheck source=qbtupd.sh
        source "$ROOT_DIR/qbtupd.sh"
        export TMPDIR="$case_dir/downloads"
        ensure_dependencies() { return 0; }
        curl() {
            local output="" url=""
            while (($#)); do
                case "$1" in
                    -o) output="$2"; shift ;;
                    https://*) url="$1" ;;
                esac
                shift
            done
            printf '%s\n' "$url" >> "$case_dir/requests"
            [[ "$case_mode" != offline ]] || return 22
            if [[ -z "$output" ]]; then
                if [[ "$url" == "$SCRIPT_RELEASE_API" ]]; then
                    [[ "$case_mode" != fallback ]] || return 22
                    printf '{"tag_name":"v%s"}\n' "$NEWER_VERSION"
                else
                    [[ "$url" == "$SCRIPT_RAW_FALLBACK" ]] || return 22
                    printf 'readonly SCRIPT_VERSION="%s"\n' "$NEWER_VERSION"
                fi
                return 0
            fi
            [[ "$case_mode" != download_failure ]] || return 22
            case "$case_mode" in
                empty) : > "$output" ;;
                bad_header) printf '<html>not a script</html>\n' > "$output" ;;
                bad_syntax) printf '#!/usr/bin/env bash\nif\n' > "$output" ;;
                *)
                    local version="$NEWER_VERSION"
                    [[ "$case_mode" != stale ]] || version="$CURRENT_VERSION"
                    [[ "$case_mode" != mismatched ]] || version="$MISMATCHED_VERSION"
                    printf '#!/usr/bin/env bash\n' > "$output"
                    if [[ "$case_mode" != missing_version ]]; then
                        printf 'readonly SCRIPT_VERSION="%s"\n' "$version" >> "$output"
                    fi
                    # Expand arguments and the output path only when the fixture runs.
                    # shellcheck disable=SC2016
                    printf 'printf "%%s\\n" "$@" > "$SELF_TEST_CASE_DIR/executed"\n' >> "$output"
                    ;;
            esac
        }
        jq() {
            cat >/dev/null
            case "$case_mode" in
                current) printf 'v%s\n' "$SCRIPT_VERSION" ;;
                older) printf 'v0.0\n' ;;
                *) printf 'v%s\n' "$NEWER_VERSION" ;;
            esac
        }
        confirm_action() {
            printf 'prompt\n' >> "$case_dir/prompts"
            [[ "$case_mode" != declined ]]
        }
        resolve_script_self_path() {
            [[ "$case_mode" != temporary ]] || return 1
            printf '%s\n' "$case_dir/current.sh"
        }
        mktemp() {
            if [[ "$case_mode" == temp_failure && $# -eq 0 ]]; then return 1; fi
            if [[ "$case_mode" == stage_failure && $# -gt 0 ]]; then return 1; fi
            command mktemp "$@"
        }
        cp() {
            if [[ "$case_mode" == backup_failure && "$1" == -p ]]; then return 1; fi
            if [[ "$case_mode" == stage_copy_failure && "$1" == -- ]]; then return 1; fi
            command cp "$@"
        }
        chmod() {
            [[ "$case_mode" != stage_chmod_failure ]] || return 1
            command chmod "$@"
        }
        mv() {
            # Verify the rename is on the destination filesystem.
            [[ "$(dirname -- "$3")" == "$(dirname -- "$4")" ]] || exit 90
            [[ "$case_mode" != replacement_failure ]] || return 1
            command mv "$@"
        }
        check_and_offer_self_update 'argument with spaces' --flag
        printf 'continued\n' > "$case_dir/continued"
    ) > "$case_dir/log" 2>&1

    if [[ "$expected" == executed ]]; then
        [[ -f "$case_dir/executed" && ! -e "$case_dir/continued" ]] || fail "$case_mode: new script did not replace the process"
        [[ "$(cat "$case_dir/executed")" == $'argument with spaces\n--flag' ]] || fail "$case_mode: arguments changed"
        if [[ "$case_mode" != temporary ]]; then
            [[ "$(cat "$case_dir/current.sh.v${CURRENT_VERSION}.bak")" == 'original updater' ]] || fail "$case_mode: backup changed"
            [[ -x "$case_dir/current.sh" ]] || fail "$case_mode: installed script is not executable"
        fi
    else
        [[ -f "$case_dir/continued" && ! -e "$case_dir/executed" ]] || fail "$case_mode: did not continue the current updater"
        [[ "$(cat "$case_dir/current.sh")" == 'original updater' ]] || fail "$case_mode: original script changed"
        if [[ "$case_mode" == backup_failure ]]; then
            [[ ! -e "$case_dir/current.sh.v${CURRENT_VERSION}.bak" ]] || fail "$case_mode: unexpected backup"
            ! grep -q 'Updated script at' "$case_dir/log" || fail "$case_mode: falsely reported success"
        fi
    fi
    if [[ "$case_mode" != temporary ]]; then
        [[ -z "$(find "$case_dir/downloads" -type f -print)" ]] || fail "$case_mode: download leaked"
    fi
    [[ -z "$(find "$case_dir" -name '.qbtupd.*' -print)" ]] || fail "$case_mode: staged file leaked"
    case "$case_mode" in
        current|older|offline) [[ ! -e "$case_dir/prompts" ]] || fail "$case_mode: unexpected prompt" ;;
    esac
    printf 'PASS: self-update %s\n' "$case_mode"
}

for case_mode in offline current older declined temp_failure download_failure empty bad_header bad_syntax stale mismatched missing_version stage_failure stage_copy_failure stage_chmod_failure backup_failure replacement_failure; do
    run_case "$case_mode" continued
done
for case_mode in success fallback temporary; do
    run_case "$case_mode" executed
done
