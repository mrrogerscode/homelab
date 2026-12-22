include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  # Resolve the DHCP lease only when the apply hook runs, not during plans.
  run_nixie = <<-SCRIPT
    link=$(ip -j -4 address show dev ens20 to 10.100.120.0/24 scope global up)
    address=$(printf '%s\n' "$link" | jq -er '
      [.[] | select(.operstate == "UP") | .addr_info[] | select(.prefixlen == 24) | .local]
      | if length == 1 then .[0] else error("Expected one 10.100.120.x/24 address on ens20") end
    ')
    exec sudo -n --preserve-env=SSH_AUTH_SOCK "$@" --address "$address"
  SCRIPT
}

terraform {
  after_hook "nixie" {
    commands    = ["apply"]
    working_dir = "${get_working_dir()}/flake"
    execute = [
      "sh", "-ec", local.run_nixie, "nixie",
      run_cmd("--terragrunt-global-cache", "--terragrunt-quiet", "sh", "-c", "command -v nixie"),
      "--installer", "path:.#nixosConfigurations.installer",
      "--flake", "path:.",
      "--hosts", "hosts.json",
    ]
  }
}

inputs = {
  hosts   = jsondecode(file("${get_terragrunt_dir()}/hosts.json"))
  cluster = jsondecode(file("${get_terragrunt_dir()}/../cluster/config.json"))
}
