variable "project_id" {
  type        = string
  description = "GCP project ID"
}

variable "region" {
  type        = string
  default     = "asia-south1"
  description = "GCP region"
}

variable "zone" {
  type        = string
  default     = "asia-south1-a"
  description = "GCP zone for zonal cluster"
}

variable "cluster_name" {
  type        = string
  default     = "trussinet-cluster"
  description = "GKE cluster name"
}

variable "indy_node_count" {
  type        = number
  default     = 4
  description = "Number of Indy validator nodes (minimum 4 for BFT f=1)"

  validation {
    condition     = var.indy_node_count >= 4
    error_message = "Indy requires at least 4 nodes for BFT consensus (f=1)."
  }
}

variable "system_node_machine_type" {
  type    = string
  default = "e2-standard-2"
}

variable "indy_node_machine_type" {
  type    = string
  default = "e2-standard-4"
}

variable "app_node_machine_type" {
  type    = string
  default = "e2-standard-2"
}
