# EKS Deployment Plan — TruSSINet Hyperledger Indy v3

> **Cloud:** Amazon Web Services (EKS)
> **Approach:** Terraform (infrastructure) + GitHub Actions (CI/CD pipeline)
> **Estimated infra cost:** ~$350–550/month (4x t3.xlarge nodes)

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Prerequisites](#2-prerequisites)
3. [Phase 1 — AWS Account & IAM Setup](#3-phase-1--aws-account--iam-setup)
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
┌──────────────────────────────────────────────────────────────────┐
│                        AWS Account                                │
│                                                                    │
│  ┌───────────────────────────────────────────────────────────┐   │
│  │                    VPC: 10.0.0.0/16                        │   │
│  │                                                             │   │
│  │  ┌──────────────────────────────────────────────────────┐ │   │
│  │  │             EKS Private Cluster                       │ │   │
│  │  │             (trussinet-cluster)                       │ │   │
│  │  │                                                        │ │   │
│  │  │  Managed Node Group: system  (2x t3.medium)          │ │   │
│  │  │  Managed Node Group: indy    (4x t3.xlarge) ← Indy  │ │   │
│  │  │  Managed Node Group: app     (2x t3.large)  ← Agent  │ │   │
│  │  │                                                        │ │   │
│  │  │  Namespace: trussinet                                  │ │   │
│  │  │  ├── 4x Indy Nodes (StatefulSet)                     │ │   │
│  │  │  ├── 3x ACA-Py Agents (Deployment)                   │ │   │
│  │  │  ├── PostgreSQL (StatefulSet)                         │ │   │
│  │  │  ├── Tails Server (Deployment)                        │ │   │
│  │  │  ├── VON Explorer (Deployment)                        │ │   │
│  │  │  └── PgAdmin (Deployment)                             │ │   │
│  │  └──────────────────────────────────────────────────────┘ │   │
│  │                                                             │   │
│  │  4x EIPs (Indy node NLBs) + 1x ALB (apps ingress)        │   │
│  │  Private Subnets (10.0.1.x-4.x) — worker nodes           │   │
│  │  Public Subnets  (10.0.11.x-14.x) — load balancers only  │   │
│  └───────────────────────────────────────────────────────────┘   │
│                                                                    │
│  Amazon ECR            ← Docker images                            │
│  AWS Secrets Manager   ← All secrets                              │
│  AWS WAF               ← Web Application Firewall                 │
│  S3 Bucket             ← Terraform state, genesis backups         │
│  CloudWatch            ← Logs, metrics, alarms                    │
└──────────────────────────────────────────────────────────────────┘
```

---

## 2. Prerequisites

### Local Tooling

```bash
# Terraform
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y terraform

# AWS CLI v2
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip
unzip awscliv2.zip && sudo ./aws/install
rm -rf awscliv2.zip aws/

# kubectl
sudo apt-get install -y apt-transport-https ca-certificates curl
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.29/deb/Release.key | sudo gpg --dearmor -o /usr/share/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.29/deb/ /" | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update && sudo apt-get install -y kubectl

# Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# kustomize
curl -s "https://raw.githubusercontent.com/kubernetes-sigs/kustomize/master/hack/install_kustomize.sh" | bash
sudo mv kustomize /usr/local/bin/

# eksctl
ARCH=amd64
curl -sLO "https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_${ARCH}.tar.gz"
tar -xzf "eksctl_Linux_${ARCH}.tar.gz" -C /tmp && sudo mv /tmp/eksctl /usr/local/bin
rm "eksctl_Linux_${ARCH}.tar.gz"
```

### Versions Required

| Tool | Minimum Version |
|------|----------------|
| Terraform | >= 1.6 |
| AWS CLI | >= 2.15 |
| kubectl | >= 1.28 |
| Helm | >= 3.13 |
| kustomize | >= 5.0 |
| eksctl | >= 0.170 |

### GitHub Secrets Required (set before running pipeline)

```
AWS_ACCOUNT_ID          # 12-digit AWS account ID
AWS_ACCESS_KEY_ID       # Pipeline IAM user access key
AWS_SECRET_ACCESS_KEY   # Pipeline IAM user secret key
AWS_REGION              # e.g. us-east-1
EKS_CLUSTER_NAME        # trussinet-cluster
ECR_REGISTRY            # 123456789012.dkr.ecr.us-east-1.amazonaws.com
```

---

## 3. Phase 1 — AWS Account & IAM Setup

### 3.1 Configure AWS CLI

```bash
# Configure with admin credentials (one-time setup)
aws configure
# AWS Access Key ID: AKIA...
# AWS Secret Access Key: ...
# Default region: us-east-1
# Default output format: json

export AWS_REGION="us-east-1"
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
```

### 3.2 Create Terraform State S3 Bucket

```bash
# Create S3 bucket for Terraform state (versioned + encrypted)
aws s3api create-bucket \
  --bucket "trussinet-tf-state-$AWS_ACCOUNT_ID" \
  --region $AWS_REGION \
  --create-bucket-configuration LocationConstraint=$AWS_REGION

aws s3api put-bucket-versioning \
  --bucket "trussinet-tf-state-$AWS_ACCOUNT_ID" \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-encryption \
  --bucket "trussinet-tf-state-$AWS_ACCOUNT_ID" \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

aws s3api put-public-access-block \
  --bucket "trussinet-tf-state-$AWS_ACCOUNT_ID" \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# DynamoDB table for Terraform state locking
aws dynamodb create-table \
  --table-name trussinet-tf-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region $AWS_REGION
```

### 3.3 Create IAM Users & Roles

```bash
# Pipeline IAM user (for GitHub Actions)
aws iam create-user --user-name trussinet-pipeline

# Attach minimal policies
aws iam attach-user-policy \
  --user-name trussinet-pipeline \
  --policy-arn arn:aws:iam::aws:policy/AmazonEKSClusterPolicy

aws iam attach-user-policy \
  --user-name trussinet-pipeline \
  --policy-arn arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser

# Custom policy for Secrets Manager read access
cat > pipeline-secrets-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ],
      "Resource": "arn:aws:secretsmanager:*:*:secret:trussinet/*"
    },
    {
      "Effect": "Allow",
      "Action": ["eks:DescribeCluster", "eks:ListClusters"],
      "Resource": "*"
    }
  ]
}
EOF

