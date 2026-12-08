#!/bin/bash
# Полное удаление ai-vpn-guard.
LABEL="com.ai-vpn-guard"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$HOME/.local/bin/ai-vpn-guard.sh"
echo "ai-vpn-guard удалён (журнал ~/Library/Logs/ai-vpn-guard.log оставлен)."
