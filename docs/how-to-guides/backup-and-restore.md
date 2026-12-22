# Backup and restore

## Prerequisites

From the development shell, select the environment and its kubeconfig:

```sh
env=production
export KUBECONFIG="$PWD/infra/$env/kubeconfig.yaml"
```

## Back up the cluster

Velero runs hourly backups. To create one now:

```sh
velero backup create --from-schedule velero-cluster --wait
velero backup get
velero backup describe BACKUP_NAME --details
```

Check the result for warnings and failed uploads.

## Update existing Kopia repositories

Backups still run hourly. To reduce Backblaze B2 Class C requests, Velero
validates the storage location every 15 minutes, syncs the backup inventory
every 30 minutes and defaults new repositories to daily maintenance.
Changing these intervals does not reset a transaction cap already reached.

After applying the platform changes in `infra/src/modules/platform/velero.tf`
and letting Argo CD sync Velero, review the existing repositories. Velero
stores the maintenance interval on each repository when it is created.

```sh
kubectl -n velero get backuprepositories.velero.io \
  -o custom-columns=NAME:.metadata.name,TYPE:.spec.repositoryType,LOCATION:.spec.backupStorageLocation,INTERVAL:.spec.maintenanceFrequency
```

Run this once to change only hourly Kopia repositories on the `default`
storage location. Other intervals and storage locations are left untouched.

```bash
(
  set -eo pipefail
  kubectl -n velero get backuprepositories.velero.io -o json |
    jq -r '.items[] | select(.spec.repositoryType == "kopia"
      and .spec.backupStorageLocation == "default"
      and (.spec.maintenanceFrequency == "1h0m0s" or .spec.maintenanceFrequency == "1h"))
      | .metadata.name' |
    while read -r repo; do
      kubectl -n velero patch backuprepositories.velero.io "$repo" \
        --type=merge -p '{"spec":{"maintenanceFrequency":"24h0m0s"}}'
    done
)
```

Repeat the inspection to confirm `24h0m0s`. Once `velero backup-location get`
shows `Available`, verify the next hourly backup and its uploads.

## Restore an application

Pause the affected Argo CD Applications and their ApplicationSet, then stop the workloads.

Start in read-only mode:

```sh
export TF_VAR_recovery_mode=true
(cd "infra/$env/platform" && terragrunt run apply)
```

Check that app reconciliation remains paused after applying the platform.

Select a backup and restore the app namespace:

```sh
velero backup get
velero restore create --from-backup BACKUP_NAME --include-namespaces APP_NAMESPACE --wait
velero restore get
velero restore describe RESTORE_NAME --details
```

Verify the restored data before resuming workloads and GitOps reconciliation.
Then resume scheduled backups:

```sh
unset TF_VAR_recovery_mode
(cd "infra/$env/platform" && terragrunt run apply)
```
