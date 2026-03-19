# TruSSINet — GKE Deployment

Full automated deployment of Hyperledger Indy v3 + ACA-Py to Google Kubernetes Engine.

## Directory Structure

```
gke-deployment/
├── terraform/              # GCP infrastructure (run once or on infra changes)
│   ├── main.tf             # Provider + GCS backend
│   ├── variables.tf
│   ├── outputs.tf
│   ├── vpc.tf              # VPC, subnets, NAT, firewall
│   ├── gke.tf              # GKE cluster + 3 node pools
│   ├── ips.tf              # 4 static IPs for Indy nodes + 1 ingress IP
│   ├── kms.tf              # KMS key for etcd secrets encryption
│   ├── registry.tf         # Artifact Registry
│   ├── secrets.tf          # Secret Manager secret resources
│   ├── workload_identity.tf# GCP SA + Workload Identity bindings
│   └── terraform.tfvars.example
├── k8s/
│   ├── base/
│   │   └── 00-namespace.yaml   # Namespace + ServiceAccount + RBAC
│   ├── overlays/gke/
│   │   ├── kustomization.yaml          # Patches base manifests for GKE
│   │   ├── 01-external-secrets.yaml    # GCP Secret Manager → K8s Secrets
│   │   ├── 03-storage/storageclass.yaml
│   │   ├── 04-indy-nodes/loadbalancer-services.yaml
│   │   ├── network-policies.yaml
│   │   └── 10-ingress.yaml
│   └── scripts/
│       ├── generate-genesis-gke.sh     # Genesis file generation
│       └── register-endorser-job.yaml
└── .github/workflows/
    └── deploy-gke.yml      # Full CI/CD pipeline
```

## Prerequisites

See [GKE_DEPLOYMENT_PLAN.md](../docs/deploy/GKE_DEPLOYMENT_PLAN.md) Phase 1 for:
- GCP project setup
- API enablement
- Service account creation
- Terraform state bucket

## Required GitHub Secrets

| Secret | Description |
|--------|-------------|
| `GCP_PROJECT_ID` | Your GCP project ID |
| `GCP_SA_KEY` | Base64 JSON of pipeline service account key |
| `GCP_REGION` | e.g. `us-central1` |
| `GCP_ZONE` | e.g. `us-central1-a` |
| `GKE_CLUSTER_NAME` | `trussinet-cluster` |

## One-time Setup

```bash
# 1. Copy and fill in terraform vars
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Edit terraform.tfvars with your project ID

# 2. Init and apply Terraform
cd terraform
terraform init
terraform apply

# 3. Set secret values in GCP Secret Manager (never in git)
gcloud secrets versions add trussinet-postgres-password \
  --data-file=- <<< "$(openssl rand -base64 32)"
# ... repeat for all secrets in secrets.tf
```

## Deploying

Push to `main` branch — the GitHub Actions pipeline runs automatically:

1. **Terraform** — provisions/updates GCP infrastructure
2. **Build** — builds 5 Docker images and pushes to Artifact Registry
3. **Genesis** — generates Indy genesis files with static IPs
4. **Deploy** — applies K8s manifests in dependency order

Or trigger manually via **Actions → Deploy to GKE → Run workflow**.

## Useful Commands

```bash
# Get cluster credentials
gcloud container clusters get-credentials trussinet-cluster \
  --zone us-central1-a --project YOUR_PROJECT_ID

# Watch pod status
kubectl get pods -n trussinet -w

# Check secret sync
kubectl get externalsecret -n trussinet

# View ingress IP
kubectl get ingress -n trussinet

# Rollback an agent
kubectl rollout undo deployment/issuer-agent -n trussinet
```
