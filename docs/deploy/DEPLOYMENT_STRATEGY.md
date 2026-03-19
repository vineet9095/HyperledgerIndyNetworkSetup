# Deployment Strategy: Terraform + CI/CD Pipeline vs Terraform Only

## Recommendation: **Terraform + GitHub Actions Pipeline**

---

## The Core Question

| Approach | Terraform Only | Terraform + Pipeline |
|----------|---------------|----------------------|
| Infrastructure | Terraform | Terraform |
| App deployment | Manual `kubectl apply` | GitHub Actions |
| Image builds | Manual `docker build/push` | Automated on push |
| Secret management | Manual rotation | Automated via CI |
| Rollback | Manual | One-click |
| Audit trail | Partial | Full |
| Team scalability | Hard | Easy |
| On-call risk | High (manual steps) | Low |

---

## Why NOT Terraform-Only

Terraform is excellent at **infrastructure** (clusters, networks, IAM, registries) but it is **not designed for application lifecycle management**:

- `kubectl_manifest` Terraform resources are fragile — they don't handle rollouts, readiness waits, or ordered pod restarts properly
- Running `terraform apply` to redeploy an app image means touching infrastructure state for every code change — dangerous
- No native support for building and pushing Docker images
- Terraform state can drift if a pod crashes and restarts with a new config
- **Genesis file chicken-and-egg problem**: Indy nodes need static IPs in genesis files *before* deploying — Terraform handles the IPs, the pipeline handles the genesis generation and deployment in the right order

---

## Why Terraform + GitHub Actions Pipeline

```
┌─────────────────────────────────────────────────────────┐
│                    Developer pushes code                  │
└─────────────────────┬───────────────────────────────────┘
                       │
          ┌────────────▼────────────┐
          │   GitHub Actions CI/CD   │
          │                          │
          │  1. Build Docker images  │
          │  2. Push to GCR/ECR      │
          │  3. Run tests            │
          │  4. Apply K8s manifests  │
          │  5. Verify rollout       │
          └────────────┬────────────┘
                       │
          ┌────────────▼────────────┐
          │      Terraform (IaC)     │
          │                          │
          │  - GKE/EKS cluster       │
          │  - VPC & networking       │
          │  - Static IPs            │
          │  - Container registry    │
          │  - Secret Manager        │
          │  - IAM/RBAC              │
          │  - Storage classes       │
          └─────────────────────────┘
```

**Separation of concerns:**
- Terraform = immutable infrastructure (changes rarely, dangerous if wrong)
- Pipeline = mutable application state (changes often, safe to re-run)

---

## Security Architecture (Both Plans)

```
Secrets Flow:
  .env (local dev)
      │
      ▼
  GCP Secret Manager / AWS Secrets Manager
      │
      ▼
  External Secrets Operator (K8s)
      │
      ▼
  Kubernetes Secrets (auto-synced)
      │
      ▼
  Pod environment variables (never in git)
```

**Key security principles:**
1. **Zero secrets in git** — `.env` never committed, secrets live in cloud secret managers
2. **Least-privilege IAM** — pipeline service account has only deploy permissions
3. **Network policies** — pods can only talk to their direct dependencies
4. **Private cluster** — API server not exposed to internet
5. **Image scanning** — Trivy scans images before push
6. **TLS everywhere** — cert-manager + Let's Encrypt for all ingress

---

## Indy Node Networking Challenge

Indy nodes currently use `hostNetwork: true` (Minikube workaround). On managed K8s this must change:

**Solution:** Each Indy node gets a **dedicated LoadBalancer Service** with a **static IP**.
Genesis files are generated with these static IPs **before** deploying nodes.

This is only possible with the Pipeline approach — Terraform allocates static IPs, pipeline reads them, generates genesis files, then deploys.

---

## Recommended Directory Structure

```
hyperledger-indy-v3/
├── terraform/
│   ├── gke/          # GKE infrastructure
│   ├── eks/          # EKS infrastructure
│   └── modules/      # Shared modules
├── k8s/
│   ├── base/         # Cloud-agnostic manifests (Kustomize base)
│   ├── overlays/
│   │   ├── gke/      # GKE-specific patches
│   │   └── eks/      # EKS-specific patches
│   └── scripts/      # Genesis generation, DID registration
├── .github/
│   └── workflows/
│       ├── deploy-gke.yml
│       └── deploy-eks.yml
└── docs/deploy/      # This directory
```
