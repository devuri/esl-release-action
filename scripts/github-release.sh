#!/usr/bin/env bash
#
# Create the GitHub release (and its tag) for this version, with the ZIP
# attached. If a re-run finds the release already there, the ZIP is replaced.
#
# Environment: GH_TOKEN, GITHUB_REPOSITORY, TAG, TARGET, PACKAGE

set -euo pipefail

fail() {
  echo "::error::$*" >&2
  exit 1
}

for name in GITHUB_REPOSITORY TAG TARGET PACKAGE; do
  [[ -n "${!name:-}" ]] || fail "$name is required"
done

[[ -f "$PACKAGE" ]] || fail "Package not found: $PACKAGE"

if output=$(gh release view "$TAG" --repo "$GITHUB_REPOSITORY" 2>&1); then
  gh release upload "$TAG" "$PACKAGE" --repo "$GITHUB_REPOSITORY" --clobber
elif ! grep -qi "not found" <<< "$output"; then
  fail "Could not check GitHub releases: $output"
else
  gh release create "$TAG" "$PACKAGE" \
    --repo "$GITHUB_REPOSITORY" \
    --target "$TARGET" \
    --title "$TAG" \
    --generate-notes
fi

echo "Published GitHub release $TAG"
