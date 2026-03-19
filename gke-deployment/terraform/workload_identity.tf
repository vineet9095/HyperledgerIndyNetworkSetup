# GCP Service Account for pods (no key files — Workload Identity)
resource "google_service_account" "trussinet_wi" {
  account_id   = "trussinet-wi"
  display_name = "TruSSINet Workload Identity SA"
  project      = var.project_id
}

# Allow the K8s ServiceAccount to impersonate this GCP SA
resource "google_service_account_iam_member" "workload_identity_binding" {
  service_account_id = google_service_account.trussinet_wi.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[trussinet/trussinet-sa]"
}

# Grant GCP SA access to Secret Manager
resource "google_project_iam_member" "secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.trussinet_wi.email}"
}

# Grant pipeline SA (GitHub Actions) access to push images and deploy
resource "google_project_iam_member" "pipeline_artifact_writer" {
  project = var.project_id
  role    = "roles/artifactregistry.writer"
  member  = "serviceAccount:pipeline-sa@${var.project_id}.iam.gserviceaccount.com"
}

resource "google_project_iam_member" "pipeline_container_developer" {
  project = var.project_id
  role    = "roles/container.developer"
  member  = "serviceAccount:pipeline-sa@${var.project_id}.iam.gserviceaccount.com"
}

resource "google_project_iam_member" "pipeline_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:pipeline-sa@${var.project_id}.iam.gserviceaccount.com"
}
