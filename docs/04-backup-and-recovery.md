# 4. Backup and recovery

[← Back to overview](../README.md)

## Strategy

| Layer | Method | Frequency | Retention |
|---|---|---|---|
| Proxmox guests | Proxmox Backup Server, snapshot mode, deduplicated | Daily 23:30 | 7 daily, 4 weekly, 2 monthly, pruned by the backup server |
| Proxmox test VMs | Manual snapshots before risky changes | As needed | Until merged |
| Hyper-V VMs | Named checkpoints for test clients | As needed | Until merged |
| Notes / documentation | Self-hosted CouchDB sync with end-to-end encryption, plus the Proxmox backup of that container | Continuous | n/a |

## Proxmox Backup Server

| Item | Value |
|---|---|
| Runs as | Container on pve4 |
| Datastore | 700 GB on a dedicated 1 TB HDD (separate from all guest disks) |
| Connection | Dedicated API token; server certificate fingerprint pinned on the cluster |
| Job scope | Every guest except the backup server itself and two test VMs |

```mermaid
flowchart LR
  P1["pve guests"] --> PBS
  P3["pve3 guests"] --> PBS
  P4["pve4 guests"] --> PBS["Proxmox Backup Server<br/>dedup + prune"]
  PBS --> HDD[("1 TB HDD")]
  PBS -. planned .-> OFF["Off-node copy"]
```

## Recovery approach

What I have recovered so far, with the problems and fixes:

- **A whole Hyper-V host:** [five VMs restored onto a new install](03-hyper-v-and-active-directory.md#moving-the-host-to-windows-server-2025).
- **Active Directory's SYSVOL:** [rebuilt on both domain controllers](08-incident-reports.md#sysvol-stopped-replicating-after-both-domain-controllers-were-restored) after that restore.

The nightly jobs are checked every morning ([how](06-maintenance.md#backup-verification-and-recovery)). Restoring from them is the next test.

## Known gaps and plan

- The datastore sits on one disk in one node. **Planned:** an off-node copy through a PBS sync job or an external target.
- Hyper-V VMs are not yet in a scheduled backup. **Planned:** Windows Server Backup on the DCs (system state) and periodic VM export.
- In December 2026 I restored all five Hyper-V VMs from encrypted copies when I [moved the host to a new OS](03-hyper-v-and-active-directory.md#moving-the-host-to-windows-server-2025). I haven't tested a restore from the nightly Proxmox backups yet. **Planned:** a monthly test that restores a container to a spare ID with no network, checks that it boots, and deletes it.
