#!/bin/bash
# Установка / обновление ai-vpn-guard для текущего пользователя macOS.
set -euo pipefail
cd "$(dirname "$0")"
LABEL="com.ai-vpn-guard"
BIN="$HOME/.local/bin/ai-vpn-guard.sh"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
install -m 755 ai-vpn-guard.sh "$BIN"
sed "s|__BIN__|$BIN|; s|__HOME__|$HOME|; s|__LABEL__|$LABEL|" com.ai-vpn-guard.plist > "$PLIST"
plutil -lint "$PLIST" >/dev/null

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "✅ ai-vpn-guard установлен и запущен. Журнал: ~/Library/Logs/ai-vpn-guard.log"
