# Home Lab Infrastructure

![Proxmox VE](https://img.shields.io/badge/Proxmox_VE-9.3-E57000?logo=proxmox&logoColor=white)
![Hyper-V](https://img.shields.io/badge/Hyper--V-Gen_2-0078D4?logo=windows&logoColor=white)
![Windows Server](https://img.shields.io/badge/Windows_Server-2025-0078D4?logo=windows&logoColor=white)
![Active Directory](https://img.shields.io/badge/Active_Directory-AGDLP_%7C_GPO-0078D4)
![Entra ID](https://img.shields.io/badge/Microsoft_Entra-Connect_%7C_Intune-0078D4?logo=microsoft&logoColor=white)
![UniFi](https://img.shields.io/badge/UniFi-4_VLANs_%2B_DMZ-0559C9?logo=ubiquiti&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-automation-5391FE?logo=powershell&logoColor=white)
![n8n](https://img.shields.io/badge/n8n-monitoring-EA4B71?logo=n8n&logoColor=white)
![pfSense](https://img.shields.io/badge/pfSense-2.9-212121?logo=pfsense&logoColor=white)
![Suricata](https://img.shields.io/badge/Suricata-IDS-EF6C00)
![T-Pot](https://img.shields.io/badge/T--Pot-honeypot-E20074)

I built this lab to practice running real infrastructure from end to end: designing it, securing it, monitoring it, patching it and fixing it when it breaks. It's also where I test client work before it goes live, such as batch scripts, Intune deployments, tenant changes and larger overhauls, and where I try out new automation ideas.

I run it like a small company's network: a **3-node Proxmox VE cluster**, a **Hyper-V host** running an **Active Directory domain** with **hybrid identity to Microsoft Entra ID and Intune**, a **segmented UniFi network**, filtered DNS, VPN-only remote access, nightly backups and an **internet-facing honeypot** contained in its own DMZ.

The documentation covers the design and the reasons behind it, the access model, backups, maintenance, the problems I hit and how I fixed them, and a prioritized list of what I still want to improve.

## What it's for

| Goal | What I built | What came out of it |
|---|---|---|
| Test client work before it goes live | A Windows environment with its own domain, client PCs, Entra ID tenant and Intune | Scripts, deployments and tenant changes are tried here first, so mistakes show up in the lab and not at a client |
| Run Windows and cloud identity together | An Active Directory domain with two Windows Server 2025 domain controllers, synced to Microsoft Entra ID | Domain PCs in the IT OU join Entra ID and enroll in Intune automatically |
| Study real attacks without risking the network | A T-Pot honeypot on its own hardware, behind two firewalls | 5.66 million interactions from 39,764 IP addresses in 30 days. Every containment control was tested before it went online |
| Find problems before they turn into outages | n8n workflows that check backups, guests, storage and DNS | The first runs caught a VM whose backups had been failing silently for 29 days |
| Keep everything patched without losing the cluster | Upgrades one node at a time, with a quorum check before each reboot | 660 packages, 223 of them security fixes, across three hosts in one night |
| Know what is running and what changed | Inventory scripts for Proxmox, Hyper-V and Active Directory, plus a public changelog | My own audit, with each finding ranked and tracked on the [roadmap](docs/05-security-and-operations.md#audit-and-remediation-roadmap) |

> The Active Directory domain and domain controller names are sanitized for publication. Only private (RFC 1918) address ranges are shown.

---

## At a glance

| | |
|---|---|
| **Compute** | 4 physical hosts (3 Proxmox nodes + 1 Hyper-V host) plus a dedicated honeypot sensor: 40 CPU threads, 128 GB RAM, about 3.3 TB of storage |
| **Workloads** | 8 LXC containers and 7 KVM VMs on Proxmox; 5 Hyper-V VMs |
| **Identity** | `corp.example.com` AD domain: 2 Windows Server 2025 DCs, department OUs, AGDLP, GPO, Entra Connect, Intune |
| **Network** | UniFi gateway and switch, 5 VLANs including a DMZ zone, DHCP reservations, AdGuard DNS filtering |
| **Remote access** | Tailscale mesh VPN with a subnet router; no inbound ports to any internal network |
| **Threat research** | T-Pot honeypot on dedicated hardware behind a pfSense DMZ firewall (PCIe NIC passthrough), Suricata IDS, default-deny rate-limited egress |
| **Backup** | Proxmox Backup Server with nightly deduplicated jobs and server-side pruning |
| **Monitoring** | n8n workflows that check backups, stopped guests, disk space, DNS and the backup server, and post to Discord; a separate check on another node watches n8n itself |
| **Tooling** | Read-only PowerShell and Bash inventory scripts, Proxmox REST API, PowerShell Direct |

## Architecture

```mermaid
flowchart TB
  ISP["Fiber ISP"] -->|"honeypot ports forwarded to the DMZ only"| GW["UniFi Cloud Gateway Ultra<br/>zone firewall · DHCP · inter-VLAN routing"]
  GW --> SW["UniFi Switch Lite 8 PoE"]
  GW --> WIFI["Wi-Fi mesh · VLAN 3"]

  subgraph V1["VLAN 1 · Infrastructure 192.168.1.0/24"]
    direction TB
    PVE["Proxmox VE cluster<br/>pve · pve3 · pve4"]
    PBS["Proxmox Backup Server"]
    DNS["AdGuard Home"]
    MON["Pulse monitoring · n8n automation"]
  end

  subgraph V2["VLAN 2 · Windows Server 192.168.2.0/24"]
    direction TB
    HV["Hyper-V host"]
    DC1["DC01<br/>main DC · Entra Connect"]
    DC2["DC02<br/>DC · DNS · FSMO"]
    W11["Windows 11 clients"]
  end

  subgraph DMZ["DMZ zone · VLAN 99 → honeypot segment 10.99.10.0/24"]
    direction LR
    PF["pfSense DMZ firewall<br/>VM 210 on pve4 · Suricata IDS"]
    HP["T-Pot honeypot sensor<br/>dedicated laptop"]
    PF ===|"passthrough NIC<br/>direct cable"| HP
  end

  SW --> V1
  SW -->|Hyper-V host on switch port 4| V2
  SW -->|VLAN 99 tagged to pve4| PF
  PVE -.-|hosts VM 210| PF
  V1 ~~~ DMZ
  DC1 <-->|replication| DC2
  DC1 -.->|sync| ENTRA["Microsoft Entra ID · Intune"]
  PVE -->|nightly| PBS
  GW -->|upstream DNS| DNS
  TS["Tailscale VPN"] -.->|subnet router| PVE
```

## Documentation

| # | Section | What's covered |
|---|---|---|
| 1 | [Network](docs/01-network.md) | Topology, VLAN design and isolation, IP plan, DNS path, remote access |
| 2 | [Proxmox VE cluster](docs/02-proxmox-cluster.md) | Nodes, storage, every container and VM, access model |
| 3 | [Hyper-V and Active Directory](docs/03-hyper-v-and-active-directory.md) | Hyper-V host and VMs, AD design, OUs, AGDLP, GPOs, hybrid identity |
| 4 | [Backup and recovery](docs/04-backup-and-recovery.md) | Backup layers, PBS design, retention, known gaps |
| 5 | [Security and operations](docs/05-security-and-operations.md) | Controls, monitoring, change management, audit roadmap |
| 6 | [Operations and maintenance](docs/06-maintenance.md) | Build standards, patch management, backup verification, documentation |
| 7 | [DMZ honeypot](docs/07-dmz-honeypot.md) | Internet-facing T-Pot behind pfSense: design, firewall policy, IDS, validation, troubleshooting |
| 8 | [Incident reports](docs/08-incident-reports.md) | What broke, why, how I fixed it and what is still open |
|  | [Changelog](CHANGELOG.md) | Notable infrastructure changes |

## Scripts

| Script | Runs on | Purpose |
|---|---|---|
| [`proxmox-inventory.sh`](scripts/proxmox-inventory.sh) | Any Proxmox node | Cluster, storage, backup jobs, per-node network, every guest's config and IPs |
| [`Collect-HyperVInventory.ps1`](scripts/Collect-HyperVInventory.ps1) | Hyper-V host (admin) | Hardware, switches, VMs, VHDX chains, checkpoints, Secure Boot/TPM, integration services |
| [`Collect-DomainInventory.ps1`](scripts/Collect-DomainInventory.ps1) | Hyper-V host (admin) | Uses **PowerShell Direct** to query the DC: domain, forest, FSMO, replication, OUs, groups, GPO links, password policy, DNS, DHCP |
| [`honeypot-alerting/`](scripts/honeypot-alerting/) | Honeypot sensor (systemd timers) | Daily Discord digest of attacker activity and 5-minute alerts for signs the sensor itself is compromised |
| [`node-watch/`](scripts/node-watch/) | A second Proxmox node (systemd timer) | Checks the node that runs the monitoring every minute, and alerts on Discord if it goes down |

The three inventory scripts only read; they change nothing. The honeypot scripts read T-Pot's data and post to Discord. `node-watch` only checks whether pages answer.

## Skills demonstrated

| Area | Skills | Where to see it |
|---|---|---|
| **Systems** | Windows Server 2025 · Active Directory DS · Group Policy · DNS · Hyper-V · Proxmox VE (LXC/KVM) · Proxmox Backup Server · Debian Linux · Docker | [Proxmox](docs/02-proxmox-cluster.md), [Hyper-V and AD](docs/03-hyper-v-and-active-directory.md) |
| **Cloud and identity** | Microsoft Entra ID · Entra Connect · hybrid join · Intune (MDM auto-enrollment) · AGDLP · least-privilege service accounts and API tokens | [Hybrid identity](docs/03-hyper-v-and-active-directory.md#hybrid-identity) |
| **Networking** | 802.1Q VLANs · network isolation · UniFi zone-based firewall · pfSense (NAT, aliases, limiters, Kea DHCP) · egress filtering · DHCP reservations · DNS filtering · VLAN-aware bridges · PCIe passthrough (VFIO/IOMMU) · Tailscale subnet routing · RSTP | [Network](docs/01-network.md), [DMZ firewall policy](docs/07-dmz-honeypot.md#network-and-firewall-policy) |
| **Security** | Honeypot deployment (T-Pot, Cowrie) · Suricata IDS (ET Open) · Elastic Stack / Kibana · containment testing · SSH hardening · threat-intelligence sharing | [DMZ honeypot](docs/07-dmz-honeypot.md) |
| **Operations** | Patch management · backup design and monitoring · root-cause troubleshooting · server migration and recovery · auditing and risk-ranked remediation · change tracking · snapshots and checkpoints · technical documentation | [Maintenance](docs/06-maintenance.md), [Incident reports](docs/08-incident-reports.md), [Problems found and fixed](docs/07-dmz-honeypot.md#problems-found-and-fixed), [Changelog](CHANGELOG.md) |
| **Automation** | PowerShell (including PowerShell Direct) · Bash · Proxmox REST API · n8n (scheduled monitoring and alerting) | [Scripts](scripts/), [n8n monitoring](docs/05-security-and-operations.md#automated-monitoring-n8n) |
