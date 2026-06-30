# 🔐 mac-security-audit

Комплексный **read-only** аудит безопасности macOS — для человека и для ИИ-агентов
(**Claude Code**, **Codex CLI**, **OpenCode**). Один скрипт собирает картину
безопасности мака и формирует аккуратный Markdown-отчёт; скилл-обёртки учат агента
разобрать находки и предложить фиксы — строго с подтверждением.

> Скрипт **ничего не меняет** в системе. Только чтение.

## Что проверяет

| # | Категория | Что ищем |
|---|---|---|
| 1 | Защиты ОС | SIP, FileVault, Gatekeeper, версия macOS, MDM |
| 2 | Сеть | слушающие порты, внешняя доступность (`0.0.0.0`/`*`), соединения |
| 3 | Файрвол | Application Firewall, stealth, pf (NAT/проброс) |
| 4 | Удалённый доступ | SSH (порт 22), Screen Sharing/VNC, ARD, TeamViewer/AnyDesk |
| 5 | VPN и туннели | Tailscale, WireGuard, OpenVPN, reverse SSH (`-R`), utun-интерфейсы |
| 6 | Перехват трафика | `/etc/hosts`, DNS, системный прокси |
| 7 | Сертификаты | сторонние доверенные root-CA (вектор MITM) |
| 8 | Persistence (базовая) | LaunchAgents/Daemons, cron, login-hooks, shell-rc |
| 9 | Persistence (продвинутая) | BTM (`sfltool dumpbtm`), системные/сетевые расширения, kext, authorization plugins, системный cron/periodic/at |
| 10 | Процессы | расположение (`/tmp` и т.п.) + подписи запущенных бинарников, свежие файлы |
| 11 | Секреты в открытом виде | `.env`/`.netrc`/`.aws`/токены в истории (только пути и счётчики) |
| 12 | SSH-ключи | права (`600`), passphrase, лишние копии, `authorized_keys`, ssh config |
| 13 | Пользователи | аккаунты, админы, автологин, гостевой |
| 14 | Логи входов | последние входы, чужие/удалённые сессии |
| 15 | Расширения браузеров | Chrome, Brave, Edge, Yandex, Opera, Vivaldi, Arc + Firefox/Safari |
| 16 | TCC | Accessibility, Input Monitoring, Screen Recording, Full Disk Access |
| 17 | Секреты в логах ИИ-агентов | Claude Code / Codex / Cursor / Windsurf — токены в транскриптах сессий (типы + счётчики, без значений) |
| 18 | Обновления ОС | авто-обновления, security-патчи, версия XProtect, история |
| 19 | Подписи приложений | `codesign` по всему `/Applications`, флаг неподписанных/неизвестных |
| 20 | Происхождение | quarantine-атрибут (откуда скачано), свежеустановленные |
| 21 | Бэкапы и блокировка | Time Machine, пароль при пробуждении + Find My/firmware (вручную) |
| 22 | Пароли браузеров | количество сохранённых паролей по профилям (без значений) |
| 23 | Расширения IDE | VS Code / Cursor / Windsurf — количество (supply-chain) |
| 24 | Карта исходящих | процесс→IP сгруппировано, выявление маячков/C2 |
| 25 | Keychain | список связок ключей (без содержимого) |
| 26 | Эскалация привилегий | `sudoers.d`, world-writable в `$PATH`, `DYLD_*`-инъекции |
| 27 | Sharing-сервисы | SMB/AFP/печать/медиа/экран — слушающие порты и процессы |

Полный справочник «норма / подозрительно / фикс с откатом» — в [`docs/CHECKS.md`](docs/CHECKS.md).
Ручные проверки вне скрипта (роутер, Apple ID, физзащита) — в [`docs/MANUAL-CHECKS.md`](docs/MANUAL-CHECKS.md).

## Быстрый старт (без агента)

```bash
git clone https://github.com/<you>/mac-security-audit.git
cd mac-security-audit
bash bin/mac-security-audit.sh
```

Отчёт появится на Рабочем столе: `~/Desktop/mac-security-report-<дата>.md`.
Часть проверок (pf, список профилей, TCC) требует `sudo` / Full Disk Access — скрипт
подскажет команды для ручного запуска.