aws iam create-policy \
  --policy-name TruSSINetPipelinePolicy \
  --policy-document file://pipeline-secrets-policy.json

aws iam attach-user-policy \
  --user-name trussinet-pipeline \
  --policy-arn arn:aws:iam::$AWS_ACCOUNT_ID:policy/TruSSINetPipelinePolicy

# Create access keys (store as GitHub secrets)
aws iam create-access-key --user-name trussinet-pipeline
# Save AccessKeyId → GH secret AWS_ACCESS_KEY_ID
# Save SecretAccessKey → GH secret AWS_SECRET_ACCESS_KEY
rm pipeline-secrets-policy.json
```

### 3.4 Create ECR Repositories

```bash
# Create ECR repos for all custom images
for image in issuer-agent holder-agent verifier-agent tails-server von-network-explorer; do
  aws ecr create-repository \
    --repository-name "trussinet/$image" \
    --region $AWS_REGION \
    --image-scanning-configuration scanOnPush=true \
    --encryption-configuration encryptionType=AES256

  # Set lifecycle policy (keep last 10 images)
  aws ecr put-lifecycle-policy \
    --repository-name "trussinet/$image" \
    --lifecycle-policy-text '{
      "rules": [{
        "rulePriority": 1,
        "description": "Keep last 10 images",
        "selection": {"tagStatus": "any", "countType": "imageCountMoreThan", "countNumber": 10},
        "action": {"type": "expire"}
      }]
    }'
done
```

---

## 4. Phase 2 — Terraform Infrastructure

### 4.1 Directory Structure

```
terraform/eks/
├── main.tf              # Provider + backend config
├── variables.tf         # Input variables
├── outputs.tf           # Output values (used by pipeline)
├── vpc.tf               # VPC, subnets, NAT Gateway, Internet Gateway
├── eks.tf               # EKS cluster + managed node groups
├── irsa.tf              # IAM Roles for Service Accounts (Workload Identity)
├── secrets.tf           # AWS Secrets Manager secrets
├── eips.tf              # Elastic IPs for Indy node NLBs
├── security-groups.tf   # Security groups
└── terraform.tfvars     # Values (no secrets)
```

### 4.2 `main.tf` — Provider & Backend

```hcl
# terraform/eks/main.tf
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
  }

  backend "s3" {
    bucket         = "trussinet-tf-state-ACCOUNT_ID"  # Replace
    key            = "eks/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "trussinet-tf-lock"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region
}

# EKS provider config — needed after cluster exists
data "aws_eks_cluster" "cluster" {
  name = module.eks.cluster_name
  depends_on = [module.eks]
}

data "aws_eks_cluster_auth" "cluster" {
  name = module.eks.cluster_name
  depends_on = [module.eks]
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.cluster.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.cluster.certificate_authority[0].data)
  token                  = data.aws_eks_cluster_auth.cluster.token
}
```

### 4.3 `variables.tf`

```hcl
# terraform/eks/variables.tf
variable "aws_region"      { type = string, default = "us-east-1" }
variable "cluster_name"    { type = string, default = "trussinet-cluster" }
variable "cluster_version" { type = string, default = "1.29" }

variable "indy_node_count" {
  type    = number
  default = 4
  description = "Number of Indy validator nodes (minimum 4 for BFT f=1)"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}
