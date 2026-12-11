#!/bin/bash
# ============================================================
#  zaport — обход блокировок YouTube / Discord
# Linux-порт Flowseal zapret-discord-youtube
#  Запуск из любой консоли:  zapret
# ============================================================

PORT="/home/soufiw/Documents/GitHub/zaport"
# Ссылка на репозиторий для обновления (вставь свою после публикации)
REPO_URL="https://github.com/USER/zaport"
CONF="$PORT/conf.env"
SVC="zapret_discord_youtube"
UNIT="/etc/systemd/system/$SVC.service"
OLD_SVC="zapret.service"
LIST_USER="$PORT/zapret-latest/lists/list-general-user.txt"
LIST_EXC="$PORT/zapret-latest/lists/list-exclude-user.txt"
EDITOR_CMD="${EDITOR:-nano}"

# палитра
B='\e[1m'        # жирный
DIM='\e[2m'      # приглушённый
GRN='\e[1;32m'
RED='\e[1;31m'
YLW='\e[1;33m'
CYN='\e[1;36m'
RST='\e[0m'

if [ "$(id -u)" -ne 0 ]; then
  echo -e "${RED}Нужен root: sudo bash $0${RST}"
  exit 1
fi
if [ ! -d "$PORT" ]; then
  echo -e "${RED}Не найдена папка: $PORT${RST}"
  exit 1
fi

# ---------- helpers ----------

conf_get() { grep "^$1=" "$CONF" 2>/dev/null | head -n1 | cut -d= -f2-; }

conf_set() {
  if grep -q "^$1=" "$CONF" 2>/dev/null; then
    sed -i "s|^$1=.*|$1=$2|" "$CONF"
  else
    echo "$1=$2" >> "$CONF"
  fi
}

svc_installed() { [ -f "$UNIT" ]; }
svc_active() { systemctl is-active --quiet "$SVC"; }
svc_enabled() { systemctl is-enabled --quiet "$SVC" 2>/dev/null; }

restart_svc() {
  if svc_installed; then
    systemctl restart "$SVC"
    sleep 2
  else
    echo -e "${YLW}Сервис не установлен — сначала установи запрет.${RST}"
    return 1
  fi
}

site_code() { curl -4 -s -o /dev/null -m 8 -w '%{http_code}' "$1"; }

