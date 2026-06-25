#!/usr/bin/env bash
# =============================================================================
# mac-security-audit.sh — комплексный аудит безопасности macOS (ТОЛЬКО ЧТЕНИЕ)
# -----------------------------------------------------------------------------
# Скрипт НИЧЕГО НЕ МЕНЯЕТ в системе. Он только собирает информацию и формирует
# Markdown-отчёт: открытые порты, внешняя доступность, файрвол, удалённый доступ,
# VPN/туннели, автозагрузка (persistence), доверенные сертификаты, гигиена
# SSH-ключей, пользователи, логи входов, расширения браузеров, TCC-разрешения.
#
# Совместим с bash 3.2 (системный /bin/bash на macOS).
# Использование:
#   ./mac-security-audit.sh                 # отчёт на ~/Desktop/mac-security-report-<дата>.md
#   ./mac-security-audit.sh /путь/file.md   # отчёт в указанный файл
#   ./mac-security-audit.sh --help
# =============================================================================

VERSION="1.0.0"

# ---- разбор аргументов -------------------------------------------------------
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  cat <<'HELP'
mac-security-audit.sh — read-only аудит безопасности macOS

  ./mac-security-audit.sh [путь-к-отчёту.md]

По умолчанию отчёт пишется на Рабочий стол. Скрипт не вносит изменений в систему.
Часть проверок (pf, системный TCC, список профилей) требует sudo — если sudo без
пароля недоступен, скрипт выведет команды для ручного запуска.
HELP
  exit 0
fi

STAMP="$(date '+%Y-%m-%d-%H%M%S')"
DATE_HUMAN="$(date '+%Y-%m-%d %H:%M:%S %Z')"
HOSTN="$(scutil --get LocalHostName 2>/dev/null || hostname -s 2>/dev/null || echo mac)"
REPORT="${1:-$HOME/Desktop/mac-security-report-$STAMP.md}"

# Всё, что выводим в stdout, дублируем в файл отчёта.
exec > >(tee "$REPORT") 2>&1

# ---- хелперы -----------------------------------------------------------------
RED="🔴"; YEL="🟡"; GRN="🟢"
WARN_N=0; CRIT_N=0
hr() { echo; }
have() { command -v "$1" >/dev/null 2>&1; }
sudo_ok() { sudo -n true >/dev/null 2>&1; }   # доступен ли sudo без пароля

# ---- предварительный сбор ключевых флагов (для сводки) -----------------------
FW_STATE="$(/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate 2>/dev/null)"
echo "$FW_STATE" | grep -q "enabled" && FW_ON=1 || FW_ON=0
STEALTH="$(/usr/libexec/ApplicationFirewall/socketfilterfw --getstealthmode 2>/dev/null)"

netstat -an -p tcp 2>/dev/null | grep -E '\.22[[:space:]]' | grep -qi listen && SSH_ON=1 || SSH_ON=0
netstat -an -p tcp 2>/dev/null | grep -E '\.5900[[:space:]]' | grep -qi listen && VNC_ON=1 || VNC_ON=0

fdesetup status 2>/dev/null | grep -q "On" && FV_ON=1 || FV_ON=0
csrutil status 2>/dev/null | grep -q "enabled" && SIP_ON=1 || SIP_ON=0
spctl --status 2>/dev/null | grep -q "enabled" && GK_ON=1 || GK_ON=0

# Слушатели, привязанные к любым интерфейсам (потенциально доступны снаружи/из LAN).
EXPOSED="$(netstat -an -p tcp 2>/dev/null | awk '/LISTEN/ && ($4 ~ /\*\./ || $4 ~ /^0\.0\.0\.0/ ) {print $4}' | sort -u)"
EXPOSED_N="$(echo "$EXPOSED" | grep -c . )"

OSVER="$(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))"

