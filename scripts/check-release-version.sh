#!/usr/bin/env bash
set -euo pipefail

release_tag="${1:-}"
script_path="${2:-qbtupd.sh}"

if [[ ! "$release_tag" =~ ^v[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
    printf 'Invalid release tag <%s>: expected vMAJOR.MINOR or vMAJOR.MINOR.PATCH.\n' "$release_tag" >&2
    exit 1
fi
if [[ ! -f "$script_path" || ! -r "$script_path" || ! -s "$script_path" ]]; then
    printf 'Release script is missing, unreadable, or empty: %s\n' "$script_path" >&2
    exit 1
fi

# Read version declarations as data; never source the release candidate.
mapfile -t header_versions < <(sed -n 's/^# Optimized & Refactored Version //p' "$script_path")
mapfile -t declared_versions < <(sed -n 's/^readonly SCRIPT_VERSION=//p' "$script_path")

if [[ ${#header_versions[@]} -ne 1 || "${header_versions[0]}" != "$release_tag" ]]; then
    printf 'Version header must appear exactly once and match release tag %s in %s.\n' "$release_tag" "$script_path" >&2
    exit 1
fi
if [[ ${#declared_versions[@]} -ne 1 || "${declared_versions[0]}" != "\"${release_tag#v}\"" ]]; then
    printf 'SCRIPT_VERSION must appear exactly once as readonly SCRIPT_VERSION="%s" in %s.\n' "${release_tag#v}" "$script_path" >&2
    exit 1
fi

printf 'Release versions match: %s (%s).\n' "$release_tag" "$script_path"