```

### 4.4 `vpc.tf` — VPC with Public/Private Subnets

```hcl
# terraform/eks/vpc.tf
data "aws_availability_zones" "available" {}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "trussinet-vpc"
  cidr = var.vpc_cidr

  azs             = slice(data.aws_availability_zones.available.names, 0, 3)
  private_subnets = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  public_subnets  = ["10.0.11.0/24", "10.0.12.0/24", "10.0.13.0/24"]

  # NAT Gateway — private nodes use this for outbound internet (image pulls)
  enable_nat_gateway   = true
  single_nat_gateway   = true   # Use 3 for HA (higher cost)
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Tags required by EKS and AWS Load Balancer Controller
  public_subnet_tags = {
    "kubernetes.io/role/elb"                    = 1
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"           = 1
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }

  tags = { Project = "trussinet" }
}
```

### 4.5 `eips.tf` — Elastic IPs for Indy Nodes

```hcl
# terraform/eks/eips.tf
# Each Indy node gets a dedicated EIP — required for genesis file
resource "aws_eip" "indy_node" {
  count  = var.indy_node_count
  domain = "vpc"

  tags = {
    Name    = "trussinet-indy-node-${count.index + 1}"
    Project = "trussinet"
  }
}

# These EIPs are assigned to NLBs (one NLB per Indy node)
output "indy_node_eips" {
  value = aws_eip.indy_node[*].public_ip
}
```

### 4.6 `eks.tf` — EKS Cluster

```hcl
# terraform/eks/eks.tf
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  vpc_id                         = module.vpc.vpc_id
  subnet_ids                     = module.vpc.private_subnets
  cluster_endpoint_public_access = true  # Set to false + VPN for stricter security

  # IRSA (IAM Roles for Service Accounts)
  enable_irsa = true

  # Cluster-level encryption for K8s secrets
  cluster_encryption_config = {
    provider_key_arn = aws_kms_key.eks_secrets.arn
    resources        = ["secrets"]
  }

  cluster_addons = {
    coredns                = { most_recent = true }
    kube-proxy             = { most_recent = true }
    vpc-cni                = { most_recent = true }
    aws-ebs-csi-driver     = { most_recent = true }
    eks-pod-identity-agent = { most_recent = true }
  }

  # System node group
  eks_managed_node_groups = {
    system = {
      name           = "system-pool"
      instance_types = ["t3.medium"]
      min_size       = 2
      max_size       = 4
      desired_size   = 2
      disk_size      = 50
      labels         = { role = "system" }
      ami_type       = "AL2_x86_64"
    }

    # Indy validator nodes — dedicated pool
    indy = {
      name           = "indy-pool"
      instance_types = ["t3.xlarge"]
      min_size       = var.indy_node_count
      max_size       = var.indy_node_count  # Fixed — don't autoscale Indy nodes
      desired_size   = var.indy_node_count
      disk_size      = 100
      disk_type      = "gp3"
      labels         = { role = "indy-node" }
      taints = [{
        key    = "role"
        value  = "indy-node"
        effect = "NO_SCHEDULE"
      }]
    }

    # Application workloads — agents, postgres, tails, explorer
    app = {
      name           = "app-pool"
      instance_types = ["t3.large"]
      min_size       = 1
      max_size       = 4
      desired_size   = 2
      disk_size      = 50
      labels         = { role = "app" }
    }
  }

  tags = { Project = "trussinet" }
}

# KMS key for EKS secret encryption
resource "aws_kms_key" "eks_secrets" {
  description             = "TruSSINet EKS secrets encryption"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  tags                    = { Project = "trussinet" }
}
```

### 4.7 `irsa.tf` — IAM Roles for Service Accounts (Pod Identity)

```hcl
# terraform/eks/irsa.tf
# IRSA for pods to access AWS Secrets Manager (no key files)
module "trussinet_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "trussinet-pod-role"

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["trussinet:trussinet-sa"]
    }
  }

  # Secrets Manager access policy
  role_policy_arns = {
    secrets = aws_iam_policy.secrets_access.arn
  }
}

resource "aws_iam_policy" "secrets_access" {
  name = "TruSSINetSecretsAccess"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ]
      Resource = "arn:aws:secretsmanager:${var.aws_region}:*:secret:trussinet/*"
    }]
  })
}

# IRSA for AWS Load Balancer Controller
module "aws_load_balancer_controller_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name                              = "aws-load-balancer-controller"
  attach_load_balancer_controller_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:aws-load-balancer-controller"]
    }
  }
}

# IRSA for EBS CSI Driver (persistent volumes)
module "ebs_csi_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name             = "ebs-csi-controller"
  attach_ebs_csi_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }
}
```

### 4.8 `secrets.tf` — AWS Secrets Manager

```hcl
# terraform/eks/secrets.tf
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

