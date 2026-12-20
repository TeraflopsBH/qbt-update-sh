#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=qbtupd.sh
source "$ROOT_DIR/qbtupd.sh"
TEST_TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP_DIR"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert_contains() {
    [[ "$1" == *"$2"* ]] || fail "missing <$2> in <$1>"
}

# Mock the process boundaries so every scenario is offline, including main.
MOCK_VERSION="5.1.2"
MOCK_JSON_FAILURE=0
MOCK_CURL_FAILURE=0
MOCK_API_FAILURE=0
REMOTE_UPDATER="$SCRIPT_VERSION"
curl() {
    printf 'request\n' >> "$TEST_TMP_DIR/requests"
    [[ "$*" == *'--connect-timeout'* && "$*" == *'--max-time'* ]] || fail 'unbounded request'
    [[ "$MOCK_CURL_FAILURE" == 0 ]] || return 22
    if [[ "$*" == *"$SCRIPT_RELEASE_API"* ]]; then
        [[ "$MOCK_API_FAILURE" == 0 ]] || return 22
        printf '{"tag_name":"v%s"}\n' "$REMOTE_UPDATER"
    elif [[ "$*" == *"$SCRIPT_RAW_FALLBACK"* ]]; then
        printf 'readonly SCRIPT_VERSION="%s"\n' "$REMOTE_UPDATER"
    else
        [[ "$*" == *"$VERSION_JSON_URL"* ]] || fail 'unexpected binary metadata source'
        printf '{"qbittorrent":"%s"}\n' "$MOCK_VERSION"
    fi
}
jq() {
    cat >/dev/null
    [[ "$MOCK_JSON_FAILURE" == 0 ]] || return 1
    if [[ "$*" == *'.tag_name'* ]]; then
        printf 'v%s\n' "$REMOTE_UPDATER"
    else
        [[ "$*" == *'.qbittorrent'* ]] || fail 'wrong metadata field'
        printf '%s\n' "$MOCK_VERSION"
    fi
}
ensure_dependencies() { return 0; }
confirm_action() { return 1; }

refresh_available_qbt_version
[[ "$LATEST_QBT_VERSION" == 5.1.2 ]] || fail 'upstream version missing before update selection'
refresh_available_qbt_version
[[ "$(wc -l < "$TEST_TMP_DIR/requests")" -eq 1 ]] || fail 'menu lookup was not cached'
printf 'PASS: upstream binary version is available and cached before selection\n'

QBT_VERSION_CHECKED_AT=$((SECONDS - 301))
MOCK_VERSION=5.2.0-rc1
refresh_available_qbt_version
[[ "$LATEST_QBT_VERSION" == 5.2.0-rc1 ]] || fail 'expired cache was not refreshed'
printf 'PASS: expired cache refreshes and preserves prerelease versions\n'

for failure in network malformed invalid_version missing_version; do
    QBT_VERSION_CHECKED_AT=-1
    MOCK_CURL_FAILURE=0 MOCK_JSON_FAILURE=0 MOCK_VERSION=5.1.2
    case "$failure" in
        network) MOCK_CURL_FAILURE=1 ;;
        malformed) MOCK_JSON_FAILURE=1 ;;
        invalid_version) MOCK_VERSION=not-a-version ;;
        missing_version) MOCK_VERSION='' ;;
    esac
    refresh_available_qbt_version
    [[ "$LATEST_QBT_VERSION" == 'Unavailable (lookup failed)' ]] || fail "$failure retained a misleading version"
    printf 'PASS: %s binary lookup remains nonfatal and explicit\n' "$failure"
done
MOCK_CURL_FAILURE=0 MOCK_JSON_FAILURE=0 MOCK_VERSION=5.1.2

(
    # Simulate declined/missing helpers without altering the machine's PATH.
    # Invoked indirectly by the sourced lookup through command -v.
    # shellcheck disable=SC2317,SC2329
    command() {
        if [[ "$1" == -v && "$2" == curl ]]; then return 1; fi
        builtin command "$@"
    }
    refresh_available_qbt_version
    [[ "$LATEST_QBT_VERSION" == 'Unavailable (missing helpers)' && "$QBT_VERSION_CHECKED_AT" == -1 ]] || fail 'missing helpers'
)
printf 'PASS: missing helpers skip optional metadata lookup\n'

check_and_offer_self_update > "$TEST_TMP_DIR/self-update" 2>&1
[[ "$LATEST_SCRIPT_VERSION" == "v$SCRIPT_VERSION" && "$LATEST_SCRIPT_SOURCE" == 'GitHub release' ]] || fail 'equal updater version is hidden'
printf 'PASS: available updater is shown even when already current\n'
IFS=. read -r major minor _ <<< "$SCRIPT_VERSION"
REMOTE_UPDATER="$major.$((10#$minor + 1))"
check_and_offer_self_update > "$TEST_TMP_DIR/self-update" 2>&1
[[ "$LATEST_SCRIPT_VERSION" == "v$REMOTE_UPDATER" ]] || fail 'declining self-update hid the available version'
printf 'PASS: declining self-update retains its available version\n'
MOCK_API_FAILURE=1
check_and_offer_self_update > "$TEST_TMP_DIR/self-update" 2>&1
[[ "$LATEST_SCRIPT_SOURCE" == 'main fallback' && "$LATEST_SCRIPT_VERSION" == "v$REMOTE_UPDATER" ]] || fail 'fallback not identified'
printf 'PASS: updater fallback source is identified\n'
MOCK_CURL_FAILURE=1
check_and_offer_self_update > "$TEST_TMP_DIR/self-update" 2>&1
[[ "$LATEST_SCRIPT_VERSION" == 'Unavailable (lookup failed)' ]] || fail 'updater lookup failure is hidden'
printf 'PASS: unavailable updater version is explicit\n'

REMOTE_UPDATER="$SCRIPT_VERSION" MOCK_API_FAILURE=0
MOCK_CURL_FAILURE=0 QBT_VERSION_CHECKED_AT=-1
print_logo() { :; }
check_root() { :; }
dietpi_marker_present() { return 0; }
sleep() { :; }
get_main_menu_choice() {
    print_version_summary '4.6.7'
    printf 'exit\n'
}
main > "$TEST_TMP_DIR/menu" 2>&1
plain="$(sed -E $'s/\033\\[[0-9;]*[[:alpha:]]//g' "$TEST_TMP_DIR/menu")"
assert_contains "$plain" "Running updater       : v$SCRIPT_VERSION"
assert_contains "$plain" "Available updater     : v$SCRIPT_VERSION (GitHub release)"
assert_contains "$plain" 'Installed qBittorrent  : 4.6.7'
assert_contains "$plain" 'Available qBittorrent  : 5.1.2 (GitHub static builds)'
assert_contains "$plain" 'userdocs/qbittorrent-nox-static'
printf 'PASS: main exposes both current and available versions before reading the menu choice\n'

plain="$(print_version_summary 'Not installed' 2>&1)"
assert_contains "$plain" 'Not installed'
printf 'PASS: absent qBittorrent installation is displayed separately from availability\n'
