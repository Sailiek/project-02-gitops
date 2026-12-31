# Bootstrap and Deployment Runbook

## Scope

This runbook describes the reference GitOps deployment on an existing compatible Kubernetes cluster. The laboratory uses single-node K3s v1.37.4+k3s1 and Argo CD v3.6.7.

It does not require Project 01. Individual bootstrap operations were validated during the project, but this consolidated procedure has not been executed end-to-end on a second empty cluster.

## Prerequisites

- Kubernetes with an enforcing NetworkPolicy implementation.
- Working cluster DNS and Metrics Server.
- A compatible persistent StorageClass; the reference uses local-path.
- Image registry connectivity and access to the pinned artifacts.
- Kubernetes administrator access for initial bootstrap.
- kubectl, Git, curl and OpenSSL on the administration machine.
- Kubernetes secret encryption at rest configured and verified.

Commands assume a configured kubectl context. The reference K3s VM uses sudo kubectl. Review the current context before making changes.

```sh
kubectl config current-context
kubectl get nodes
kubectl get storageclass
kubectl top nodes
```

For the released baseline, inspect the application and GitOps release references. The operational Argo CD Applications follow main; reproducing an immutable release requires deliberately pinning their targetRevision in a separate test environment.

## 1. Install Argo CD

For a fresh cluster only:

```sh
kubectl create namespace argocd

curl -fL \
  https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml \
  -o argocd-install.yaml

sha256sum argocd-install.yaml
```

The reference installation manifest had SHA256:

```
d66136c93d0bb5af563e5dc784dfdf1276e13a2e2dbcd559454c84ebebcfbb04
```

This is a recorded reference checksum, not an independently verified upstream signature. Review the downloaded manifest before applying it.

```sh
kubectl apply --server-side -n argocd -f argocd-install.yaml
kubectl -n argocd get pods
```

Wait until the Argo CD components are operational. Keep its services internal. For administrative UI access:

```sh
kubectl -n argocd port-forward --address 127.0.0.1 svc/argocd-server 8443:443
```

Use an SSH tunnel when operating on a remote cluster. Securely retrieve the initial admin credential, rotate it and remove the initial credential Secret when no longer needed. Do not log or commit credentials.

## 2. Create application namespaces

From the repository root:

```sh
kubectl apply -f bootstrap/namespaces/
```

The namespaces enforce restricted Pod Security.

## 3. Provision external database secrets

Create one private environment file for each namespace outside the repository, using independent randomly generated passwords.

Each file requires:

| Key | Purpose |
|---|---|
| POSTGRES_PASSWORD | Database administrator password |
| CHESS_MIGRATOR_PASSWORD | Migration role password |
| CHESS_APP_PASSWORD | Runtime role password |
| MIGRATION_DATABASE_URL | SQLAlchemy URL using chess_migrator |
| DATABASE_URL | SQLAlchemy URL using chess_app |

The SQLAlchemy URLs use the postgresql+psycopg scheme, host postgres, port 5432 and database chess_openings.

Generate new credentials only for a fresh environment. Never overwrite credentials associated with an existing persistent database without coordinated password rotation.

Keep the private files outside Git with mode 0600. The reference deployment streams the files over SSH rather than storing additional plaintext copies on the VM.

```sh
kubectl -n chess-staging create secret generic chess-db-secret \
  --from-env-file=/secure/operator-controlled/path/chess-staging.env

kubectl -n chess-production create secret generic chess-db-secret \
  --from-env-file=/secure/operator-controlled/path/chess-production.env
```

Do not print Secret values or commit rendered Secret manifests.

## 4. Bootstrap Argo CD projects and staging

```sh
kubectl apply -f argocd/00-default-project.yaml
kubectl apply -f argocd/10-chess-project.yaml

kubectl apply --dry-run=server -k apps/chess/overlays/staging
kubectl apply --dry-run=server -k apps/chess/overlays/production

kubectl apply -f argocd/20-chess-staging.yaml
```

Workloads must be reconciled by Argo CD. Do not directly apply the operational overlays with kubectl outside an explicitly reviewed recovery procedure.

Wait for staging synchronization and confirm that the resources exist before running:

```sh
kubectl -n chess-staging rollout status statefulset/postgres --timeout=240s

kubectl -n chess-staging wait --for=condition=complete \
  job/chess-db-migrate --timeout=300s

kubectl -n chess-staging rollout status deployment/chess-api --timeout=240s
```

## 5. Restrict PostgreSQL migration metadata privileges

After the initial migration succeeds:

```sh
kubectl -n chess-staging exec -i sts/postgres -- \
  psql -X -U postgres -d chess_openings -v ON_ERROR_STOP=1 \
  < bootstrap/database/10-restrict-alembic-runtime.sql
```

This idempotent administrative step is outside Argo CD reconciliation. Repeat it after a fresh deployment or a migration that recreates the metadata table.

See [database security](security.md) for the corresponding validation.

## 6. Validate staging

```sh
kubectl -n chess-staging get pods,pvc,hpa,jobs

kubectl -n chess-staging exec deploy/chess-api -c api -- \
  python -c 'import urllib.request; print([(p, urllib.request.urlopen("http://127.0.0.1:8000"+p, timeout=5).status) for p in ("/health/live", "/health/ready")])'
```

Expected: healthy workloads, bound PVC, completed migration, one Ready API replica at rest, and two HTTP 200 responses.

For functional testing, import only the synthetic fixture from the application repository into staging. Follow its documented importer procedure. Run the [load test](observability.md) when capacity permits.

## 7. Promote to simulated production

Review the staging-validated immutable digest and confirm it is the intended production artifact.

The same digest must be promoted through a protected Git pull request, without rebuilding.

On fresh bootstrap:

```sh
kubectl apply -f argocd/30-chess-production.yaml
```

Synchronize production explicitly through Argo CD after staging validation. Check the PostgreSQL StatefulSet, migration Job and API Deployment as in staging.

Repeat the administrative SQL step in chess-production and verify both health endpoints. Do not import staging fixture data into production unless explicitly required for a separate experiment.

## 8. Final checks

```sh
kubectl -n argocd get applications
kubectl get pvc -A
kubectl -n chess-staging get hpa
kubectl -n chess-staging get networkpolicy
kubectl -n chess-production get networkpolicy
```

Ensure both applications are Synced and Healthy, and that only staging has an HPA.

## Troubleshooting and rollback

- Image pull failures: verify registry connectivity and the pinned image reference.
- Migration failures: inspect migration Job status and sanitized logs; verify connectivity and credentials without printing them.
- API NotReady: inspect database readiness, migration revisions and probe status.
- GitOps drift: inspect the Argo CD diff and reconcile the intended Git state.
- Defective rollout: revert the offending Git change and verify recovery.

See [failed rollout recovery](resilience.md) for the observed test.

Do not use destructive pruning, force replacement or PVC deletion as generic troubleshooting steps. Application rollback is not database rollback.

## Operational boundaries

Cluster installation, credential provisioning, Argo CD bootstrap and administrative SQL are operator-managed. Application manifests are GitOps-managed.

Single-node local storage is not a disaster-recovery solution. Fresh-cluster reconstruction, backup restoration and multi-version schema migration remain separate validation activities.