# ---- ШАПКА И СВОДКА -----------------------------------------------------------
echo "# 🔐 Аудит безопасности macOS"
echo
echo "- **Хост:** \`$HOSTN\`"
echo "- **Дата:** $DATE_HUMAN"
echo "- **macOS:** $OSVER"
echo "- **Скрипт:** mac-security-audit v$VERSION (read-only — изменений не вносит)"
echo
echo "## 📋 Сводка"
echo
[ "$FW_ON" = "1" ] && echo "- $GRN Файрвол: включён" || { echo "- $RED Файрвол: **ВЫКЛЮЧЕН**"; CRIT_N=$((CRIT_N+1)); }
[ "$SSH_ON" = "1" ] && { echo "- $YEL Входящий SSH (порт 22): **открыт**"; WARN_N=$((WARN_N+1)); } || echo "- $GRN Входящий SSH (порт 22): закрыт"
[ "$VNC_ON" = "1" ] && { echo "- $YEL Screen Sharing / VNC (5900): **открыт**"; WARN_N=$((WARN_N+1)); } || echo "- $GRN Screen Sharing / VNC (5900): закрыт"
[ "$FV_ON" = "1" ] && echo "- $GRN FileVault (шифрование диска): включён" || { echo "- $RED FileVault: **ВЫКЛЮЧЕН**"; CRIT_N=$((CRIT_N+1)); }
[ "$SIP_ON" = "1" ] && echo "- $GRN SIP: включён" || { echo "- $RED SIP: **ВЫКЛЮЧЕН**"; CRIT_N=$((CRIT_N+1)); }
[ "$GK_ON" = "1" ] && echo "- $GRN Gatekeeper: включён" || { echo "- $RED Gatekeeper: **ВЫКЛЮЧЕН**"; CRIT_N=$((CRIT_N+1)); }
if [ "$EXPOSED_N" -gt 0 ]; then echo "- $YEL Слушателей на всех интерфейсах: **$EXPOSED_N** (см. раздел «Сеть»)"; WARN_N=$((WARN_N+1)); fi
echo
echo "> Итого: $CRIT_N критичных, $WARN_N предупреждений. Это эвристика — итоговую оценку делает человек/агент по разделам ниже."
hr

# ---- 1. ЗАЩИТЫ ОС -------------------------------------------------------------
echo "## 1. Базовые защиты ОС"
echo '```'
echo "SIP:        $(csrutil status 2>/dev/null)"
echo "FileVault:  $(fdesetup status 2>/dev/null)"
echo "Gatekeeper: $(spctl --status 2>/dev/null)"
echo "macOS:      $OSVER"
echo '```'
echo "### MDM / Управление устройством"
echo '```'
profiles status -type enrollment 2>&1
echo '```'
if sudo_ok; then
  echo "Установленные профили конфигурации:"
  echo '```'
  sudo -n profiles -P 2>&1 | head -40
  echo '```'
else
  echo "> Список профилей требует sudo. Проверь вручную: \`sudo profiles -P\`"
fi
hr

# ---- 2. СЕТЬ ------------------------------------------------------------------
echo "## 2. Сеть: слушающие порты и внешняя доступность"
echo "### Слушающие TCP-порты"
echo '```'
lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR==1 || /LISTEN/'
echo '```'
echo "### Порты на всех интерфейсах (потенциально видны из LAN/снаружи)"
echo '```'
netstat -an -p tcp 2>/dev/null | awk 'NR<3 || (/LISTEN/ && ($4 ~ /\*\./ || $4 ~ /^0\.0\.0\.0/))'
echo '```'
echo "> Привязка к \`*\`/\`0.0.0.0\` = сервис доступен другим устройствам сети. Привязка к \`127.0.0.1\` = только локально (безопаснее)."
echo "### Установленные исходящие/входящие соединения"
echo '```'
lsof -nP -i -sTCP:ESTABLISHED 2>/dev/null | awk 'NR==1 || /ESTABLISHED/' | head -60
echo '```'
hr

# ---- 3. ФАЙРВОЛ ---------------------------------------------------------------
echo "## 3. Файрвол"
echo '```'
echo "$FW_STATE"
echo "$STEALTH"
/usr/libexec/ApplicationFirewall/socketfilterfw --getblockall 2>/dev/null
echo '```'
echo "### pf (низкоуровневый файрвол / проброс портов)"
if sudo_ok; then
  echo '```'
  sudo -n pfctl -s info 2>&1 | head -3
  echo "--- NAT/RDR ---"
  sudo -n pfctl -s nat 2>&1 | head -20
  echo '```'
else
  echo "> Требует sudo. Проверь вручную: \`sudo pfctl -s nat && sudo pfctl -s rules\`"
  echo "> Если в выводе только анкоры \`com.apple/*\` без правил \`rdr\` — проброса нет (норма)."
