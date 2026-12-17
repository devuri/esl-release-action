#!/usr/bin/env bash
#
# Read the plugin version from the ZIP's main plugin file header and check
# whether that version has already been released on GitHub.
#
# Environment: PACKAGE, GH_TOKEN, GITHUB_REPOSITORY, GITHUB_OUTPUT
# Outputs:     version, tag, released ("true" when the tag already has a release)

set -euo pipefail

fail() {
  echo "::error::$*" >&2
  exit 1
}

[[ -n "${PACKAGE:-}" ]] || fail "PACKAGE is required"
[[ -f "$PACKAGE" ]] || fail "Package not found: $PACKAGE"

version=""

# The main plugin file is a .php file directly inside the ZIP's top-level folder
# whose header declares "Plugin Name:".
while IFS= read -r file; do
  header=$(unzip -p "$PACKAGE" "$file" | head -c 8192 | tr -d '\r' || true)

  if grep -qiE '^[[:space:]/*#@]*Plugin Name:' <<< "$header"; then
    version=$(grep -iE '^[[:space:]/*#@]*Version:' <<< "$header" | head -n 1 \
      | sed -E 's/^.*[Vv][Ee][Rr][Ss][Ii][Oo][Nn]:[[:space:]]*//; s/[[:space:]]+$//' || true)
    break
  fi
done < <(unzip -Z1 "$PACKAGE" | grep -E '^[^/]+/[^/]+\.php$' || true)

[[ -n "$version" ]] || fail "No plugin header with a Version: was found in $PACKAGE"
[[ "$version" =~ ^[0-9A-Za-z][0-9A-Za-z.+-]*$ ]] || fail "Invalid plugin Version: \"$version\""

tag="v$version"

if output=$(gh release view "$tag" --repo "$GITHUB_REPOSITORY" 2>&1); then
  released=true
  echo "::notice::$tag is already released. Bump the plugin Version to publish a new release."
elif grep -qi "not found" <<< "$output"; then
  released=false
  echo "Releasing $tag"
else
  fail "Could not check GitHub releases: $output"
fi

{
  echo "version=$version"
  echo "tag=$tag"
  echo "released=$released"
} >> "$GITHUB_OUTPUT"
