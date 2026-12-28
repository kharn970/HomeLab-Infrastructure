# 6. Operations and maintenance

[← Back to overview](../README.md)

The standards I follow to keep the lab consistent, patched, recoverable and documented.

## Build standards

New systems start from the same baseline:

| Standard | Applied as |
|---|---|
| Placement by role | Infrastructure on **pve**, applications on **pve3**, Windows, lab and backup workloads on **pve4** |
| Isolation | Unprivileged LXC containers by default; VMs only where a full kernel or Windows is required |
| Networking | Each switch port carries only the VLANs that node's guests use, and a guest that needs a VLAN is tagged into it ([how each node does it](01-network.md#vlans)); infrastructure services on static IPs with matching DHCP reservations |
| Protection | Covered by the nightly backup job automatically; only the backup server itself and disposable test VMs are excluded |
| Identity | Users and computers placed in department OUs; access granted through role groups (AGDLP) |
| Documentation | Inventory, network plan and changelog updated after each change |

## Patch management

| Platform | Approach |
|---|---|
| Proxmox VE | One node at a time. Guests are shut down for the reboot because they use local disks, and cluster quorum is confirmed before moving to the next node |
| Windows Server | One domain controller at a time |
| Containers and test VMs | Snapshot or checkpoint first, then patch |

## Backup verification and recovery

- An n8n workflow checks the nightly job's log every morning and reports any guest that failed or was skipped, so I find out the same day.
- All five Hyper-V VMs were restored from copies in December 2026, when I [rebuilt the host](03-hyper-v-and-active-directory.md#moving-the-host-to-windows-server-2025). A restore from the nightly Proxmox backups hasn't been tested yet; the plan is in [Backup and recovery](04-backup-and-recovery.md#known-gaps-and-plan).

## Monitoring-driven maintenance

Alerts decide what I fix first. The [n8n workflows](05-security-and-operations.md#automated-monitoring-n8n) report stopped guests, low disk space, DNS problems and backup failures. Anything I can't fix straight away goes on the [remediation roadmap](05-security-and-operations.md#audit-and-remediation-roadmap).

## Documentation

I write these pages myself and use scripts to collect the facts, so the settings come from the live systems and not from memory.

| Source | Collected by |
|---|---|
| Proxmox cluster, storage, backup jobs and every guest | [`proxmox-inventory.sh`](../scripts/proxmox-inventory.sh) and a weekly n8n workflow that compares the inventory with the previous week |
| Hyper-V host, VMs, disks and checkpoints | [`Collect-HyperVInventory.ps1`](../scripts/Collect-HyperVInventory.ps1) |
| Active Directory, GPOs, DNS and DHCP | [`Collect-DomainInventory.ps1`](../scripts/Collect-DomainInventory.ps1) over PowerShell Direct |

All three scripts only read; they change nothing.
