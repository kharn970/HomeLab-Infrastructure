# Changelog

Notable infrastructure changes to the lab, newest first.

## 2026-12-27

- Hyper-V host moved from Windows 10 Pro to a new install of Windows Server 2025 Standard. All five virtual machines were exported, encrypted, copied to network storage and restored with their checkpoints and virtual TPMs.
- One of the first copies was damaged, and the test after copying caught it before anything was erased. The copies were redone in two stages, each checked against the original by hash.
- Both domain controllers were restored at the same time, which leaves SYSVOL replication waiting for a master copy. Fixed with Microsoft's authoritative DFSR sync, using the PDC Emulator as the source.
- The Proxmox node that stayed off after the December 21 power outage is now set to power on by itself when power returns. The setting was changed from Linux and confirmed after a restart. A second node had the same setting and was changed too; it takes effect at its next restart.
- Added a check on a second node that watches the node running the monitoring, and the automation server itself, every minute. It alerts on Discord after three failed checks and again on recovery. Tested by cutting the node's power: the alert arrived, and the node started by itself when the power came back.
- Published incident reports for the power outage, the VLAN leak and the SYSVOL recovery.

## 2026-12-26

- Switch ports limited to the VLANs each server needs, closing a VLAN leak between networks. Verified with packet captures on each server before and after.

## 2026-12-25

- All three Proxmox hosts upgraded and rebooted onto the current kernel, one at a time: 660 packages, 223 of them security fixes. Each upgrade was approved in the new n8n form, and cluster quorum was checked before each reboot. All 12 guests in the backup plan were backed up the same night with no failures.
- Backup server and automation server containers upgraded, each with a snapshot first: 184 packages, 108 of them security fixes. Their services were confirmed running afterwards.
- The pfSense firewall VM is back in the nightly backups, after being left out since November.
- The honeypot is offline while its results are written up: the internet port forwards are paused. The full 30-day data set is exported.
- Automated patching installed on all three Proxmox nodes. One n8n workflow checks the hosts and three critical containers for updates and counts the security fixes. Nothing on that list is upgraded until I approve it in a login-protected form, and hosts are never rebooted automatically. A second workflow updates the other containers weekly, with a snapshot first. The approval workflow did its first real upgrades the same night; both schedules are still switched off.
- The patching workflows use least-privilege access: one service account and SSH key per workflow, accepted only from the automation server. A forced command and exact sudo rules allow only the few update actions each one needs, with no shell.
- Fixed before going live: a failed login on one node could show another node's result as its own, so a failed upgrade might have been reported as successful. Every answer must now name the node it came from.
- Backup server health monitoring is live: garbage collection, prune, verify, datastore usage and failed tasks are checked every morning with a read-only token, with a full summary on Mondays. An empty task list now raises a warning, because it means the token has lost access rather than that everything is fine.
- Backup retention documented from the live settings: 7 daily, 4 weekly and 2 monthly, with daily garbage collection and weekly verification.
- The automation server now has a second DNS resolver, so it can still send alerts when the main DNS server is down. Tested by shutting the DNS server down: the alert arrived during the outage and the recovery message after it.
- The DNS server's container now uses a public resolver for its own lookups. Its previous one didn't answer, which stalled package updates.
- Corrected the time zone on one Proxmox node, whose nightly backups had been running four hours late. The backup scheduler then repeated its job every two minutes for about 25 minutes, until it was restarted. All of those backups succeeded, and the fix is in the install guide.
- The daily backup report no longer flags two test VMs that are deliberately not backed up.
- Retired an unused container and removed it from the inventory, monitoring and update lists.
- The domain controller holding all FSMO roles no longer runs on a checkpoint. Checkpoints are disabled on both domain controllers.

## 2026-12-24

- DNS monitoring is live: every five minutes n8n checks that AdGuard Home is running, that filtering is on and that its upstream resolver answers. It alerts once per problem and once on recovery.
- Added a dedicated AdGuard account for that monitoring, separate from the administrator's own login.

## 2026-12-22

- The honeypot's 30-day collection window ended: 5.66 million interactions from 39,764 unique IP addresses, with the sensor collecting for 86.8% of the time.
- The automation server's web interface moved from HTTP to HTTPS, with a certificate from a private certificate authority.
- Built five new n8n workflows, all switched off until tested. Their decision logic is tested offline with simulated failures first.
  - **DNS health:** every five minutes, checks that the DNS server is running, filtering and reaching its upstream resolver.
  - **Backup server health:** every morning, checks garbage collection, prune and verify jobs, datastore usage and failed tasks.
  - **Host updates:** every morning, lists waiting updates for the Proxmox hosts and critical containers, and installs only what is approved in a form.
  - **Container updates:** every week, takes a snapshot of each remaining container and then upgrades it.
  - **Honeypot containment:** isolates the honeypot by pausing its firewall if the sensor itself shows signs of compromise, and asks for approval when the evidence is weaker. It targets a test VM until it passes a drill.

