# Static regional IPs — one per Indy node
# These IPs go into the genesis file BEFORE nodes are deployed
resource "google_compute_address" "indy_node" {
  count   = var.indy_node_count
  name    = "trussinet-indy-node-${count.index + 1}"
  region  = var.region
  project = var.project_id

  description = "Static IP for Indy node ${count.index + 1} LoadBalancer"
}

# Static global IP for the application ingress (agents, explorer, pgadmin)
resource "google_compute_global_address" "ingress" {
  name    = "trussinet-ingress-ip"
  project = var.project_id
}
