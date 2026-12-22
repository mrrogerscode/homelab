mock_provider "kubernetes" {}

variables {
  kubeconfig         = "/dev/null"
  control_plane_ips  = ["192.0.2.3"]
  load_balancer_cidr = "192.0.2.32/27"
  domain             = "local.example.com"
  public_domain      = "example.com"
  resource_prefix    = "homelab-test"
  unifi              = { host = "https://192.0.2.1", site = "default", dns = ["192.0.2.1"] }
  backup = {
    location    = { bucket = "test", endpoint = "https://example.com", region = "test" }
    credentials = { repository_credentials = "test", repository_password = "test" }
  }
}

run "split_dns" {
  command = plan

  assert {
    condition = (
      yamldecode(kubernetes_manifest.external_dns.manifest.spec.sources[0].helm.values).excludeDomains == [var.domain] &&
      contains(yamldecode(kubernetes_manifest.external_dns.manifest.spec.sources[0].helm.values).extraArgs, "--gateway-name=public") &&
      yamldecode(kubernetes_manifest.external_dns_unifi[0].manifest.spec.sources[0].helm.values).domainFilters == [var.domain] &&
      contains(yamldecode(kubernetes_manifest.external_dns_unifi[0].manifest.spec.sources[0].helm.values).extraArgs, "--gateway-name=gateway")
    )
    error_message = "Public and private DNS must follow different gateways and never overlap."
  }
  assert {
    condition = yamldecode(yamldecode(kubernetes_manifest.cloudflared.manifest.spec.sources[0].helm.values).configMaps.config.data["config.yaml"]).ingress == [
      { hostname = "draw.example.com", service = "https://public-istio.istio-system" },
      { service = "http_status:404" },
    ]
    error_message = "The tunnel must never route to the private gateway."
  }
  assert {
    condition = {
      for name, gateway in yamldecode(kubernetes_manifest.istio_resources.manifest.spec.sources[0].helm.values).rawResources :
      name => [for listener in gateway.manifest.spec.listeners : [listener.hostname, listener.tls.certificateRefs[0].name] if listener.protocol == "HTTPS"]
      if gateway.manifest.kind == "Gateway"
      } == {
      gateway = [["*.local.example.com", "private-wildcard-tls"]]
      public  = [["*.example.com", "public-wildcard-tls"]]
    }
    error_message = "Each HTTPS gateway needs its own wildcard and TLS secret."
  }
}

run "single_domain" {
  command = plan
  variables {
    unifi         = null
    public_domain = null
  }
  assert {
    condition = (
      length(kubernetes_manifest.external_dns_unifi) == 0 &&
      yamldecode(kubernetes_manifest.external_dns.manifest.spec.sources[0].helm.values).domainFilters == [var.domain]
    )
    error_message = "Single-domain deployments must not require UniFi."
  }
}
