#!/bin/bash
set -Eeuo pipefail
source "${PHP_UPDATE_CONFIG:-/etc/php-auto-update.conf}"
STATE=/var/lib/php-auto-update
[[ ${PHP_UPDATE_PREFLIGHT:-0} == 1 ]] || mkdir -p "$STATE"
validate_config() {
    [[ -x $PHP_LINK && -r $APACHE_CONF && -f $APP_DIR/artisan ]] || { echo 'Invalid PHP_LINK, APACHE_CONF or APP_DIR' >&2; return 1; }
    [[ $MAX_AGE =~ ^[1-9][0-9]*$ && $HEALTH_PATH == /* && ${#HOSTS[@]} -gt 0 ]] || { echo 'Invalid health or monitor configuration' >&2; return 1; }
    local host
    for host in "${HOSTS[@]}"; do
        [[ $host =~ ^[a-zA-Z0-9.-]+$ && $host != example.com && $host != *.example.com ]] || { echo "Replace sample or invalid host: $host" >&2; return 1; }
    done
    (cd "$APP_DIR" && timeout 60 "$PHP_LINK" artisan help "$ARTISAN_NOTIFY_COMMAND" >/dev/null) || { echo 'Artisan notification command unavailable' >&2; return 1; }
}
notify() {
    local msg="[$(hostname)] $*"
    echo "$msg" >&2
    (cd "$APP_DIR" && timeout 60 "$PHP_LINK" artisan "$ARTISAN_NOTIFY_COMMAND" --msg="$msg") || echo 'Slack notification failed' >&2
}
detect() {
    local binary owner web
    binary=$(readlink -e "$PHP_LINK") || return 1
    owner=$(rpm -qf --qf '%{NAME}' "$binary") || return 1
    [[ $owner =~ ^(php[0-9]{2,})-php-cli$ ]] || return 1
    PREFIX=${BASH_REMATCH[1]}
    [[ $binary == /opt/remi/$PREFIX/root/usr/bin/php ]] || return 1
    web=$(awk '/^[[:space:]]*SetHandler[[:space:]]/ {print}' "$APACHE_CONF" | grep -E 'fcgi:' || true)
    [[ -n $web ]] || return 1
    while IFS= read -r line; do
        [[ $line == *"/var/opt/remi/$PREFIX/run/php-fpm/www.sock|fcgi://localhost"* ]] || return 1
    done <<< "$web"
    UNIT=$PREFIX-php-fpm.service
    FPM=/opt/remi/$PREFIX/root/usr/sbin/php-fpm
    rpm -q "$PREFIX-php-fpm" >/dev/null || return 1
}
health() {
    local host code attempt ok
    "$PHP_LINK" -v >/dev/null || return 1
    "$FPM" -t || return 1
    systemctl is-active --quiet "$UNIT" || return 1
    for host in "${HOSTS[@]}"; do
        ok=0
        for attempt in 1 2 3; do
            code=$(curl -sS --connect-timeout 5 --max-time 30 --resolve "$host:443:127.0.0.1" -o /dev/null -w '%{http_code}' "https://$host$HEALTH_PATH") || code=000
            echo "$host HTTP $code"
            if [[ $code == 200 ]]; then ok=1; break; fi
            sleep 2
        done
        (( ok )) || return 1
    done
}
fingerprint() { rpm -qa --qf '%{NAME} %{EPOCH} %{VERSION} %{RELEASE} %{ARCH}\n' "$PREFIX*" | LC_ALL=C sort; }
record() { printf '%s\n' "$2" > "$STATE/$1.tmp"; mv -f "$STATE/$1.tmp" "$STATE/$1"; }
