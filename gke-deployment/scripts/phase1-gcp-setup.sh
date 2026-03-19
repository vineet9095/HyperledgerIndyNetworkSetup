#!/usr/bin/env bash
# =============================================================================
# TruSSINet — Phase 1: GCP Bootstrap
# Creates project resources that must exist BEFORE terraform init runs.
#
# What this script does:
#   1. Enables required GCP APIs
#   2. Creates the Terraform state GCS bucket (backend "gcs" in main.tf)
#   3. Creates the pipeline-sa service account (used by GitHub Actions)
#   4. Grants pipeline-sa the IAM roles it needs to run Terraform
#   5. Downloads a JSON key for pipeline-sa (→ GitHub Secret GCP_SA_KEY)
#
# What Terraform handles (do NOT create these here):
#   - trussinet-wi SA and Workload Identity binding
#   - VPC, GKE, IPs, KMS, Artifact Registry
#   - Secret Manager secret resources (values set manually after)
#   - Most IAM bindings for pipeline-sa (container.developer, etc.)
#
# Prerequisites:
#   gcloud CLI installed and authenticated as a project Owner
# =============================================================================

set -euo pipefail

# ─── CONFIGURE THESE ─────────────────────────────────────────────────────────
PROJECT_ID="${1:-}"          # pass as first arg, or set here
REGION="${2:-asia-south1}"   # matches terraform/variables.tf default
# ─────────────────────────────────────────────────────────────────────────────

if [[ -z "$PROJECT_ID" ]]; then
  echo "Usage: $0 <project-id> [region]"
  echo "  e.g. $0 my-trussinet-project us-central1"
  exit 1
fi

TF_STATE_BUCKET="trussinet-tf-state"
PIPELINE_SA="pipeline-sa"
PIPELINE_SA_EMAIL="${PIPELINE_SA}@${PROJECT_ID}.iam.gserviceaccount.com"
KEY_FILE="pipeline-sa-key.json"

echo "============================================================"
echo "  TruSSINet Phase 1 GCP Bootstrap"
echo "  Project : $PROJECT_ID"
echo "  Region  : $REGION"
echo "  Bucket  : $TF_STATE_BUCKET"
echo "============================================================"
echo ""

# ─── 1. Set active project ───────────────────────────────────────────────────
echo ">>> Setting active project..."
gcloud config set project "$PROJECT_ID"

# ─── 2. Enable required APIs ─────────────────────────────────────────────────
echo ""
echo ">>> Enabling GCP APIs (this takes ~2 minutes)..."
gcloud services enable \
  cloudresourcemanager.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  compute.googleapis.com \
  container.googleapis.com \
  artifactregistry.googleapis.com \
  secretmanager.googleapis.com \
  cloudkms.googleapis.com \
  storage.googleapis.com \
  monitoring.googleapis.com \
  logging.googleapis.com \
  --project="$PROJECT_ID"

echo "    APIs enabled."

# ─── 3. Create Terraform state bucket ────────────────────────────────────────
echo ""
echo ">>> Creating Terraform state bucket: gs://$TF_STATE_BUCKET ..."
if gsutil ls -b "gs://${TF_STATE_BUCKET}" &>/dev/null; then
  echo "    Bucket already exists — skipping creation."
else
  gsutil mb -p "$PROJECT_ID" -l "$REGION" "gs://${TF_STATE_BUCKET}"
fi

gsutil versioning set on "gs://${TF_STATE_BUCKET}"
gsutil ubla set on "gs://${TF_STATE_BUCKET}"        # uniform bucket-level access
echo "    Bucket ready with versioning + UBLA."

# ─── 4. Create pipeline-sa ───────────────────────────────────────────────────
echo ""
echo ">>> Creating service account: $PIPELINE_SA ..."
if gcloud iam service-accounts describe "$PIPELINE_SA_EMAIL" &>/dev/null; then
  echo "    Service account already exists — skipping creation."
else
  gcloud iam service-accounts create "$PIPELINE_SA" \
    --display-name="TruSSINet CI/CD Pipeline SA" \
    --project="$PROJECT_ID"