## 2026-12-21

- A power outage took down the Proxmox node that runs the honeypot firewall and the automation server. It didn't power back on by itself and stayed down for about 29 hours, until it was started by hand. Nothing alerted, because the monitoring runs on that node. Automatic power-on and a check from outside the node are planned.

## 2026-12-13

- Automation server (n8n) upgraded from 2.38.7 to 2.49.9, the current patched 2.x release, picking up the security fixes published since September. A full backup and a workflow and credential export were taken first and verified by SHA-256 in three locations, and the container was snapshotted before the change.
- The first upgrade attempt failed when the container's 10 GiB disk filled up during the install. Rolled back to the snapshot, grew the disk to 20 GiB, cleared the package cache and retried successfully. All workflows were confirmed present after the upgrade.
- Automation service hardened: it now restarts automatically on failure, its data directory is pinned so maintenance commands and the service always use the same database, and outbound usage telemetry is off.
- n8n 3.0 supports only Docker-based installs, so moving the automation server to the official container image is planned before upgrading to 3.x.
- Honeypot: corrected a typo in two port forwards. The VNC and Redis services had received no internet traffic since go-live, which the findings take into account.
- Hyper-V host memory upgraded from 48 GB to 64 GB.

## 2026-11-29

- Honeypot sensor: NVMe power saving (APST and PCIe ASPM) disabled after the SSD dropped off the PCIe bus and left the sensor unresponsive for about 45 hours. Drive health checked (no media errors); the outage window is excluded from the 30-day statistics.
- Honeypot firewall: blocked one network's address range at the WAN. Ten of its addresses had flooded RDP with connections and made up about 90% of the RDP traffic in the first week. The full data later showed the flood had already stopped before the block, and that the network came back from other addresses. The rule covers TCP and UDP and sits above the honeypot's port forwards.

## 2026-11-26

- Wi-Fi network firewall policies tightened: Wi-Fi is now blocked from both wired lab networks, with a single device-based exception that allows return traffic only. A broad rule allowing any internal device to reach that device was removed.

## 2026-11-24

- Proxmox node: the onboard Intel NIC (e1000e) hung and took the node and its guests offline, including the honeypot firewall. Segmentation offloads (TSO/GSO) disabled persistently as the fix. The backup server and automation containers now start at boot in an explicit order.

## 2026-11-22

- DMZ honeypot went live: T-Pot on a dedicated laptop behind the pfSense firewall VM, with Suricata IDS on the firewall and default-deny, rate-limited egress. See section 7 of the documentation.
- Added the DMZ honeypot to the main infrastructure documentation as section 7, with the network, Proxmox and security pages updated to match.
- Network and architecture diagrams updated to show the honeypot's physical path through the switch, the pfSense VM and its passthrough NIC.
- VLAN 99 moved from per-network isolation to explicit UniFi DMZ zone policies.
- pfSense updated to 2.9.2; DHCP moved from ISC to Kea.
- Honeypot alerting added: real-time alerts and a daily digest to Discord, running on the sensor under a restricted service account. The scripts are in the repository.

## 2026-11-19

- pfSense VM: a spare PCIe NIC on a Proxmox node passed through as the DMZ interface, replacing a missing bridge that had been failing the VM's backups.

## 2026-11-18

- Added an n8n workflow that publishes this changelog to GitHub every Sunday.

## 2026-11-17

- Disposable lab guests (Ubuntu test VM, pfSense lab firewall, Windows 11 workstation) excluded from nightly backups by policy.

## 2026-11-16

- Added automated monitoring with n8n: daily backup verification, stopped-guest alerts, disk-space thresholds and a weekly inventory diff.
- The four monitoring workflows in detail: a daily check that every guest was backed up in the last 26 hours, a check every 15 minutes that always-on guests and all nodes are up, a disk-space check four times a day, and a weekly inventory compared with the week before. They report to Discord. The guest and disk checks post when something changes, so a lasting problem doesn't flood the channel.
- The first runs found three real problems: a firewall VM whose backups were failing, a node running its backups in the wrong time zone, and a container disk at 87%.

## 2026-11-15

- Added VM 108 (security tooling, Kali Linux) on pve3, VLAN 3.
- Published the initial infrastructure documentation and inventory scripts.