fi
hr

# ---- 4. УДАЛЁННЫЙ ДОСТУП ------------------------------------------------------
echo "## 4. Удалённый доступ"
echo '```'
[ "$SSH_ON" = "1" ] && echo "SSH (Remote Login): ВКЛЮЧЁН — порт 22 слушает" || echo "SSH (Remote Login): выключен"
[ "$VNC_ON" = "1" ] && echo "Screen Sharing / VNC: ВКЛЮЧЁН — порт 5900 слушает" || echo "Screen Sharing / VNC: выключен"
echo "ARD / Remote Management:"; ls /Library/Preferences/com.apple.RemoteManagement.plist >/dev/null 2>&1 && echo "  настроен (см. plist)" || echo "  не настроен (выключен)"
echo "Запущенные средства удалённого доступа:"
pgrep -lf -i "teamviewer|anydesk|screensharing|RemoteManagement|vnc" 2>/dev/null | grep -v pgrep || echo "  (не запущены)"
echo '```'
hr

# ---- 5. VPN И ТУННЕЛИ ---------------------------------------------------------
echo "## 5. VPN и туннели"
echo '```'
echo "--- Tailscale ---"
if [ -x "/Applications/Tailscale.app/Contents/MacOS/Tailscale" ]; then
  /Applications/Tailscale.app/Contents/MacOS/Tailscale status 2>/dev/null | head -15 || echo "  (Tailscale установлен, статус недоступен)"
elif have tailscale; then tailscale status 2>/dev/null | head -15; else echo "  (не установлен)"; fi
echo "--- VPN/туннель процессы ---"
pgrep -lf -i "openvpn|wireguard|wg-|autossh|ngrok|cloudflared|frpc|sshuttle|proton|surfshark|outline" 2>/dev/null | grep -v pgrep || echo "  (нет)"
echo "--- Активные туннельные интерфейсы (utun/tun/tap/ppp с IP) ---"
ifconfig 2>/dev/null | awk '/^(utun|tun|tap|wg|ppp)[0-9]/{iface=$1} /inet /{if(iface){print iface, $2; iface=""}}'
echo "--- Reverse SSH (-R, проброс порта мака на удалённый сервер) ---"
pgrep -lf "ssh.*-R " 2>/dev/null | grep -v pgrep || echo "  (нет)"
echo '```'
hr

# ---- 6. СЕТЕВОЙ ПЕРЕХВАТ ------------------------------------------------------
echo "## 6. Перехват трафика: hosts / DNS / прокси"
echo "### /etc/hosts (нестандартные записи)"
echo '```'
grep -vE '^[[:space:]]*#|^[[:space:]]*$' /etc/hosts 2>/dev/null || echo "(пусто)"
echo '```'
echo "### DNS-серверы"
echo '```'
scutil --dns 2>/dev/null | grep 'nameserver\[' | sort -u
echo '```'
echo "### Системный прокси (по сетевым службам)"
echo '```'
for svc in $(networksetup -listallnetworkservices 2>/dev/null | tail -n +2); do
  for t in getwebproxy getsecurewebproxy getsocksfirewallproxy getautoproxyurl; do
    res="$(networksetup -$t "$svc" 2>/dev/null)"
    echo "$res" | grep -qiE 'Enabled: Yes|URL: http' && echo "[$svc] $t -> $(echo "$res" | tr '\n' ' ')"
  done
done | sort -u || true
echo "(если выше пусто — прокси нигде не включён)"
echo '```'
hr

# ---- 7. ДОВЕРЕННЫЕ СЕРТИФИКАТЫ ------------------------------------------------
echo "## 7. Доверенные сторонние root-сертификаты (вектор MITM)"
echo "> Сертификат с кастомной настройкой доверия = тот, кто владеет его ключом, может подделать HTTPS любого сайта. Здесь должны быть только осознанно добавленные (корп-CA, гос-ЭЦП и т.п.)."
echo "### Admin domain"
echo '```'
security dump-trust-settings -d 2>&1 | head -40
echo '```'
echo "### User domain"
echo '```'
security dump-trust-settings 2>&1 | head -40
echo '```'
hr

