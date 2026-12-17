#!/bin/bash
source /usr/local/lib/php-auto-update/common.sh
exec 9>"$STATE/update.lock"
flock -n 9 || exit 1
trap 'rc=$?; notify "PHP自動更新失敗 (exit=$rc, line=$LINENO)"; exit "$rc"' ERR
detect || { notify 'PHP系統判定失敗・CLI/Web不一致'; exit 1; }
health || { notify '更新前ヘルスチェック失敗'; exit 1; }
previous=$(cat "$STATE/prefix" 2>/dev/null || true)
before=$(fingerprint)
# Persist pending state before DNF so interrupted transactions are not forgotten.
had_pending=0
[[ ! -f $STATE/pending ]] || had_pending=1
record pending "$PREFIX"
dnf -y --refresh upgrade "$PREFIX*"
after=$(fingerprint)
if [[ $before != "$after" || $had_pending == 1 || ( -f $STATE/applied && $(cat "$STATE/applied") != "$after" && $previous == "$PREFIX" ) ]]; then
    "$FPM" -t
    # Explicit restart ensures all workers and mapped extensions are replaced.
    systemctl restart "$UNIT"
fi
health || { notify '更新後ヘルスチェック失敗'; exit 1; }
record applied "$after"
record prefix "$PREFIX"
record last_success "$(date +%s)"
rm -f "$STATE/pending"
if [[ $previous != "$PREFIX" ]]; then notify "PHP自動更新対象: ${previous:-初回} → $PREFIX"; fi
if [[ $before != "$after" ]]; then notify "PHP更新完了: $PREFIX $("$PHP_LINK" -r 'echo PHP_VERSION;')"; fi
