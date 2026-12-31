# DevSecOps & GitOps Factory — Kubernetes Delivery

GitOps-based delivery of a FastAPI and PostgreSQL reference application on an isolated K3s laboratory.

This repository contains the operational Kubernetes desired state. The [application repository](https://github.com/Sailiek/project-02-devsecops-gitops-factory) contains the application, tests, CI security gates and container build pipeline.

## Architecture

```mermaid
flowchart TD
    CI[GitHub Actions] --> GHCR[GHCR immutable images]
    Git[GitOps repository] --> Argo[Argo CD]
    Argo --> Stage[Staging namespace]
    Argo --> Prod[Simulated production namespace]
    GHCR --> Stage
    GHCR --> Prod
    Stage --> SA[API with HPA 1-3]
    Stage --> SD[(PostgreSQL / PVC)]
    Prod --> PA[API - fixed replica]
    Prod --> PD[(PostgreSQL / PVC)]
    SA --> SD
    PA --> PD
```

Staging reconciles automatically with self-healing. Production requires explicit synchronization after a controlled promotion. Both environments use separate credentials and persistent data.

## Validated capabilities

- Kustomize base and independent staging/production overlays.
- Immutable image references and Git-based promotion.
- Argo CD drift detection, self-healing and rollback.
- Restricted Pod Security, dedicated workload identities and default-deny NetworkPolicies.
- Separate database roles for migrations and runtime.
- Persistent PostgreSQL storage and dependency recovery.
- Staging HPA with observed scale-up and scale-down.
- Protected GitOps main branch with pull requests required.

## Observed results

| Scenario | Result |
|---|---|
| HTTP load benchmark | 29,065 / 29,065 successful responses |
| High-load phase | 199.64 requests/s |
| High-load p95 | 14.26 ms |
| Autoscaling | 1 -> 3 -> 2 -> 1 replicas |
| Failed staging rollout | Detected by Kubernetes and Argo CD |
| Recovery | Git revert; original Ready pod retained |
| Environment isolation | Tested allowed and denied connections |

Results are laboratory observations using a synthetic dataset, not production capacity or availability guarantees.

## Documentation

- [Bootstrap and deployment](docs/bootstrap.md)
- [GitOps architecture and promotion](docs/gitops.md)
- [Kubernetes and database security](docs/security.md)
- [Observability and autoscaling](docs/observability.md)
- [Failed rollout and recovery](docs/resilience.md)
- [Benchmark evidence](docs/evidence/p02-s07-benchmark.json)

## Scope and limitations

Single-node K3s, simulated production, local persistent storage and no mandatory Project 01 dependency. No high availability, disaster-recovery guarantee or independent approval process is claimed. Container vulnerability exceptions are laboratory-only and time-limited.
