#!/usr/bin/env bash
set -euo pipefail

TAG="${1:?Usage: publish-script-release.sh vMAJOR.MINOR[.PATCH]}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
bash "$SCRIPT_DIR/check-release-version.sh" "$TAG" qbtupd.sh

existing_tag="$(git ls-remote --tags origin "refs/tags/$TAG")"
if [[ -n "$existing_tag" ]]; then
    git fetch --no-tags origin "refs/tags/$TAG"
    if [[ "$(git rev-parse 'FETCH_HEAD^{commit}')" != "$(git rev-parse HEAD)" ]]; then
        echo "Tag $TAG points to another commit. Bump SCRIPT_VERSION before publishing." >&2
        exit 1
    fi
    # Allow a retry after this job created the release but upload failed.
    if gh release view "$TAG" >/dev/null 2>&1; then
        exit 0
    fi
fi
gh release create "$TAG" --target "$(git rev-parse HEAD)" \
    --title "DietPi qBittorrent Updater $TAG" --generate-notes --latest
