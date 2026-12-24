#!/usr/bin/env bash
#
# Scenario tests for the action's scripts. Fake curl and gh (tests/bin) stand
# in for the store and GitHub, so nothing leaves the machine. Needs bash, jq,
# php, zip and unzip.
#
#   bash tests/run.sh
#
T=$(cd "$(dirname "$0")" && pwd)
S=${S:-$T/../scripts}
export PATH="$T/bin:$PATH" GITHUB_REPOSITORY=acme/chirp

# Two plugin ZIPs: one with Version: 1.4.0, one with Version: v1.4.0.
FIX=$(mktemp -d)
trap 'rm -rf "$FIX"' EXIT
mkdir -p "$FIX/pkg/acme-chirp"
printf '<?php\n/**\n * Plugin Name: Acme Chirp\n * Version: 1.4.0\n */\n' > "$FIX/pkg/acme-chirp/acme-chirp.php"
(cd "$FIX/pkg" && zip -qr "$FIX/acme-140.zip" acme-chirp)
sed -i 's/1.4.0/v1.4.0/' "$FIX/pkg/acme-chirp/acme-chirp.php"
(cd "$FIX/pkg" && zip -qr "$FIX/acme-v140.zip" acme-chirp)
pass=0; failn=0
# run NAME EXPECT_EXIT SCRIPT [VAR=val ...] ; then assertions on $OUT, $GO (outputs), $LOGTXT
run() {
  local name=$1 want=$2 script=$3; shift 3
  export LOG; LOG=$(mktemp); local go; go=$(mktemp)
  OUT=$(env GITHUB_OUTPUT="$go" "$@" bash "$S/$script" 2>&1); local rc=$?
  GO=$(cat "$go"); LOGTXT=$(cat "$LOG"); rm -f "$go" "$LOG"
  if { [[ "$want" == 0 ]] && [[ $rc == 0 ]]; } || { [[ "$want" != 0 ]] && [[ $rc != 0 ]]; }; then CUR_OK=1; else CUR_OK=0; fi
  CUR="$name (exit $rc)"
}
check() { # check DESCRIPTION CONDITION...
  if (( CUR_OK )) && "$@"; then pass=$((pass+1)); else failn=$((failn+1)); echo "FAIL: $CUR :: ${*}"; echo "$OUT" | sed 's/^/    /'; echo "    outputs: $GO"; echo "    calls: $LOGTXT"; fi
}
has() { grep -qF -- "$2" <<< "$1"; }
hasnt() { ! grep -qF -- "$2" <<< "$1"; }