## Установка под ИИ-агентов

### Claude Code
Скопируй скилл в свой проект или глобально:
```bash
cp -r skills/mac-security-audit ~/.claude/skills/
```
Затем в Claude Code: `/mac-security-audit` (или просто «проверь безопасность мака»).
Описание лежит в [`skills/mac-security-audit/SKILL.md`](skills/mac-security-audit/SKILL.md).

### Codex CLI
```bash
cp codex/prompts/mac-security-audit.md ~/.codex/prompts/
```
Затем в Codex: `/mac-security-audit`. Codex также читает [`AGENTS.md`](AGENTS.md)
из корня репозитория.

### OpenCode
```bash
mkdir -p ~/.config/opencode/command
cp opencode/command/mac-security-audit.md ~/.config/opencode/command/
```
Затем в OpenCode: `/mac-security-audit`. OpenCode тоже учитывает [`AGENTS.md`](AGENTS.md).

> Во всех случаях агент: запускает скрипт → читает отчёт → объясняет норму/риски →
> предлагает фиксы с откатом, ничего не меняя без твоего подтверждения.

## Вычистка секретов из логов (redaction)

Если аудит (раздел 17) нашёл токены в логах ИИ-агентов, их можно **вычистить без
удаления истории** — `bin/redact-agent-secrets.sh` заменяет значения на `[REDACTED]`,
сохраняя структуру и текст сессий:

```bash
bash bin/redact-agent-secrets.sh                       # DRY-RUN (ничего не меняет)
bash bin/redact-agent-secrets.sh --apply               # бэкап + замена (STRICT)
bash bin/redact-agent-secrets.sh --apply --aggressive  # + generic api_key/secret/password=
```

Два уровня (компромисс точность/полнота, см. `skills/mac-security-audit/secret-patterns.sh`):
- **STRICT** (по умолчанию) — vendor-токены (`sk-ant-`, `sk-`, `ghp_`, `AKIA`, `AIza`, Stripe, SendGrid, npm…), **JWT** (`eyJ…` — Supabase/Auth0), **Telegram bot-токены**, **connection strings** (`postgres://user:pass@…` — маскируется только пароль), **PEM private keys**. Высокая точность.
- **AGGRESSIVE** (`--aggressive`) — дополнительно generic `api_key=`/`secret=`/`password=`/`token=…`. Ловит больше, но возможны ложные (упоминания в коде/обсуждениях). Для логов безопасно.

- По умолчанию **dry-run**. `--apply` сначала копирует оригиналы в бэкап на Рабочий стол.
- Маскирует с сохранением типа: `sk-ant-…` → `sk-ant-[REDACTED]`. JSON/JSONL остаются валидными.
- Нужен `ripgrep` (скорость) и `perl` (есть в macOS из коробки).
- Для «голых» высокоэнтропийных секретов без префикса (например AWS secret key, 40 символов base64) — используй [gitleaks](https://github.com/gitleaks/gitleaks)/[trufflehog](https://github.com/trufflesecurity/trufflehog) с энтропийным анализом.
- ⚠ **redaction ≠ ротация.** Засветившиеся ключи всё равно лучше перевыпустить.

## Философия безопасности

- **Read-only.** Скрипт не вносит изменений. Все фиксы — отдельно и только с подтверждением.
- **Откат для всего.** Каждая рекомендация в `docs/CHECKS.md` идёт с командой отката.
- **Бэкап перед удалением** сертификатов/ключей.
- **Отчёт приватный.** В нём IP, имена, инфраструктура — не коммить его (см. `.gitignore`).

## Требования

- macOS (тестировалось на macOS 26). `python3` опционален (нужен только для
  расшифровки имён расширений; без него выводятся ID).
- `ripgrep` (`brew install ripgrep`) — рекомендуется для раздела 17 (скан логов
  агентов): на гигабайтах логов он в десятки раз быстрее `grep`. Без него скрипт
  всё равно отработает через `grep`, но медленнее (и предупредит об этом).

## Лицензия

[MIT](LICENSE).
