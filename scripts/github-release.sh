#!/usr/bin/env bash
#
# Create the GitHub release for this version, with the ZIP attached. Runs
# only when the action's github-release input is "true".
#
# - A release for the tag already exists (from an earlier run or another
#   release tool, such as release-please): it is left unchanged.
# - The tag exists without a release: the release uses it, but only when the
#   tag points at the commit being released.
# - Versions with a pre-release part (1.3.0-beta.1) become pre-releases.
#
# Environment: GH_TOKEN, GITHUB_REPOSITORY, TAG, TARGET, PACKAGE, GITHUB_OUTPUT
# Outputs:     created ("true" when this run created the release)

set -euo pipefail

fail() {
  echo "::error::$*" >&2
  exit 1
}

for name in GITHUB_REPOSITORY TAG TARGET PACKAGE; do
  [[ -n "${!name:-}" ]] || fail "$name is required"
done

[[ -f "$PACKAGE" ]] || fail "Package not found: $PACKAGE"

created=false

if output=$(gh release view "$TAG" --repo "$GITHUB_REPOSITORY" --json tagName 2>&1); then
  echo "::notice::GitHub release $TAG already exists, so it was left unchanged."
elif ! grep -qi "not found" <<< "$output"; then
  fail "Could not check GitHub releases: $output"
else
  args=(--repo "$GITHUB_REPOSITORY" --title "$TAG" --generate-notes)

  # The commit an existing tag points at. An annotated tag points at a tag
  # object, which points at the commit.
  if ref=$(gh api "repos/$GITHUB_REPOSITORY/git/ref/tags/$TAG" 2>&1); then
    type=$(jq -r '.object.type' <<< "$ref")
    commit=$(jq -r '.object.sha' <<< "$ref")

    if [[ "$type" == "tag" ]]; then
      commit=$(gh api "repos/$GITHUB_REPOSITORY/git/tags/$commit" --jq '.object.sha') \
        || fail "Could not read tag $TAG"
    fi

    [[ "$commit" == "$TARGET" ]] \
      || fail "Tag $TAG already exists on commit $commit, not on the commit being released ($TARGET). Move or delete the tag, or bump the plugin Version."

    args+=(--verify-tag)
  elif grep -q "HTTP 404" <<< "$ref"; then
    args+=(--target "$TARGET")
  else
    fail "Could not check tag $TAG: $ref"
  fi

  if [[ "$TAG" == *-* ]]; then
    args+=(--prerelease)
  fi

  gh release create "$TAG" "$PACKAGE" "${args[@]}"
  created=true
  echo "Published GitHub release $TAG"
fi

echo "created=$created" >> "${GITHUB_OUTPUT:-/dev/null}"
