#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP_DIR"' EXIT

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

run_case() {
    local scenario="$1" expected="$2" missing="${3-curl jq}"
    local case_dir="$TEST_TMP_DIR/$1"
    mkdir -p "$case_dir"
    (
        # shellcheck source=qbtupd.sh
        source "$ROOT_DIR/qbtupd.sh"
        installed=0
        # Simulate missing commands without changing PATH or calling real APT.
        # Called through command -v in the sourced dependency installer.
        # shellcheck disable=SC2317,SC2329
        command() {
            if [[ "$1" == -v ]]; then
                printf '%s\n' "$2" >> "$case_dir/command-checks"
                if [[ "$scenario" == apt_missing && "$2" == apt-get ]]; then return 1; fi
                if [[ " $missing " == *" $2 "* ]] &&
                   [[ "$installed" == 0 || "$scenario" == unavailable_after_install ]]; then
                    return 1
                fi
                return 0
            fi
            builtin command "$@"
        }
        confirm_action() {
            printf 'consent\n' >> "$case_dir/events"
            [[ "$scenario" != declined ]]
        }
        apt-get() {
            printf '%s\n' "$*" >> "$case_dir/apt"
            [[ -s "$case_dir/events" ]] || exit 90
            if [[ "$1" == update ]]; then
                [[ "$scenario" != update_failure ]] || return 1
            else
                [[ "${DEBIAN_FRONTEND:-}" == noninteractive ]] || exit 91
                [[ "$scenario" != install_failure ]] || return 1
                installed=1
            fi
        }
        curl() {
            printf 'lookup\n' >> "$case_dir/events"
            [[ -z "$missing" || "$installed" == 1 ]] || exit 92
            printf '{"tag_name":"v%s"}\n' "$SCRIPT_VERSION"
        }
        jq() {
            cat >/dev/null
            printf 'v%s\n' "$SCRIPT_VERSION"
        }
        if [[ "$scenario" == restore_without_network ]]; then
            ensure_dependencies restore
        else
            check_and_offer_self_update
        fi
        printf 'continued\n' > "$case_dir/continued"
    ) > "$case_dir/log" 2>&1

    [[ -f "$case_dir/continued" ]] || fail "$scenario did not continue"
    case "$expected" in
        installed)
            [[ "$(cat "$case_dir/events")" == $'consent\nlookup' ]] || fail "$scenario: wrong consent/lookup order"
            [[ "$(head -n1 "$case_dir/apt")" == update ]] || fail "$scenario: missing apt update"
            [[ "$(tail -n1 "$case_dir/apt")" == "install -y --no-install-recommends --no-upgrade $missing" ]] || fail "$scenario: wrong packages or options"
            ;;
        skipped)
            ! grep -qx lookup "$case_dir/events" 2>/dev/null || fail "$scenario: network lookup after failed bootstrap"
            grep -q 'Skipping updater self-update' "$case_dir/log" || fail "$scenario: no skip explanation"
            ;;
        ready)
            [[ "$(cat "$case_dir/events")" == lookup ]] || fail "$scenario: unexpected consent prompt"
            [[ ! -e "$case_dir/apt" ]] || fail "$scenario: unnecessary APT invocation"
            ;;
        restore)
            [[ ! -e "$case_dir/events" && ! -e "$case_dir/apt" ]] || fail "$scenario: restore needed network helpers"
            ! grep -Ex 'curl|jq' "$case_dir/command-checks" || fail "$scenario: restore checked network helpers"
            ;;
    esac
    case "$scenario" in
        declined|apt_missing) [[ ! -e "$case_dir/apt" ]] || fail "$scenario: APT ran without consent" ;;
        update_failure) [[ "$(cat "$case_dir/apt")" == update ]] || fail "$scenario: install ran after update failure" ;;
    esac
    printf 'PASS: self-update dependencies %s\n' "$scenario"
}

run_case ready ready ''
run_case missing_curl installed curl
run_case missing_jq installed jq
run_case missing_both installed
run_case missing_sed installed sed
run_case declined skipped
run_case apt_missing skipped
run_case update_failure skipped
run_case install_failure skipped
run_case unavailable_after_install skipped
run_case restore_without_network restore

# Unsupported hosts must be rejected before self-update can offer APT changes.
if (
    # shellcheck source=qbtupd.sh
    source "$ROOT_DIR/qbtupd.sh"
    print_logo() { :; }
    check_root() { :; }
    sleep() { :; }
    dietpi_marker_present() { return 1; }
    check_and_offer_self_update() { touch "$TEST_TMP_DIR/unsupported-self-update"; }
    main
) > "$TEST_TMP_DIR/unsupported.log" 2>&1; then
    fail 'unsupported host was accepted'
fi
[[ ! -e "$TEST_TMP_DIR/unsupported-self-update" ]] || fail 'self-update ran before DietPi detection'
printf 'PASS: unsupported host skips self-update bootstrap\n'
