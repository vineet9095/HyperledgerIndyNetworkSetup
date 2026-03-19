# Secret Manager secrets — Terraform creates the secret resources only.
# Secret VALUES are set manually by admin (see README — never commit values).
locals {
  secret_names = [
    "postgres-user",
    "postgres-password",
    "postgres-db",
    "issuer-wallet-key",
    "issuer-admin-api-key",
    "issuer-jwt-secret",
    "holder-wallet-key",
    "holder-admin-api-key",
    "holder-jwt-secret",
    "verifier-wallet-key",
    "verifier-admin-api-key",
    "pgadmin-email",
    "pgadmin-password",
  ]
}

resource "google_secret_manager_secret" "app_secrets" {
  for_each  = toset(local.secret_names)
  secret_id = "trussinet-${each.key}"
  project   = var.project_id

  replication {
    auto {}
  }

  labels = {
    project = "trussinet"
  }
}
