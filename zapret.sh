#!/bin/bash
# ============================================================
#  ZAPORT — обход блокировок YouTube / Discord
#  Linux-порт Flowseal zapret-discord-youtube
#  Запуск из любой консоли:  zapret
#  Поддержка: systemd, OpenRC, runit, dinit, s6
# ============================================================

# папка определяется по расположению скрипта — работает у любого пользователя
PORT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Ссылка на репозиторий для обновления
REPO_URL="https://github.com/extrapolate1337/zaport"
CONF="$PORT/conf.env"
SVC="zapret_discord_youtube"
UNIT="/etc/systemd/system/$SVC.service"
OLD_SVC="zapret.service"
LIST_USER="$PORT/zapret-latest/lists/list-general-user.txt"
LIST_EXC="$PORT/zapret-latest/lists/list-exclude-user.txt"
EDITOR_CMD="${EDITOR:-nano}"

# палитра
B='\e[1m'
DIM='\e[2m'
GRN='\e[1;32m'
RED='\e[1;31m'
YLW='\e[1;33m'
CYN='\e[1;36m'
BOX='\e[1;32m'
RST='\e[0m'

if [ "$(id -u)" -ne 0 ]; then
  echo -e "${RED}Нужен root: sudo bash $0${RST}"
  exit 1
fi
if [ ! -d "$PORT" ]; then
  echo -e "${RED}Не найдена папка: $PORT${RST}"
  exit 1
fi

# ---------- система инициализации ----------

INIT_SYS=unknown
if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  INIT_SYS=systemd
elif command -v rc-service >/dev/null 2>&1 && command -v rc-update >/dev/null 2>&1; then
  INIT_SYS=openrc
elif command -v sv >/dev/null 2>&1 && command -v runsvdir >/dev/null 2>&1; then
  INIT_SYS=runit
elif command -v dinitctl >/dev/null 2>&1; then
  INIT_SYS=dinit
elif command -v s6-svscan >/dev/null 2>&1 || command -v s6-rc >/dev/null 2>&1; then
  INIT_SYS=s6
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

svc_installed() {
  case "$INIT_SYS" in
    systemd) [ -f "$UNIT" ] ;;
    openrc)  [ -f "/etc/init.d/$SVC" ] ;;
    runit)   [ -d "/etc/sv/$SVC" ] ;;
    dinit)   [ -f "/etc/dinit.d/$SVC" ] ;;
    *)
      local out
      out=$( cd "$PORT" && ./service.sh service status 2>/dev/null )
      [ -n "$out" ] && [[ "$out" != *"не установлен"* ]]
      ;;
  esac
}

svc_active() { pgrep -f "nfqws.*--qnum=220" >/dev/null 2>&1; }

svc_enabled() {
  case "$INIT_SYS" in
    systemd) systemctl is-enabled --quiet "$SVC" 2>/dev/null ;;
    openrc)  rc-update show 2>/dev/null | grep -q "$SVC" ;;
    runit)   sv status "$SVC" >/dev/null 2>&1 ;;
    dinit)   [ -e "/etc/dinit.d/boot.d/$SVC" ] ;;
    *)       svc_installed ;;
  esac
}

svc_ctl() {
  if [ "$INIT_SYS" = systemd ]; then
    systemctl "$1" "$SVC"
  else
    ( cd "$PORT" && ./service.sh service "$1" )
  fi
}

restart_svc() {
  if svc_installed; then
    svc_ctl restart
    sleep 2
  else
    echo -e "${YLW}Сервис не установлен — сначала установи Запрет.${RST}"
    return 1
  fi
}

site_code() { curl -4 -s -o /dev/null -m 8 -w '%{http_code}' "$1"; }

