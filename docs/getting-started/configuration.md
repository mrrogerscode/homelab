# Configuration

## Configure nodes

Edit `infra/production/metal/hosts.json` with your machines' static IPs, MAC addresses, and disk paths.
Installation erases the disks.

> [!NOTE]
> **Example**
>
> ```json title="infra/production/metal/hosts.json"
> {
>   "homelab-1": {"ip": "192.168.1.110", "mac_address": "02:00:00:00:00:01", "disk": "/dev/sda"},
>   "homelab-2": {"ip": "192.168.1.111", "mac_address": "02:00:00:00:00:02", "disk": "/dev/sda"},
>   "homelab-3": {"ip": "192.168.1.112", "mac_address": "02:00:00:00:00:03", "disk": "/dev/sda"},
>   "homelab-4": {"ip": "192.168.1.113", "mac_address": "02:00:00:00:00:04", "disk": "/dev/sda"}
> }
> ```

## Configure the cluster

Edit `infra/production/cluster/config.json` with your network settings.
Set `init_host` to a host in the inventory:

```json
{
  "init_host": "homelab-1",
  "vip": "192.168.1.100",
  "load_balancer_cidr": "192.168.1.224/27",
  "network": {"prefix_length": 24, "gateway": "192.168.1.1"}
}
```

For tagged node networking, add `vlan_id` to `network`, for example:

```json
"network": {"vlan_id": 121, "prefix_length": 24, "gateway": "10.100.121.1", "dns": ["10.100.121.1"]}
```

Set node IPs, the control-plane VIP, and the load-balancer pool to addresses
on that VLAN. VLAN IDs must be integers from 1 to 4094. Omit `vlan_id` or
set it to `null` to keep untagged networking.

The installed system creates `vlan121` on the NIC matching each node's
`mac_address` and places its IP, default route, and DNS configuration on that
interface, not the physical NIC. Switch ports must allow VLAN 121 tagged.
PXE and the installer remain untagged, so those ports also need an untagged
provisioning network with DHCP. The deployment machine must reach both the
provisioning network and the installed nodes' VLAN IPs. Have console access
before applying network changes to existing nodes; SSH connectivity will change.

## Configure services

Update the following settings in `infra/production/`:

- Public domain (`mirante.ca`): `domain` in `dns` and `tunnel`, `zone_name` in
  `dns`, and `public_domain` in `platform`.
- Private domain (`local.mirante.ca`): `domain` in `argocd` and `platform`.
  This also sets the Kanidm identity domain and OAuth callbacks. Configure it
  **before first install**; changing an existing identity domain requires migration.
- `network.dns` in `cluster/config.json` supplies the installed nodes and K3s
  with IPv4 resolvers. In production use UniFi, not a public fallback. The
  deployment machine must also resolve private names through UniFi for SSO and
  Forgejo setup. Allow DNS (UDP/TCP 53) and access to the gateway LoadBalancer.

Only `apps/*.yaml` is deployed. The blog example stays disabled until renamed.
See [public routing](../how-to-guides/expose-services-to-the-internet.md).

## Create credentials

Production reads Bitwarden password fields through `bw`; staging uses `pass`.
Unlock the vault before loading the environment. If a lookup matches several
items, use the intended item's UUID in `infra/production/.envrc`.

### UniFi (production)

1. Verify UniFi OS 5.x and Network 9.0.0 or later. The
   [webhook](https://github.com/home-operations/external-dns-unifi-webhook/tree/0.11.0)
   uses an undocumented local DNS API. Confirm compatibility on Network 11
   with a new hostname before retiring manual records.
2. In `platform/terragrunt.hcl`, set `unifi.host` to the controller's local
   HTTPS origin (not a Site Manager URL), and `site` to the short site name
   (`default`). Allow the cluster to reach the controller on TCP 443.
3. Keep a permanent UniFi DNS record for `unifi.local.mirante.ca` pointing to
   the controller, not the Istio gateway. It must resolve from VLAN 121 before
   ExternalDNS starts. Check `curl -sS -o /dev/null https://unifi.local.mirante.ca/`
   without disabling TLS verification. For a private CA, put **only the public
   CA certificate** in `infra/production/platform/unifi-ca.pem` and test with
   `--cacert` pointing to that file.
4. Create a dedicated local API key under **Control Plane > Integrations**.
   Limit the account to Site Admin after creating the key. Store the key as
   `homelab/production/unifi/apiKey` in Bitwarden. Never add it to Terragrunt
   inputs or the repository. Review and re-authorize the changed environment
   with `direnv allow infra/production` from the repository root.

After deployment, compare `nslookup test.local.mirante.ca 10.100.121.1` with
`kubectl -n istio-system get service gateway-istio`. The answer should match
the assigned LoadBalancer IP. Verify public DNS has no address for the private
name. Both controllers use `upsert-only`: review conflicts and clean up stale
records manually, including any old proxied records in Cloudflare.

### Cloudflare

1. Add your domain to Cloudflare and enable R2.
2. Create a token under **Manage Account** -> **Account API Tokens** -> **Create Token** -> **Start from scratch**:

| Scope | Permission | Access |
| --- | --- | --- |
| Entire Account | Account API Tokens | Edit |
| Entire Account | Workers R2 Storage | Edit |
| Specified Domains | DNS | Edit |
| Specified Domains | Zone | Read |
| Entire Account | Cloudflare One Connector: cloudflared | Edit |

Store `accountId`, `tokenId` and `token` under `homelab/production/cloudflare/`
in Bitwarden.

### Backblaze

Generate a new [B2 master application key](https://secure.backblaze.com/app_keys.htm)
and store `keyId` and `key` under `homelab/production/backblaze/` in Bitwarden.

> [!IMPORTANT]
> Each B2 account has one master application key,
> so you likely need to use the same key for both staging and production.

---

After examining the diff, commit and push the changes.
Continue with [deployment](deployment.md).
