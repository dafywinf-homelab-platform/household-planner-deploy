#!/usr/bin/env bash
# Waits until SIT runs version $1 and the site answers. The pod's service account can only look at that one Deployment.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$1 wait=${WAIT_SECONDS:-600} said=''
host=$(sed -nE 's/^host: (.+)$/\1/p' environments/sit.yaml)

while [ "$SECONDS" -lt "$wait" ]; do
  state=$(kubectl -n household-planner-sit get deployment planner -o json | jq -r --arg v "$version" '
    (.spec.template.spec.containers[0].image | capture(":(?<v>[^:@]+)@").v) as $asked
    | if $asked != $v then "Argo CD has not picked it up yet: SIT is on \($asked)"
      elif (.status.observedGeneration // 0) < .metadata.generation or (.status.updatedReplicas // 0) < .spec.replicas
        or (.status.availableReplicas // 0) < .spec.replicas or (.status.replicas // 0) > .spec.replicas
      then "starting \($v)" else "ready" end') || state="the cluster didn't answer"
  if [ "$state" = ready ]; then
    if curl -sSf --max-time 10 -o /dev/null "https://$host/api/engine"; then
      echo "SIT runs $version and answers, after ${SECONDS}s: https://$host"; exit 0
    fi
    state="$version runs, but the site doesn't answer yet"
  fi
  [ "$state" = "$said" ] || echo "$state"
  said=$state
  sleep "${POLL_SECONDS:-5}"
done
echo "SIT isn't running $version after ${wait}s. Last seen: $said" >&2
exit 1
