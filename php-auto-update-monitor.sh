#!/bin/bash
source /usr/local/lib/php-auto-update/common.sh
issues=()
for timer in php-auto-update.timer php-auto-update-monitor.timer; do
    systemctl is-enabled --quiet "$timer" && systemctl is-active --quiet "$timer" || issues+=("$timer 停止")
done
last=$(cat "$STATE/last_success" 2>/dev/null || echo 0)
[[ $last =~ ^[0-9]+$ ]] || last=0
(( $(date +%s) - last <= MAX_AGE )) || issues+=('最終正常実行から90分超過')
if detect; then
    [[ $(cat "$STATE/prefix" 2>/dev/null || true) == "$PREFIX" ]] || issues+=('PHP系統追随未確認')
    systemctl is-active --quiet "$UNIT" || issues+=('FPM停止')
else
    issues+=('PHP系統判定失敗')
fi
if ((${#issues[@]})); then
    msg=$(printf '%s\n' "${issues[@]}")
    notify "$msg"
    exit 1
fi
