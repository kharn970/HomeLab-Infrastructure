# 5. Security and operations

[← Back to overview](../README.md)

## Security controls in place

| Area | Control |
|---|---|
| Perimeter | No inbound port forwards to internal networks; remote access only through Tailscale. Honeypot ports forward only to the DMZ firewall |
| Segmentation | 5 VLANs (one an isolated, unused VLAN); honeypot DMZ behind two independent firewall layers (UniFi zone policies and pfSense), with the sensor on separate hardware |
| Detection | Suricata IDS (ET Open) on the DMZ firewall and on the honeypot sensor; firewall tripwire rules log any DMZ attempt to reach a private address |
| Egress | DMZ limited to HTTP/HTTPS outbound, rate-limited to 10 Mbit/s, logged default deny |
| DNS | Network-wide filtering through AdGuard Home |
| Least privilege | Read-only auditor account for documentation; read-only API tokens for monitoring; Domain, Enterprise and Schema Admins limited to a single admin account |
| Identity | AGDLP group model, department OUs, pre-logon legal banner by GPO, Intune enrollment |
| Endpoints | Windows 11 VMs on UEFI with Secure Boot and vTPM 2.0 |
| Containers | All LXC containers unprivileged |
| Data | End-to-end encrypted note sync |
| Switching | RSTP, rogue DHCP server detection, DHCP guarding on the DMZ VLAN; each server port carries only the VLANs its guests use |

## Monitoring

- **Pulse** dashboard for node, guest and storage health across the cluster.
- **UniFi** client and device monitoring, plus a daily WAN speed test.
- Backup job notifications through the Proxmox notification system.
- Honeypot sensor: daily Discord digest and 5-minute compromise alerts ([section 7](07-dmz-honeypot.md#alerting)).

### Automated monitoring (n8n)

Six n8n workflows check the lab through read-only API accounts and report to a private Discord channel:

| Workflow | Schedule | Alerts on |
|---|---|---|
| Daily backup report | Daily 07:00 | Checks last night's backup log for every guest except a short exclusion list; reports any that failed or were skipped, plus datastore usage |
| Guests down check | Every 15 min | A guest that should always run stops, or a node goes offline; alerts once on change and again on recovery |
| Disk space watch | Every 6 h | Storage pools, node root disks and container disks crossing 80/90% (containers 85/95%), plus a Monday summary |
| Weekly docs update | Sundays 06:00 | Regenerates the infrastructure inventory from the API and reports what changed since the previous week |
| DNS health | Every 5 min | AdGuard Home stops, filtering is switched off, or its upstream resolver doesn't answer |
| Backup server health | Daily 07:15 | Garbage collection, prune, verify or other tasks fail, or the datastore fills up; full summary on Mondays |

State (what was already reported) is kept in workflow static data so alerts fire on changes, not every run. The first runs caught a VM whose backups had silently failed for 29 days and a node running its backup window in the wrong time zone.

### Watching the monitor

n8n runs on pve4, so it can't report that pve4 is down. [`node-watch`](../scripts/node-watch/), a small script on another node, checks pve4 and n8n every minute and posts to Discord by itself.

## Change management

Each managed system has a documentation page with a dated change log. Before a risky change, the guest is snapshotted (Proxmox) or checkpointed (Hyper-V). After the change, the documentation and the remediation tracker are updated.

## Audit and remediation roadmap

Findings from the latest read-only audit, prioritized:

| Priority | Finding | Remediation |
|---|---|---|
| High | Backups stored on a single disk in one node | Add off-node replication of the PBS datastore |
| High | DNS role on only one DC | Install DNS on the second DC; each DC uses the other one first and itself second |
| Medium | Hyper-V time synchronization enabled on DC VMs | Disable for DCs; PDC Emulator syncs to external NTP |
| Medium | AD Recycle Bin not enabled | Enable the Recycle Bin |
| Medium | Some services on dynamic DHCP addresses | Add DHCP reservations |
| Medium | The fixes from the [December power outage](08-incident-reports.md#a-power-outage-took-down-a-node-and-nothing-alerted) haven't been tested in a real power cut | Cut pve4's power for five minutes; the alert must arrive and the node must start by itself |
| Low | The DMZ firewall VM is not on the stopped-guest alert list | Add it to the n8n guests-down workflow |
