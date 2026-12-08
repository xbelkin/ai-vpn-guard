#!/bin/bash
# ai-vpn-guard — сторож: не даёт нейросетям работать без VPN на macOS.
# Поддерживаемые VPN-приложения: Happ (режим TUN), VmVApp. Другие добавляются в VPN_TUNNELS.
#
# Приложения (Gemini, ChatGPT, Claude, Perplexity):
#   запущено без VPN → ставится на паузу, открывается VPN-приложение, ждём VPN до WAIT_VPN секунд.
#   VPN включился → приложение продолжает работу. Не включился → приложение закрывается.
#   VPN выходит через запрещённую страну (RU/BY) → приложение закрывается.
#   Трафик к сайтам нейросетей идёт мимо туннеля (исключения/раздельное туннелирование) → закрывается.
# Браузеры (Opera Neon, Opera, Chrome, Safari):
#   VPN выключен → вкладки с сайтами нейросетей закрываются.

# ---------- настройки ----------
APPS='/Applications/(Gemini|ChatGPT|Claude|Perplexity)\.app/Contents/'
SITES="gemini.google.com chatgpt.com chat.openai.com claude.ai perplexity.ai aistudio.google.com notebooklm.google.com"
CHECK_HOSTS="gemini.google.com chatgpt.com claude.ai"   # по ним проверяем, что трафик идёт в туннель
BROWSERS=("Opera Neon" "Opera" "Google Chrome" "Safari")
BAD_COUNTRIES="RU BY"   # страны выхода, через которые нейросетям нельзя
WAIT_VPN=25             # сколько секунд ждать, пока включишь VPN
TICK=0.5                # как часто проверять (секунды)
# VPN-приложения: "Имя приложения|путь к процессу туннеля". Первое установленное откроется при паузе.
VPN_TUNNELS=(
  "Happ|Happ.app/Contents/PlugIns/Tunnel.appex"
  "VmVApp|VmVApp.app/Contents/PlugIns/VmVTunnel.appex"
)
LOG="$HOME/Library/Logs/ai-vpn-guard.log"
PAUSE_FILE="$HOME/.ai-vpn-guard-pause"   # если файл есть — сторож ничего не делает
# --------------------------------

last_geo=0
tick_n=0

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

notify() { # $1 заголовок, $2 текст
  osascript -e "display notification \"$2\" with title \"$1\" sound name \"Basso\"" >/dev/null 2>&1
}

vpn_name() { # имя VPN-приложения, чей туннель сейчас работает (пусто — ни одного)
  local e
  for e in "${VPN_TUNNELS[@]}"; do
    pgrep -f "${e#*|}" >/dev/null && { echo "${e%%|*}"; return; }
  done
}

vpn_app_to_open() { # первое установленное VPN-приложение
  local e
  for e in "${VPN_TUNNELS[@]}"; do
    [ -d "/Applications/${e%%|*}.app" ] && { echo "${e%%|*}"; return; }
  done
}

vpn_up() {
  # маршрут по умолчанию идёт через utun и процесс туннеля одного из VPN-приложений жив
  route -n get default 2>/dev/null | grep -q 'interface: utun' && [ -n "$(vpn_name)" ]
}

leaking_host() { # выводит сайт нейросети, трафик к которому идёт мимо туннеля
  local h ip
  for h in $CHECK_HOSTS; do
    ip=$(dscacheutil -q host -a name "$h" 2>/dev/null | awk '/^ip_address:/{print $2; exit}')
    [ -z "$ip" ] && continue
    route -n get "$ip" 2>/dev/null | grep -q 'interface: utun' || { echo "$h"; return; }
  done
}

exit_country() {
  curl -s --max-time 4 https://www.cloudflare.com/cdn-cgi/trace | awk -F= '/^loc=/{print $2}'
}

app_names() {
  pgrep -fl "$APPS" | grep -oE '/Applications/[^/]+\.app' | sort -u |
    sed 's|/Applications/||; s|\.app||' | paste -sd ',' - | sed 's/,/, /g'
}

kill_apps() { # $1 причина
  local names; names=$(app_names)
  pkill -9 -f "$APPS"
  log "ЗАКРЫТО: $names — $1"
  notify "🛡 $names закрыт" "$1. Включи VPN и запусти снова."
  last_geo=0
}

wait_for_vpn() {
  local names; names=$(app_names)
  pkill -STOP -f "$APPS"
  log "ПАУЗА: $names — VPN выключен, жду до ${WAIT_VPN} с"
  local vapp; vapp=$(vpn_app_to_open)
  notify "🛡 $names на паузе" "VPN выключен. Включи его${vapp:+ в $vapp} — приложение продолжит само."
  [ -n "$vapp" ] && open -a "$vapp" 2>/dev/null
  local i=0 max=$((WAIT_VPN * 2))
  while [ $i -lt $max ]; do
    sleep 0.5; i=$((i + 1))
    if vpn_up; then
      sleep 1   # даём туннелю устояться
      pkill -CONT -f "$APPS"
      log "ПРОДОЛЖЕНО: $names — VPN включён"
      last_geo=0
      return
    fi
    pgrep -f "$APPS" >/dev/null || return   # приложение закрыли вручную
  done
  pkill -CONT -f "$APPS"
  kill_apps "VPN так и не включился за ${WAIT_VPN} с"
}

close_ai_tabs() {
  local b sites_list=""
  for s in $SITES; do sites_list="$sites_list\"$s\","; done
  sites_list="{${sites_list%,}}"
  for b in "${BROWSERS[@]}"; do
    pgrep -xq "$b" 2>/dev/null || pgrep -fq "/Applications/$b.app/Contents/MacOS/" || continue
    local n
    n=$(osascript 2>/dev/null <<OSA
set sites to $sites_list
set closed to 0
if application "$b" is running then
  tell application "$b"
    repeat with w in windows
      set tl to tabs of w
      repeat with k from (count of tl) to 1 by -1
        set t to item k of tl
        set u to ""
        try
          set u to URL of t
        end try
        repeat with s in sites
          if u contains (s as text) then
            close t
            set closed to closed + 1
            exit repeat
          end if
        end repeat
      end repeat
    end repeat
  end tell
end if
return closed
OSA
)
    if [ -n "$n" ] && [ "$n" -gt 0 ] 2>/dev/null; then
      log "ВКЛАДКИ: $b — закрыто $n (VPN выключен)"
      notify "🛡 Закрыто вкладок: $n" "$b: сайты нейросетей без VPN не открываем. Включи VPN."
    fi
  done
}

log "сторож запущен"
while true; do
  sleep "$TICK"
  [ -f "$PAUSE_FILE" ] && continue
  tick_n=$((tick_n + 1))

  if pgrep -f "$APPS" >/dev/null; then
    if ! vpn_up; then
      wait_for_vpn
    else
      now=$(date +%s)
      if [ $((now - last_geo)) -ge 30 ]; then
        c=$(exit_country); last_geo=$now
        leak=$(leaking_host)
        if [ -n "$c" ] && [[ " $BAD_COUNTRIES " == *" $c "* ]]; then
          kill_apps "VPN ($(vpn_name)) выходит через $c"
        elif [ -n "$leak" ]; then
          kill_apps "$leak идёт мимо VPN ($(vpn_name)) — проверь исключения"
        fi
      fi
    fi
  else
    last_geo=0
  fi

  # браузеры — раз в 2 секунды и только если VPN выключен
  if [ $((tick_n % 4)) -eq 0 ] && ! vpn_up; then
    close_ai_tabs
  fi
done
