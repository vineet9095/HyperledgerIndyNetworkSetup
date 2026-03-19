resource "google_compute_network" "vpc" {
  name                    = "trussinet-vpc"
  auto_create_subnetworks = false
  project                 = var.project_id
}

resource "google_compute_subnetwork" "gke_subnet" {
  name          = "trussinet-gke-subnet"
  ip_cidr_range = "10.0.0.0/20"
  region        = var.region
  network       = google_compute_network.vpc.id
  project       = var.project_id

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

# Cloud Router + NAT — private nodes pull images via this
resource "google_compute_router" "router" {
  name    = "trussinet-router"
  region  = var.region
  network = google_compute_network.vpc.id
  project = var.project_id
}

resource "google_compute_router_nat" "nat" {
  name    = "trussinet-nat"
  router  = google_compute_router.router.name
  region  = var.region
  project = var.project_id

  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# Firewall: allow Indy node P2P and client ports from internet
resource "google_compute_firewall" "indy_nodes" {
  name    = "allow-indy-nodes"
  network = google_compute_network.vpc.id
  project = var.project_id

  allow {
    protocol = "tcp"
    ports    = ["9701", "9702", "9703", "9704", "9801", "9802", "9803", "9804"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["indy-node"]

  description = "Allow Indy validator and client port traffic"
}

# Firewall: allow health checks from GCP LB probes
resource "google_compute_firewall" "lb_health_checks" {
  name    = "allow-lb-health-checks"
  network = google_compute_network.vpc.id
  project = var.project_id

  allow {
    protocol = "tcp"
  }

  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  description   = "Allow GCP load balancer health checks"
}
