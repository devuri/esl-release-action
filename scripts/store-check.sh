#!/usr/bin/env bash
#
# Decide whether this version needs deploying by asking the store which
# version it already has, through its public update check:
#   GET {store}/wp-json/esl/v1/updates/{product}
#
# - The store has no release yet (404 update_not_found): deploy.
# - The store has an older version: deploy.
# - The store already has this version: skip. The store would accept it again
#   and replace the package behind a version customers already have, so a
#   new build needs a new Version.
# - The store has a newer version: fail now (the store would refuse it).
#
# Versions are compared with PHP's version_compare(), the rule the store uses.
#
# Environment: ESL_STORE_URL, PRODUCT, VERSION, GITHUB_OUTPUT
# Outputs:     deploy ("true" or "false"), store-version (empty when none)

set -euo pipefail

fail() {
  echo "::error::$*" >&2
  exit 1
}

for name in ESL_STORE_URL PRODUCT VERSION; do
  [[ -n "${!name:-}" ]] || fail "$name is required"
done

endpoint="${ESL_STORE_URL%/}/wp-json/esl/v1/updates/$PRODUCT"

response=$(mktemp)
trap 'rm -f "$response"' EXIT

status=$(curl --silent --show-error \
  --retry 3 --retry-delay 10 --retry-connrefused \
  --header 'Accept: application/json' \
  --header 'Cache-Control: no-cache' \
  --output "$response" --write-out '%{http_code}' \
  "$endpoint") || fail "Could not reach $endpoint"

code=$(jq -r '.code // empty' "$response" 2>/dev/null || true)
current=""

if [[ "$status" == "200" ]]; then
  current=$(jq -r '.version // empty' "$response" 2>/dev/null || true)
  [[ -n "$current" ]] || fail "Unexpected response from $endpoint: $(head -c 500 "$response")"
elif [[ "$status" != "404" || "$code" != "update_not_found" ]]; then
  fail "The store's update check did not answer (HTTP $status${code:+, $code}): $(head -c 500 "$response")"
fi

if [[ -z "$current" ]]; then
  deploy=true
  echo "The store has no release of $PRODUCT yet: deploying $VERSION"
else
  # shellcheck disable=SC2016 # $argv is PHP's, not bash's.
  order=$(php -r 'echo version_compare($argv[1], $argv[2]);' "$VERSION" "$current")

  case "$order" in
    1)
      deploy=true
      echo "The store has $PRODUCT $current: deploying $VERSION"
      ;;
    0)
      deploy=false
      echo "::notice::The store already has $PRODUCT $VERSION, so nothing was deployed. Bump the plugin Version to deploy a new build."
      ;;
    *)
      fail "The store has $PRODUCT $current, which is newer than $VERSION. Deploy from the branch with the latest Version."
      ;;
  esac
fi

{
  echo "deploy=$deploy"
  echo "store-version=$current"
} >> "${GITHUB_OUTPUT:-/dev/null}"

if [[ "$deploy" == "false" && -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    echo "### Not deployed"
    echo ""
    echo "The store already has \`$PRODUCT\` $VERSION. Bump the plugin Version to deploy a new build."
  } >> "$GITHUB_STEP_SUMMARY"
fi
