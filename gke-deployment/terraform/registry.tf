resource "google_artifact_registry_repository" "trussinet" {
  provider      = google-beta
  location      = var.region
  repository_id = "trussinet"
  description   = "TruSSINet Docker images"
  format        = "DOCKER"
  project       = var.project_id

  # Auto-delete old images — keep last 10 per tag
  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "keep-last-10"
    action = "KEEP"
    most_recent_versions {
      keep_count = 10
    }
  }

  cleanup_policies {
    id     = "delete-untagged-after-7d"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "604800s" # 7 days
    }
  }
}
