#!/usr/bin/env bash
#
# Read the plugin version from the ZIP's main plugin file header.
#
# Environment: PACKAGE, GITHUB_OUTPUT
# Outputs:     version, tag ("v" + version)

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
# A version starts with a digit: "v1.2.3" in the header would become the tag
# "vv1.2.3" and would not match what the store reads from the ZIP.
[[ "$version" =~ ^[0-9][0-9A-Za-z.+-]*$ ]] \
  || fail "Invalid plugin Version: \"$version\" (use a number such as 1.4.0, without a leading v)"

echo "Version: $version"

{
  echo "version=$version"
  echo "tag=v$version"
} >> "$GITHUB_OUTPUT"
