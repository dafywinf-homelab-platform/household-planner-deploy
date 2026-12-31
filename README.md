# household-planner-deploy

Which version of the household planner runs on the homelab cluster, and how. Argo CD deploys this repository, and Renovate keeps the version current. The planner's code and image are private. **This repository is public: nothing real goes in it.**

SIT is at <https://planner-sit.home.dafydd-winfield.uk>, on the home network only. It has no login and holds a made-up couple, Bob and Jane. Its plans last only as long as the pod, so it goes back to them at each restart or new version. **Never put a real plan in it.**

| Path | What it is |
| --- | --- |
| `chart/` | Deployment, Service and Ingress |
| `environments/sit.yaml` | The version (with its digest), address and memory |
| `secrets/sit/` | SealedSecret `ghcr-pull`, for pulling the private image |
| `argocd/sit/` | The Argo CD Applications. `homelab-gitops` registers this folder |

## How a change gets here

1. A merge to `main` of the planner publishes `ghcr.io/dafywinf/household-planner:0.1.<run>`, once every test has passed.
2. Renovate opens a pull request here with the new version and digest, and merges it when Validate passes.
3. Argo CD sees it within 3 minutes and rolls it out.

**Roll back:** set `image.tag` back to the earlier version and digest, and add an `allowedVersions` rule to `renovate.json`, or Renovate offers the newer one again.

## The token

One GitHub token (classic) that can only `read:packages`, used in two places: sealed in `secrets/sit/`, and as `GHCR_READ_TOKEN` in Mend's settings for this repository. When it expires, replace both.
