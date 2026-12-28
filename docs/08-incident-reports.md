# 8. Incident reports

[← Back to overview](../README.md)

Three problems from December 2026, written up the way I would for a team: what happened, why, how I fixed it and what is still open. Times are US Central.

| Date | Incident | Impact | Status |
|---|---|---|---|
| 2026-12-27 | [SYSVOL stopped replicating after both domain controllers were restored](#sysvol-stopped-replicating-after-both-domain-controllers-were-restored) | Group Policy files couldn't replicate between the DCs | Fixed |
| 2026-12-26 | [VLANs reached servers that didn't need them](#vlans-reached-servers-that-didnt-need-them) | Guests on two nodes could see traffic from other networks | Fixed |
| 2026-12-21 | [A power outage took down a node, and nothing alerted](#a-power-outage-took-down-a-node-and-nothing-alerted) | About 29 hours without the honeypot firewall, automation, alerts and backups | Fixed; a full outage test is still to do |

---

## SYSVOL stopped replicating after both domain controllers were restored

**Summary:** I moved the Hyper-V host to Windows Server 2025 and restored both domain controllers from copies. SYSVOL, the shared folder that holds Group Policy files and logon scripts, stayed stuck in its first sync on both. I made one DC the source and let the other copy from it.

### How I found it

Microsoft warns about this when every DC is restored at once, so I checked SYSVOL before using the domain. Both DCs logged DFSR event 4614 and stayed in state 2, which means "waiting for the first sync".

### Root cause

A restored DC doesn't trust its own copy of SYSVOL. It asks another DC for a good one. I had restored both, so each waited for the other and neither could be the source. Active Directory itself uses a different replication system and was working normally.

### Fix

I backed up SYSVOL on both DCs and confirmed that Active Directory replication was clean. Then I followed Microsoft's authoritative sync procedure, with DC02 as the source because it holds the PDC Emulator role.

| Step | Why | Event that confirmed it |
|---|---|---|
| Stop the DFS Replication service on both DCs, then turn SYSVOL replication off for both in Active Directory. Mark DC02 as authoritative | Neither DC can overwrite the other while the source is being chosen | |
| Start the service on DC02 | It reads the new setting | 4114: SYSVOL replication is off |
| Turn replication back on for DC02 | It declares its own copy the good one | 4602: SYSVOL initialized as the source |
| Start the service on DC01, then turn replication back on | It copies everything from DC02 | 4114, then 4604: first sync finished |

**Checked afterwards:** both DCs in state 4 (normal), SYSVOL and NETLOGON shared on both, all five policies present, and no Active Directory replication errors.

### What I learned

- Restoring every DC at once always needs this step. With a working DC still online, the restored one simply copies from it.
- The order matters. Marking the wrong DC as the source would push its older or empty copy to the other one, which is why the backup came first.
- **Still open:** the DCs aren't in a scheduled backup yet. It is on the [backup plan](04-backup-and-recovery.md#known-gaps-and-plan).

Microsoft's documentation: [restoring virtual domain controllers](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/get-started/virtual-dc/virtualized-domain-controller-deployment-and-configuration), [forcing an authoritative SYSVOL sync](https://learn.microsoft.com/en-us/troubleshoot/windows-server/group-policy/force-authoritative-non-authoritative-synchronization).

---

## VLANs reached servers that didn't need them

**Summary:** The switch sent every VLAN to every Proxmox node, and on two nodes that traffic was passed on to the guests. A compromised guest could have listened to networks it had no business seeing. I limited each switch port to the VLANs that node's guests use.

### Timeline

| Date | Event |
|---|---|
| 2026-11-22 | While testing the honeypot, I saw broadcasts from the DMZ VLAN inside a VM on a different node. I put it on the remediation roadmap |
| 2026-12-26 | Captured on the nodes themselves to confirm the cause, then fixed the ports one at a time |

### Root cause

Two settings that are harmless alone caused it together:

1. The switch ports were on *Allow All*, so every VLAN reached every node.
2. The network bridge on pve and pve3 isn't VLAN-aware, so it doesn't filter by VLAN. It passes tagged traffic to every guest attached to it.

### Fix and proof

I captured tagged traffic on the nodes' network cards with `tcpdump -eni nic0 vlan`: on pve and pve3 before the change, and on all three after it. `-e` shows the VLAN tag, `-n` skips name lookups, `-i nic0` picks the physical card, and `vlan` keeps only tagged frames.

| Node | VLANs its guests use | Before | After |
|---|---|---|---|
| pve | None | VLANs 2, 3, 4 and 99 arriving | No tagged frames in 2 minutes |
| pve3 | 3 | VLAN 99 arriving as well | 50 of 50 frames were VLAN 3 |
| pve4 | 2 and 99 | Port allowed every VLAN | Only VLANs 2 and 99 |

After each change I checked that the services on that node still answered.

### What I learned

- The firewall between VLANs only sees traffic that goes through the gateway. A guest that can join a VLAN directly goes around it.
- A switch port should carry only the VLANs the device behind it needs. *Allow All* is easy to set up and easy to forget.
- It stayed open for 34 days, while the honeypot was online. A finding that weakens the separation between networks should be fixed before something risky goes live.
- **Not tested:** I proved that the traffic arrived, but didn't try sending traffic into another VLAN from a guest.

---

## A power outage took down a node, and nothing alerted

**Summary:** A power outage shut down pve4, and it didn't come back on when the power did. It stayed off for about 29 hours, until I started it by hand. No alert was sent, because the system that sends the alerts runs on the same node.

### Timeline

| Time | Event |
|---|---|
| 21 Dec, 16:39 | Last event recorded by the honeypot |
| 21 Dec, 23:30 | The nightly backup couldn't run, because the backup server was down too |
| 22 Dec, 19:02 | The honeypot's planned 30 days ended while it was offline |
| 22 Dec, 21:25 | Events arrive again after I started the node by hand. The automation server is back by 21:30 |

### Impact

- pve4 runs the honeypot's firewall, the automation server and the backup server, so all three were down.
- The honeypot lost the last 26.4 hours of its collection. With the earlier hardware faults, it collected for 86.8% of the 30 days.
- The honeypot sits behind that firewall, so it was cut off from the internet and not left exposed.

### Root cause

- **Why it went down:** the power outage.
- **Why it stayed down:** its BIOS setting for a power loss (*AC Recovery*) was set to Off, so it waited for someone to press the button.
- **Why nobody knew:** the alerts run on the node that failed. I had already seen this on 24 November, when a network card fault took the same node offline and I only noticed because a dashboard wouldn't load. I wrote it down but hadn't fixed it.

### Fix

Both done on 27 December:

- **Power:** I changed *AC Recovery* from Off to On. pve4 is a Dell, so Linux can read and change its BIOS settings under `/sys/class/firmware-attributes/`. It took effect after a restart, and I confirmed the new value afterwards. The node that now does the checking had the same setting, so I changed it there too.
- **Alerts:** a small script on another node, [`node-watch`](../scripts/node-watch/), checks pve4 and the automation server every minute. It posts to Discord after three failed checks in a row, and again on recovery.

### What is still open

| Action | What it prevents |
|---|---|
| Cut pve4's power for five minutes, and confirm that the alert arrives and the node starts by itself | Finding out in the next outage that one of the fixes doesn't work |
| Restart the checking node so its own power setting takes effect | Nothing left to send the alert after an outage that takes everything down |
| Consider a battery backup | Going down in a short outage at all |

The test is on the [remediation roadmap](05-security-and-operations.md#audit-and-remediation-roadmap).

### What I learned

- Monitoring can't report its own failure. Something outside it has to watch it.
- A warning that already happened once is not a low priority. The November fault was the same gap with a shorter outage.
