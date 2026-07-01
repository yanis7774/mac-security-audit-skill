# 🔐 mac-security-audit

![Platform](https://img.shields.io/badge/platform-macOS-lightgrey)
![Shell](https://img.shields.io/badge/shell-bash-green)
![Mode](https://img.shields.io/badge/mode-read--only-brightgreen)
![Agents](https://img.shields.io/badge/agents-Claude%20Code%20·%20Codex%20·%20OpenCode-blueviolet)
![License](https://img.shields.io/badge/license-MIT-blue)

Комплексный **read-only** аудит безопасности macOS — для человека и для ИИ-агентов
(**Claude Code**, **Codex CLI**, **OpenCode**). Один скрипт собирает картину
безопасности мака в аккуратный Markdown-отчёт; скиллы агентов разбирают находки и
предлагают фиксы — строго с подтверждением. Отдельная утилита вычищает секреты,
утёкшие в логи ИИ-агентов, не удаляя историю сессий.

**🌐 [English](README.md) · [Русский](README.ru.md)**

> ⚠️ Скрипт аудита **ничего не меняет** в системе. Только чтение.

## Зачем

Мак незаметно накапливает риски: открытые порты, забытые reverse-туннели, истёкший
доверенный root-сертификат, всё ещё помеченный «доверять», API-ключи, утёкшие в
транскрипты ИИ-агентов. `mac-security-audit` показывает всё это за один проход и
передаёт находки человеку или агенту для разбора — ничего не трогая, пока ты не решишь.

## Что проверяет (27 разделов)

| # | Категория | Что ищем |
|---|---|---|
| 1 | Защиты ОС | SIP, FileVault, Gatekeeper, версия macOS, MDM |
| 2 | Сеть | слушающие порты, внешняя доступность (`0.0.0.0`/`*`), соединения |
| 3 | Файрвол | Application Firewall, stealth, pf (NAT/проброс) |
| 4 | Удалённый доступ | SSH (:22), Screen Sharing/VNC, ARD, TeamViewer/AnyDesk |
| 5 | VPN и туннели | Tailscale, WireGuard, OpenVPN, reverse SSH, utun-интерфейсы |
| 6 | Перехват трафика | `/etc/hosts`, DNS, системный прокси |
| 7 | Сертификаты | сторонние доверенные root-CA (вектор MITM) |
| 8 | Persistence (базовая) | LaunchAgents/Daemons, cron, login-hooks, shell-rc |
| 9 | Persistence (продвинутая) | BTM (`sfltool dumpbtm`), системные/сетевые расширения, kext, authorization plugins |
| 10 | Процессы | расположение (`/tmp` и т.п.) + подписи запущенных бинарников |
| 11 | Секреты в открытом виде | `.env`/`.netrc`/`.aws`/история shell (только пути и счётчики) |
| 12 | SSH-ключи | права (`600`), passphrase, лишние копии, `authorized_keys` |
| 13 | Пользователи | аккаунты, админы, автологин, гостевой |
| 14 | Логи входов | последние входы, чужие/удалённые сессии |
| 15 | Расширения браузеров | Chrome, Brave, Edge, Yandex, Opera, Vivaldi, Arc + Firefox/Safari |
| 16 | TCC (приватность) | Accessibility, Input Monitoring, Screen Recording, Full Disk, Автоматизация |
| 17 | Секреты в логах ИИ-агентов | Claude Code / Codex / Cursor / Windsurf (типы и счётчики, без значений) |
| 18 | Обновления ОС | авто-обновления, security-патчи, версия XProtect, история |
| 19 | Подписи приложений | `codesign` по всему `/Applications`, флаг неподписанных |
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

## Пример вывода

```markdown
# 🔐 Аудит безопасности macOS
- Хост: example-macbook   ·   macOS: 26.5 (25F71)

## 📋 Сводка
- 🔴 Файрвол: ВЫКЛЮЧЕН
- 🟡 Входящий SSH (порт 22): открыт
- 🟢 FileVault: включён   ·   🟢 SIP: включён   ·   🟢 Gatekeeper: включён
- 🟡 Слушателей на всех интерфейсах: 3

> 1 критичный, 2 предупреждения. Эвристика — итог по разделам делает человек/агент.
```

## Быстрый старт (без агента)

```bash
git clone https://github.com/<you>/mac-security-audit.git
cd mac-security-audit
bash bin/mac-security-audit.sh
```

Отчёт появится на Рабочем столе: `~/Desktop/mac-security-report-<дата>.md`.
Часть проверок (pf, профили, BTM, TCC) требует `sudo`/Full Disk Access — скрипт
выведет точные команды для ручного запуска.

## Установка под ИИ-агентов

У каждого агента скилл лежит в его нативном месте — одно ядро, три тонкие обёртки:

### Claude Code → `skills/mac-security-audit/`
```bash
cp -r skills/mac-security-audit ~/.claude/skills/
```
Затем в Claude Code: `/mac-security-audit` (или «проверь безопасность мака»). Папка
скилла самодостаточна (`SKILL.md` + ядро + паттерны).

### Codex CLI → `codex/prompts/`
```bash
cp codex/prompts/mac-security-audit.md ~/.codex/prompts/
```
Затем `/mac-security-audit`. Codex также читает [`AGENTS.md`](AGENTS.md).

### OpenCode → `opencode/command/`
```bash
mkdir -p ~/.config/opencode/command
cp opencode/command/mac-security-audit.md ~/.config/opencode/command/
```
Затем `/mac-security-audit`. OpenCode тоже учитывает [`AGENTS.md`](AGENTS.md).

> Во всех случаях агент: запускает скрипт → читает отчёт → объясняет норму/риски →
> предлагает фиксы с откатом, ничего не меняя без твоего подтверждения.

## Вычистка секретов из логов агентов (redaction)

Если раздел 17 нашёл токены в логах ИИ-агентов, их можно вычистить **без удаления
истории** — `bin/redact-agent-secrets.sh` заменяет значения на `[REDACTED]`,
сохраняя структуру:

```bash
bash bin/redact-agent-secrets.sh                       # DRY-RUN (ничего не меняет)
bash bin/redact-agent-secrets.sh --apply               # бэкап + замена (STRICT)
bash bin/redact-agent-secrets.sh --apply --aggressive  # + generic api_key/secret/password=
```

- **STRICT** (по умолчанию): vendor-токены (`sk-ant-`, `ghp_`, `AKIA`, `AIza`, Stripe,
  SendGrid…), **JWT** (Supabase/Auth0), **Telegram bot-токены**, **connection strings**
  (маскируется только пароль), **PEM private keys**. Высокая точность.
- **AGGRESSIVE**: дополнительно generic `api_key=`/`secret=`/`password=`. Больше охват,
  возможны ложные (для логов безопасно).
- `--apply` сначала копирует оригиналы в бэкап на Рабочий стол. Маскирует с сохранением
  типа: `sk-ant-…` → `sk-ant-[REDACTED]`. JSON остаётся валидным.
- Для «голых» высокоэнтропийных секретов без префикса —
  [gitleaks](https://github.com/gitleaks/gitleaks) / [trufflehog](https://github.com/trufflesecurity/trufflehog).
- ⚠️ **redaction ≠ ротация.** Засветившиеся ключи всё равно перевыпусти.

## Философия безопасности

- **Read-only.** Аудит ничего не меняет. Фиксы — отдельно и только с подтверждением.
- **Откат для всего.** Каждая рекомендация в `docs/CHECKS.md` идёт с командой отката.
- **Бэкап перед удалением** сертификатов/ключей.
- **Отчёты приватны.** В них IP, имена, инфраструктура — не коммить их (см. `.gitignore`).

## Требования

- macOS (тестировалось на macOS 26).
- `ripgrep` (`brew install ripgrep`) — рекомендуется для раздела 17 (скан логов агентов):
  на гигабайтах логов в десятки раз быстрее `grep`. Без него — fallback на `grep` с предупреждением.
- `python3` — опционально (только для расшифровки имён расширений браузеров).

## Раскладка репозитория

```
skills/mac-security-audit/   → скилл Claude Code (SKILL.md + ядро + secret-patterns.sh)
codex/prompts/               → промпт Codex CLI
opencode/command/            → команда OpenCode
AGENTS.md                    → общий контракт (Codex/OpenCode читают его)
bin/                         → автономный запуск + redact-agent-secrets.sh
docs/CHECKS.md               → справочник: норма / подозрительно / фикс с откатом
docs/MANUAL-CHECKS.md        → ручные чек-листы (роутер, Apple ID, физзащита)
examples/sample-report.md    → обезличенный пример отчёта
```

Ядро аудита лежит внутри папки скилла Claude (чтобы скилл был самодостаточным при
копировании); `bin/mac-security-audit.sh` — тонкая обёртка для запуска из корня
репозитория и для Codex/OpenCode.

## Лицензия

[MIT](LICENSE).