check_sites() {
  local yt gv dc
  yt=$(site_code https://www.youtube.com)
  gv=$(site_code https://redirector.googlevideo.com)
  dc=$(site_code https://discord.com)
  fmt() { if [ "$1" != "000" ]; then echo -e "${GRN}открыт${RST} ${DIM}($1)${RST}"; else echo -e "${RED}заблокирован${RST}"; fi; }
  echo -e "  youtube      $(fmt "$yt")"
  echo -e "  видео CDN    $(fmt "$gv")"
  echo -e "  discord      $(fmt "$dc")"
  [ "$yt" != "000" ] && [ "$gv" != "000" ]
}

strategy_list() {
  ls "$PORT/zapret-latest"/general*.bat "$PORT/zapret-latest"/discord*.bat 2>/dev/null \
    | xargs -r -n1 basename | sort -u
}

game_mode_status() {
  if [ "$(conf_get gamefiltertcp)" = "true" ] && [ "$(conf_get gamefilterudp)" = "true" ]; then
    echo "вкл"
  else
    echo "выкл"
  fi
}

line() { echo -e "${DIM}──────────────────────────────────────────────${RST}"; }

header() {
  line
  echo -e "  ${GRN}${B}⚡ zaport${RST} ${DIM}· обход блокировок youtube / discord${RST}"
  line
}

status_block() {
  local st aut
  if svc_active; then st="${GRN}● работает${RST}"; else st="${RED}○ остановлен${RST}"; fi
  if svc_enabled; then aut="${GRN}автозагрузка вкл${RST}"; else aut="${YLW}автозагрузка выкл${RST}"; fi
  echo -e "  $st  ${DIM}·${RST}  $aut"
  echo -e "  ${DIM}стратегия:${RST} $(conf_get strategy)  ${DIM}· интерфейс:${RST} $(conf_get interface)"
  line
}

menu_item() { echo -e "  ${CYN}[$1]${RST} $2"; }

ask() { read -rp "$(echo -e "${GRN}${B}❯${RST} $1")" "$2"; }

pause() { echo; read -rp "Enter — продолжить..." _; }

wrong() { echo -e "${RED}Нет такого пункта.${RST}"; sleep 1; }

# ---------- установка / удаление ----------

install_zapret() {
  clear
  header
  echo "Выключаю старый запрет (он останется в /opt/zapret, можно вернуть)..."
  systemctl disable --now "$OLD_SVC" zapret-list-update.timer 2>/dev/null
  echo "Устанавливаю новый запрет..."
  ( cd "$PORT" && ./service.sh service install )
  printf '#!/bin/bash\nexec sudo bash %s/zapret.sh "$@"\n' "$PORT" > /usr/local/bin/zapret
  chmod +x /usr/local/bin/zapret
  echo -e "${GRN}Готово. Команда 'zapret' открывает это меню из любой консоли.${RST}"
  pause
}

uninstall_zapret() {
  clear
  header
  ask "Удалить запрет полностью (сервис, файлы, команду zapret)? [y/N]: " a
  [[ "$a" =~ ^[Yy]$ ]] || return
  echo "Останавливаю и удаляю сервис..."
  ( cd "$PORT" && ./service.sh service remove ) 2>/dev/null
  systemctl stop "$SVC" 2>/dev/null
  rm -f "$UNIT"
  systemctl daemon-reload
  rm -f /usr/local/bin/zapret /home/soufiw/.local/bin/zapret
  ask "Удалить также старый запрет в /opt/zapret? [y/N]: " b
  if [[ "$b" =~ ^[Yy]$ ]]; then
    systemctl stop "$OLD_SVC" 2>/dev/null
    systemctl disable "$OLD_SVC" zapret-list-update.timer 2>/dev/null
    rm -f /usr/lib/systemd/system/zapret.service /usr/lib/systemd/system/zapret-list-update.service /usr/lib/systemd/system/zapret-list-update.timer
    rm -f /usr/bin/zapret
    rm -rf /opt/zapret
    systemctl daemon-reload
    echo "Старый запрет удалён."
  fi
  echo -e "${GRN}Запрет удалён.${RST}"
  rm -rf "$PORT"
  exit 0
}

# ---------- сервис ----------

service_menu() {
  while true; do
    clear
    header
    echo -e "  ${B}сервис${RST}"
    status_block
    menu_item 1 "запустить"
    menu_item 2 "остановить"
    menu_item 3 "перезапустить"
    menu_item 4 "статус и логи"
    menu_item 0 "назад"
    echo
    ask "пункт: " CHOICE
    case "$CHOICE" in
      1) systemctl start "$SVC"; sleep 2; echo -e "${GRN}Запущен.${RST}"; pause ;;
      2) systemctl stop "$SVC"; echo -e "${GRN}Остановлен.${RST}"; pause ;;
      3) restart_svc && echo -e "${GRN}Перезапущен.${RST}"; pause ;;
      4) systemctl status "$SVC" --no-pager -l | head -20; echo; journalctl -u "$SVC" -n 20 --no-pager; pause ;;
      0) return ;;
      *) wrong ;;
    esac
  done
}

# ---------- конфигурация ----------