# ---- 8. АВТОЗАГРУЗКА / PERSISTENCE -------------------------------------------
echo "## 8. Автозагрузка (persistence)"
echo "### LaunchAgents/Daemons"
echo '```'
for d in "$HOME/Library/LaunchAgents" "/Library/LaunchAgents" "/Library/LaunchDaemons"; do
  echo "### $d"
  ls -la "$d" 2>/dev/null | tail -n +2 || echo "  (нет/пусто)"
  echo
done
echo '```'
echo "### Подозрительные инлайн-команды в plist (curl/base64/eval/…)"
echo '```'
grep -rlE 'curl |wget |base64|eval |python3? -c|osascript -e|/dev/tcp|nc -l?[[:space:]]' \
  "$HOME/Library/LaunchAgents" /Library/LaunchAgents /Library/LaunchDaemons 2>/dev/null \
  || echo "(чисто — ничего подозрительного не найдено)"
echo '```'
echo "### cron / login-hooks / shell-rc"
echo '```'
echo "crontab пользователя:"; crontab -l 2>&1 | grep -vE '^[[:space:]]*#' | head || true
echo "LoginHook:";  defaults read com.apple.loginwindow LoginHook 2>&1 | head -1
echo "LogoutHook:"; defaults read com.apple.loginwindow LogoutHook 2>&1 | head -1
echo "Подозрительное в shell-rc:"
grep -nEH 'curl |wget |base64|eval |/dev/tcp|nc -l?[[:space:]]|\| *(ba)?sh' \
  "$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" 2>/dev/null \
  | grep -vE '#|conda|rbenv|nvm|brew shellenv' | head || echo "  (чисто)"
echo '```'
echo "### Свежие файлы (<14 дней) в типичных местах малвари"
echo '```'
find "$HOME/Library/LaunchAgents" /Library/LaunchAgents /Library/LaunchDaemons \
     /tmp /var/tmp /Users/Shared -type f -mtime -14 2>/dev/null \
  | grep -vE '\.(log|out|err|state|uarplog)$' | head -30 || echo "(ничего свежего)"
echo '```'
hr