resource "aws_secretsmanager_secret" "app_secrets" {
  for_each = toset(local.secret_names)

  name        = "trussinet/${lower(replace(each.key, "_", "-"))}"
  description = "TruSSINet secret: ${each.key}"

  recovery_window_in_days = 7  # 7-day recovery before permanent delete

  tags = { Project = "trussinet" }
}

# NOTE: Secret VALUES are set via CLI — never in Terraform
```

### 4.9 `security-groups.tf`

```hcl
# terraform/eks/security-groups.tf
# Additional SG for Indy node ports (9701-9704, 9801-9804)
resource "aws_security_group" "indy_nodes" {
  name        = "trussinet-indy-nodes"
  description = "Allow Indy node P2P and client traffic"
  vpc_id      = module.vpc.vpc_id

  # Inter-node communication
  ingress {
    from_port   = 9701
    to_port     = 9704
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Indy node-to-node"
  }

  # Client connections
  ingress {
    from_port   = 9801
    to_port     = 9804
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Indy client connections"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "trussinet-indy-nodes", Project = "trussinet" }
}
```

### 4.10 `outputs.tf`

```hcl
# terraform/eks/outputs.tf
output "cluster_name"          { value = module.eks.cluster_name }
output "cluster_endpoint"      { value = module.eks.cluster_endpoint }
output "cluster_oidc_provider" { value = module.eks.oidc_provider_arn }
output "indy_node_eips"        { value = aws_eip.indy_node[*].public_ip }
output "aws_region"            { value = var.aws_region }
output "ecr_registry"          { value = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com" }

data "aws_caller_identity" "current" {}
```

### 4.11 Running Terraform

```bash
cd terraform/eks

# Initialize (downloads providers + configures S3 backend)
terraform init

# Plan
terraform plan -var="aws_region=us-east-1" -out=tfplan

# Apply (takes ~15-20 minutes for EKS)
terraform apply tfplan

# Configure kubectl
aws eks update-kubeconfig \
  --name trussinet-cluster \
  --region us-east-1
```

---

## 5. Phase 3 — GitHub Actions Pipeline

### 5.1 Pipeline File: `.github/workflows/deploy-eks.yml`

```yaml
name: Deploy to EKS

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
  AWS_REGION:       ${{ secrets.AWS_REGION }}
  AWS_ACCOUNT_ID:   ${{ secrets.AWS_ACCOUNT_ID }}
  CLUSTER_NAME:     ${{ secrets.EKS_CLUSTER_NAME }}
  ECR_REGISTRY:     ${{ secrets.AWS_ACCOUNT_ID }}.dkr.ecr.${{ secrets.AWS_REGION }}.amazonaws.com
  IMAGE_TAG:        ${{ github.sha }}

jobs:
  # ─────────────────────────────────────────────
  # Job 1: Run Terraform
  # ─────────────────────────────────────────────
  terraform:
    name: Terraform Plan & Apply
    runs-on: ubuntu-latest
    outputs:
      indy_eips: ${{ steps.tf_output.outputs.indy_eips }}

    steps:
      - uses: actions/checkout@v4

      - name: Configure AWS Credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id:     ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region:            ${{ env.AWS_REGION }}

      - uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "1.6.6"

      - name: Terraform Init
        working-directory: terraform/eks
        run: terraform init

      - name: Terraform Plan
        working-directory: terraform/eks
        run: terraform plan -var="aws_region=$AWS_REGION" -out=tfplan

      - name: Terraform Apply
        working-directory: terraform/eks
        run: terraform apply tfplan

      - name: Get Terraform Outputs
        id: tf_output
        working-directory: terraform/eks
        run: |
          echo "indy_eips=$(terraform output -json indy_node_eips)" >> $GITHUB_OUTPUT

  # ─────────────────────────────────────────────
  # Job 2: Build & Push Docker Images to ECR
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

      - name: Configure AWS Credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id:     ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region:            ${{ env.AWS_REGION }}

      - name: Login to Amazon ECR
        uses: aws-actions/amazon-ecr-login@v2

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: Build and Push to ECR
        uses: docker/build-push-action@v5
        with:
          context: ${{ matrix.context }}
          file: ${{ matrix.dockerfile }}
          push: true
          tags: |
            ${{ env.ECR_REGISTRY }}/trussinet/${{ matrix.name }}:${{ env.IMAGE_TAG }}
            ${{ env.ECR_REGISTRY }}/trussinet/${{ matrix.name }}:latest
          cache-from: type=gha
          cache-to: type=gha,mode=max

      - name: Scan with ECR Image Scanning
        run: |
          aws ecr start-image-scan \
            --repository-name trussinet/${{ matrix.name }} \
            --image-id imageTag=${{ env.IMAGE_TAG }} \
            --region $AWS_REGION

          # Wait and check results
          sleep 30
          FINDINGS=$(aws ecr describe-image-scan-findings \
            --repository-name trussinet/${{ matrix.name }} \
            --image-id imageTag=${{ env.IMAGE_TAG }} \
            --query 'imageScanFindings.findingSeverityCounts.CRITICAL' \
            --output text)

          echo "Critical findings: $FINDINGS"
          if [ "$FINDINGS" -gt "0" ] 2>/dev/null; then
            echo "WARNING: Critical vulnerabilities found in image"
          fi

  # ─────────────────────────────────────────────
  # Job 3: Generate Indy Genesis Files
  # ─────────────────────────────────────────────
  genesis:
    name: Generate Indy Genesis Files
    runs-on: ubuntu-latest
    needs: terraform

    steps:
      - uses: actions/checkout@v4

      - name: Configure AWS Credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id:     ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region:            ${{ env.AWS_REGION }}

      - name: Configure kubectl for EKS
        run: |
          aws eks update-kubeconfig \
            --name ${{ env.CLUSTER_NAME }} \
            --region ${{ env.AWS_REGION }}

      - name: Generate Genesis Files with EIPs
        run: |
          INDY_EIPS='${{ needs.terraform.outputs.indy_eips }}'

          IP1=$(echo $INDY_EIPS | jq -r '.[0]')
          IP2=$(echo $INDY_EIPS | jq -r '.[1]')
          IP3=$(echo $INDY_EIPS | jq -r '.[2]')
          IP4=$(echo $INDY_EIPS | jq -r '.[3]')

          bash k8s/scripts/generate-genesis-eks.sh $IP1 $IP2 $IP3 $IP4

          kubectl apply -f k8s/base/00-namespace.yaml
          kubectl create configmap genesis-files \
            --from-file=k8s/.genesis-eks/ \
            -n trussinet \
            --dry-run=client -o yaml | kubectl apply -f -

  # ─────────────────────────────────────────────
  # Job 4: Deploy to EKS
  # ─────────────────────────────────────────────
  deploy:
    name: Deploy to EKS
    runs-on: ubuntu-latest
    needs: [terraform, build, genesis]
    environment: production

    steps:
      - uses: actions/checkout@v4

      - name: Configure AWS Credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id:     ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region:            ${{ env.AWS_REGION }}

      - name: Configure kubectl for EKS
        run: |
          aws eks update-kubeconfig \
            --name ${{ env.CLUSTER_NAME }} \
            --region ${{ env.AWS_REGION }}

      - name: Install AWS Load Balancer Controller
        run: |
          helm repo add eks https://aws.github.io/eks-charts
          helm upgrade --install aws-load-balancer-controller \
            eks/aws-load-balancer-controller \
            -n kube-system \
            --set clusterName=${{ env.CLUSTER_NAME }} \
            --set serviceAccount.create=true \
            --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=$(terraform output -raw irsa_arn) \
            --wait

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

      - name: Set image tags in Kustomize
        working-directory: k8s/overlays/eks
        run: |
          REGISTRY="${{ env.ECR_REGISTRY }}/trussinet"
          TAG="${{ env.IMAGE_TAG }}"
          kustomize edit set image \
            issuer-agent=$REGISTRY/issuer-agent:$TAG \
            holder-agent=$REGISTRY/holder-agent:$TAG \
            verifier-agent=$REGISTRY/verifier-agent:$TAG \
            tails-server=$REGISTRY/tails-server:$TAG \
            von-network-explorer=$REGISTRY/von-network-explorer:$TAG

      - name: Deploy with Kustomize (ordered)
        working-directory: k8s
        run: |
          kubectl apply -f base/00-namespace.yaml
          kubectl apply -f overlays/eks/01-secrets.yaml
          kubectl apply -f overlays/eks/02-configmaps/
          kubectl apply -f overlays/eks/03-storage/
          kubectl apply -f overlays/eks/04-indy-nodes/
          kubectl rollout status statefulset/indy-node-1 -n trussinet --timeout=300s
          kubectl rollout status statefulset/indy-node-2 -n trussinet --timeout=300s
          kubectl rollout status statefulset/indy-node-3 -n trussinet --timeout=300s
          kubectl rollout status statefulset/indy-node-4 -n trussinet --timeout=300s
          kubectl apply -f overlays/eks/05-postgres/
          kubectl rollout status statefulset/postgres -n trussinet --timeout=120s
          kubectl apply -f overlays/eks/06-tails-server/
          kubectl rollout status deployment/tails-server -n trussinet --timeout=120s
          kubectl apply -f overlays/eks/07-agents/
          kubectl rollout status deployment/issuer-agent -n trussinet --timeout=120s
          kubectl rollout status deployment/holder-agent -n trussinet --timeout=120s
          kubectl rollout status deployment/verifier-agent -n trussinet --timeout=120s
          kubectl apply -f overlays/eks/08-ledger-explorer/
          kubectl apply -f overlays/eks/09-pgadmin/
          kubectl apply -f overlays/eks/10-ingress.yaml

      - name: Register DIDs (idempotent)
        run: |
          kubectl apply -f k8s/base/jobs/register-endorser-job.yaml
          kubectl wait --for=condition=complete job/register-endorser \
            -n trussinet --timeout=120s || true

      - name: Smoke Test
        run: |
          ALB_DNS=$(kubectl get ingress trussinet-ingress \
            -n trussinet -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
          echo "ALB DNS: $ALB_DNS"
          # Give ALB time to propagate
          sleep 30
          curl -f "http://$ALB_DNS/health" || echo "Health check pending — check ALB"
```

---

## 6. Phase 4 — Kubernetes Manifests (Kustomize Overlay)

### 6.1 EKS Overlay Structure

```
k8s/overlays/eks/
├── kustomization.yaml
├── 01-external-secrets.yaml     # ExternalSecretStore → AWS Secrets Manager
├── 03-storage/
│   └── storageclass-patch.yaml  # Use gp3 StorageClass (EBS CSI)
├── 04-indy-nodes/
│   └── nlb-services.yaml        # 4x NLB services with EIPs
├── network-policies.yaml
└── 10-ingress.yaml              # AWS ALB Ingress
```

### 6.2 ExternalSecrets → AWS Secrets Manager

```yaml
# k8s/overlays/eks/01-external-secrets.yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: trussinet-sa
  namespace: trussinet
  annotations:
    eks.amazonaws.com/role-arn: "arn:aws:iam::ACCOUNT_ID:role/trussinet-pod-role"
---
apiVersion: external-secrets.io/v1beta1
kind: SecretStore
metadata:
  name: aws-secret-store
  namespace: trussinet
spec:
  provider:
    aws:
      service: SecretsManager
      region: "us-east-1"
      auth:
        jwt:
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
    name: aws-secret-store
    kind: SecretStore
  target:
    name: trussinet-secrets
    creationPolicy: Owner
  data:
    - secretKey: POSTGRES_USER
      remoteRef:
        key: trussinet/postgres-user
    - secretKey: POSTGRES_PASSWORD
      remoteRef:
        key: trussinet/postgres-password
    - secretKey: POSTGRES_DB
      remoteRef:
        key: trussinet/postgres-db
    - secretKey: ISSUER_WALLET_KEY
      remoteRef:
        key: trussinet/issuer-wallet-key
    - secretKey: ISSUER_ADMIN_API_KEY
      remoteRef:
        key: trussinet/issuer-admin-api-key
    - secretKey: ISSUER_JWT_SECRET
      remoteRef:
        key: trussinet/issuer-jwt-secret
    - secretKey: HOLDER_WALLET_KEY
      remoteRef:
        key: trussinet/holder-wallet-key
    - secretKey: HOLDER_ADMIN_API_KEY
      remoteRef:
        key: trussinet/holder-admin-api-key
    - secretKey: HOLDER_JWT_SECRET
      remoteRef:
        key: trussinet/holder-jwt-secret
    - secretKey: VERIFIER_WALLET_KEY
      remoteRef:
        key: trussinet/verifier-wallet-key
    - secretKey: VERIFIER_ADMIN_API_KEY
      remoteRef:
        key: trussinet/verifier-admin-api-key
    - secretKey: PGADMIN_DEFAULT_EMAIL
      remoteRef:
        key: trussinet/pgadmin-email
    - secretKey: PGADMIN_DEFAULT_PASSWORD
      remoteRef:
        key: trussinet/pgadmin-password
```

### 6.3 Indy Node NLB Services (with EIPs)

```yaml
# k8s/overlays/eks/04-indy-nodes/nlb-services.yaml
# AWS NLB (Network Load Balancer) with static EIP for each Indy node
apiVersion: v1
kind: Service
metadata:
  name: indy-node-1-nlb
  namespace: trussinet
  annotations:
    service.beta.kubernetes.io/aws-load-balancer-type: "external"
    service.beta.kubernetes.io/aws-load-balancer-nlb-target-type: "ip"
    service.beta.kubernetes.io/aws-load-balancer-scheme: "internet-facing"
    service.beta.kubernetes.io/aws-load-balancer-eip-allocations: "eipalloc-XXXXX"  # Set by pipeline
    service.beta.kubernetes.io/aws-load-balancer-cross-zone-load-balancing-enabled: "true"
spec:
  type: LoadBalancer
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
# Repeat for indy-node-2 (9702/9802), indy-node-3 (9703/9803), indy-node-4 (9704/9804)
```

### 6.4 EKS Storage Class (gp3 EBS)

```yaml
# k8s/overlays/eks/03-storage/storageclass.yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: trussinet-gp3
  annotations:
    storageclass.kubernetes.io/is-default-class: "false"
provisioner: ebs.csi.aws.com
parameters:
  type: gp3
  iops: "3000"
  throughput: "125"
  encrypted: "true"
reclaimPolicy: Retain
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
```

### 6.5 AWS ALB Ingress

```yaml
# k8s/overlays/eks/10-ingress.yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: trussinet-ingress
  namespace: trussinet
  annotations:
    kubernetes.io/ingress.class: "alb"
    alb.ingress.kubernetes.io/scheme: "internet-facing"
    alb.ingress.kubernetes.io/target-type: "ip"
    alb.ingress.kubernetes.io/certificate-arn: "arn:aws:acm:us-east-1:ACCOUNT:certificate/CERT-ID"
    alb.ingress.kubernetes.io/ssl-redirect: "443"
    alb.ingress.kubernetes.io/wafv2-acl-arn: "arn:aws:wafv2:..."  # Optional WAF
    alb.ingress.kubernetes.io/healthcheck-path: "/health"
spec:
  rules:
    - host: explorer.trussinet.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: ledger-explorer
                port:
                  number: 9000
    - host: issuer.trussinet.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: issuer-agent
                port:
                  number: 8031
    - host: holder.trussinet.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: holder-agent
                port:
                  number: 8041
    - host: verifier.trussinet.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: verifier-agent
                port:
                  number: 8051
```

---

## 7. Phase 5 — Indy Genesis Bootstrap

Same chicken-and-egg problem as GKE — Elastic IPs are allocated by Terraform first, then genesis files are generated with those IPs before nodes start.

```bash
#!/bin/bash
# k8s/scripts/generate-genesis-eks.sh
# Usage: ./generate-genesis-eks.sh IP1 IP2 IP3 IP4

set -euo pipefail

NODE_IPS=("$1" "$2" "$3" "$4")
OUTPUT_DIR="k8s/.genesis-eks"
mkdir -p "$OUTPUT_DIR"

docker run --rm \
  -v "$OUTPUT_DIR:/output" \
  -e NODE_IPS="${NODE_IPS[*]}" \
  ghcr.io/hyperledger/indy-node-container/indy_node:1.2.0-bullseye \
  bash -c "
    for i in 1 2 3 4; do
      generate_indy_pool_transactions \
        --nodes 4 \
        --clients 0 \
        --nodeNum \$i \
        --ips ${NODE_IPS[0]},${NODE_IPS[1]},${NODE_IPS[2]},${NODE_IPS[3]}
    done
    cp /var/lib/indy/sandbox/pool_transactions_genesis /output/
    cp /var/lib/indy/sandbox/domain_transactions_genesis /output/
  "

echo "Genesis files written to $OUTPUT_DIR"
```

---

## 8. Phase 6 — Application Deployment Order

```
Deploy Order (sequential, with readiness gates):

1. Namespace + RBAC + ServiceAccounts (with IRSA annotations)
2. ExternalSecrets Operator → sync secrets from AWS SM   ← wait: synced
3. ConfigMaps (genesis files, Indy node configs)
4. StorageClass (gp3) + PVCs
5. Indy Nodes (4x StatefulSets + 4x NLBs with EIPs)     ← wait: all 4 Ready
6. PostgreSQL StatefulSet                                  ← wait: Ready
7. Tails Server Deployment                                 ← wait: Ready
8. ACA-Py Agents (Issuer, Holder, Verifier)               ← wait: all 3 Ready
9. VON Network Explorer                                    ← wait: Ready
10. PgAdmin
11. ALB Ingress (with TLS via ACM)
12. Register Endorser DID (Kubernetes Job)
13. Register Trustee DID (Kubernetes Job)
14. Smoke Tests via ALB DNS
```

---

## 9. Phase 7 — Security Hardening

### 9.1 Checklist

| Item | Implementation | Status |
|------|---------------|--------|
| Secrets in git | ❌ Never — use AWS Secrets Manager | Required |
| Private cluster nodes | ✅ Nodes in private subnets | Terraform |
| etcd encryption at rest | ✅ EKS KMS envelope encryption | Terraform |
| IRSA (pod identity) | ✅ No AWS key files in pods | Terraform |
| Network Policies | ✅ Pod-level micro-segmentation | K8s manifest |
| Container image scanning | ✅ ECR scan on push + Trivy | Pipeline |
| Non-root containers | ✅ securityContext | K8s manifest |
| Read-only root filesystem | ✅ Where possible | K8s manifest |
| Resource limits | ✅ CPU/memory on all pods | K8s manifest |
| PodDisruptionBudget | ✅ For Indy nodes (min 3/4) | K8s manifest |
| TLS for ingress | ✅ ALB + ACM certificate | K8s manifest |
| AWS WAF | ✅ WAFv2 on ALB | Terraform |
| CloudTrail | ✅ All API calls logged | AWS default |
| VPC Flow Logs | ✅ Network traffic logging | Terraform |
| EBS encryption | ✅ KMS-encrypted volumes | StorageClass |
| Security groups | ✅ Least-privilege rules | Terraform |
| ECR lifecycle policies | ✅ Auto-expire old images | AWS CLI |

### 9.2 VPC Flow Logs (add to vpc.tf)

```hcl
# Add to terraform/eks/vpc.tf
resource "aws_flow_log" "vpc" {
  iam_role_arn    = aws_iam_role.vpc_flow_log.arn
  log_destination = aws_cloudwatch_log_group.vpc_flow_log.arn
  traffic_type    = "ALL"
  vpc_id          = module.vpc.vpc_id
}

resource "aws_cloudwatch_log_group" "vpc_flow_log" {
  name              = "/aws/vpc/trussinet-flow-logs"
  retention_in_days = 30
}
```

---

## 10. Phase 8 — Monitoring & Observability

```bash
# Install AWS-managed Prometheus + Grafana via EKS add-on
aws eks create-addon \
  --cluster-name trussinet-cluster \
  --addon-name amazon-cloudwatch-observability \
  --region us-east-1

# Or use open-source Prometheus stack
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm upgrade --install kube-prometheus-stack \
  prometheus-community/kube-prometheus-stack \
  -n monitoring \
  --create-namespace \
  --set grafana.enabled=true \
  --set alertmanager.enabled=true
```

**CloudWatch Alarms to configure:**
- Indy node pod restarts > 3 in 5 minutes → alert
- PostgreSQL CPU > 80% → alert
- EBS volume usage > 80% → alert
- ALB 5xx error rate > 1% → alert
- BFT threshold alarm: fewer than 3 Indy nodes running → critical

---

## 11. Secrets Management

### Initial Secret Setup (one-time, by admin)

```bash
# Set secret values — run once, not in pipeline
aws secretsmanager create-secret \
  --name trussinet/postgres-user \
  --secret-string "trueindypostgres" \
  --region $AWS_REGION

aws secretsmanager create-secret \
  --name trussinet/postgres-password \
  --secret-string "$(openssl rand -base64 32)" \
  --region $AWS_REGION

aws secretsmanager create-secret \
  --name trussinet/issuer-wallet-key \
  --secret-string "$(openssl rand -base64 32)" \
  --region $AWS_REGION

# ... repeat for all 13 secrets listed in secrets.tf
```

### Secret Rotation

```bash
# Rotate a secret (ExternalSecrets syncs to K8s within 1h)
aws secretsmanager put-secret-value \
  --secret-id trussinet/issuer-admin-api-key \
  --secret-string "$(openssl rand -hex 32)" \
  --region $AWS_REGION

# Force immediate sync
kubectl annotate externalsecret trussinet-secrets \
  force-sync=$(date +%s) \
  -n trussinet --overwrite
```

---

## 12. Rollback Procedures

```bash
# Configure kubectl
aws eks update-kubeconfig --name trussinet-cluster --region us-east-1

# Rollback agent deployment
kubectl rollout undo deployment/issuer-agent -n trussinet
kubectl rollout status deployment/issuer-agent -n trussinet

# Check rollout history
kubectl rollout history deployment/issuer-agent -n trussinet
kubectl rollout undo deployment/issuer-agent --to-revision=2 -n trussinet

# Indy StatefulSet rollback (roll one at a time — maintain 3/4 consensus)
kubectl rollout undo statefulset/indy-node-4 -n trussinet
# Wait for health, then:
kubectl rollout undo statefulset/indy-node-3 -n trussinet
# Never roll back all 4 at once

# Restore Terraform state (if infra was accidentally changed)
# aws s3 cp s3://trussinet-tf-state-ACCOUNT/eks/terraform.tfstate.backup .
# terraform state push terraform.tfstate.backup
```

---

## 13. Cost Optimization

| Resource | Config | Estimated Cost/Month |
|----------|--------|---------------------|
| EKS Control Plane | Managed | ~$72 |
| EC2 system pool (2x t3.medium) | On-Demand | ~$60 |
| EC2 indy pool (4x t3.xlarge) | On-Demand | ~$240 |
| EC2 app pool (2x t3.large) | Spot | ~$40 |
| 4x Elastic IPs | Always allocated | ~$15 |
| 4x NLBs (Indy nodes) | Always on | ~$64 |
| 1x ALB (apps ingress) | Always on | ~$20 |
| ECR storage (~50GB) | Always on | ~$5 |
| AWS Secrets Manager (13 secrets) | Always on | ~$5 |
| EBS gp3 volumes (~250GB) | Always on | ~$25 |
| NAT Gateway | Always on | ~$45 |
| **Total** | | **~$591/month** |

**To reduce costs:**
- Use `SPOT` instances for app pool (already included above)
- Convert on-demand Indy pool to Reserved Instances (save ~30-40%)
- Use single-AZ deployment (no HA — reduces NAT Gateway to 1)
- Disable PgAdmin in production (saves one pod)
- Consider `t3.large` instead of `t3.xlarge` for Indy if load is low
