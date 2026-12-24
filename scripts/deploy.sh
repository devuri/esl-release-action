#!/usr/bin/env bash
#
# Upload a plugin ZIP to the store.
#
# Required environment:
#   ESL_STORE_URL      Store base URL, e.g. https://store.example.com
#   ESL_DEPLOY_SECRET  Store deploy secret
#   PRODUCT            Product slug in the store
#   PACKAGE            Path to the plugin ZIP
#   VERSION            Plugin version, e.g. 1.4.0 (the ZIP's Version: header)
#
# Can be run outside GitHub Actions for a manual deploy:
#   ESL_STORE_URL=... ESL_DEPLOY_SECRET=... PRODUCT=my-plugin \
#   PACKAGE=dist/my-plugin.zip VERSION=1.4.0 ./deploy.sh

set -euo pipefail

fail() {
  echo "::error::$*" >&2
  exit 1
}

for name in ESL_STORE_URL ESL_DEPLOY_SECRET PRODUCT PACKAGE VERSION; do
  [[ -n "${!name:-}" ]] || fail "$name is required"
done

# shellcheck disable=SC2153 # VERSION is checked by the loop above.
version="$VERSION"
[[ "$version" =~ ^[0-9] ]] || fail "VERSION must be the plugin version, e.g. 1.4.0 (got \"$version\")"
endpoint="${ESL_STORE_URL%/}/wp-json/esl-deploy/v1/release"

[[ -f "$PACKAGE" ]] || fail "Package not found: $PACKAGE"

echo "Deploying $PRODUCT $version from $PACKAGE"

response=$(mktemp)
trap 'rm -f "$response"' EXIT

status=$(curl --silent --show-error \
  --retry 3 --retry-delay 10 --retry-connrefused \
  --output "$response" --write-out '%{http_code}' \
  --header "X-ESL-Deploy-Secret: $ESL_DEPLOY_SECRET" \
  --form-string "product=$PRODUCT" \
  --form-string "version=$version" \
  --form "package=@$PACKAGE;type=application/zip" \
  "$endpoint") || fail "Could not reach $endpoint"

if [[ "$status" != "200" ]]; then
  code=$(jq -r '.code // empty' "$response" 2>/dev/null || true)
  message=$(jq -r '.message // empty' "$response" 2>/dev/null || true)
  fail "Store rejected the release (HTTP $status${code:+, $code}): ${message:-$(head -c 500 "$response")}"
fi

checksum=$(jq -r '.data.checksum // empty' "$response" 2>/dev/null || true)

[[ "$checksum" =~ ^[a-f0-9]{64}$ ]] \
  || fail "Unexpected response from $endpoint: $(head -c 500 "$response")"

echo "Deployed $PRODUCT $version (sha256 $checksum)"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "checksum=$checksum" >> "$GITHUB_OUTPUT"
fi

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    echo "### Deployed to store"
    echo ""
    echo "| Product | Version | SHA-256 |"
    echo "|---|---|---|"
    echo "| \`$PRODUCT\` | $version | \`$checksum\` |"
  } >> "$GITHUB_STEP_SUMMARY"
fi
