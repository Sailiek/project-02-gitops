# Kubernetes and Database Security

## Network isolation

Both environments use six NetworkPolicies enforcing default-deny
ingress and egress, explicit CoreDNS access, API and migration access
to PostgreSQL, and access to the API from designated client pods.

The same-namespace application flows are permitted, while cross-namespace
database connections are denied.

Validation demonstrated:
- Successful intra-namespace PostgreSQL connections.
- Rejected cross-namespace PostgreSQL connections.
- Authorized client access to the API.
- Rejected direct database access from client pods.
- Migration-labelled probe access to PostgreSQL.
- Rejected API and database access from an unrelated pod.
- Successful HTTP readiness request through Kubernetes DNS and Service.

The migration probe validated connectivity, not migration execution.
NetworkPolicy selectors are not a strong workload identity mechanism.

## Workload identities and RBAC

FastAPI and PostgreSQL use dedicated ServiceAccounts in each environment.
Automatic token mounting is disabled and no additional RBAC permissions
are granted.

The completed migration Job retains its default ServiceAccount with
token automount disabled, avoiding unnecessary recreation.

Twenty-four authorization checks across the four dedicated identities
confirmed denial of sensitive Kubernetes operations.

## Secrets management

Database credentials are provisioned outside Git through the documented
bootstrap procedure. K3s secrets encryption at rest is enabled.

All five secret values were verified as distinct between staging and
production without displaying their contents.

## PostgreSQL least privilege

The runtime role chess_app and the migration role chess_migrator are
separate non-superuser identities.

The runtime role cannot create schemas objects in public and retains
application CRUD permissions. The migration role owns the database.

After Alembic migrations, execute the administrative SQL script:

    bootstrap/database/10-restrict-alembic-runtime.sql

Example, on the administration machine with configured SSH access:

    ssh p02-k3s "sudo kubectl -n chess-staging exec -i postgres-0 -- psql -X -U postgres -d chess_openings -v ON_ERROR_STOP=1" < bootstrap/database/10-restrict-alembic-runtime.sql

Repeat explicitly for chess-production after staging validation.

The script retains SELECT access to alembic_version while revoking
INSERT, UPDATE and DELETE from the runtime role.

Positive read tests and negative update tests succeeded in both environments.
The SQL update test uses a false predicate and a transaction to avoid
changing data.

This is an idempotent, versioned administrative bootstrap operation.
It must be repeated after a fresh deployment or if migrations recreate
the version table. Argo CD does not reconcile database privileges.

## Delivery and validation

- NetworkPolicy deployment: GitOps PR #2, commit 73da59a.
- Dedicated ServiceAccounts: GitOps PR #3, commit 2ea255f.
- Automatic staging reconciliation and explicit production synchronization.
- Existing PostgreSQL PVCs and data preserved.
- Final liveness and readiness checks returned HTTP 200 in both environments.

## Known limitations

- Argo CD application-controller retains broad Kubernetes privileges.
  AppProject restrictions limit application intent but are not equivalent
  to a Kubernetes RBAC boundary.
- Staging and simulated production share one physical Kubernetes node.
- Administrative database privilege reconciliation remains manual.
- Advanced secret rotation and external secrets management are deferred.
- Runtime application CRUD grants remain broader than individual endpoints
  may require and should be reviewed against future application needs.
- These checks demonstrate the tested security properties, not absolute
  cluster isolation or production-grade security.
