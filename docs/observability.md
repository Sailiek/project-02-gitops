# Scalability, Observability and SRE Validation

## Architecture

The staging Chess API uses a Kubernetes Horizontal Pod Autoscaler
with the following configuration:

- Minimum replicas: 1
- Maximum replicas: 3
- CPU target: 60% of the API container CPU request
- CPU request: 250m per API container
- Scale-down stabilization window: 120 seconds
- Metrics source: Kubernetes Metrics Server

Production retains a fixed replica count of one.

The staging overlay removes the Deployment's declared replica count.
Argo CD ignores /spec/replicas for the staging chess-api Deployment
and enables RespectIgnoreDifferences to avoid conflicting with HPA.

All other declared configuration remains subject to GitOps
reconciliation and self-healing.

## Load testing

The benchmark targets GET /openings in staging only.

The load generator runs as a temporary, non-root Kubernetes Job
with restricted security settings, no mounted service account token,
no application credentials and bounded resources.

### Reproduce

From the repository root, using an authorized Kubernetes context:

    kubectl create --dry-run=server -f tests/load/chess-load-test.yaml
    kubectl create -f tests/load/chess-load-test.yaml
    kubectl logs -f job/chess-load-test -n chess-staging

Monitor autoscaling and resource utilization:

    kubectl get hpa -n chess-staging -w
    kubectl top nodes
    kubectl top pods -n chess-staging

After saving the results:

    kubectl delete job chess-load-test -n chess-staging

## Validation results

Benchmark performed on 2026-12-31.

| Phase | Requests | Actual req/s | Success | p50 | p95 |
|---|---:|---:|---:|---:|---:|
| Baseline | 300 | 9.97 | 100% | 4.03 ms | 12.22 ms |
| Medium | 4800 | 79.88 | 100% | 4.67 ms | 10.24 ms |
| High | 23965 | 199.64 | 100% | 6.34 ms | 14.26 ms |

Total: 29065 successful requests with no observed HTTP
or transport errors.

Raw benchmark results:
[evidence/p02-s07-benchmark.json](evidence/p02-s07-benchmark.json).

The HPA automatically scaled from one to three replicas,
then back to two and one after the load ended.

Both Argo CD applications remained Synced and Healthy
in the observed monitoring samples.

Production retained its fixed replica count.
Both PostgreSQL persistent volumes were preserved.

## Laboratory SLI/SLO targets

| SLI | Proposed laboratory SLO |
|---|---|
| HTTP success rate across all attempts | >= 99.9% |
| HTTP p95 latency for successful requests | <= 50 ms |
| Throughput during the high-load phase | >= 190 req/s |

These targets were established after the initial benchmark
and must be evaluated against subsequent runs.
They are not production availability guarantees or SLAs.

## Observability

- Metrics Server provides current pod and node CPU/memory metrics.
- Kubernetes events provide evidence of scaling decisions.
- The benchmark measures throughput, success rate and latency.
- Uvicorn provides HTTP access logs in text format.
- Application code supports structured JSON logging for selected
  events, including import and failure events.
- Structured application events were not observed in the sampled
  successful HTTP request logs.

These sources, together with CI security findings and deployment
events, are candidates for Project 03 detection pipelines.

## Limitations

- Single-node K3s cluster with 4 vCPUs and 6 GiB RAM.
- Maximum of three API replicas deliberately enforced.
- Small synthetic dataset.
- PostgreSQL remains a single instance.
- No maximum sustainable throughput established.
- No production load testing.
- No persistent metrics or centralized logging platform.
- No long-term availability measurements.
- Autoscaling compatibility observed during the benchmark;
  an explicit forced synchronization while scaled out was not tested.

Prometheus, Grafana, centralized logging and advanced
alerting remain future improvements.
