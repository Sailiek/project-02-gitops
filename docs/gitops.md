# GitOps architecture and validation

## Architecture

- GitHub Actions builds and validates the application container.
- GHCR stores immutable application artifacts.
- This repository defines the desired Kubernetes state.
- Kustomize provides a shared base and environment overlays.
- Argo CD v3.6.7 reconciles workloads on a single-node K3s cluster.
- CI requires no direct Kubernetes access.

## Environment management

| Environment | Synchronization | Self-healing | Auto-prune |
|---|---|---|---|
| Staging | Automatic | Enabled | Disabled |
| Simulated production | Manual | Disabled | Disabled |

Each environment has a separate namespace, PostgreSQL instance,
persistent volume and externally provisioned credentials.

Namespace creation, secret provisioning and Argo CD bootstrap
are explicit administrator operations outside application reconciliation.

## Synchronization order

- Wave -5: dedicated workload ServiceAccounts.
- Wave -4: NetworkPolicy allow rules.
- Wave -3: default-deny NetworkPolicies.
- Wave -2: application configuration and PostgreSQL.
- Wave -1: Alembic migration Job.
- Wave 0: application Deployment and Service.

The migration Job is pinned independently from application releases.
Schema evolution requires an explicit migration lifecycle and
compatibility review.

## Security controls

- Argo CD services remain ClusterIP.
- Administrative UI access uses SSH tunneling and loopback port forwarding.
- The default AppProject is restricted.
- A dedicated AppProject allows one repository, two namespaces
  and an explicit resource-kind allowlist.
- Application secrets remain outside Git.
- Container images are referenced by digest.
- Force, replace and automatic pruning are not used.

## Validation results — 2026-12-29

| Test | Result |
|---|---|
| Kustomize rendering and server-side dry run | PASS |
| Adoption of existing staging workloads | PASS |
| Existing pod and PVC identities preserved during adoption | PASS |
| Manual drift detection | PASS |
| Autonomous self-healing | PASS, approximately 1 second observed |
| Production bootstrap and sync waves | PASS |
| Same artifact promoted without rebuilding | PASS |
| Independent PostgreSQL storage | PASS |
| Automatic staging image update | PASS |
| Git-based application rollback | PASS |
| PostgreSQL persistence during rollout and rollback | PASS |
| Liveness and readiness | HTTP 200 |

## Artifact references

- Baseline A: sha256:3cea07f701547097fc2ce75edda0965b1f707d436279558e01ac9d21624176fb
- Candidate B: sha256:913ce9376a6bc00c2fb49e0942ee913c6f69672031f15aa81714bec9f41c1967

Both artifacts were published following successful application CI runs.

## Git evidence

- Initial Kustomize configuration: 41b13b9
- Argo CD bootstrap: 9c57d05
- Automated staging reconciliation: 0463450
- Production promotion, PR #1: a6e7ea9
- Staging image update A to B: be4ef8a
- Application rollback B to A: c7c23bd

## Limitations and next steps

- Single-node cluster and simulated production environment.
- Namespaces do not guarantee network or workload isolation.
- Standard Argo CD installation retains broad Kubernetes privileges.
- AppProject restrictions do not replace Kubernetes RBAC.
- Argo CD installation references a pinned release, but component
  images have not all been pinned by digest.
- Production promotion uses human review in a single-contributor lab.
- No independent approval enforcement or automated promotion yet.
- Application bootstrap is versioned but not self-managed by Argo CD.
- Rollback validates artifact switching with an unchanged database
  schema, not database recovery or a business-logic regression.
- No continuous availability or production SLA claim.
- Image vulnerability exceptions from the application repository
  remain subject to their documented review and expiration policy.

Workload security hardening was completed in P02-S06.

## Security hardening

See [Kubernetes and Database Security](security.md) for network isolation, RBAC, database privilege bootstrap and validation results.

## Observability and autoscaling

See [Scalability and SRE validation](observability.md) for the staging HPA configuration, reproducible load tests, benchmark results and laboratory SLOs.

## Failed rollout recovery

See [Failed Release Detection and GitOps Recovery](resilience.md) for the controlled S08 failure and Git-based recovery.
