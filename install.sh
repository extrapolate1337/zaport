#!/bin/bash
# ============================================================
#  Установка Запрета одной командой (curl):
#  bash -c "$(curl -fsSL https://raw.githubusercontent.com/extrapolate1337/zaport/main/install.sh)"
# ============================================================
set -e

# Репозиторий проекта:
REPO_URL="https://github.com/extrapolate1337/zaport"

# папка реального пользователя (даже если запущено через sudo)
REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)
DIR="$REAL_HOME/zaport"

for cmd in git curl; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Нужен $cmd — установи его сначала."; exit 1; }
done

echo "==> Скачиваю Запрет..."
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" pull --ff-only || true
else
  git clone "$REPO_URL" "$DIR"
fi
cd "$DIR"

echo "==> Скачиваю стратегии Flowseal и движок nfqws..."
./service.sh download-deps --default

if [ ! -f conf.env ]; then
  IFACE=$(ip route show default 2>/dev/null | awk '{print $5; exit}')
  [ -z "$IFACE" ] && IFACE=any
  printf 'strategy=general.bat\ninterface=%s\ngamefiltertcp=false\ngamefilterudp=false\n' "$IFACE" > conf.env
  echo "==> Конфиг создан: стратегия general.bat, интерфейс $IFACE"
fi

if command -v systemctl >/dev/null 2>&1 && [ -f /usr/lib/systemd/system/zapret.service ]; then
  echo "==> Выключаю старый запрет (чтобы не мешал)..."
  sudo systemctl disable --now zapret.service zapret-list-update.timer 2>/dev/null || true
fi

echo "==> Устанавливаю сервис..."
./service.sh service install

echo "==> Создаю команду zapret..."
sudo tee /usr/local/bin/zapret >/dev/null <<EOF
#!/bin/bash
exec sudo bash $DIR/zapret.sh "\$@"
EOF
sudo chmod +x /usr/local/bin/zapret

echo
echo "ГОТОВО! Открой меню из любой консоли командой:  zapret"
echo "Если YouTube не работает: zapret -> 2 -> 3 (автоподбор стратегии)."
