# 3. Hyper-V and Active Directory

[← Back to overview](../README.md)

I use this environment to test client work before it goes live: batch scripts, Intune deployments, tenant changes and larger overhauls. It's also where I try out new automation ideas.

## Hyper-V host

| Item | Value |
|---|---|
| Hardware | Core i7-10700K (8C/16T), 64 GB RAM, 1 TB SATA SSD, 2.5 GbE |
| OS | Windows Server 2025 Standard (evaluation, Desktop Experience) with the Hyper-V role. It replaced Windows 10 Pro in December 2026: [how the move went](#moving-the-host-to-windows-server-2025) |
| Network | External virtual switch bound to the 2.5 GbE NIC, shared with the host |
| Placement | VLAN 2 (Windows Server), static address |
| Other | Only runs Hyper-V |

### Virtual machines

All five are Generation 2 (UEFI, Secure Boot) on the External Switch.

| Name | Role | OS | vCPU / RAM | Disk |
|---|---|---|---|---|
| DC01 | Main domain controller, Global Catalog, Entra Connect, file server | Windows Server 2025 | 2 / 8 GB dynamic (4 to 16) | 127 GB |
| DC02 | Domain controller, DNS, all FSMO roles | Windows Server 2025 | 1 / 8 GB | 128 GB |
| WS01 | Domain workstation (IT OU) | Windows 11 Business | 2 / 8 GB | 127 GB |
| WS02 | Cloud-joined client (Microsoft Entra ID) for testing Intune deployments; kept out of the domain on purpose | Windows 11 Pro | 2 / 8 GB | 127 GB |
| WS-TEST | Disposable client joined to the on-premises domain, reset with checkpoints | Windows 11 | 2 / 8 GB | 80 GB |

The clients cover different join types on purpose, so I can test the same change against each: WS02 is joined only to Entra ID, WS-TEST to the on-premises domain.

Windows 11 VMs have a virtual TPM. Checkpoints are **disabled** on both DCs, and automatic checkpoints are off everywhere; named checkpoints ("freshly joined", "pre domain removal") give repeatable starting points for client testing.

### Moving the host to Windows Server 2025

The host ran Windows 10, which was past end of support. Windows Server can't be installed over Windows 10 and keep everything, so I did a clean install and restored the VMs: export each one, encrypt it, copy it to network storage, reinstall, import. The virtual TPM certificates went with them, because the Windows 11 VMs don't start on another host without them.

| Problem | Cause | Fix |
|---|---|---|
| One VM's copy was damaged | Not found. The memory test, a compression benchmark and the event log were all clean | The test after copying caught it before anything was erased. I redid the copies in two stages: create and test on the host, then send and compare SHA-256 hashes |
| DC01 didn't start after the import | Its virtual DVD drive still pointed at an ISO that was gone | Emptied the drive |
| SYSVOL replication was stuck on both DCs (DFSR event 4614) | Both were imported at the same time, so each one waited for the other to send it a copy | Checked AD replication and backed up SYSVOL first, then ran Microsoft's authoritative DFSR sync with the PDC Emulator as the source. Both DCs ended in state 4 with all policies present |

## Active Directory design

| Item | Value |
|---|---|
| Domain | `corp.example.com` (NetBIOS `CORP`) |
| Functional levels | Domain: Windows Server 2025. Forest: Windows Server 2016 |
| Domain controllers | 2 writable, both Global Catalogs, replication verified |
| FSMO roles | All five on DC02 |
| Sites | Default-First-Site-Name |

```mermaid
flowchart TB
  DC1["DC01<br/>GC · Entra Connect"] <-->|AD replication| DC2["DC02<br/>GC · DNS · PDC · RID · Infra · Schema · Naming"]
  DC1 -.->|Entra Connect sync| ENTRA["Microsoft Entra ID"]
  ENTRA --> INTUNE["Microsoft Intune"]
  GPO["GPO: Intune enrollment"] --> WS["Windows 11 clients"]
  WS --> INTUNE
```

### OU structure

Department OUs, each split into Users and Computers, so user and computer GPOs can be linked separately.

```
corp.example.com
├── Domain Controllers
├── Finance ── Users / Computers
├── HR ─────── Users / Computers
├── IT ─────── Users / Computers
└── Sales ──── Users / Computers
```

### Group strategy (AGDLP)

Permissions are never granted to users directly.

```
Accounts ──► Global role groups ──► Universal group ──► Domain local resource group ──► Permission
             Inside Sales            All Company Sales   Modify Sales DB                 Modify on Sales DB
             Outside Sales
             Sales Support
```

### Group Policy

| GPO | Linked to | Effect |
|---|---|---|
| Default Domain Policy | Domain | Password policy (complexity, history 24, max age 42 days) |
| Default Domain Controllers Policy | Domain Controllers | DC baseline |
| Sign In Warning | IT \ Computers | Legal notice before sign-in |
| Wallpapers | IT \ Users | Standard desktop |
| Intune enrollment | IT \ Computers | Automatic MDM enrollment into Intune |

### Hybrid identity

- **Microsoft Entra Connect** on the main DC synchronizes users to Microsoft Entra ID.
- The tenant's `onmicrosoft.com` domain is registered as an alternate UPN suffix.
- Domain-joined computers in the IT OU become **hybrid Entra joined** and auto-enroll in **Intune** through Group Policy.
