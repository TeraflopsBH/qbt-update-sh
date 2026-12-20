#!/usr/bin/env bash
set -euo pipefail

script_path="${1:-qbtupd.sh}"
if [[ ! -f "$script_path" || ! -r "$script_path" || ! -s "$script_path" ]]; then
    printf 'Release script is missing, unreadable, or empty: %s\n' "$script_path" >&2
    exit 1
fi

# Inspect the declaration as data without executing the candidate.
mapfile -t declarations < <(sed -n 's/^readonly SCRIPT_VERSION=//p' "$script_path")
if [[ ${#declarations[@]} -ne 1 || ! "${declarations[0]}" =~ ^\"([0-9]+\.[0-9]+(\.[0-9]+)?)\"$ ]]; then
    printf 'Expected exactly one readonly SCRIPT_VERSION="MAJOR.MINOR[.PATCH]" declaration in %s.\n' "$script_path" >&2
    exit 1
fi
printf '%s\n' "${BASH_REMATCH[1]}"
