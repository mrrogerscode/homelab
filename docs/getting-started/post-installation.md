# Post-installation

## Access the cluster

Export the environment's kubeconfig, e.g., production:

```sh
export KUBECONFIG="$PWD/infra/production/kubeconfig.yaml"
```

## Create users

Follow the [user onboarding guide](user-onboarding.md) to create accounts and assign access.
Use SSO to sign in to applications.

## Subscribe to monitoring alerts

ntfy uses its own accounts, not SSO. Create a regular reader once per cluster
and enter a new password at the prompt. Do not use Alertmanager's `alerts`
account or its publishing token.

```sh
kubectl -n monitoring-system exec -it deployment/ntfy -- ntfy user add alerts-reader
kubectl -n monitoring-system exec deployment/ntfy -- ntfy access alerts-reader alerts ro
```

Open `https://ntfy.<private-domain>` on the LAN or VPN, sign in as
`alerts-reader`, and subscribe to the `alerts` topic on that server. Allow
browser notifications and keep the tab open. The account and read-only grant
are stored on the ntfy persistent volume.

Notifications group alerts by namespace, alert name and severity. Each shows
the firing and resolved counts and a short summary when shared by the group.
Open the notification to view alerts in Grafana.

## Verify backups

Follow the [backup and restore guide](../how-to-guides/backup-and-restore.md) to check backups and restore data.

## Run tests

Run offline checks:

```sh
just test
```

Run live tests against staging:

```sh
just test e2e staging
```

See the [testing reference](../reference/testing.md) for individual checks.
