#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TEST_TMP_DIR"' EXIT
mkdir -p "$TEST_TMP_DIR/bin"
RELEASE_TEST_TAG="v$(bash "$ROOT_DIR/scripts/read-script-version.sh" "$ROOT_DIR/qbtupd.sh")"
export RELEASE_TEST_TAG

# Mock Git and gh at the process boundary: no remote operations are performed.
cat > "$TEST_TMP_DIR/bin/git" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
case "$1" in
    ls-remote)
        [[ "$RELEASE_TEST_MODE" != lookup_failure ]] || exit 1
        if [[ "$RELEASE_TEST_MODE" != fresh ]]; then printf 'abc\trefs/tags/%s\n' "$RELEASE_TEST_TAG"; fi
        ;;
    fetch) [[ "$RELEASE_TEST_MODE" != fetch_failure ]] ;;
    rev-parse)
        if [[ "$2" == 'FETCH_HEAD^{commit}' && "$RELEASE_TEST_MODE" == different_commit ]]; then
            printf 'different\n'
        else
            printf 'checked-commit\n'
        fi
        ;;
    *) exit 90 ;;
esac
MOCK
cat > "$TEST_TMP_DIR/bin/gh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$RELEASE_TEST_LOG"
case "$1 $2" in
    'release view') [[ "$RELEASE_TEST_MODE" == retry ]] ;;
    'release create') exit 0 ;;
    *) exit 91 ;;
esac
MOCK
chmod +x "$TEST_TMP_DIR/bin/git" "$TEST_TMP_DIR/bin/gh"

for scenario in fresh retry missing_release different_commit lookup_failure fetch_failure; do
    export RELEASE_TEST_MODE="$scenario" RELEASE_TEST_LOG="$TEST_TMP_DIR/$scenario.commands"
    result=0
    (cd "$ROOT_DIR"; PATH="$TEST_TMP_DIR/bin:$PATH" bash scripts/publish-script-release.sh "$RELEASE_TEST_TAG") > "$TEST_TMP_DIR/$scenario.log" 2>&1 || result=$?
    case "$scenario" in
        fresh|missing_release)
            [[ "$result" == 0 ]] || { cat "$TEST_TMP_DIR/$scenario.log"; exit 1; }
            grep -Fxq "release create $RELEASE_TEST_TAG --target checked-commit --title DietPi qBittorrent Updater $RELEASE_TEST_TAG --generate-notes --latest" "$RELEASE_TEST_LOG"
            ;;
        retry)
            [[ "$result" == 0 && "$(cat "$RELEASE_TEST_LOG")" == "release view $RELEASE_TEST_TAG" ]] || exit 1
            ;;
        *)
            [[ "$result" != 0 && ! -e "$RELEASE_TEST_LOG" ]] || exit 1
            ;;
    esac
    printf 'PASS: release publication %s\n' "$scenario"
done
