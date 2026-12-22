# Certificate management

Certificates are generated and managed by [cert-manager](https://cert-manager.io) with [Let's Encrypt](https://letsencrypt.org),
and renewed automatically.

Production requests separate `*.local.mirante.ca` and `*.mirante.ca`
certificates for the private and public Istio gateways. Public browsers see
Cloudflare's edge certificate; `cloudflared` verifies the public gateway's
origin certificate. LAN and VPN clients see the private gateway's certificate.
Both gateways use the same Cloudflare DNS-01 solver in the public `mirante.ca`
zone. Only validation TXT records are needed there for private certificates,
not application addresses. Allow cert-manager to query public recursive DNS
at `1.1.1.1` and `8.8.8.8` on port 53 for its self-checks.

cert-manager watches `Gateway` resources across the cluster.
When you create a `Gateway` with the issuer annotation:

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  annotations:
    cert-manager.io/cluster-issuer: acme
  name: gateway
  namespace: istio-system
spec:
  gatewayClassName: istio
  listeners:
    - name: https
      hostname: '*.example.com'
      port: 443
      protocol: HTTPS
      tls:
        mode: Terminate
        certificateRefs:
          - name: wildcard-tls
      allowedRoutes:
        namespaces:
          from: All
```

```mermaid
flowchart LR
  User -- 6 --> Gateway

  subgraph cluster[Homelab cluster]
    Gateway --- Secret
    Gateway -. 1 .-> Certificate
    Certificate -. 5 .-> Secret
    Certificate -- 2 --> CertificateRequest -- 3 --> Order -- 4 --> Challenge
  end

  Order -.- ACMEServer[ACME server]

  subgraph dnsprovider[DNS provider]
    TXT
  end

  Challenge -- 4.a --> TXT
  ACMEServer -.- Challenge
  ACMEServer -. "4.b" .-> TXT
```

1. cert-manager creates a corresponding `Certificate` resource
2. Based on the `Certificate` resource, cert-manager creates a `CertificateRequest` resource to request a signed certificate from the configured `ClusterIssuer`
3. The `CertificateRequest` will create an order with an ACME server (we use Let's Encrypt), which is represented by the `Order` resource
4. Then cert-manager will perform a [DNS-01](https://cert-manager.io/docs/configuration/acme/dns01) `Challenge`:
    1. Create a DNS TXT record (contains a computed key)
    2. The ACME server retrieve this key via a DNS lookup and validate that we own the domain for the requested certificate
5. cert-manager stores the certificate (typically `tls.crt` and `tls.key`) in the `Secret` specified in the `Gateway` configuration
6. Now you can access the HTTPS website with a valid certificate

A much more detailed diagram can be found in the official documentation under [certificate lifecycle](https://cert-manager.io/docs/concepts/certificate/#certificate-lifecycle).
