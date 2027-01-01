#!/usr/bin/env bash
# Tries the pipeline's scripts against made-up answers from the registry, GitHub and the cluster. Validate runs it.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/repo/environments"
cp -r "$root/ci" "$work/repo/ci"
digest=sha256:$(printf 'a%.0s' {1..64})
export PATH="$work/bin:$PATH" ANSWERS="$work" IMAGE_TOKEN=secret-one DEPLOY_TOKEN=secret-two WAIT_SECONDS=2 POLL_SECONDS=1

# Stand-ins for curl and kubectl. This curl refuses a token in its arguments
cat > "$work/bin/curl" <<'STUB'
#!/usr/bin/env bash
case "$*" in *secret-*) echo "token in the arguments" >&2; exit 99 ;; esac
url=${!#}
case "$url" in
  */token\?*) echo '{"token":"secret-three"}' ;;
  */tags/list*last=) cat "$ANSWERS/tags" ;;
  */tags/list*) cat "$ANSWERS/tags2" ;;
  */pulls\?*) cat "$ANSWERS/pulls" ;;
  */check-runs*) cat "$ANSWERS/checks" ;;
  */api/engine) exit "$(cat "$ANSWERS/site")" ;;
  *) echo "unexpected $url" >&2; exit 98 ;;
esac
STUB
# shellcheck disable=SC2016
printf '#!/usr/bin/env bash\ncat "$ANSWERS/deployment"\n' > "$work/bin/kubectl"
chmod +x "$work/bin/"*

in_sit() { printf 'image:\n  repository: ghcr.io/x\n  tag: %s@%s\n\nhost: sit.example\n' "$1" "$digest" > "$work/repo/environments/sit.yaml"; }
tags() { printf '%s\n' "$@" | jq -R . | jq -s '{tags: .}' > "$work/tags"; }
pull() { # version state merged_at
  jq -n --arg t "feat: planner $1" --arg s "$2" --argjson m "$3" \
    '[{number: 7, title: $t, state: $s, merged_at: $m, auto_merge: {}, head: {sha: "abc"}}]' > "$work/pulls"; }
check() { jq -n --arg s "$1" --arg c "$2" '{check_runs: [{id: 1, status: $s, conclusion: $c}]}' > "$work/checks"; }
deployment() { # version available
  jq -n --arg i "ghcr.io/x:$1@$digest" --argjson a "$2" '{metadata: {generation: 2},
    spec: {replicas: 1, template: {spec: {containers: [{image: $i}]}}},
    status: {observedGeneration: 2, replicas: 1, updatedReplicas: 1, availableReplicas: $a}}' > "$work/deployment"; }

failures=0
expect() { # what, expected, actual
  if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "WRONG $1: expected '$2', got '$3'"; failures=$((failures + 1)); fi; }
look() { rm -f "$work/repo/found"; "$work/repo/ci/look.sh" >/dev/null || true; cat "$work/repo/found" 2>/dev/null || echo error; }
outcome() { if "$work/repo/ci/$1.sh" "$2" >/dev/null 2>&1; then echo ok; else echo fails; fi; }

echo '{"tags":[]}' > "$work/tags2"; echo '[]' > "$work/pulls"; check completed success; echo 0 > "$work/site"
in_sit 0.1.9; tags 0.1.9 0.1.8 latest
expect "nothing newer" "current 0.1.9" "$(look)"
tags 0.1.9 0.1.10 0.1.2
expect "0.1.10 is newer than 0.1.9" "new 0.1.10" "$(look)"
pull 0.1.10 open null; check in_progress ''
expect "its pull request is still being checked" "new 0.1.10" "$(look)"
check completed failure
expect "it failed validate" "failed 0.1.10" "$(look)"
pull 0.1.10 closed null
expect "its pull request was closed" "closed 0.1.10" "$(look)"
pull 0.1.10 closed '"2026-12-31"'
expect "put back to an older version" "rolled-back 0.1.10" "$(look)"
tags 0.1.9 0.1.10 0.1.11
expect "the version after a rollback" "new 0.1.11" "$(look)"
echo "a reason" > "$work/repo/HOLD"
expect "on hold" "hold 0.1.9" "$(look)"
rm "$work/repo/HOLD"
seq 1 1000 | sed 's/^/0.0./' | jq -R . | jq -s '{tags: .}' > "$work/tags"; echo '{"tags":["0.1.12"]}' > "$work/tags2"
expect "the newest is on the second page" "new 0.1.12" "$(look)"
echo '{}' > "$work/tags"
expect "the registry lists nothing" error "$(look)"

pull 0.1.10 closed '"2026-12-31"'; expect "merged" ok "$(outcome merged 0.1.10)"
pull 0.1.10 open null; check completed failure; expect "not merged, as validate failed" fails "$(outcome merged 0.1.10)"
check in_progress ''; expect "never merged" fails "$(outcome merged 0.1.10)"
expect "no pull request for 0.1.1, only 0.1.10" fails "$(outcome merged 0.1.1)"

deployment 0.1.10 1; expect "running" ok "$(outcome running 0.1.10)"
deployment 0.1.10 0; expect "never ready" fails "$(outcome running 0.1.10)"
deployment 0.1.9 1; expect "Argo CD never picked it up" fails "$(outcome running 0.1.10)"
deployment 0.1.10 1; echo 22 > "$work/site"; expect "the site doesn't answer" fails "$(outcome running 0.1.10)"

[ "$failures" = 0 ] || { echo "$failures wrong"; exit 1; }
