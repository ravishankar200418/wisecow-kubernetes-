# Wisecow on Kubernetes — AccuKnox DevOps Trainee Practical Assessment

Containerisation and deployment of the [Wisecow application](https://github.com/nyrahul/wisecow)
on Kubernetes, with GitHub Actions CI/CD, TLS through Ingress + cert-manager,
and two automation scripts for Problem Statement 2.

## What is included

| Requirement | Implementation |
| --- | --- |
| Dockerfile | `Dockerfile` — Debian slim image with `fortune-mod`, `cowsay`, `netcat-openbsd`, non-root user, health check, port `4499` |
| Kubernetes deployment | `k8s/deployment.yaml` — 2 replicas, rolling update, resource requests/limits, readiness and liveness probes |
| Kubernetes service | `k8s/service.yaml` — ClusterIP service exposing port `80` → container port `4499` |
| CI: build and push image | `.github/workflows/ci-cd.yaml` — builds on every push/PR and pushes `latest` + commit-SHA tags to GitHub Container Registry (GHCR) on `main` |
| CD challenge goal | Same workflow, `deploy` job — applies manifests and rolls out the new SHA image when enabled |
| TLS challenge goal | `k8s/ingress.yaml` + `k8s/cluster-issuer.yaml` — NGINX Ingress with cert-manager and Let's Encrypt |
| Problem Statement 2, Objective 1 | `scripts/system_health_monitor.sh` — CPU, memory, disk and top processes with threshold alerts |
| Problem Statement 2, Objective 4 | `scripts/app_health_checker.py` — HTTP status-code based up/down checker |

## Architecture

```text
GitHub push to main
        |
        v
GitHub Actions ---- build ----> GHCR image (latest + sha-<commit>)
        |                              |
        | deploy job (optional)        | pull
        v                              v
kubectl apply -k k8s/  -------->  Kubernetes Deployment (2 pods, port 4499)
                                       |
                                  Service (80)
                                       |
                              Ingress + TLS (443)
                                       |
                                     User
```

## Run locally with Docker

```bash
docker build -t wisecow:latest .
docker run --rm -p 4499:4499 wisecow:latest
```

Open <http://localhost:4499> or test from a terminal:

```bash
curl http://localhost:4499/
python3 scripts/app_health_checker.py http://localhost:4499/
```

## Deploy to Kubernetes

Prerequisites: a Kubernetes cluster, `kubectl` configured for it, and the
image available in GHCR (the CI workflow publishes it after the first push to
`main`). Make the GHCR package public, or add an image pull secret if it is
private.

```bash
kubectl apply -k k8s/
kubectl -n wisecow rollout status deployment/wisecow
kubectl -n wisecow get pods,service,ingress
```

Quick local test without a domain:

```bash
kubectl -n wisecow port-forward service/wisecow 8080:80
curl http://localhost:8080/
```

## TLS (challenge goal)

1. Install the NGINX Ingress Controller and cert-manager in the cluster.
2. Replace `wisecow.example.com` in `k8s/ingress.yaml` with a real domain and
   point its DNS record to the ingress controller's external IP/hostname.
3. Update the email in `k8s/cluster-issuer.yaml` if needed, then apply it once:

   ```bash
   kubectl apply -f k8s/cluster-issuer.yaml
   kubectl apply -k k8s/
   kubectl -n wisecow get ingress,certificate
   ```

cert-manager requests a Let's Encrypt certificate, stores it in the
`wisecow-tls` secret, and renews it automatically. The ingress redirects
HTTP to HTTPS.

## CI/CD with GitHub Actions

The workflow in `.github/workflows/ci-cd.yaml` runs on pushes and pull
requests to `main`:

- **Pull request:** builds the image and smoke-tests it with `curl`.
- **Push to `main`:** builds and pushes
  `ghcr.io/<github-username>/wisecow:latest` and
  `ghcr.io/<github-username>/wisecow:sha-<commit>` to GHCR using the built-in
  `GITHUB_TOKEN` — no Docker Hub password is needed.
- **Continuous deployment (challenge goal):** after connecting a cluster,
  add these in the repository settings and the `deploy` job will apply the
  manifests and roll out each new image automatically:
  - Secret `KUBE_CONFIG`: base64-encoded kubeconfig
    (`base64 -w0 ~/.kube/config`)
  - Variable `ENABLE_DEPLOY`: `true`

## Problem Statement 2 scripts

### 1. System Health Monitoring Script (Bash)

```bash
chmod +x scripts/system_health_monitor.sh
./scripts/system_health_monitor.sh

# Custom thresholds:
CPU_THRESHOLD=70 MEM_THRESHOLD=75 DISK_THRESHOLD=85 ./scripts/system_health_monitor.sh
```

It samples CPU from `/proc/stat`, memory from `/proc/meminfo`, disk usage with
`df`, prints the top 5 processes by CPU and memory, and writes alerts to the
console and `system_health.log` when a threshold is exceeded. Exit code `1`
means at least one threshold was exceeded.

### 4. Application Health Checker (Python)

```bash
python3 scripts/app_health_checker.py http://localhost:4499/
python3 scripts/app_health_checker.py https://wisecow.example.com/ --timeout 5
python3 scripts/app_health_checker.py http://localhost:4499/ --interval 10 --checks 5
```

It reports `UP` when the HTTP status matches the expected code (default
`200`), otherwise `DOWN`, with response time. Exit code `0` means up and `1`
means down.

## Repository structure

```text
.
├── Dockerfile
├── wisecow.sh
├── .github/workflows/ci-cd.yaml
├── k8s/
│   ├── namespace.yaml
│   ├── deployment.yaml
│   ├── service.yaml
│   ├── ingress.yaml
│   ├── cluster-issuer.yaml
│   └── kustomization.yaml
└── scripts/
    ├── system_health_monitor.sh
    └── app_health_checker.py
```

## Notes

- The original Wisecow source is from <https://github.com/nyrahul/wisecow>
  (Apache-2.0, see `LICENSE`).
- The container runs as a non-root user and drops all Linux capabilities in
  Kubernetes.
- TCP probes are used because Wisecow is a small netcat-based server; this
  checks that the port is accepting connections without depending on its
  minimal HTTP response format.
