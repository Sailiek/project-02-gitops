# Failed Release Detection and GitOps Recovery

## Objective

Validate F09 by demonstrating a deliberately defective staging rollout, without changing application artifacts, database schemas or production resources.

## Preconditions

- Staging and production Synced and Healthy.
- One Ready staging API replica.
- RollingUpdate strategy with maxSurge and maxUnavailable set to 25%.
- Staging HPA limited to one to three replicas.
- Both environments running the same validated baseline image.

## Controlled failure

A temporary staging-only Kustomize patch changed the readiness probe path to `/health/s08-intentional-failure` and reduced progressDeadlineSeconds to 90.

Before deployment, the endpoint was confirmed to return HTTP 404. The rendered production manifests were byte-identical to their baseline and server-side dry-run succeeded.

The test was merged through protected main:

- [Failure PR #7](https://github.com/Sailiek/project-02-gitops/pull/7)
- Commit `933b2a5`

## Observed behavior

- New API pod started but remained NotReady.
- Original pod remained Running and Ready.
- EndpointSlice marked the original endpoint Ready and the new endpoint NotReady.
- Kubernetes reported ProgressDeadlineExceeded.
- Argo CD reported staging Synced but Degraded.
- Production remained Synced and Healthy.

The observations distinguish desired-state synchronization from application health.

## Recovery

The failed configuration was reverted using Git and merged through a second pull request:

- [Recovery PR #8](https://github.com/Sailiek/project-02-gitops/pull/8)
- Commit `354b23b`

Argo CD reconciled staging automatically. The original pod was retained, the failed ReplicaSet scaled to zero, and the progress deadline returned to 600 seconds.

Final validation:

- Both environments Synced and Healthy.
- Four health endpoints returned HTTP 200.
- Both PostgreSQL PVCs were retained.
- Staging contained four synthetic games; production contained zero.
- Alembic revision `0001_create_games` matched the expected revision in both API images.

## Troubleshooting commands

```sh
kubectl -n chess-staging get pods,rs,hpa
kubectl -n chess-staging rollout status deployment/chess-api
kubectl -n chess-staging describe deployment chess-api
kubectl -n chess-staging get endpointslice \
  -l kubernetes.io/service-name=chess-api
kubectl -n chess-staging get events --sort-by=.lastTimestamp
kubectl -n argocd get applications
```

Restore the last valid desired state through Git and verify reconciliation. Do not force-delete persistent storage or bypass GitOps reconciliation to resolve this scenario.

## Limitations

The test demonstrated retention of a Ready endpoint, not continuous HTTP availability throughout the experiment. No database rollback, node failure, future schema evolution or business-logic regression was simulated.
