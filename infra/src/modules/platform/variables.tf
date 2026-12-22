variable "kubeconfig" {
  type = string
}

variable "control_plane_ips" {
  type = list(string)
}

variable "repository" {
  type = object({
    url      = string
    revision = string
  })
  default = {
    url      = "http://forgejo-http.forgejo:3000/ops/homelab.git"
    revision = "master"
  }
}

variable "recovery_mode" {
  type        = bool
  default     = false
  description = "Pause workload auto-sync and keep backups read-only while restoring data."
}

variable "domain" {
  type        = string
  description = "Default domain for private applications, identity and SSO."
}

variable "public_domain" {
  type        = string
  default     = null
  description = "Cloudflare zone for public services. Omit in single-domain environments."
}

variable "unifi" {
  type = object({
    host    = string
    site    = string
    dns     = list(string)
    ca_cert = optional(string)
  })
  default = null

  validation {
    condition     = var.unifi == null ? true : startswith(var.unifi.host, "https://") && length(var.unifi.dns) > 0
    error_message = "UniFi requires a local HTTPS controller and at least one DNS resolver."
  }
}

variable "resource_prefix" {
  type = string
}

variable "ceph_replica_count" {
  type    = number
  default = 2
  validation {
    condition     = var.ceph_replica_count >= 1 && floor(var.ceph_replica_count) == var.ceph_replica_count
    error_message = "Ceph replica count must be a positive integer."
  }
}

variable "load_balancer_cidr" {
  type        = string
  description = "Application LoadBalancer subnet advertised by kube-vip and Tailscale."
}

variable "backup" {
  sensitive = true
  type = object({
    location = object({
      bucket   = string
      endpoint = string
      region   = string
    })
    credentials = object({
      repository_credentials = string
      repository_password    = string
    })
  })
}