check_sites() {
  local yt gv dc
  yt=$(site_code https://www.youtube.com)
  gv=$(site_code https://redirector.googlevideo.com)
  dc=$(site_code https://discord.com)
  fmt() { if [ "$1" != "000" ]; then echo -e "${GRN}работает${RST} ${DIM}($1)${RST}"; else echo -e "${RED}НЕ работает${RST}"; fi; }
  echo -e "  YouTube:     $(fmt "$yt")"
  echo -e "  Видео (CDN): $(fmt "$gv")"
  echo -e "  Discord:     $(fmt "$dc")"
  [ "$yt" != "000" ] && [ "$gv" != "000" ]
}

strategy_list() {
  ls "$PORT/zapret-latest"/general*.bat "$PORT/zapret-latest"/discord*.bat 2>/dev/null \
    | xargs -r -n1 basename | sort -u
}

game_mode_status() {
  if [ "$(conf_get gamefiltertcp)" = "true" ] && [ "$(conf_get gamefilterudp)" = "true" ]; then
    echo "включен"
  else
    echo "выключен"
  fi
}

W=50
box_top()    { echo -e "${BOX}╭$(printf '─%.0s' $(seq 1 $W))╮${RST}"; }
box_bottom() { echo -e "${BOX}╰$(printf '─%.0s' $(seq 1 $W))╯${RST}"; }
box_line() {
  local text="$1" plain pad
  plain=$(echo -e "$text" | sed 's/\x1b\[[0-9;]*m//g')
  pad=$((W - ${#plain}))
  [ "$pad" -lt 0 ] && pad=0
  echo -e "${BOX}│${RST}${text}$(printf '%*s' "$pad" '')${BOX}│${RST}"
}

header() {
  box_top
  box_line "  ${B}${CYN}ZAPORT${RST} ${DIM}· обход блокировок youtube / discord${RST}"
  box_bottom
}

section() { echo -e "${CYN}──${RST} ${B}$1${RST} ${CYN}──${RST}"; }

status_block() {
  local st aut
  if svc_active; then st="${GRN}● работает${RST}"; else st="${RED}○ остановлен${RST}"; fi
  if svc_enabled; then aut="${GRN}автозагрузка вкл${RST}"; else aut="${YLW}автозагрузка выкл${RST}"; fi
  echo -e "  $st   ${DIM}·${RST}   $aut"
  echo -e "  ${DIM}стратегия:${RST} ${B}$(conf_get strategy)${RST}"
  echo -e "  ${DIM}интерфейс:${RST} $(conf_get interface)   ${DIM}· init:${RST} $INIT_SYS"
}

menu_item() { echo -e "  ${GRN}${B}$1)${RST} $2"; }
menu_zero() { echo -e "  ${RED}0)${RST} ${DIM}$1${RST}"; }

ask() { read -rp "$(echo -e "${GRN}$1${RST}")" "$2"; }

pause() { echo; read -rp "Нажми Enter чтобы продолжить..." _; }

wrong() { echo -e "${RED}Неверный ввод! Попробуй снова.${RST}"; sleep 1; }

show_logs() {
  case "$INIT_SYS" in
    systemd)
      systemctl status "$SVC" --no-pager -l | head -20
      echo; journalctl -u "$SVC" -n 20 --no-pager
      ;;
    openrc)
      rc-service "$SVC" status
      [ -f "/var/log/$SVC.log" ] && tail -n 30 "/var/log/$SVC.log"
      ;;
    *)
      ( cd "$PORT" && ./service.sh service status )
      ;;
  esac
}

# ---------- установка / удаление ----------

install_zapret() {
  clear
  header
  if [ "$INIT_SYS" = systemd ] && [ -f "/usr/lib/systemd/system/$OLD_SVC" ]; then
    echo "Выключаю старый запрет (он останется в /opt/zapret, можно вернуть)..."
    systemctl disable --now "$OLD_SVC" zapret-list-update.timer 2>/dev/null
  fi
  echo "Устанавливаю новый запрет ($INIT_SYS)..."
  ( cd "$PORT" && ./service.sh service install )
  printf '#!/bin/bash\nexec sudo bash %s/zapret.sh "$@"\n' "$PORT" > /usr/local/bin/zapret
  chmod +x /usr/local/bin/zapret
  echo -e "${GRN}Готово. Команда 'zapret' открывает это меню из любой консоли.${RST}"
  pause
}

uninstall_zapret() {
  clear
  header
  ask "Удалить Запрет полностью (сервис, файлы, команду zapret)? [y/N]: " a
  [[ "$a" =~ ^[Yy]$ ]] || return
  echo "Останавливаю и удаляю сервис..."
  ( cd "$PORT" && ./service.sh service remove ) 2>/dev/null
  svc_ctl stop 2>/dev/null
  [ "$INIT_SYS" = systemd ] && { rm -f "$UNIT"; systemctl daemon-reload; }
  rm -f /usr/local/bin/zapret
  # убрать враппер из ~/.local/bin реального пользователя (не root)
  REAL_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
  [ -n "$REAL_HOME" ] && rm -f "$REAL_HOME/.local/bin/zapret"
  ask "Удалить также старый запрет в /opt/zapret? [y/N]: " b
  if [[ "$b" =~ ^[Yy]$ ]]; then
    if [ "$INIT_SYS" = systemd ]; then
      systemctl stop "$OLD_SVC" 2>/dev/null
      systemctl disable "$OLD_SVC" zapret-list-update.timer 2>/dev/null
      rm -f /usr/lib/systemd/system/zapret.service /usr/lib/systemd/system/zapret-list-update.service /usr/lib/systemd/system/zapret-list-update.timer
      systemctl daemon-reload
    fi
    rm -f /usr/bin/zapret
    rm -rf /opt/zapret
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
    section "Управление сервисом"
    status_block
    echo
    menu_zero "Назад в меню"
    menu_item 1 "Запустить"
    menu_item 2 "Остановить"
    menu_item 3 "Перезапустить"
    menu_item 4 "Статус и логи"
    echo
    ask "Выберите действие: " CHOICE
    case "$CHOICE" in
      1) svc_ctl start; sleep 2; echo -e "${GRN}Запущен.${RST}"; pause ;;
      2) svc_ctl stop; echo -e "${GRN}Остановлен.${RST}"; pause ;;
      3) restart_svc && echo -e "${GRN}Перезапущен.${RST}"; pause ;;
      4) show_logs; pause ;;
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
    echo -e "${RED}Стратегии не найдены. Обнови Запрет (пункт 1).${RST}"
    pause; return
  fi
  clear
  header
  section "Выбор стратегии"
  echo -e "  ${DIM}Текущая:${RST} ${GRN}$(conf_get strategy)${RST}"
  echo
  for s in "${strategies[@]}"; do
    if [ "$s" = "$(conf_get strategy)" ]; then
      echo -e "  ${CYN}$i)${RST} $s ${GRN}← текущая${RST}"
    else
      echo -e "  ${CYN}$i)${RST} $s"
    fi
    i=$((i+1))
  done
  echo
  echo -e "  ${YLW}T)${RST} Проверить все конфиги (тест каждой стратегии)"
  menu_zero "Назад"
  echo
  ask "Номер стратегии или T: " choice
  case "$choice" in
    0) return ;;
    [Tt]|[Тт]) test_all_strategies; return ;;
  esac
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

