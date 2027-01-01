#!/usr/bin/env bash
# Is there a newer image than the one in SIT? Writes "<state> <version>" to the file "found":
#   current      SIT has the newest version
#   hold         there is a HOLD file, so nothing moves
#   rolled-back  the newest version was merged before, and SIT was put back to an older one. It stays there
#   closed       someone closed the newest version's pull request without merging it
#   failed       the newest version didn't pass `validate`
#   new          there is a newer version to deploy
# Needs IMAGE_TOKEN (read:packages) and DEPLOY_TOKEN.
set -euo pipefail
cd "$(dirname "$0")/.."
. ci/common.sh

found() { echo "$1 $2" > found; echo "$1: $3"; exit 0; }

now=$(sed -nE 's/^  tag: ([0-9]+\.[0-9]+\.[0-9]+)@sha256:[0-9a-f]{64}$/\1/p' "$SIT")
[ -n "$now" ] || { echo "No version and digest in $SIT" >&2; exit 1; }
[ ! -e HOLD ] || found hold "$now" "SIT stays on $now: $(head -1 HOLD)"

token=$(curl -sSf --retry 3 --max-time 20 -K <(printf 'user = "dafywinf:%s"\n' "$IMAGE_TOKEN") \
  "$REGISTRY/token?service=ghcr.io&scope=repository:$IMAGE:pull" | jq -er .token)

# Every tag, a page at a time
tags='' last=''
while :; do
  page=$(curl -sSf --retry 3 --max-time 20 -K <(printf 'header = "Authorization: Bearer %s"\n' "$token") \
    "$REGISTRY/v2/$IMAGE/tags/list?n=1000&last=$last" | jq -r '.tags // [] | .[]')
  [ -n "$page" ] || break
  tags+=$page$'\n'
  [ "$(wc -l <<<"$page")" -ge 1000 ] || break
  last=$(tail -1 <<<"$page")
done
newest=$(grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' <<<"$tags" | sort -V | tail -1) || true
[ -n "$newest" ] || { echo "The registry lists no versions of $IMAGE" >&2; exit 1; }

if [ "$(printf '%s\n%s\n' "$now" "$newest" | sort -V | tail -1)" = "$now" ]; then
  found current "$now" "SIT has the newest version, $now"
fi

pull=$(pull_for "$newest")
if [ -n "$pull" ]; then
  number=$(jq -r .number <<<"$pull")
  if [ "$(jq -r .merged_at <<<"$pull")" != null ]; then
    found rolled-back "$newest" "SIT was put back to $now. It moves again with the version after $newest"
  elif [ "$(jq -r .state <<<"$pull")" = closed ]; then
    found closed "$newest" "Pull request #$number for $newest was closed without merging"
  elif [ "$(validate_state "$(jq -r .head.sha <<<"$pull")")" = failed ]; then
    found failed "$newest" "$newest didn't pass validate: see pull request #$number"
  fi
fi
found new "$newest" "$newest is out, and SIT has $now"