fi

# ─── 5. Grant pipeline-sa IAM roles ──────────────────────────────────────────
# These are the roles needed to RUN Terraform (provision infra).
# After terraform apply, workload_identity.tf grants pipeline-sa the
# application-level roles (container.developer, artifactregistry.writer, etc.)
echo ""
echo ">>> Granting IAM roles to $PIPELINE_SA_EMAIL ..."
ROLES=(
  "roles/editor"                          # provision VPC, GKE, IPs, KMS, AR
  "roles/resourcemanager.projectIamAdmin" # set IAM bindings via Terraform
  "roles/iam.serviceAccountAdmin"         # create trussinet-wi SA via Terraform
  "roles/storage.admin"                   # read/write TF state bucket
  "roles/iam.serviceAccountTokenCreator"  # required for Workload Identity setup
)

for ROLE in "${ROLES[@]}"; do
  echo "    + $ROLE"
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${PIPELINE_SA_EMAIL}" \
    --role="$ROLE" \
    --condition=None \
    --quiet
done

echo "    Roles granted."

# ─── 6. Download JSON key for GitHub Actions ─────────────────────────────────
echo ""
echo ">>> Downloading JSON key for pipeline-sa → $KEY_FILE ..."
if [[ -f "$KEY_FILE" ]]; then
  echo "    $KEY_FILE already exists — delete it first if you want a new key."
else
  gcloud iam service-accounts keys create "$KEY_FILE" \
    --iam-account="$PIPELINE_SA_EMAIL"
  echo "    Key saved to $KEY_FILE"
fi

# ─── 7. Print GitHub Secrets setup instructions ──────────────────────────────
echo ""
echo "============================================================"
echo "  Phase 1 complete. Next steps:"
echo "============================================================"
echo ""
echo "1. Encode the key and set GitHub Secrets:"
echo ""
echo "   Base64-encode:"
echo "   base64 -w0 $KEY_FILE"
echo ""
echo "   Then in your GitHub repo → Settings → Secrets → Actions, set:"
echo ""
echo "   GCP_PROJECT_ID  = $PROJECT_ID"
echo "   GCP_REGION      = $REGION"
echo "   GCP_ZONE        = asia-south1-a"
echo "   GKE_CLUSTER_NAME = trussinet-cluster"
echo "   GCP_SA_KEY      = <paste base64 output above>"
echo ""
echo "2. Copy terraform.tfvars.example → terraform.tfvars and set project_id:"
echo ""
echo "   cd $(dirname "$0")/../terraform"
echo "   cp terraform.tfvars.example terraform.tfvars"
echo "   # Edit terraform.tfvars and set:  project_id = \"$PROJECT_ID\""
echo ""
echo "3. Run Phase 2 (Terraform):"
echo ""
echo "   terraform init"
echo "   terraform plan  -var='project_id=$PROJECT_ID'"
echo "   terraform apply -var='project_id=$PROJECT_ID'"
echo ""
echo "4. After terraform apply, populate Secret Manager values:"
echo "   (Terraform creates the secret resources; you fill in values)"
echo ""
echo "   SECRETS=(postgres-user postgres-password postgres-db"
echo "     issuer-wallet-key issuer-admin-api-key issuer-jwt-secret"
echo "     holder-wallet-key holder-admin-api-key holder-jwt-secret"
echo "     verifier-wallet-key verifier-admin-api-key"
echo "     pgadmin-email pgadmin-password)"
echo ""
echo "   for s in \"\${SECRETS[@]}\"; do"
echo "     echo \"Set value for trussinet-\$s:\""
echo "     read -rs val"
echo "     echo \"\$val\" | gcloud secrets versions add trussinet-\$s --data-file=-"
echo "   done"
echo ""
echo "   (pgadmin-email is a plain email, not a password — no need for rand)"
echo ""
echo "⚠  Keep $KEY_FILE out of git — it is already in .gitignore."
echo "   Delete it locally once GCP_SA_KEY is set in GitHub."
echo "============================================================"