change_strategy() {
  local strategies=() i=1 choice
  mapfile -t strategies < <(strategy_list)
  if [ "${#strategies[@]}" -eq 0 ]; then
    echo -e "${RED}Стратегии не найдены. Обнови запрет (пункт 1).${RST}"
    pause; return
  fi
  clear
  header
  echo -e "  ${B}выбор стратегии${RST} ${DIM}· текущая: $(conf_get strategy)${RST}"
  line
  for s in "${strategies[@]}"; do
    if [ "$s" = "$(conf_get strategy)" ]; then
      echo -e "  ${CYN}[$i]${RST} $s ${GRN}← текущая${RST}"
    else
      echo -e "  ${CYN}[$i]${RST} $s"
    fi
    i=$((i+1))
  done
  menu_item 0 "назад"
  echo
  ask "номер: " choice
  [ "$choice" = "0" ] && return
  if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#strategies[@]}" ]; then
    local sel="${strategies[$((choice-1))]}"
    conf_set strategy "$sel"
    echo -e "Стратегия: ${GRN}$sel${RST}. Перезапускаю..."
    restart_svc
  else
    wrong
  fi
  pause
}

autotune() {
  if ! svc_installed; then
    echo -e "${YLW}Сначала установи запрет.${RST}"; pause; return
  fi
  local prev
  prev=$(conf_get strategy)
  local strategies=() rest=()
  mapfile -t rest < <(strategy_list | grep -v '^general\.bat$')
  strategies=(general.bat "${rest[@]}")
  clear
  header
  echo "Перебираю стратегии, проверяю YouTube после каждой."
  echo "Займёт несколько минут. Ctrl+C — прервать и вернуть прежнюю."
  echo
  trap 'echo; echo "Прервано — возвращаю стратегию $prev"; conf_set strategy "$prev"; restart_svc; exit 130' INT TERM
  local n=0
  for s in "${strategies[@]}"; do
    n=$((n+1))
    echo -e "${CYN}[$n/${#strategies[@]}]${RST} $s"
    conf_set strategy "$s"
    systemctl restart "$SVC"
    sleep 2
    local yt gv
    yt=$(site_code https://www.youtube.com)
    gv=$(site_code https://redirector.googlevideo.com)
    echo -e "    ${DIM}youtube=$yt  видео=$gv${RST}"
    if [ "$yt" != "000" ] && [ "$gv" != "000" ]; then
      echo
      echo -e "${GRN}${B}Готово! Рабочая стратегия: $s${RST}"
      trap - INT TERM
      pause; return
    fi
  done
  echo
  echo -e "${RED}Ни одна не сработала. Возвращаю прежнюю: $prev${RST}"
  conf_set strategy "$prev"
  restart_svc
  trap - INT TERM
  pause
}

change_interface() {
  local ifaces=() i=1 k
  mapfile -t ifaces < <(ip -o link show | awk -F': ' '{print $2}' | cut -d@ -f1)
  echo -e "  ${DIM}текущий интерфейс:${RST} $(conf_get interface)"
  for x in "${ifaces[@]}"; do echo -e "  ${CYN}[$i]${RST} $x"; i=$((i+1)); done
  ask "номер: " k
  if [[ "$k" =~ ^[0-9]+$ ]] && [ "$k" -ge 1 ] && [ "$k" -le "${#ifaces[@]}" ]; then
    conf_set interface "${ifaces[$((k-1))]}"
    echo -e "Интерфейс: ${GRN}$(conf_get interface)${RST}"
    svc_active && restart_svc
  else
    wrong
  fi
  pause
}

list_add() {
  local file="$1" name="$2" d
  ask "домен или IP в $name: " d
  [ -z "$d" ] && return
  if grep -qx "$d" "$file" 2>/dev/null; then
    echo "Уже есть в листе."
  else
    echo "$d" >> "$file"
    echo -e "${GRN}Добавлено: $d${RST}"
    svc_active && restart_svc
  fi
  pause
}

list_del() {
  local file="$1" name="$2" d
  echo "Сейчас в листе ($name):"
  cat "$file" 2>/dev/null
  ask "домен или IP для удаления: " d
  [ -z "$d" ] && return
  if grep -qx "$d" "$file" 2>/dev/null; then
    grep -vx "$d" "$file" > "$file.tmp" && mv "$file.tmp" "$file"
    echo -e "${GRN}Удалено: $d${RST}"
    svc_active && restart_svc
  else
    echo "Не найдено в листе."
  fi
  pause
}

config_menu() {
  while true; do
    clear
    header
    echo -e "  ${B}конфигурация${RST}"
    echo -e "  ${DIM}стратегия:${RST} $(conf_get strategy)  ${DIM}· интерфейс:${RST} $(conf_get interface)  ${DIM}· игры:${RST} $(game_mode_status)"
    line
    if [ "$(game_mode_status)" = "вкл" ]; then
      menu_item 1 "выключить игровой режим"
    else
      menu_item 1 "включить игровой режим"
    fi
    menu_item 2 "сменить стратегию"
    menu_item 3 "подобрать стратегию автоматически"
    menu_item 4 "сменить интерфейс"
    menu_item 5 "добавить домен/IP в лист обхода"
    menu_item 6 "удалить домен/IP из листа обхода"
    menu_item 7 "добавить домен/IP в лист исключений"
    menu_item 8 "удалить домен/IP из листа исключений"
    menu_item 9 "редактировать лист обхода"
    menu_item 10 "редактировать лист исключений"
    menu_item 0 "назад"
    echo
    ask "пункт: " CHOICE
    case "$CHOICE" in
      1)
        if [ "$(game_mode_status)" = "вкл" ]; then
          conf_set gamefiltertcp false; conf_set gamefilterudp false
        else
          conf_set gamefiltertcp true; conf_set gamefilterudp true
        fi
        svc_active && restart_svc ;;
      2) change_strategy ;;
      3) autotune ;;
      4) change_interface ;;
      5) list_add "$LIST_USER" "лист обхода" ;;
      6) list_del "$LIST_USER" "лист обхода" ;;
      7) list_add "$LIST_EXC" "лист исключений" ;;
      8) list_del "$LIST_EXC" "лист исключений" ;;
      9) "$EDITOR_CMD" "$LIST_USER"; svc_active && restart_svc ;;
      10) "$EDITOR_CMD" "$LIST_EXC"; svc_active && restart_svc ;;
      0) return ;;
      *) wrong ;;
    esac
  done
}

