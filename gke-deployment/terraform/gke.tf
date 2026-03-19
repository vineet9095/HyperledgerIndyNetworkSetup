resource "google_container_cluster" "primary" {
  provider = google-beta
  name     = var.cluster_name
  location = var.zone
  project  = var.project_id

  # Remove default node pool — we manage our own
  remove_default_node_pool = true
  initial_node_count       = 1

  network    = google_compute_network.vpc.id
  subnetwork = google_compute_subnetwork.gke_subnet.id

  # Private cluster — worker nodes have no public IPs
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false # public endpoint kept for kubectl
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }

  # VPC-native networking (alias IPs)
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  # Workload Identity — pods use GCP service accounts, no key files
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Encrypt Kubernetes secrets in etcd with KMS
  database_encryption {
    state    = "ENCRYPTED"
    key_name = google_kms_crypto_key.gke_secrets.id
  }

  # Calico network policy for pod-level firewall
  network_policy {
    enabled  = true
    provider = "CALICO"
  }

  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  # Restrict kubectl to known CIDRs — change 0.0.0.0/0 to your VPN/office IP
  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = "0.0.0.0/0"
      display_name = "all-temporary"
    }
  }

  release_channel {
    channel = "REGULAR"
  }

  addons_config {
    http_load_balancing {
      disabled = false
    }
    horizontal_pod_autoscaling {
      disabled = false
    }
    network_policy_config {
      disabled = false
    }
  }

  logging_service    = "logging.googleapis.com/kubernetes"
  monitoring_service = "monitoring.googleapis.com/kubernetes"

  depends_on = [google_kms_crypto_key_iam_member.gke_secrets]
}

# System node pool — kube-system + ingress workloads
resource "google_container_node_pool" "system" {
  name       = "system-pool"
  cluster    = google_container_cluster.primary.name
  location   = var.zone
  node_count = 2
  project    = var.project_id

  node_config {
    machine_type = var.system_node_machine_type
    disk_size_gb = 50
    disk_type    = "pd-ssd"

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    oauth_scopes = ["https://www.googleapis.com/auth/cloud-platform"]

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  upgrade_settings {
    max_surge       = 1
    max_unavailable = 0
  }
}

# Indy node pool — dedicated tainted nodes for Indy validators
resource "google_container_node_pool" "indy" {
  name       = "indy-pool"
  cluster    = google_container_cluster.primary.name
  location   = var.zone
  node_count = var.indy_node_count
  project    = var.project_id

  node_config {
    machine_type = var.indy_node_machine_type
    disk_size_gb = 100
    disk_type    = "pd-ssd"

    labels = {
      role    = "indy-node"
      project = "trussinet"
    }

    taint {
      key    = "role"
      value  = "indy-node"
      effect = "NO_SCHEDULE"
    }

    tags = ["indy-node"]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    oauth_scopes = ["https://www.googleapis.com/auth/cloud-platform"]

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  # Never autoscale Indy nodes — BFT requires exact count
  upgrade_settings {
    max_surge       = 1
    max_unavailable = 0
  }
}

# App node pool — agents, postgres, tails, explorer
resource "google_container_node_pool" "app" {
  name    = "app-pool"
  cluster = google_container_cluster.primary.name
  location = var.zone
  project = var.project_id

  autoscaling {
    min_node_count = 1
    max_node_count = 4
  }

  node_config {
    machine_type = var.app_node_machine_type
    disk_size_gb = 50
    disk_type    = "pd-ssd"

    labels = {
      role    = "app"
      project = "trussinet"
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    oauth_scopes = ["https://www.googleapis.com/auth/cloud-platform"]

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
