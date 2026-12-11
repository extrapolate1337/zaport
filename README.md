# Запрет для Linux (YouTube / Discord)

Linux-порт виндового [zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube) с удобным меню управления.
Стратегии обхода берутся из репозитория Flowseal, движок — [zapret (nfqws)](https://github.com/bol-van/zapret).

## Установка (одна команда)

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/extrapolate1337/zaport/main/install.sh)"
```

Скрипт сам: скачает стратегии и движок, создаст конфиг, выключит старый запрет (если был), поставит сервис с автозапуском и создаст команду `zapret`.

Нужны: `git`, `curl`, `nftables` или `iptables`.
Системы инициализации: **systemd, OpenRC, runit, dinit, s6** — определяется автоматически.
Движок `nfqws` скачивается готовым бинарником (glibc): Ubuntu, Debian, Arch, Fedora, openSUSE и т.п. На Alpine (musl) потребуется сборка из исходников.

## Использование

Открой меню из любой консоли:

```bash
zapret
```

Меню:
- **1) Обновить Запрет** — обновляет скрипт, стратегии и движок из репозитория (можно вставить свою ссылку)
- **2) Сменить конфигурацию запрета** — стратегии, автоподбор, интерфейс, игровой режим, листы доменов
- **3) Управление сервисом запрета** — запустить / остановить / перезапустить / логи
- **4) Проверить сайты** — YouTube, видео (googlevideo), Discord
- **5) Удалить Запрет** — полное удаление (сервис, файлы, команда)

## Если YouTube не работает

Основная стратегия `general.bat` подходит не всем провайдерам. Запусти автоподбор:

```
zapret → 2 → 3
```

Он переберёт все стратегии Flowseal и оставит ту, с которой YouTube откроется.

## Ручная установка

```bash
git clone https://github.com/extrapolate1337/zaport.git ~/zaport
cd ~/zaport
bash install.sh
```

## Файлы

- `zapret.sh` — меню управления (команда `zapret`)
- `install.sh` — установка одной командой через curl
- `conf.env` — локальный конфиг (стратегия, интерфейс, игровой режим), создаётся при установке
- `service.sh`, `src/` — Linux-порт [Sergeydigl3/zapret-discord-youtube-linux](https://github.com/Sergeydigl3/zapret-discord-youtube-linux)