# ---------- обновление ----------

update_zapret() {
  clear
  header
  echo "Обновление: скрипт + стратегии Flowseal + движок nfqws"
  echo -e "  ${DIM}репозиторий:${RST} $REPO_URL"
  ask "ссылка на репозиторий (Enter — текущий): " link
  [ -n "$link" ] && REPO_URL="$link"
  if [ -d "$PORT/.git" ]; then
    git -C "$PORT" remote set-url origin "$REPO_URL"
    echo "Обновляю скрипт..."
    git -C "$PORT" pull --ff-only || echo -e "${YLW}Скрипт не обновился (другой репозиторий или нет изменений). Продолжаю.${RST}"
  else
    echo -e "${YLW}Папка не git-репозиторий — обновляю только стратегии и движок.${RST}"
  fi
  echo "Скачиваю свежие стратегии и движок..."
  ( cd "$PORT" && ./service.sh download-deps --default )
  svc_active && restart_svc
  pause
}

# ---------- главное меню ----------

while true; do
  clear
  header
  status_block
  if svc_installed; then
    menu_item 1 "обновить запрет"
    menu_item 2 "конфигурация и стратегии"
    menu_item 3 "сервис: старт / стоп / рестарт"
    menu_item 4 "проверить сайты"
    menu_item 5 "удалить запрет"
    menu_item 0 "выход"
  else
    menu_item 1 "установить запрет"
    menu_item 0 "выход"
  fi
  echo
  echo -e "${DIM}zaport · стратегии Flowseal · запуск: zapret${RST}"
  echo
  ask "пункт: " CHOICE
  if svc_installed; then
    case "$CHOICE" in
      1) update_zapret ;;
      2) config_menu ;;
      3) service_menu ;;
      4) echo "Проверяю сайты (до 30 секунд):"; check_sites; pause ;;
      5) uninstall_zapret ;;
      0) exit 0 ;;
      *) wrong ;;
    esac
  else
    case "$CHOICE" in
      1) install_zapret ;;
      0) exit 0 ;;
      *) wrong ;;
    esac
  fi
done
