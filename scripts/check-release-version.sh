#!/usr/bin/env bash
set -euo pipefail

release_tag="${1:-}"
script_path="${2:-qbtupd.sh}"

if [[ ! "$release_tag" =~ ^v[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
    printf 'Invalid release tag <%s>: expected vMAJOR.MINOR or vMAJOR.MINOR.PATCH.\n' "$release_tag" >&2
    exit 1
fi
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
version="$(bash "$SCRIPT_DIR/read-script-version.sh" "$script_path")"
if [[ "v$version" != "$release_tag" ]]; then
    printf 'Release tag %s does not match SCRIPT_VERSION="%s" in %s.\n' "$release_tag" "$version" "$script_path" >&2
    exit 1
fi

printf 'Release versions match: %s (%s).\n' "$release_tag" "$script_path"