# ---- 9. SSH-КЛЮЧИ -------------------------------------------------------------
echo "## 9. Гигиена SSH-ключей"
echo '```'
for k in "$HOME"/.ssh/id_* "$HOME"/.ssh/*_rsa "$HOME"/.ssh/*_ed25519; do
  [ -f "$k" ] || continue
  case "$k" in *.pub) continue;; esac
  head -3 "$k" 2>/dev/null | grep -q "BEGIN" || continue
  perms="$(stat -f '%Lp' "$k" 2>/dev/null)"
  enc="без passphrase"; head -3 "$k" 2>/dev/null | grep -q "ENCRYPTED" && enc="зашифрован"
  pflag=""; [ "$perms" != "600" ] && pflag=" $YEL права $perms (должно 600)"
  eflag=""; [ "$enc" = "без passphrase" ] && eflag=" $YEL"
  echo "$(basename "$k"): $enc$eflag | права $perms$pflag"
done
echo '```'
echo "> Ключи без passphrase: при утечке файла = мгновенный доступ к серверам. Права должны быть 600."
hr

# ---- 10. ПОЛЬЗОВАТЕЛИ ---------------------------------------------------------
echo "## 10. Пользователи и доступ"
echo '```'
echo "Пользователи (не системные):"
dscl . list /Users 2>/dev/null | grep -vE '^_|^daemon$|^nobody$|^root$|^Guest$'
echo "Администраторы:"; dscl . -read /Groups/admin GroupMembership 2>/dev/null
echo "Автологин:"; defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>&1 | head -1
echo "Гостевой аккаунт:"; sysadminctl -guestAccount status 2>&1 | tail -1
echo '```'
hr

# ---- 11. ЛОГИ ВХОДОВ ----------------------------------------------------------
echo "## 11. Последние входы"
echo '```'
last 2>/dev/null | head -15
echo '```'
echo "> Ищи входы НЕ твоего пользователя или с удалённых адресов (поле host)."
hr

# ---- 12. РАСШИРЕНИЯ БРАУЗЕРОВ --------------------------------------------------
echo "## 12. Расширения браузеров"
echo '```'
if have python3; then
python3 - <<'PYEOF'
import os, json, glob
AS = os.path.expanduser("~/Library/Application Support")
browsers = {
    "Chrome": "Google/Chrome", "Brave": "BraveSoftware/Brave-Browser",
    "Edge": "Microsoft Edge", "Yandex": "Yandex/YandexBrowser",
    "Opera": "com.operasoftware.Opera", "Chromium": "Chromium",
    "Vivaldi": "Vivaldi", "Arc": "Arc",
}
def name_of(extdir):
    vers = [d for d in glob.glob(os.path.join(extdir, "*")) if os.path.isdir(d)]
    if not vers: return "?"
    last = sorted(vers)[-1]
    try: m = json.load(open(os.path.join(last, "manifest.json"), encoding="utf-8"))
    except Exception: return "?"
    nm = m.get("name", "?")
    if isinstance(nm, str) and nm.startswith("__MSG_"):
        key = nm[6:-2]; dl = m.get("default_locale", "en")
        for loc in [dl, "en", "en_US", "ru"]:
            p = os.path.join(last, "_locales", loc, "messages.json")
            if os.path.exists(p):
                try:
                    md = json.load(open(p, encoding="utf-8"))
                    for k, v in md.items():
                        if k.lower() == key.lower(): return v.get("message", nm)
                except Exception: pass
    return nm
for label, sub in browsers.items():
    root = os.path.join(AS, sub)
    if not os.path.isdir(root): continue
    rows = []
    for ep in glob.glob(os.path.join(root, "*", "Extensions")):
        prof = os.path.basename(os.path.dirname(ep))
        for ed in glob.glob(os.path.join(ep, "*")):
            eid = os.path.basename(ed)
            if eid == "Temp": continue
            rows.append((prof, name_of(ed), eid))
    if rows:
        print(f"== {label} ==")
        for prof, nm, eid in sorted(set(rows)):
            print(f"  [{prof}] {nm}  ({eid})")
PYEOF
else
  echo "(python3 не найден — пропускаю расшифровку имён; список ID можно посмотреть в chrome://extensions)"
fi
echo '```'
echo "> Сверь, что все расширения тебе знакомы. Особое внимание — крипто-кошелькам и инструментам экспорта cookies."
hr

# ---- 13. TCC ------------------------------------------------------------------
echo "## 13. Приватные разрешения (TCC) — ТРЕБУЕТ РУЧНОЙ ПРОВЕРКИ"
echo "База TCC.db защищена SIP и читается только процессом с «Полным доступом к диску»."
echo
echo "**Проверь глазами:** Системные настройки → Конфиденциальность и безопасность →"
echo "- **Универсальный доступ (Accessibility)** — полный контроль/кейлоггинг ← самое важное"
echo "- **Мониторинг ввода (Input Monitoring)** — перехват клавиатуры"
echo "- **Запись экрана (Screen Recording)**"
echo "- **Полный доступ к диску (Full Disk Access)**"
echo
echo "Ищи незнакомые приложения, дубликаты системных процессов, голые интерпретаторы (python/node) с этими правами."
if sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "select 1" >/dev/null 2>&1; then
  echo
  echo "### USER TCC (терминалу выдан Full Disk Access):"
  echo '```'
  sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" \
    "SELECT service, client, CASE auth_value WHEN 2 THEN 'ALLOW' WHEN 3 THEN 'ALLOW' WHEN 0 THEN 'deny' ELSE auth_value END FROM access ORDER BY service" 2>&1 | head -60
  echo '```'
else
  echo
  echo "> Чтобы прочитать TCC из CLI: дай терминалу «Полный доступ к диску», перезапусти его и выполни:"
  echo "> \`sqlite3 \"\$HOME/Library/Application Support/com.apple.TCC/TCC.db\" \"SELECT service,client,auth_value FROM access\"\`"
fi
hr

# ---- ХВОСТ --------------------------------------------------------------------
echo "## ✅ Дальше"
echo
echo "Скрипт собрал данные. Триаж (что норма / что подозрительно) и рекомендации по"
echo "устранению с командами и откатами — см. \`docs/CHECKS.md\` в репозитории."
echo
echo "> Отчёт содержит чувствительные данные (IP, имена, инфраструктуру) — **не публикуй его как есть**."
echo
echo "---"
echo "_Сгенерировано mac-security-audit v$VERSION • $DATE_HUMAN • $HOSTN_"

# отдаём путь к отчёту в stderr оригинала недоступно (stdout перенаправлен), поэтому пишем явно
sync
