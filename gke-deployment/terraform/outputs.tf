output "cluster_name" {
  value       = google_container_cluster.primary.name
  description = "GKE cluster name"
}

output "cluster_endpoint" {
  value       = google_container_cluster.primary.endpoint
  description = "GKE cluster API endpoint"
  sensitive   = true
}

output "indy_node_ips" {
  value       = google_compute_address.indy_node[*].address
  description = "Static IPs for Indy node LoadBalancers (used in genesis files)"
}

output "ingress_ip" {
  value       = google_compute_global_address.ingress.address
  description = "Global static IP for application ingress"
}

output "artifact_registry" {
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/trussinet"
  description = "Artifact Registry base URL for image pushes"
}

output "workload_identity_sa_email" {
  value       = google_service_account.trussinet_wi.email
  description = "GCP SA email used by pods via Workload Identity"
}

output "region" {
  value = var.region
}

output "zone" {
  value = var.zone
}
