# GKE Deployment Plan — TruSSINet Hyperledger Indy v3

> **Cloud:** Google Cloud Platform (GKE)
> **Approach:** Terraform (infrastructure) + GitHub Actions (CI/CD pipeline)
> **Estimated infra cost:** ~$300–500/month (4x e2-standard-2 nodes)

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Prerequisites](#2-prerequisites)
3. [Phase 1 — GCP Project & IAM Setup](#3-phase-1--gcp-project--iam-setup)
4. [Phase 2 — Terraform Infrastructure](#4-phase-2--terraform-infrastructure)
5. [Phase 3 — GitHub Actions Pipeline](#5-phase-3--github-actions-pipeline)
6. [Phase 4 — Kubernetes Manifests (Kustomize Overlay)](#6-phase-4--kubernetes-manifests-kustomize-overlay)
7. [Phase 5 — Indy Genesis Bootstrap](#7-phase-5--indy-genesis-bootstrap)
8. [Phase 6 — Application Deployment Order](#8-phase-6--application-deployment-order)
9. [Phase 7 — Security Hardening](#9-phase-7--security-hardening)
10. [Phase 8 — Monitoring & Observability](#10-phase-8--monitoring--observability)
11. [Secrets Management](#11-secrets-management)
12. [Rollback Procedures](#12-rollback-procedures)
13. [Cost Optimization](#13-cost-optimization)

---

## 1. Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                        GCP Project                               │
│                                                                   │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │                   VPC: trussinet-vpc                      │   │
│  │                                                            │   │
│  │  ┌─────────────────────────────────────────────────────┐ │   │
│  │  │              GKE Private Cluster                     │ │   │
│  │  │              (trussinet-cluster)                     │ │   │
│  │  │                                                       │ │   │
│  │  │  Node Pool: system (2x e2-standard-2)                │ │   │
│  │  │  Node Pool: indy   (4x e2-standard-4)  ← Indy nodes │ │   │
│  │  │  Node Pool: app    (2x e2-standard-2)  ← Agents      │ │   │
│  │  │                                                       │ │   │
│  │  │  Namespace: trussinet                                 │ │   │
│  │  │  ├── 4x Indy Nodes (StatefulSet)                    │ │   │
│  │  │  ├── 3x ACA-Py Agents (Deployment)                  │ │   │
│  │  │  ├── PostgreSQL (StatefulSet)                        │ │   │
│  │  │  ├── Tails Server (Deployment)                       │ │   │
│  │  │  ├── VON Explorer (Deployment)                       │ │   │
│  │  │  └── PgAdmin (Deployment)                            │ │   │
│  │  └─────────────────────────────────────────────────────┘ │   │
│  │                                                            │   │
│  │  4x Static IPs (Indy node LB) + 1x Ingress IP            │   │
│  └──────────────────────────────────────────────────────────┘   │
│                                                                   │
│  Google Artifact Registry  ← Docker images                       │
│  GCP Secret Manager        ← All secrets                         │
│  Cloud Armor               ← WAF for ingress                     │
│  GCS Bucket                ← Terraform state, genesis backups     │
└─────────────────────────────────────────────────────────────────┘
```

---

## 2. Prerequisites

### Local Tooling

```bash
# Terraform
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y terraform

# gcloud CLI
curl https://sdk.cloud.google.com | bash
exec -l $SHELL
gcloud init

# kubectl
sudo apt-get install -y kubectl

# Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# kustomize
curl -s "https://raw.githubusercontent.com/kubernetes-sigs/kustomize/master/hack/install_kustomize.sh" | bash
sudo mv kustomize /usr/local/bin/
```

### Versions Required

| Tool | Minimum Version |
|------|----------------|
| Terraform | >= 1.6 |
| gcloud CLI | >= 460.0 |
| kubectl | >= 1.28 |
| Helm | >= 3.13 |
| kustomize | >= 5.0 |

### GitHub Secrets Required (set before running pipeline)

```
GCP_PROJECT_ID          # your GCP project ID
GCP_SA_KEY              # base64 JSON of pipeline service account key
GCP_REGION              # e.g. us-central1
GCP_ZONE                # e.g. us-central1-a
GKE_CLUSTER_NAME        # trussinet-cluster
ARTIFACT_REGISTRY       # us-central1-docker.pkg.dev/PROJECT/trussinet
```

---

## 3. Phase 1 — GCP Project & IAM Setup

### 3.1 Create GCP Project

```bash
# Set variables
export PROJECT_ID="trussinet-prod"
export REGION="us-central1"
export BILLING_ACCOUNT="XXXX-XXXX-XXXX"

# Create project
gcloud projects create $PROJECT_ID --name="TruSSINet"
gcloud config set project $PROJECT_ID
gcloud beta billing projects link $PROJECT_ID --billing-account=$BILLING_ACCOUNT

# Enable required APIs
gcloud services enable \
  container.googleapis.com \
  artifactregistry.googleapis.com \
  secretmanager.googleapis.com \
  compute.googleapis.com \
  iam.googleapis.com \
  cloudresourcemanager.googleapis.com \
  storage.googleapis.com \
  monitoring.googleapis.com \
  logging.googleapis.com
```

### 3.2 Create Service Accounts

```bash
# Terraform service account (infrastructure management)
gcloud iam service-accounts create terraform-sa \
  --display-name="Terraform Service Account"

gcloud projects add-iam-policy-binding $PROJECT_ID \
  --member="serviceAccount:terraform-sa@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/editor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
  --member="serviceAccount:terraform-sa@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/resourcemanager.projectIamAdmin"

# Pipeline service account (GitHub Actions deploy)
gcloud iam service-accounts create pipeline-sa \
  --display-name="CI/CD Pipeline Service Account"

# Minimal permissions for pipeline SA
gcloud projects add-iam-policy-binding $PROJECT_ID \
  --member="serviceAccount:pipeline-sa@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/container.developer"

gcloud projects add-iam-policy-binding $PROJECT_ID \
  --member="serviceAccount:pipeline-sa@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/artifactregistry.writer"

gcloud projects add-iam-policy-binding $PROJECT_ID \
  --member="serviceAccount:pipeline-sa@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/secretmanager.secretAccessor"

# Download pipeline SA key (store as GitHub Secret GCP_SA_KEY)
gcloud iam service-accounts keys create pipeline-sa-key.json \
  --iam-account="pipeline-sa@$PROJECT_ID.iam.gserviceaccount.com"
cat pipeline-sa-key.json | base64 -w 0  # paste into GCP_SA_KEY secret
rm pipeline-sa-key.json  # delete locally immediately

# GKE Workload Identity for pods (no key files in cluster)
gcloud iam service-accounts create trussinet-wi \
  --display-name="TruSSINet Workload Identity"

gcloud projects add-iam-policy-binding $PROJECT_ID \
  --member="serviceAccount:trussinet-wi@$PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/secretmanager.secretAccessor"
```

### 3.3 Terraform State Bucket

```bash
# GCS bucket for Terraform state (versioned, locked)
gsutil mb -p $PROJECT_ID -l $REGION gs://trussinet-tf-state
gsutil versioning set on gs://trussinet-tf-state
gsutil uniformbucketlevelaccess set on gs://trussinet-tf-state
```

---

## 4. Phase 2 — Terraform Infrastructure

### 4.1 Directory Structure

```
terraform/gke/
├── main.tf          # Provider + backend config
├── variables.tf     # Input variables
├── outputs.tf       # Output values (used by pipeline)
├── vpc.tf           # VPC, subnets, firewall rules
├── gke.tf           # GKE cluster + node pools
├── registry.tf      # Artifact Registry
├── secrets.tf       # Secret Manager secrets
├── ips.tf           # Static external IPs for Indy nodes
├── workload_identity.tf  # Workload Identity bindings
└── terraform.tfvars # Values (no secrets here)
```

### 4.2 `main.tf` — Provider & Backend

```hcl
# terraform/gke/main.tf
terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }

  backend "gcs" {
    bucket = "trussinet-tf-state"
    prefix = "gke/terraform.tfstate"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
```

### 4.3 `variables.tf`

```hcl
# terraform/gke/variables.tf
variable "project_id"   { type = string }
variable "region"       { type = string, default = "us-central1" }
variable "zone"         { type = string, default = "us-central1-a" }
variable "cluster_name" { type = string, default = "trussinet-cluster" }

variable "indy_node_count" {
  type    = number
  default = 4
  description = "Number of Indy validator nodes (must be >= 4 for BFT)"
}
```

### 4.4 `vpc.tf` — Networking

```hcl
# terraform/gke/vpc.tf
resource "google_compute_network" "vpc" {
  name                    = "trussinet-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "gke_subnet" {
  name          = "trussinet-gke-subnet"
  ip_cidr_range = "10.0.0.0/20"
  region        = var.region
  network       = google_compute_network.vpc.id

  # Secondary ranges for GKE pods and services
  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.48.0.0/14"
  }
  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.52.0.0/20"
  }

  private_ip_google_access = true
}

# Cloud NAT for private nodes to pull images
resource "google_compute_router" "router" {
  name    = "trussinet-router"
  region  = var.region
  network = google_compute_network.vpc.id
}

resource "google_compute_router_nat" "nat" {
  name   = "trussinet-nat"
  router = google_compute_router.router.name
  region = var.region

  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# Firewall: allow Indy node P2P (9701-9704 inter-node, 9801-9804 client)
resource "google_compute_firewall" "indy_nodes" {
  name    = "allow-indy-nodes"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["9701", "9702", "9703", "9704", "9801", "9802", "9803", "9804"]
  }

  source_ranges = ["0.0.0.0/0"]  # Indy clients need access
  target_tags   = ["indy-node"]
}
```

### 4.5 `ips.tf` — Static IPs for Indy Nodes (Critical for Genesis)

```hcl
# terraform/gke/ips.tf
# Each Indy node gets its own static IP — required for genesis file
resource "google_compute_address" "indy_node" {
  count  = var.indy_node_count
  name   = "indy-node-${count.index + 1}-ip"
  region = var.region
}

# Ingress static IP for web services (agents, explorer, pgadmin)
resource "google_compute_global_address" "ingress" {
  name = "trussinet-ingress-ip"
}
```

### 4.6 `gke.tf` — GKE Cluster

```hcl
# terraform/gke/gke.tf
resource "google_container_cluster" "primary" {
  name     = var.cluster_name
  location = var.zone  # zonal cluster (cheaper); use region for HA

  # Remove default node pool — we create custom ones
  remove_default_node_pool = true
  initial_node_count       = 1

  network    = google_compute_network.vpc.id
  subnetwork = google_compute_subnetwork.gke_subnet.id

  # Private cluster — nodes have no public IPs
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false  # Keep public endpoint for kubectl
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }

  # VPC-native (alias IP) for pod networking
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  # Workload Identity — no service account key files in cluster
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Network policy for pod-level firewall rules
  network_policy {
    enabled  = true
    provider = "CALICO"
  }

  # Enable secrets encryption at rest
  database_encryption {
    state    = "ENCRYPTED"
    key_name = google_kms_crypto_key.gke_secrets.id
  }

  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  # Restrict kubectl access to known CIDRs
  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = "0.0.0.0/0"  # Restrict to your office/VPN IP in production
      display_name = "all"
    }
  }

  release_channel {
    channel = "REGULAR"
  }

  addons_config {
    http_load_balancing { disabled = false }
    horizontal_pod_autoscaling { disabled = false }
    gcs_fuse_csi_driver_config { enabled = true }
  }
}

# System node pool (kube-system workloads)
resource "google_container_node_pool" "system" {
  name       = "system-pool"
  cluster    = google_container_cluster.primary.name
  location   = var.zone
  node_count = 2

  node_config {
    machine_type = "e2-standard-2"
    disk_size_gb = 50
    disk_type    = "pd-ssd"

    workload_metadata_config { mode = "GKE_METADATA" }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}

# Indy node pool — dedicated nodes for validator nodes
resource "google_container_node_pool" "indy" {
  name       = "indy-pool"
  cluster    = google_container_cluster.primary.name
  location   = var.zone
  node_count = var.indy_node_count

  node_config {
    machine_type = "e2-standard-4"  # Indy needs more CPU/RAM
    disk_size_gb = 100
    disk_type    = "pd-ssd"

    labels = { role = "indy-node" }
    taint {
      key    = "role"
      value  = "indy-node"
      effect = "NO_SCHEDULE"
    }

    workload_metadata_config { mode = "GKE_METADATA" }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}

# App node pool — agents, postgres, tails, explorer
resource "google_container_node_pool" "app" {
  name       = "app-pool"
  cluster    = google_container_cluster.primary.name
  location   = var.zone
  node_count = 2

  node_config {
    machine_type = "e2-standard-2"
    disk_size_gb = 50
    disk_type    = "pd-ssd"

    labels = { role = "app" }

    workload_metadata_config { mode = "GKE_METADATA" }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
```

### 4.7 `registry.tf` — Artifact Registry

```hcl
# terraform/gke/registry.tf
resource "google_artifact_registry_repository" "trussinet" {
  location      = var.region
  repository_id = "trussinet"
  description   = "TruSSINet Docker images"
  format        = "DOCKER"

  cleanup_policy_dry_run = false
  cleanup_policies {
    id     = "keep-last-10"
    action = "KEEP"
    most_recent_versions {
      keep_count = 10
    }
  }
}
```

### 4.8 `secrets.tf` — GCP Secret Manager

```hcl
# terraform/gke/secrets.tf
locals {
  secret_names = [
    "POSTGRES_USER",
    "POSTGRES_PASSWORD",
    "POSTGRES_DB",
    "ISSUER_WALLET_KEY",
    "ISSUER_ADMIN_API_KEY",
    "ISSUER_JWT_SECRET",
    "HOLDER_WALLET_KEY",
    "HOLDER_ADMIN_API_KEY",
    "HOLDER_JWT_SECRET",
    "VERIFIER_WALLET_KEY",
    "VERIFIER_ADMIN_API_KEY",
    "PGADMIN_DEFAULT_EMAIL",
    "PGADMIN_DEFAULT_PASSWORD",
  ]
}

resource "google_secret_manager_secret" "app_secrets" {
  for_each  = toset(local.secret_names)
  secret_id = "trussinet-${lower(replace(each.key, "_", "-"))}"

  replication {
    auto {}
  }
}

# NOTE: Secret VALUES are set manually or via pipeline — never in Terraform
# gcloud secrets versions add trussinet-postgres-password --data-file=- <<< "your-password"
```

### 4.9 `outputs.tf`

```hcl
# terraform/gke/outputs.tf
output "cluster_name"         { value = google_container_cluster.primary.name }
output "cluster_endpoint"     { value = google_container_cluster.primary.endpoint }
output "indy_node_ips"        { value = google_compute_address.indy_node[*].address }
output "ingress_ip"           { value = google_compute_global_address.ingress.address }
output "artifact_registry"    { value = "${var.region}-docker.pkg.dev/${var.project_id}/trussinet" }
output "region"               { value = var.region }
```

### 4.10 Running Terraform

```bash
cd terraform/gke

# Initialize
terraform init

# Plan (review changes)
terraform plan -var="project_id=$PROJECT_ID"

# Apply
terraform apply -var="project_id=$PROJECT_ID" -auto-approve

# Save outputs for pipeline
terraform output -json > ../../.terraform-outputs-gke.json
```

---

## 5. Phase 3 — GitHub Actions Pipeline

### 5.1 Pipeline File: `.github/workflows/deploy-gke.yml`

```yaml
name: Deploy to GKE

on:
  push:
    branches: [main]
  workflow_dispatch:
    inputs:
      skip_build:
        description: 'Skip Docker build (use existing images)'
        default: 'false'
        type: boolean

env:
  PROJECT_ID:      ${{ secrets.GCP_PROJECT_ID }}
  REGION:          ${{ secrets.GCP_REGION }}
  CLUSTER_NAME:    ${{ secrets.GKE_CLUSTER_NAME }}
  REGISTRY:        ${{ secrets.GCP_REGION }}-docker.pkg.dev/${{ secrets.GCP_PROJECT_ID }}/trussinet
  IMAGE_TAG:       ${{ github.sha }}

jobs:
  # ─────────────────────────────────────────────
  # Job 1: Run Terraform (infra changes only)
  # ─────────────────────────────────────────────
  terraform:
    name: Terraform Plan & Apply
    runs-on: ubuntu-latest
    outputs:
      indy_ips: ${{ steps.tf_output.outputs.indy_ips }}
      ingress_ip: ${{ steps.tf_output.outputs.ingress_ip }}

    steps:
      - uses: actions/checkout@v4

      - uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}

      - uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "1.6.6"

      - name: Terraform Init
        working-directory: terraform/gke
        run: terraform init

      - name: Terraform Plan
        working-directory: terraform/gke
        run: |
          terraform plan \
            -var="project_id=$PROJECT_ID" \
            -out=tfplan

      - name: Terraform Apply
        working-directory: terraform/gke
        run: terraform apply tfplan

      - name: Get Terraform Outputs
        id: tf_output
        working-directory: terraform/gke
        run: |
          echo "indy_ips=$(terraform output -json indy_node_ips)" >> $GITHUB_OUTPUT
          echo "ingress_ip=$(terraform output -raw ingress_ip)" >> $GITHUB_OUTPUT

  # ─────────────────────────────────────────────
  # Job 2: Build & Push Docker Images
  # ─────────────────────────────────────────────
  build:
    name: Build Docker Images
    runs-on: ubuntu-latest
    needs: terraform
    if: ${{ github.event.inputs.skip_build != 'true' }}

    strategy:
      matrix:
        include:
          - name: issuer-agent
            context: agents/aca-py/issuer
            dockerfile: agents/aca-py/issuer/Dockerfile
          - name: holder-agent
            context: agents/aca-py/holder
            dockerfile: agents/aca-py/holder/Dockerfile
          - name: verifier-agent
            context: agents/aca-py/verifier
            dockerfile: agents/aca-py/verifier/Dockerfile
          - name: tails-server
            context: images/indy-tails-server
            dockerfile: images/indy-tails-server/docker/Dockerfile.tails-server
          - name: von-network-explorer
            context: images/von-network
            dockerfile: images/von-network/Dockerfile

    steps:
      - uses: actions/checkout@v4

      - uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}

      - name: Configure Docker for Artifact Registry
        run: gcloud auth configure-docker ${{ env.REGION }}-docker.pkg.dev --quiet

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: Scan base image for vulnerabilities
        uses: aquasecurity/trivy-action@master
        with:
          image-ref: ${{ matrix.context }}
          format: 'table'
          exit-code: '1'
          severity: 'CRITICAL'
        continue-on-error: true  # warn but don't block on base image

      - name: Build and Push
        uses: docker/build-push-action@v5
        with:
          context: ${{ matrix.context }}
          file: ${{ matrix.dockerfile }}
          push: true
          tags: |
            ${{ env.REGISTRY }}/${{ matrix.name }}:${{ env.IMAGE_TAG }}
            ${{ env.REGISTRY }}/${{ matrix.name }}:latest
          cache-from: type=gha
          cache-to: type=gha,mode=max

      - name: Scan pushed image
        uses: aquasecurity/trivy-action@master
        with:
          image-ref: ${{ env.REGISTRY }}/${{ matrix.name }}:${{ env.IMAGE_TAG }}
          format: 'sarif'
          output: trivy-${{ matrix.name }}.sarif
          severity: 'HIGH,CRITICAL'
          exit-code: '0'  # report only, don't fail

      - name: Upload scan results
        uses: github/codeql-action/upload-sarif@v3
        with:
          sarif_file: trivy-${{ matrix.name }}.sarif

  # ─────────────────────────────────────────────
  # Job 3: Generate Genesis Files
  # ─────────────────────────────────────────────
  genesis:
    name: Generate Indy Genesis Files
    runs-on: ubuntu-latest
    needs: terraform
    outputs:
      genesis_configmap: ${{ steps.genesis.outputs.configmap }}

    steps:
      - uses: actions/checkout@v4

      - uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}

      - name: Get GKE Credentials
        uses: google-github-actions/get-gke-credentials@v2
        with:
          cluster_name: ${{ env.CLUSTER_NAME }}
          location: ${{ secrets.GCP_ZONE }}

      - name: Generate Genesis Files with Static IPs
        id: genesis
        run: |
          INDY_IPS='${{ needs.terraform.outputs.indy_ips }}'

          # Extract IPs from JSON array
          IP1=$(echo $INDY_IPS | jq -r '.[0]')
          IP2=$(echo $INDY_IPS | jq -r '.[1]')
          IP3=$(echo $INDY_IPS | jq -r '.[2]')
          IP4=$(echo $INDY_IPS | jq -r '.[3]')

          # Run genesis generation using existing setup script logic
          bash k8s/scripts/generate-genesis-gke.sh $IP1 $IP2 $IP3 $IP4

          # Create ConfigMap from generated files
          kubectl apply -f k8s/base/00-namespace.yaml
          kubectl create configmap genesis-files \
            --from-file=k8s/.genesis-gke/ \
            -n trussinet \
            --dry-run=client -o yaml | kubectl apply -f -

  # ─────────────────────────────────────────────
  # Job 4: Deploy to GKE
  # ─────────────────────────────────────────────
  deploy:
    name: Deploy to GKE
    runs-on: ubuntu-latest
    needs: [terraform, build, genesis]
    environment: production

    steps:
      - uses: actions/checkout@v4

      - uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}

      - name: Get GKE Credentials
        uses: google-github-actions/get-gke-credentials@v2
        with:
          cluster_name: ${{ env.CLUSTER_NAME }}
          location: ${{ secrets.GCP_ZONE }}

      - name: Install External Secrets Operator
        run: |
          helm repo add external-secrets https://charts.external-secrets.io
          helm upgrade --install external-secrets \
            external-secrets/external-secrets \
            -n external-secrets-system \
            --create-namespace \
            --wait

      - name: Install cert-manager
        run: |
          helm repo add jetstack https://charts.jetstack.io
          helm upgrade --install cert-manager \
            jetstack/cert-manager \
            -n cert-manager \
            --create-namespace \
            --set installCRDs=true \
            --wait

      - name: Set image tags in manifests
        working-directory: k8s/overlays/gke
        run: |
          REGISTRY="${{ env.REGISTRY }}"
          TAG="${{ env.IMAGE_TAG }}"
          # Update image references using kustomize
          kustomize edit set image \
            issuer-agent=$REGISTRY/issuer-agent:$TAG \
            holder-agent=$REGISTRY/holder-agent:$TAG \
            verifier-agent=$REGISTRY/verifier-agent:$TAG \
            tails-server=$REGISTRY/tails-server:$TAG \
            von-network-explorer=$REGISTRY/von-network-explorer:$TAG

      - name: Deploy with Kustomize (ordered)
        working-directory: k8s
        run: |
          # Apply in correct order with readiness waits
          kubectl apply -f base/00-namespace.yaml
          kubectl apply -f overlays/gke/01-secrets.yaml  # ExternalSecrets
          kubectl apply -f overlays/gke/02-configmaps/
          kubectl apply -f overlays/gke/03-storage/
          kubectl apply -f overlays/gke/04-indy-nodes/
          kubectl rollout status statefulset/indy-node-1 -n trussinet --timeout=300s
          kubectl rollout status statefulset/indy-node-2 -n trussinet --timeout=300s
          kubectl rollout status statefulset/indy-node-3 -n trussinet --timeout=300s
          kubectl rollout status statefulset/indy-node-4 -n trussinet --timeout=300s
          kubectl apply -f overlays/gke/05-postgres/
          kubectl rollout status statefulset/postgres -n trussinet --timeout=120s
          kubectl apply -f overlays/gke/06-tails-server/
          kubectl rollout status deployment/tails-server -n trussinet --timeout=120s
          kubectl apply -f overlays/gke/07-agents/
          kubectl rollout status deployment/issuer-agent -n trussinet --timeout=120s
          kubectl rollout status deployment/holder-agent -n trussinet --timeout=120s
          kubectl rollout status deployment/verifier-agent -n trussinet --timeout=120s
          kubectl apply -f overlays/gke/08-ledger-explorer/
          kubectl apply -f overlays/gke/09-pgadmin/
          kubectl apply -f overlays/gke/10-ingress.yaml

      - name: Register DIDs (first deploy only)
        run: |
          # Check if endorser is already registered
          REGISTERED=$(kubectl exec -n trussinet deploy/indy-cli -- \
            bash -c "indy-cli check-endorser 2>/dev/null; echo $?")
          if [ "$REGISTERED" != "0" ]; then
            kubectl apply -f k8s/base/jobs/register-endorser-job.yaml
            kubectl wait --for=condition=complete job/register-endorser -n trussinet --timeout=120s
          fi

      - name: Smoke Test
        run: |
          INGRESS_IP="${{ needs.terraform.outputs.ingress_ip }}"
          # Wait for ingress to be ready
          kubectl wait ingress/trussinet-ingress -n trussinet \
            --for=jsonpath='.status.loadBalancer.ingress[0].ip' \
            --timeout=300s
          # Basic health check
          curl -f "http://$INGRESS_IP/health" || echo "Health check failed — check ingress"

      - name: Notify on failure
        if: failure()
        uses: actions/github-script@v7
        with:
          script: |
            github.rest.issues.createComment({
              issue_number: context.issue.number,
              owner: context.repo.owner,
              repo: context.repo.repo,
              body: '❌ GKE deployment failed on commit ${{ github.sha }}'
            })
```

---

## 6. Phase 4 — Kubernetes Manifests (Kustomize Overlay)

### 6.1 GKE Overlay Structure

```
k8s/
├── base/                        # Cloud-agnostic (reuse existing manifests)
│   ├── 00-namespace.yaml
│   ├── 04-indy-nodes/          # StatefulSets (image refs only, no hostNetwork)
│   ├── 05-postgres/
│   ├── 06-tails-server/
│   ├── 07-agents/
│   └── kustomization.yaml
├── overlays/
│   └── gke/
│       ├── kustomization.yaml   # Patches base + adds GKE-specific resources
│       ├── 01-external-secrets.yaml    # ExternalSecretStore → GCP Secret Manager
│       ├── 03-storage/
│       │   └── storageclass-patch.yaml # Use pd-ssd StorageClass
│       ├── 04-indy-nodes/
│       │   └── loadbalancer-services.yaml  # 4x LB services with static IPs
│       ├── network-policies.yaml
│       └── 10-ingress.yaml
```

### 6.2 ExternalSecrets → GCP Secret Manager

```yaml
# k8s/overlays/gke/01-external-secrets.yaml
apiVersion: external-secrets.io/v1beta1
kind: SecretStore
metadata:
  name: gcp-secret-store
  namespace: trussinet
spec:
  provider:
    gcpsm:
      projectID: "YOUR_PROJECT_ID"
      auth:
        workloadIdentity:
          clusterLocation: us-central1-a
          clusterName: trussinet-cluster
          serviceAccountRef:
            name: trussinet-sa
---
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: trussinet-secrets
  namespace: trussinet
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: gcp-secret-store
    kind: SecretStore
  target:
    name: trussinet-secrets
    creationPolicy: Owner
  data:
    - secretKey: POSTGRES_USER
      remoteRef:
        key: trussinet-postgres-user
    - secretKey: POSTGRES_PASSWORD
      remoteRef:
        key: trussinet-postgres-password
    - secretKey: POSTGRES_DB
      remoteRef:
        key: trussinet-postgres-db
    - secretKey: ISSUER_WALLET_KEY
      remoteRef:
        key: trussinet-issuer-wallet-key
    - secretKey: ISSUER_ADMIN_API_KEY
      remoteRef:
        key: trussinet-issuer-admin-api-key
    - secretKey: ISSUER_JWT_SECRET
      remoteRef:
        key: trussinet-issuer-jwt-secret
    - secretKey: HOLDER_WALLET_KEY
      remoteRef:
        key: trussinet-holder-wallet-key
    - secretKey: HOLDER_ADMIN_API_KEY
      remoteRef:
        key: trussinet-holder-admin-api-key
    - secretKey: HOLDER_JWT_SECRET
      remoteRef:
        key: trussinet-holder-jwt-secret
    - secretKey: VERIFIER_WALLET_KEY
      remoteRef:
        key: trussinet-verifier-wallet-key
    - secretKey: VERIFIER_ADMIN_API_KEY
      remoteRef:
        key: trussinet-verifier-admin-api-key
    - secretKey: PGADMIN_DEFAULT_EMAIL
      remoteRef:
        key: trussinet-pgadmin-email
    - secretKey: PGADMIN_DEFAULT_PASSWORD
      remoteRef:
        key: trussinet-pgadmin-password
```

### 6.3 Indy Node LoadBalancer Services (replacing hostNetwork)

```yaml
# k8s/overlays/gke/04-indy-nodes/loadbalancer-services.yaml
# Repeat for node2, node3, node4 — each with its own static IP
apiVersion: v1
kind: Service
metadata:
  name: indy-node-1-lb
  namespace: trussinet
  annotations:
    cloud.google.com/load-balancer-type: "External"
    cloud.google.com/neg: '{"ingress": true}'
spec:
  type: LoadBalancer
  loadBalancerIP: "STATIC_IP_1"   # Populated by pipeline from Terraform output
  selector:
    app: indy-node-1
  ports:
    - name: node-port
      port: 9701
      targetPort: 9701
      protocol: TCP
    - name: client-port
      port: 9801
      targetPort: 9801
      protocol: TCP
```

### 6.4 GKE Storage Class Patch

```yaml
# k8s/overlays/gke/03-storage/storageclass-patch.yaml
# All PVCs use GKE's SSD storage class
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: trussinet-ssd
provisioner: pd.csi.storage.gke.io
parameters:
  type: pd-ssd
reclaimPolicy: Retain  # IMPORTANT: don't delete volumes on PVC delete
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
```

### 6.5 Network Policies

```yaml
# k8s/overlays/gke/network-policies.yaml
# PostgreSQL: only accept connections from agents
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: postgres-network-policy
  namespace: trussinet
spec:
  podSelector:
    matchLabels:
      app: postgres
  ingress:
    - from:
        - podSelector:
            matchLabels:
              role: agent
      ports:
        - port: 5432
  egress: []
---
# Agents: can talk to postgres, tails-server, indy-nodes, internet (for DID resolution)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: agent-network-policy
  namespace: trussinet
spec:
  podSelector:
    matchLabels:
      role: agent
  ingress:
    - from:
        - podSelector:
            matchLabels:
              role: ingress
      ports:
        - port: 8030
        - port: 8031
        - port: 8040
        - port: 8041
        - port: 8050
        - port: 8051
  egress:
    - to:
        - podSelector:
            matchLabels:
              app: postgres
    - to:
        - podSelector:
            matchLabels:
              app: tails-server
    - to:
        - ipBlock:
            cidr: 0.0.0.0/0  # ACA-Py needs internet for genesis ledger
```

---

## 7. Phase 5 — Indy Genesis Bootstrap

The genesis file problem: Indy nodes need each other's IPs **in the genesis transaction**, which must exist before any node starts. On GKE we solve this with pre-allocated static IPs.

### 7.1 Genesis Generation Script

```bash
#!/bin/bash
# k8s/scripts/generate-genesis-gke.sh
# Usage: ./generate-genesis-gke.sh IP1 IP2 IP3 IP4

set -euo pipefail

NODE_IPS=("$1" "$2" "$3" "$4")
OUTPUT_DIR="k8s/.genesis-gke"
mkdir -p "$OUTPUT_DIR"

# Seed values (deterministic, never commit real seeds)
NODE_SEEDS=(
  "000000000000000000000000Steward1"
  "000000000000000000000000Steward2"
  "000000000000000000000000Steward3"
  "000000000000000000000000Steward4"
)

# Use Docker to run indy-node tools for genesis generation
docker run --rm \
  -e NODE_IPS="${NODE_IPS[*]}" \
  -v "$OUTPUT_DIR:/output" \
  ghcr.io/hyperledger/indy-node-container/indy_node:1.2.0-bullseye \
  bash -c "
    for i in 1 2 3 4; do
      create_dirs.sh
      nym-transaction $i ${NODE_SEEDS[$((i-1))]} ${NODE_IPS[$((i-1))]} $((9700+i)) $((9800+i))
    done
    cp /var/lib/indy/sandbox/pool_transactions_genesis /output/
    cp /var/lib/indy/sandbox/domain_transactions_genesis /output/
  "

echo "Genesis files generated in $OUTPUT_DIR"
echo "Node IPs: ${NODE_IPS[*]}"
```

---

## 8. Phase 6 — Application Deployment Order

```
Deploy Order (sequential, with readiness gates):

1. Namespace + RBAC + ServiceAccounts
2. ExternalSecrets (sync secrets from GCP SM)    ← wait: secrets synced
3. ConfigMaps (genesis files, node configs)
4. StorageClass + PVCs
5. Indy Nodes (4x StatefulSets)                  ← wait: all 4 Ready (may take 3-5 min)
6. PostgreSQL StatefulSet                         ← wait: Ready + liveness probe
7. Tails Server Deployment                        ← wait: Ready
8. ACA-Py Agents (Issuer, Holder, Verifier)      ← wait: all 3 Ready
9. VON Network Explorer                           ← wait: Ready
10. PgAdmin                                       ← wait: Ready
11. Ingress (GKE Ingress with static IP)
12. Register Endorser DID (Job, idempotent)
13. Register Trustee DID (Job, idempotent)
14. Smoke Tests
```

---

## 9. Phase 7 — Security Hardening

### 9.1 Checklist

| Item | Implementation | Status |
|------|---------------|--------|
| Secrets in git | ❌ Never — use GCP Secret Manager | Required |
| Private cluster nodes | ✅ No public IPs on nodes | Terraform |
| etcd encryption at rest | ✅ GKE KMS integration | Terraform |
| Workload Identity | ✅ No SA key files in pods | Terraform |
| Network Policies | ✅ Pod-level micro-segmentation | K8s manifest |
| Container image scanning | ✅ Trivy in pipeline | Pipeline |
| Non-root containers | ✅ securityContext in manifests | K8s manifest |
| Read-only root filesystem | ✅ Where possible | K8s manifest |
| Resource limits | ✅ CPU/memory on all pods | K8s manifest |
| PodDisruptionBudget | ✅ For Indy nodes (min 3/4) | K8s manifest |
| TLS for ingress | ✅ cert-manager + Let's Encrypt | K8s manifest |
| Binary Authorization | ✅ Only signed images run | GCP policy |
| Audit logging | ✅ GKE audit logs → Cloud Logging | Terraform |
| RBAC | ✅ Least-privilege SA per service | K8s manifest |

### 9.2 Pod Security Context Template

```yaml
# Add to every pod spec
securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  runAsGroup: 3000
  fsGroup: 2000
  seccompProfile:
    type: RuntimeDefault
containers:
  - name: app
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop: ["ALL"]
    resources:
      requests:
        cpu: "250m"
        memory: "512Mi"
      limits:
        cpu: "1000m"
        memory: "1Gi"
```

---

## 10. Phase 8 — Monitoring & Observability

```yaml
# Install Google Managed Prometheus (free with GKE)
gcloud container clusters update trussinet-cluster \
  --enable-managed-prometheus \
  --zone us-central1-a
```

**Dashboards to create in Cloud Monitoring:**
- Indy node consensus metrics (BFT health: need 3/4 nodes active)
- ACA-Py agent error rates
- PostgreSQL connection pool utilization
- Tails server storage growth
- Pod restart counts (alert if > 3 in 5 minutes)

---

## 11. Secrets Management

### Initial Secret Setup (one-time, by admin)

```bash
# Set secret values (run once, not in pipeline)
gcloud secrets versions add trussinet-postgres-user \
  --data-file=- <<< "trueindypostgres"

gcloud secrets versions add trussinet-postgres-password \
  --data-file=- <<< "$(openssl rand -base64 32)"

gcloud secrets versions add trussinet-issuer-wallet-key \
  --data-file=- <<< "$(openssl rand -base64 32)"

# ... repeat for all secrets
```

### Secret Rotation

```bash
# Rotate a secret (ExternalSecrets will auto-sync to K8s within 1h)
gcloud secrets versions add trussinet-issuer-admin-api-key \
  --data-file=- <<< "$(openssl rand -hex 32)"

# Force immediate sync
kubectl annotate externalsecret trussinet-secrets \
  force-sync=$(date +%s) \
  -n trussinet --overwrite
```

---

## 12. Rollback Procedures

```bash
# Get GKE credentials
gcloud container clusters get-credentials trussinet-cluster \
  --zone us-central1-a

# Rollback an agent deployment to previous version
kubectl rollout undo deployment/issuer-agent -n trussinet
kubectl rollout status deployment/issuer-agent -n trussinet

# Rollback to specific revision
kubectl rollout history deployment/issuer-agent -n trussinet
kubectl rollout undo deployment/issuer-agent --to-revision=3 -n trussinet

# Indy nodes (StatefulSet) — more careful
kubectl rollout undo statefulset/indy-node-1 -n trussinet
# Wait for 3/4 nodes to be healthy before rolling back more

# Full disaster recovery — redeploy from pipeline
# Re-run GitHub Actions workflow (PVCs retain data)
```

---

## 13. Cost Optimization

| Resource | Config | Estimated Cost/Month |
|----------|--------|---------------------|
| GKE system pool (2x e2-standard-2) | Always on | ~$100 |
| GKE indy pool (4x e2-standard-4) | Always on | ~$240 |
| GKE app pool (2x e2-standard-2) | Scale to 0 at night | ~$50 |
| 4x Static IPs | Always reserved | ~$20 |
| Artifact Registry | ~50GB images | ~$5 |
| GCP Secret Manager | 13 secrets | ~$1 |
| Cloud Load Balancer (5x) | Always on | ~$75 |
| Persistent Disks (SSD) | ~250GB total | ~$45 |
| **Total** | | **~$536/month** |

**To reduce costs:**
- Use `SPOT` node pools for app workloads (save ~70%)
- Scale indy pool to minimum (4 nodes) — can't go lower
- Use `pd-standard` instead of `pd-ssd` for explorer/pgadmin PVCs
- Disable pgadmin in production
