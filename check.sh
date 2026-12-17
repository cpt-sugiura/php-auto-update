#!/bin/bash
set -Eeuo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ $EUID == 0 ]] || { echo 'Run with sudo'; exit 1; }
mode=${1:-pre}
[[ -f php-auto-update.conf.example ]] || { echo 'Missing required sample: php-auto-update.conf.example' >&2; exit 1; }
bash -n php-auto-update.conf.example
if command -v git >/dev/null && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if git ls-files --error-unmatch -- php-auto-update.conf >/dev/null 2>&1; then
        echo 'Real config is tracked by Git; remove it from the index before continuing' >&2; exit 1
    fi
    git check-ignore -q -- php-auto-update.conf || { echo 'Real config must be ignored by Git' >&2; exit 1; }
    if git check-ignore -q -- php-auto-update.conf.example; then
        echo 'Sample config must not be ignored by Git' >&2; exit 1
    fi
fi
[[ -f php-auto-update.conf ]] || { echo 'Missing config: cp php-auto-update.conf.example php-auto-update.conf; edit it before installation' >&2; exit 1; }
for cmd in rpm dnf curl flock systemctl httpd timeout awk grep; do command -v "$cmd" >/dev/null; done
for f in *.sh php-auto-update.conf; do bash -n "$f"; done
if [[ $mode == pre ]]; then
    # Load project config without installing anything.
    PHP_UPDATE_CONFIG="$PWD/php-auto-update.conf"
    PHP_UPDATE_PREFLIGHT=1
    source ./common.sh
    httpd -t
    validate_config
    detect
    health
    echo "Preflight OK: $PREFIX"
elif [[ $mode == post ]]; then
    for f in php-auto-update.sh php-auto-update-monitor.sh; do cmp "$f" "/usr/local/sbin/$f"; done
    cmp common.sh /usr/local/lib/php-auto-update/common.sh
    cmp php-auto-update.conf /etc/php-auto-update.conf
    for f in systemd/*; do cmp "$f" "/etc/systemd/system/${f##*/}"; done
    source /usr/local/lib/php-auto-update/common.sh
    validate_config
    detect
    health
    for timer in php-auto-update.timer php-auto-update-monitor.timer; do systemctl is-enabled --quiet "$timer"; systemctl is-active --quiet "$timer"; done
    systemctl list-timers --all 'php-auto-update*'
    echo 'Installation OK (actual update history is separate)'
else echo 'Usage: check.sh pre|post'; exit 2; fi