STORE=(ESL_STORE_URL=https://shop.example.com/ PRODUCT=acme-chirp)

# ── version.sh ──
run "version: plain" 0 version.sh PACKAGE="$FIX/acme-140.zip"
check has "$GO" "version=1.4.0"; check has "$GO" "tag=v1.4.0"; check hasnt "$LOGTXT" "gh "
run "version: leading v refused" 1 version.sh PACKAGE="$FIX/acme-v140.zip"
check has "$OUT" "without a leading v"

# ── store-check.sh ──
run "store: first release" 0 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_STATUS=404 FAKE_BODY='{"ok":false,"code":"update_not_found"}'
check has "$GO" "deploy=true"; check has "$LOGTXT" "https://shop.example.com/wp-json/esl/v1/updates/acme-chirp"
run "store: older" 0 store-check.sh "${STORE[@]}" VERSION=1.10.0 FAKE_BODY='{"version":"1.9.2"}'
check has "$GO" "deploy=true"; check has "$GO" "store-version=1.9.2"
run "store: same version skipped" 0 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_BODY='{"version":"1.4.0"}'
check has "$GO" "deploy=false"; check has "$OUT" "::notice::The store already has acme-chirp 1.4.0"
run "store: beta to final" 0 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_BODY='{"version":"1.4.0-beta.1"}'
check has "$GO" "deploy=true"
run "store: newer refused" 1 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_BODY='{"version":"1.10.0"}'
check has "$OUT" "newer than 1.4.0"
run "store: no ESL route" 1 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_STATUS=404 FAKE_BODY='{"code":"rest_no_route"}'
check has "$OUT" "rest_no_route"
run "store: server error" 1 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_STATUS=503 FAKE_BODY='<html>down</html>'
check has "$OUT" "HTTP 503"
run "store: 200 without version" 1 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_BODY='<html>login</html>'
check has "$OUT" "Unexpected response"
run "store: unreachable" 1 store-check.sh "${STORE[@]}" VERSION=1.4.0 FAKE_CURL_FAIL=1
check has "$OUT" "Could not reach"

# ── deploy.sh ──
DEP=("${STORE[@]}" ESL_DEPLOY_SECRET=s3cret PACKAGE="$FIX/acme-140.zip")
run "deploy: version sent as is" 0 deploy.sh "${DEP[@]}" VERSION=1.4.0 FAKE_BODY="{\"data\":{\"checksum\":\"$(printf 'a%.0s' {1..64})\"}}"
check has "$LOGTXT" "version=1.4.0"; check has "$GO" "checksum="
run "deploy: leading v refused" 1 deploy.sh "${DEP[@]}" VERSION=v1.4.0
check has "$OUT" "VERSION must be the plugin version"; check hasnt "$LOGTXT" "esl-deploy"

# ── github-release.sh ──
SHA=1111111111111111111111111111111111111111; OTHER=2222222222222222222222222222222222222222
REL=(TAG=v1.4.0 "TARGET=$SHA" PACKAGE="$FIX/acme-140.zip")
run "release: existing left alone" 0 github-release.sh "${REL[@]}" GH_VIEW=exists
check has "$GO" "created=false"; check hasnt "$LOGTXT" "release create"; check hasnt "$LOGTXT" "release upload"; check has "$OUT" "left unchanged"
run "release: new tag" 0 github-release.sh "${REL[@]}" GH_VIEW=missing GH_TAG=missing
check has "$GO" "created=true"; check has "$LOGTXT" "--target $SHA"; check hasnt "$LOGTXT" "--prerelease"; check hasnt "$LOGTXT" "--verify-tag"
run "release: lightweight tag on this commit" 0 github-release.sh "${REL[@]}" GH_VIEW=missing GH_TAG=light:$SHA
check has "$LOGTXT" "--verify-tag"; check hasnt "$LOGTXT" "--target"
run "release: annotated tag on this commit" 0 github-release.sh "${REL[@]}" GH_VIEW=missing GH_TAG=annotated:ffff:$SHA
check has "$LOGTXT" "--verify-tag"; check has "$LOGTXT" "git/tags/ffff"
run "release: tag on another commit" 1 github-release.sh "${REL[@]}" GH_VIEW=missing GH_TAG=light:$OTHER
check has "$OUT" "already exists on commit $OTHER"; check hasnt "$LOGTXT" "release create"
run "release: annotated tag on another commit" 1 github-release.sh "${REL[@]}" GH_VIEW=missing GH_TAG=annotated:ffff:$OTHER
check hasnt "$LOGTXT" "release create"
run "release: prerelease" 0 github-release.sh TAG=v1.5.0-beta.1 "TARGET=$SHA" PACKAGE="$FIX/acme-140.zip" GH_VIEW=missing GH_TAG=missing
check has "$LOGTXT" "--prerelease"
run "release: GitHub error" 1 github-release.sh "${REL[@]}" GH_VIEW=error
check has "$OUT" "Could not check GitHub releases"; check hasnt "$LOGTXT" "release create"
run "release: tag lookup error" 1 github-release.sh "${REL[@]}" GH_VIEW=missing GH_TAG=error
check has "$OUT" "Could not check tag"

echo "passed $pass, failed $failn"
(( failn == 0 ))
