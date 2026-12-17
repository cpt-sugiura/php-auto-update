#!/bin/bash
set -Eeuo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ $EUID == 0 ]] || { echo 'Run with sudo'; exit 1; }
bash check.sh pre
for unit in php-auto-update.service php-auto-update-monitor.service; do
    if systemctl is-active --quiet "$unit"; then echo "$unit running; retry later"; exit 1; fi
done
systemctl stop php-auto-update.timer php-auto-update-monitor.timer 2>/dev/null || true
install -d -m 0755 /usr/local/lib/php-auto-update /var/lib/php-auto-update
install -m 0644 common.sh /usr/local/lib/php-auto-update/common.sh
install -m 0600 php-auto-update.conf /etc/php-auto-update.conf
install -m 0755 php-auto-update.sh php-auto-update-monitor.sh /usr/local/sbin/
install -m 0644 systemd/* /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now php-auto-update.timer php-auto-update-monitor.timer
bash check.sh post
