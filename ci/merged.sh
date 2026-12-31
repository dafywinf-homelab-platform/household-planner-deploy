#!/usr/bin/env bash
# Waits for GitHub to merge the pull request for version $1. Fails as soon as `validate` does. Needs DEPLOY_TOKEN.
set -euo pipefail
cd "$(dirname "$0")/.."
. ci/common.sh
version=$1 wait=${WAIT_SECONDS:-600} said=''

while [ "$SECONDS" -lt "$wait" ]; do
  pull=$(pull_for "$version")
  if [ -z "$pull" ]; then
    state="no pull request for $version yet"
  else
    number=$(jq -r .number <<<"$pull")
    if [ "$(jq -r .merged_at <<<"$pull")" != null ]; then
      echo "Merged #$number after ${SECONDS}s"; exit 0
    fi
    if [ "$(jq -r .state <<<"$pull")" = closed ]; then
      echo "#$number was closed without merging" >&2; exit 1
    fi
    checks=$(validate_state "$(jq -r .head.sha <<<"$pull")")
    if [ "$checks" = failed ]; then
      echo "$version didn't pass validate, so it was not merged: https://github.com/$REPO/pull/$number" >&2; exit 1
    fi
    state="#$number is open, validate: $checks, auto-merge: $(jq -r 'if .auto_merge then "on" else "off" end' <<<"$pull")"
  fi
  [ "$state" = "$said" ] || echo "$state"
  said=$state
  sleep "${POLL_SECONDS:-5}"
done
echo "Not merged after ${wait}s. Last seen: $said" >&2
exit 1
