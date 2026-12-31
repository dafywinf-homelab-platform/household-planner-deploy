#!/usr/bin/env bash
# Encrypts the token that lets the cluster pull the private image, into secrets/sit/ghcr-pull.sealedsecret.yaml, which is
# safe to commit. Asks for the token without showing it. Only the cluster's sealed-secrets controller can decrypt it.
#   scripts/seal-pull-token.sh
# Make the token at https://github.com/settings/tokens: classic, with read:packages and nothing else.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cert=${SEALED_SECRETS_CERT:-$root/scripts/pub-cert.pem}   # public by design, from homelab-gitops
user=dafywinf
out=$root/secrets/sit/ghcr-pull.sealedsecret.yaml

if [ -t 0 ]; then read -r -s -p "Token (hidden): " token; echo >&2; else IFS= read -r token; fi
[ -n "$token" ] || { echo "No token given" >&2; exit 1; }

# Never in a process's arguments: written to a private folder that is removed at the end
tmp=$(mktemp -d); chmod 700 "$tmp"; trap 'rm -rf "$tmp"' EXIT
auth=$(printf '%s:%s' "$user" "$token" | base64 | tr -d '\n')
printf '{"auths":{"ghcr.io":{"auth":"%s"}}}' "$auth" > "$tmp/config.json"

# Does it work? Asks the registry for a token to pull the image with
code=$(printf 'user = "%s:%s"\n' "$user" "$token" | curl -s -o "$tmp/answer" -w '%{http_code}' -K - \
  "https://ghcr.io/token?service=ghcr.io&scope=repository:$user/household-planner:pull") || code=000
if [ "$code" != 200 ] && [ -z "${SKIP_CHECK:-}" ]; then
  echo "GitHub didn't accept that token (answer $code). Nothing was written." >&2; exit 1
fi

mkdir -p "$(dirname "$out")"
kubectl create secret generic ghcr-pull --namespace household-planner-sit --type kubernetes.io/dockerconfigjson \
  --from-file=.dockerconfigjson="$tmp/config.json" --dry-run=client -o yaml | kubeseal --cert "$cert" --format yaml > "$tmp/sealed.yaml"
{
  echo "# The private image's pull token, encrypted. Only the cluster can decrypt it. Replace it with scripts/seal-pull-token.sh"
  cat "$tmp/sealed.yaml"
} > "$out"
echo "Wrote $out" >&2
