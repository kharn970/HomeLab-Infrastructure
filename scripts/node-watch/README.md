# node-watch

[← Back to overview](../../README.md)

A small Bash script that checks a few web addresses every minute and posts to Discord when one stops answering, then again when it's back. It changes nothing on the systems it checks.

**Why it exists:** n8n sends the lab's other alerts, and it runs on pve4. When pve4 lost power in December 2026, nothing was left running to report it ([incident report](../../docs/08-incident-reports.md#a-power-outage-took-down-a-node-and-nothing-alerted)). This runs on a different node and depends on nothing on pve4.

## How it decides

| Rule | Why |
|---|---|
| Alerts after 3 failed checks in a row | One lost packet or a quick service restart isn't an outage |
| One message per problem, one on recovery | A long outage doesn't flood the channel |
| Remembers an alert as sent only if Discord accepted it | If the internet is down, it tries again a minute later |
| Checks n8n's `/healthz/readiness` page, not just its port | That page also needs n8n's database to be working |

## Files

| File | Installed to | Purpose |
|---|---|---|
| `node-watch` | `/usr/local/bin/` | The check |
| `node-watch.service` | `/etc/systemd/system/` | Runs it once, locked down (see below) |
| `node-watch.timer` | `/etc/systemd/system/` | Starts it every minute |
| `targets.example` | `/etc/node-watch/targets` | The addresses to check, one `name\|address` per line |
| `install.sh` | | Checks the addresses, asks for the webhook, installs and starts it |

## Security

- **No standing account.** `DynamicUser=yes` runs it as a temporary user that exists only during the check, with no capabilities and a read-only view of the system.
- **The webhook is treated as a secret.** Only root can read the file. systemd hands a copy to this service (`LoadCredential`), and `curl` reads it from a pipe, so it never shows in the process list.
- **Certificate checks are off** for the addresses it watches, because they use the lab's own certificates. It sends nothing secret to them. Discord's certificate is always checked.

## Install

```bash
cp targets.example targets    # then edit it
bash install.sh               # as root
```

## Limits

- It can't alert while its own node or the internet is down. n8n's guests-down check covers the other direction, by reporting nodes that go offline.
- After an outage that takes everything down, its own node has to power back on by itself.
