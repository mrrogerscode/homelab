include "root" {
  path = find_in_parent_folders("root.hcl")
}

dependencies {
  paths = ["../argocd"]
}

dependency "cluster" {
  config_path = "../cluster"
}

dependency "backup" {
  config_path = "../backup"
}

locals {
  cluster = jsondecode(file("${get_terragrunt_dir()}/../cluster/config.json"))
  ca_file = "${get_terragrunt_dir()}/unifi-ca.pem"
}

inputs = {
  kubeconfig         = dependency.cluster.outputs.kubeconfig_path
  load_balancer_cidr = local.cluster.load_balancer_cidr
  control_plane_ips  = [for host in jsondecode(file("${get_terragrunt_dir()}/../metal/hosts.json")) : host.ip]
  domain             = "local.mirante.ca"
  public_domain      = "mirante.ca"
  unifi = {
    host    = "https://unifi.local.mirante.ca"
    site    = "default"
    dns     = local.cluster.network.dns
    ca_cert = fileexists(local.ca_file) ? file(local.ca_file) : null
  }
  backup = dependency.backup.outputs.backup
}
