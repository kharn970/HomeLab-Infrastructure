#!/usr/bin/env bash
# Installs or updates node-watch. Run as root on pve, from the folder that holds these files.
set -euo pipefail                # stop at the first error
cd "$(dirname "$0")"
[[ $EUID -eq 0 ]] || { echo "Run this as root."; exit 1; }
[[ -f targets ]]  || { echo "No 'targets' file here. Copy targets.example to targets and edit it."; exit 1; }

echo "1. Checking that each address answers from here"
while IFS='|' read -r name url || [[ -n $name ]]; do
    [[ -z $name || $name == \#* ]] && continue
    code=$(curl --silent --insecure --max-time 5 --output /dev/null --write-out '%{http_code}' "$url" || true)
    echo "   $name: HTTP $code"
    [[ $code == 200 ]] || { echo "   Expected 200. Nothing installed."; exit 1; }
done < targets

install -d -o root -g root -m 0755 /etc/node-watch
if [[ ! -s /etc/node-watch/webhook ]]; then
    echo "2. Paste the Discord webhook address and press Enter (nothing will show)"
    read -rs hook                # -s: don't show it, -r: keep it exactly as pasted
    hook=${hook//[[:space:]]/}
    [[ $hook =~ ^https://(discord|discordapp)\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+$ ]] || { echo "   That isn't a Discord webhook address. Nothing installed."; exit 1; }
    curl --silent --show-error --fail --max-time 10 --output /dev/null --header 'Content-Type: application/json' \
         --data '{"username":"node-watch","content":"✅ node-watch test: messages from pve arrive here."}' \
         --config <(printf 'url = "%s"\n' "$hook") || { echo "   Discord refused the test message. Nothing installed."; exit 1; }
    ( umask 077; printf '%s\n' "$hook" > /etc/node-watch/webhook )      # umask 077: only root can read it
    unset hook
    echo "   Test message sent. Check Discord."
else
    echo "2. Webhook already saved, keeping it"
fi

echo "3. Installing"
install -o root -g root -m 0644 targets /etc/node-watch/targets
install -o root -g root -m 0755 node-watch /usr/local/bin/node-watch
install -o root -g root -m 0644 node-watch.service node-watch.timer /etc/systemd/system/
systemctl daemon-reload          # makes systemd read the new files
systemctl start node-watch.service      # one run now. A mistake stops the script here, before the timer is on
systemctl enable --now node-watch.timer
systemctl list-timers node-watch.timer --no-pager
echo "Done."
