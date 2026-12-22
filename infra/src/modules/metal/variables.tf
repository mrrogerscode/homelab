variable "hosts" {
  type        = any
  description = "Host inventory keyed by host name"
}

variable "cluster" {
  type = object({
    init_host          = string
    vip                = string
    load_balancer_cidr = string
    network = object({
      vlan_id       = optional(number)
      prefix_length = number
      gateway       = string
      dns           = optional(list(string), [])
    })
  })
  description = "Cluster initializer and control-plane virtual IP"

  validation {
    condition     = alltrue([for ip in var.cluster.network.dns : can(cidrnetmask("${ip}/32"))])
    error_message = "network.dns must contain IPv4 resolver addresses."
  }

  validation {
    condition = var.cluster.network.vlan_id == null ? true : (
      var.cluster.network.vlan_id >= 1 &&
      var.cluster.network.vlan_id <= 4094 &&
      floor(var.cluster.network.vlan_id) == var.cluster.network.vlan_id
    )
    error_message = "network.vlan_id must be an integer between 1 and 4094, or null for untagged networking."
  }
}
