locals {
  external_dns_chart = {
    repoURL        = "https://kubernetes-sigs.github.io/external-dns"
    chart          = "external-dns"
    targetRevision = "1.24.0"
  }
  external_dns_defaults = {
    annotationFilter   = "external-dns.kubernetes.io/exclude notin (true)"
    gatewayNamespace   = "istio-system"
    interval           = "5m"
    policy             = "upsert-only"
    resources          = { requests = { cpu = "10m", memory = "32Mi" } }
    serviceMonitor     = { enabled = true }
    triggerLoopOnEvent = true
  }
}

resource "kubernetes_manifest" "external_dns" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "external-dns"
      namespace = "argocd"
    }
    spec = {
      project = kubernetes_manifest.system_project.manifest.metadata.name
      sources = [merge(local.external_dns_chart, {
        helm = {
          releaseName = "external-dns"
          values = yamlencode(merge(local.external_dns_defaults, {
            env = [for key, name in { "api-token" = "CF_API_TOKEN", "zone-id" = "CF_ZONE_ID" } : {
              name = name
              valueFrom = {
                secretKeyRef = {
                  key  = key
                  name = "cloudflare-api-token"
                }
              }
            }]
            extraArgs      = concat(["--zone-id-filter=$(CF_ZONE_ID)"], var.unifi == null ? [] : ["--gateway-name=public"])
            domainFilters  = [local.public_domain]
            excludeDomains = var.unifi == null ? [] : [var.domain]
            provider       = { name = "cloudflare" }
            sources        = ["service", "gateway-httproute"]
            txtOwnerId     = var.resource_prefix
          }))
        }
      })]
      destination       = { name = "in-cluster", namespace = "external-dns" }
      ignoreDifferences = local.ignore_differences
      syncPolicy = merge(local.sync_policy, {
        automated = {
          enabled  = !var.recovery_mode
          prune    = true
          selfHeal = true
        }
      })
    }
  }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.unifi == null ? var.domain == local.public_domain : endswith(var.domain, ".${local.public_domain}")
      error_message = "Split DNS requires UniFi and a private domain below the public Cloudflare domain."
    }
  }
}

resource "kubernetes_manifest" "external_dns_unifi" {
  count = var.unifi == null ? 0 : 1
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "external-dns-unifi"
      namespace = "argocd"
    }
    spec = {
      project = kubernetes_manifest.system_project.manifest.metadata.name
      sources = [merge(local.external_dns_chart, {
        helm = {
          releaseName = "external-dns-unifi"
          values = yamlencode(merge(local.external_dns_defaults, {
            sources       = ["gateway-httproute"]
            extraArgs     = ["--gateway-name=gateway"]
            domainFilters = [var.domain]
            txtOwnerId    = "${var.resource_prefix}-unifi"
            txtPrefix     = "k8s.%%{record_type}-"
            extraVolumes = var.unifi.ca_cert == null ? [] : [{
              name = "unifi-ca"
              secret = {
                secretName = "unifi-dns"
                items      = [{ key = "ca.crt", path = "ca.crt" }]
              }
            }]
            provider = {
              name = "webhook"
              webhook = {
                image = {
                  repository = "ghcr.io/home-operations/external-dns-unifi-webhook"
                  tag        = "0.11.0"
                }
                env = concat([
                  { name = "UNIFI_HOST", value = var.unifi.host },
                  { name = "UNIFI_SITE", value = var.unifi.site },
                  { name = "UNIFI_SKIP_TLS_VERIFY", value = "false" },
                  {
                    name      = "UNIFI_API_KEY"
                    valueFrom = { secretKeyRef = { name = "unifi-dns", key = "api-key" } }
                  },
                ], var.unifi.ca_cert == null ? [] : [{ name = "UNIFI_CA_CERT", value = "/etc/unifi/ca.crt" }])
                extraVolumeMounts = var.unifi.ca_cert == null ? [] : [{
                  name      = "unifi-ca"
                  mountPath = "/etc/unifi"
                  readOnly  = true
                }]
                readinessProbe = { httpGet = { path = "/readyz", port = "http-webhook" } }
              }
            }
          }))
        }
      })]
      destination       = { name = "in-cluster", namespace = "external-dns" }
      ignoreDifferences = local.ignore_differences
      syncPolicy = merge(local.sync_policy, {
        automated = {
          enabled  = !var.recovery_mode
          prune    = true
          selfHeal = true
        }
      })
    }
  }
  lifecycle {
    prevent_destroy = true
  }
}

resource "kubernetes_manifest" "external_dns_resources" {
  depends_on = [kubernetes_manifest.openbao]
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name        = "external-dns-resources"
      namespace   = "argocd"
      annotations = { "argocd.argoproj.io/compare-options" = "IncludeMutationWebhook=true" }
    }
    spec = {
      project = kubernetes_manifest.system_project.manifest.metadata.name
      sources = [{
        repoURL        = "ghcr.io/bjw-s-labs/helm"
        chart          = "app-template"
        targetRevision = "5.3.0"
        helm = {
          releaseName = "external-dns-resources"
          values = yamlencode({
            global = { createDefaultServiceAccount = false }
            secrets = merge({
              cloudflare = {
                forceRename = "cloudflare-api-token"
                stringData = {
                  "api-token" = "bao:secret/data/external-dns/cloudflare#api_token"
                  "zone-id"   = "bao:secret/data/external-dns/cloudflare#zone_id"
                }
              }
              }, var.unifi == null ? {} : {
              unifi = {
                forceRename = "unifi-dns"
                stringData = merge({
                  "api-key" = "bao:secret/data/external-dns/unifi#api_key"
                }, var.unifi.ca_cert == null ? {} : { "ca.crt" = var.unifi.ca_cert })
              }
            })
          })
        }
      }]
      destination       = { name = "in-cluster", namespace = "external-dns" }
      ignoreDifferences = local.ignore_differences
      syncPolicy = merge(local.sync_policy, {
        automated = {
          enabled  = !var.recovery_mode
          prune    = true
          selfHeal = true
        }
      })
    }
  }
  lifecycle {
    prevent_destroy = true
  }
}
