# Expose services to the internet

> [!NOTE]
>
> This tutorial is for Cloudflare Tunnel users, please skip if you use port forwarding.

By default, use `gateway` and `{{ .Values.global.domain }}` for a private app.
In production, UniFi ExternalDNS points its hostname at the gateway's dynamic
LoadBalancer IP. Cloudflare ExternalDNS excludes the private suffix.

Public exposure requires both an explicit route and a tunnel rule:

1. Apply the `tunnel` unit and use the `public` Gateway with the Cloudflare
   proxy annotation and `{{ .Values.global.publicDomain }}` in the app values.
2. Add the exact public hostname to the ingress list in
   `infra/src/modules/platform/cloudflared.tf` before the final 404, targeting
   `https://public-istio.istio-system`. Never target `gateway-istio` from the tunnel.
   Update the tunnel allowlist test in `platform/tests/routing.tftest.hcl`.

Only `draw.mirante.ca` is enabled initially. The following example shows the
resulting `HTTPRoute` for a future website (replace `example.com` with your domain):

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: website
  namespace: website
  annotations:
    external-dns.kubernetes.io/cloudflare-proxied: "true"
spec:
  parentRefs:
    - name: public
      namespace: istio-system
      sectionName: https
  hostnames:
    - www.example.com
  rules:
    - backendRefs:
        - name: website
          port: 3000
```

The `public` Gateway supplies the DNS target for the environment's tunnel.
