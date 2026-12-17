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

# Find the main plugin file the same way the store does: a .php file at the
# ZIP root or one folder down (ignoring __MACOSX) whose header has a
# "Plugin Name:". If several match, the file named after its folder wins.
header_value() {
  grep -iE "^[[:space:]/*#@]*$1:" <<< "$2" | head -n 1 \
    | sed -E "s/^[^:]*:[[:space:]]*//; s/[[:space:]]+$//" || true
}

candidates=()

while IFS= read -r file; do
  header=$(unzip -p "$PACKAGE" "$file" | head -c 8192 | tr -d '\r' || true)

  if [[ -n "$(header_value 'Plugin Name' "$header")" ]]; then
    candidates+=("$file")
  fi
done < <(unzip -Z1 "$PACKAGE" | grep -iE '^([^/]+/)?[^/]+\.php$' | grep -viE '^__macosx/' || true)

main=""

if (( ${#candidates[@]} == 1 )); then
  main="${candidates[0]}"
else
  for file in "${candidates[@]}"; do
    if [[ "$file" == */* ]]; then
      folder="${file%%/*}"
      name="${file##*/}"
      base="${name%.*}"
      if [[ "${base,,}" == "${folder,,}" ]]; then
        [[ -z "$main" ]] || { main=""; break; }
        main="$file"
      fi
    fi
  done
fi

[[ ${#candidates[@]} -gt 0 ]] || fail "No PHP file with a Plugin Name: header was found at the root or one folder down in $PACKAGE"
[[ -n "$main" ]] || fail "Several plugin files found in $PACKAGE (${candidates[*]}); could not tell which is the main one"

version=$(header_value 'Version' "$(unzip -p "$PACKAGE" "$main" | head -c 8192 | tr -d '\r' || true)")

[[ -n "$version" ]] || fail "$main has no Version: header"

echo "Main plugin file: $main"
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