# тест ВСЕХ стратегий с таблицей результатов
test_all_strategies() {
  if ! svc_installed; then
    echo -e "${YLW}Сначала установи Запрет.${RST}"; pause; return
  fi
  local prev
  prev=$(conf_get strategy)
  local strategies=() results=()
  mapfile -t strategies < <(strategy_list)
  clear
  header
  echo "Проверяю ВСЕ стратегии по очереди (${#strategies[@]} шт.)."
  echo "Это займёт до ~10 минут. Ctrl+C — прервать и вернуть текущую."
  echo
  trap 'echo; echo "Прервано — возвращаю стратегию $prev"; conf_set strategy "$prev"; restart_svc; exit 130' INT TERM
  local n=0 s yt gv dc
  for s in "${strategies[@]}"; do
    n=$((n+1))
    echo -e "${CYN}[$n/${#strategies[@]}]${RST} $s"
    conf_set strategy "$s"
    restart_svc
    yt=$(site_code https://www.youtube.com)
    gv=$(site_code https://redirector.googlevideo.com)
    dc=$(site_code https://discord.com)
    results+=("$s|$yt|$gv|$dc")
    echo -e "    ${DIM}youtube=$yt  видео=$gv  discord=$dc${RST}"
  done
  conf_set strategy "$prev"
  restart_svc
  trap - INT TERM

  clear
  header
  section "Результаты проверки всех конфигов"
  echo -e "  СТРАТЕГИЯ                        YOUTUBE   ВИДЕО     DISCORD"
  echo -e "  ${DIM}────────────────────────────────────────────────────────────${RST}"
  local working=() r name codes
  for r in "${results[@]}"; do
    name="${r%%|*}"
    codes="${r#*|}"
    yt="${codes%%|*}"; codes="${codes#*|}"
    gv="${codes%%|*}"; dc="${codes##*|}"
    mark() { if [ "$1" != "000" ]; then printf "${GRN}открыт${RST}    "; else printf "${RED}блок${RST}      "; fi; }
    printf "  %-32s " "$name"
    mark "$yt"; mark "$gv"; mark "$dc"
    echo
    if [ "$yt" != "000" ] && [ "$gv" != "000" ]; then
      working+=("$name")
    fi
  done
  echo
  if [ "${#working[@]}" -eq 0 ]; then
    echo -e "${RED}Ни одна стратегия не открыла YouTube полностью.${RST}"
    echo -e "${DIM}Оставлена прежняя: $prev${RST}"
  else
    echo -e "${GRN}Полностью рабочие (YouTube + видео):${RST}"
    local j=1
    for w in "${working[@]}"; do
      echo -e "  ${CYN}$j)${RST} $w"
      j=$((j+1))
    done
    echo -e "  ${DIM}Текущая оставлена: $prev${RST}"
    echo
    ask "Применить рабочую (номер, Enter — оставить текущую): " pick
    if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "${#working[@]}" ]; then
      conf_set strategy "${working[$((pick-1))]}"
      restart_svc
      echo -e "${GRN}Применена стратегия: ${working[$((pick-1))]}${RST}"
    fi
  fi
  pause
}

autotune() {
  if ! svc_installed; then
    echo -e "${YLW}Сначала установи Запрет.${RST}"; pause; return
  fi
  local prev
  prev=$(conf_get strategy)
  local strategies=() rest=()
  mapfile -t rest < <(strategy_list | grep -v '^general\.bat$')
  strategies=(general.bat "${rest[@]}")
  clear
  header
  echo "Перебираю стратегии, проверяю YouTube после каждой."
  echo "Остановлюсь на первой рабочей. Ctrl+C — прервать и вернуть прежнюю."
  echo
  trap 'echo; echo "Прервано — возвращаю стратегию $prev"; conf_set strategy "$prev"; restart_svc; exit 130' INT TERM
  local n=0
  for s in "${strategies[@]}"; do
    n=$((n+1))
    echo -e "${CYN}[$n/${#strategies[@]}]${RST} $s"
    conf_set strategy "$s"
    restart_svc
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
  echo -e "  ${DIM}Текущий интерфейс:${RST} $(conf_get interface)"
  for x in "${ifaces[@]}"; do echo -e "  ${CYN}$i)${RST} $x"; i=$((i+1)); done
  ask "Номер: " k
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
  ask "Домен или IP в $name: " d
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
  ask "Домен или IP для удаления: " d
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
    section "Конфигурация Запрета"
    echo -e "  ${DIM}Стратегия:${RST} $(conf_get strategy)"
    echo -e "  ${DIM}Интерфейс:${RST} $(conf_get interface)  ${DIM}· Игровой режим:${RST} $(game_mode_status)"
    echo
    menu_zero "Назад в меню"
    if [ "$(game_mode_status)" = "включен" ]; then
      menu_item 1 "Выключить игровой режим"
    else
      menu_item 1 "Включить игровой режим"
    fi
    menu_item 2 "Сменить стратегию"
    menu_item 3 "Подобрать стратегию автоматически (до первой рабочей)"
    menu_item 4 "Сменить интерфейс"
    menu_item 5 "Добавить домен/IP в лист обхода"
    menu_item 6 "Удалить домен/IP из листа обхода"
    menu_item 7 "Добавить домен/IP в лист исключений"
    menu_item 8 "Удалить домен/IP из листа исключений"
    menu_item 9 "Редактировать лист обхода"
    menu_item 10 "Редактировать лист исключений"
    echo
    ask "Выберите действие: " CHOICE
    case "$CHOICE" in
      1)
        if [ "$(game_mode_status)" = "включен" ]; then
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
  echo -e "  ${DIM}Репозиторий:${RST} $REPO_URL"
  ask "Ссылка на репозиторий (Enter — текущий): " link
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
  echo
  if svc_installed; then
    menu_zero "Выйти"
    menu_item 1 "Обновить Запрет"
    menu_item 2 "Конфигурация и стратегии"
    menu_item 3 "Управление сервисом"
    menu_item 4 "Проверить сайты"
    menu_item 5 "Удалить Запрет"
  else
    menu_zero "Выйти"
    menu_item 1 "Установить Запрет"
  fi
  echo
  echo -e "${DIM}zaport · github.com/extrapolate1337/zaport · запуск: zapret${RST}"
  echo
  ask "Выберите действие: " CHOICE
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
