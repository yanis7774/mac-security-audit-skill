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
| 8 | Persistence | LaunchAgents/Daemons, cron, login-hooks, shell-rc, свежие файлы |
| 9 | SSH-ключи | права (`600`), наличие passphrase, лишние копии |
| 10 | Пользователи | аккаунты, админы, автологин, гостевой |
| 11 | Логи входов | последние входы, чужие/удалённые сессии |
| 12 | Расширения браузеров | Chrome, Brave, Edge, Yandex, Opera (с расшифровкой имён) |
| 13 | TCC | Accessibility, Input Monitoring, Screen Recording, Full Disk Access |

Полный справочник «норма / подозрительно / фикс с откатом» — в [`docs/CHECKS.md`](docs/CHECKS.md).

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

## Философия безопасности

- **Read-only.** Скрипт не вносит изменений. Все фиксы — отдельно и только с подтверждением.
- **Откат для всего.** Каждая рекомендация в `docs/CHECKS.md` идёт с командой отката.
- **Бэкап перед удалением** сертификатов/ключей.
- **Отчёт приватный.** В нём IP, имена, инфраструктура — не коммить его (см. `.gitignore`).

## Требования

- macOS (тестировалось на macOS 26). `python3` опционален (нужен только для
  расшифровки имён расширений; без него выводятся ID).

## Лицензия

[MIT](LICENSE).
