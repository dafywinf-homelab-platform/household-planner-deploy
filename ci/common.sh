# shellcheck shell=bash disable=SC2034
# Shared by the pipeline's scripts. Sourced, not run
REPO=dafywinf-homelab-platform/household-planner-deploy
IMAGE=dafywinf/household-planner
BRANCH=sit/household-planner            # the one branch Renovate uses here, see ci/renovate.js
SIT=environments/sit.yaml
GITHUB_API=${GITHUB_API:-https://api.github.com}
REGISTRY=${REGISTRY:-https://ghcr.io}

# Tokens go to curl through a file descriptor, never in its arguments, where `ps` would show them
github() { # path
  curl -sSf --retry 3 --max-time 20 -H 'Accept: application/vnd.github+json' \
    -K <(printf 'header = "Authorization: Bearer %s"\n' "$DEPLOY_TOKEN") "$GITHUB_API/repos/$REPO/$1"
}

# The latest pull request that moves SIT to version $1, as JSON, or nothing. Titles end with "planner 0.1.7"
pull_for() {
  github "pulls?state=all&head=${REPO%%/*}:$BRANCH&per_page=50" |
    jq -c --arg v "$1" '[.[] | select(.title | endswith("planner " + $v))] | sort_by(.number) | last // empty'
}

# passed, failed or waiting: the `validate` check on commit $1
validate_state() {
  github "commits/$1/check-runs?check_name=validate" | jq -r '
    [.check_runs[]] | sort_by(.id) | last
    | if . == null or .status != "completed" then "waiting"
      elif .conclusion == "success" then "passed" else "failed" end'
}
