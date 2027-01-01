# household-planner-deploy

Which version of the household planner runs on the homelab cluster, and how. Argo CD deploys this repository. The planner's code and image are private. **This repository is public: nothing real goes in it.**

SIT is at <https://planner-sit.home.dafydd-winfield.uk>, on the home network only. It has no login and holds a made-up couple, Bob and Jane. Its plans last only as long as the pod, so it goes back to them at each restart or new version. **Never put a real plan in it.**

| Path | What it is |
| --- | --- |
| `chart/` | Deployment, Service and Ingress |
| `environments/sit.yaml` | The version (with its digest), address and memory |
| `secrets/sit/` | SealedSecret `ghcr-pull`, for pulling the private image |
| `ci/` | The Jenkins pipeline that deploys each new version, its scripts and Renovate's settings |
| `argocd/sit/` | The Argo CD Applications. `homelab-gitops` registers this folder |

## How a change gets here

1. A merge to `main` of the planner publishes `ghcr.io/dafywinf/household-planner:0.1.<run>`, once every test has passed.
2. The Jenkins job [household-planner/sit/deploy](https://jenkins.home.dafydd-winfield.uk/job/household-planner/job/sit/job/deploy/) looks for a newer version every 2 minutes, as GitHub can't reach the homelab to tell it.
3. If there is one, the job runs our own Renovate, which opens a pull request that sets `image.tag` in `environments/sit.yaml` to the new version and digest. It merges itself once `validate` passes.
4. Argo CD checks this repository about every minute and rolls it out. The job waits until SIT runs the new version and answers.

Each run in Jenkins says what it found:

| Colour | Description | Meaning |
| --- | --- | --- |
| Green | `current`, `deployed` | SIT has the newest version |
| Green | `hold`, `rolled-back` | Someone put it back or stopped it, see below |
| Red | `new` | Something went wrong on the way. The log says what |
| Amber | `failed`, `closed` | The newest version didn't pass `validate`, or its pull request was closed. It is tried once. The next version is picked up as usual |

`renovate.json` is for the hosted Renovate and keeps it off, so that it never needs a token for the private image. Ours ignores that file and uses `ci/renovate.js`. Why: ADR-030 in `homelab-architecture`.

The job, its schedule and the versions of Renovate and the tools image are in `homelab-gitops`, in `apps/platform/ci/jenkins.yaml`. `ci/test.sh` tries the scripts against made-up answers, and `validate` runs it.

## Rolling back

Open a pull request that sets `image.tag` back to the earlier version and digest: `git log -p environments/sit.yaml` has them all. The job sees that the newest version was merged before and leaves SIT alone. **The next new version is deployed as usual.**

**To stop that too**, add a file called `HOLD` in the same pull request, with the reason on its first line. Nothing moves until it is deleted.

## The tokens

The cluster pulls the image with one GitHub token (classic) that can only `read:packages`, sealed in `secrets/sit/`. Replace it with `scripts/seal-pull-token.sh` before it expires.

The Jenkins job has two of its own, which no other job can use: one reads the image, the other writes to this repository only. Replace them with `make seal-planner-sit-deployer` in `homelab-gitops`.
