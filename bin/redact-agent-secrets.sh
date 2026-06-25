#!/usr/bin/env bash
# =============================================================================
# redact-agent-secrets.sh — вычистка (redaction) токенов из логов ИИ-агентов
# БЕЗ удаления самих логов и истории сессий.
# -----------------------------------------------------------------------------
# ⚠ В ОТЛИЧИЕ от mac-security-audit.sh, этот скрипт ИЗМЕНЯЕТ файлы: заменяет
# найденные токены на [REDACTED], сохраняя префикс-тип и всю остальную историю.
# Перед изменением ОБЯЗАТЕЛЬНО делает резервную копию.
#
#   ./redact-agent-secrets.sh            # DRY-RUN: показать, что будет вычищено (НЕ меняет)
#   ./redact-agent-secrets.sh --apply    # бэкап + реальная замена токенов на [REDACTED]
#
# Сканируются: ~/.claude/projects, ~/.claude/history.jsonl, ~/.codex/sessions,
# ~/.codex/archived_sessions, Cursor/User/History, ~/.aider
# (.windsurf исключён — там ложные срабатывания в node_modules расширений).
#
# Замечание: redaction убирает секреты с диска, но НЕ заменяет ротацию. Ключ,
# который уже светился, лучше всё равно перевыпустить.
# =============================================================================

APPLY=0
[ "${1:-}" = "--apply" ] && APPLY=1
[ "${1:-}" = "--help" ] && { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

have(){ command -v "$1" >/dev/null 2>&1; }

# Высокоэнтропийные токены (без generic API_KEY=… чтобы не задеть обсуждения в логах)
RE='sk-ant-[A-Za-z0-9_-]{20}|sk-[A-Za-z0-9]{32}|gh[po]_[A-Za-z0-9]{20}|github_pat_[A-Za-z0-9_]{30}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{12}|AIza[0-9A-Za-z_-]{35}|glpat-[A-Za-z0-9_-]{20}'

DIRS=("$HOME/.claude/projects" "$HOME/.claude/history.jsonl" "$HOME/.codex/sessions" "$HOME/.codex/archived_sessions" "$HOME/Library/Application Support/Cursor/User/History" "$HOME/.aider")
EXIST=(); for d in "${DIRS[@]}"; do [ -e "$d" ] && EXIST+=("$d"); done
[ ${#EXIST[@]} -eq 0 ] && { echo "Логи агентов не найдены — чистить нечего."; exit 0; }

# Список файлов с токенами (rg быстрый; fallback на grep)
if have rg; then
  FILES="$(rg -l --no-messages -g '!node_modules' -g '!*EXAMPLE*' -e "$RE" "${EXIST[@]}" 2>/dev/null)"
else
  FILES="$(grep -rIlE --exclude-dir=node_modules "$RE" "${EXIST[@]}" 2>/dev/null)"
fi
N=$(printf '%s\n' "$FILES" | grep -c .)
[ "$N" -eq 0 ] && { echo "Токенов в логах не найдено — чистить нечего."; exit 0; }

# Примерное число совпадений (для информации)
if have rg; then
  TOT=$(rg -oN --no-messages -g '!node_modules' -e "$RE" "${EXIST[@]}" 2>/dev/null | grep -vi EXAMPLE | grep -c .)
else
  TOT="?"
fi
echo "Файлов с токенами: $N   |   совпадений токенов: ~$TOT"

# ---- DRY-RUN -----------------------------------------------------------------
if [ "$APPLY" -eq 0 ]; then
  echo
  echo "=== DRY-RUN — ни один файл НЕ изменён. Будут отредактированы: ==="
  printf '%s\n' "$FILES" | sed "s#$HOME/#~/#" | head -40
  [ "$N" -gt 40 ] && echo "  … и ещё $((N-40)) файлов"
  echo
  echo "Запусти с  --apply  чтобы заменить токены на [REDACTED] (сначала будет создан бэкап)."
  exit 0
fi

# ---- APPLY -------------------------------------------------------------------
TS="$(date +%Y%m%d-%H%M%S)"
BDIR="$HOME/Desktop/agent-logs-backup-$TS"
echo "1) Бэкап оригиналов в: $BDIR"
COUNT=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  rel="${f#$HOME/}"
  mkdir -p "$BDIR/$(dirname "$rel")"
  cp -p "$f" "$BDIR/$rel" && COUNT=$((COUNT+1))
done <<< "$FILES"
echo "   скопировано файлов: $COUNT"
echo "   ⚠ бэкап содержит ОРИГИНАЛЫ с ключами — храни безопасно или удали после проверки."

echo "2) Замена токенов на [REDACTED] (на месте, префикс-тип сохраняется)…"
CHANGED=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  perl -i -pe '
    s/sk-ant-[A-Za-z0-9_-]{20,}/sk-ant-[REDACTED]/g;
    s/sk-[A-Za-z0-9]{32,}/sk-[REDACTED]/g;
    s/gh([po])_[A-Za-z0-9]{20,}/gh${1}_[REDACTED]/g;
    s/github_pat_[A-Za-z0-9_]{30,}/github_pat_[REDACTED]/g;
    s/AKIA[0-9A-Z]{16}/AKIA[REDACTED]/g;
    s/xox([baprs])-[A-Za-z0-9-]{12,}/xox${1}-[REDACTED]/g;
    s/AIza[0-9A-Za-z_-]{35}/AIza[REDACTED]/g;
    s/glpat-[A-Za-z0-9_-]{20,}/glpat-[REDACTED]/g;
  ' "$f" 2>/dev/null && CHANGED=$((CHANGED+1))
done <<< "$FILES"
echo "   обработано файлов: $CHANGED"

echo "3) Проверка: сколько токенов осталось…"
if have rg; then
  LEFT=$(rg -oN --no-messages -g '!node_modules' -e "$RE" "${EXIST[@]}" 2>/dev/null | grep -vi EXAMPLE | grep -c .)
  echo "   осталось совпадений: $LEFT (ожидается 0; PEM-ключи и нестандартные форматы чистятся вручную)"
fi
echo
echo "Готово. Оригиналы в $BDIR. История сессий сохранена, значения токенов вычищены."
echo "Напоминание: redaction ≠ ротация. Критичные ключи, что светились, лучше перевыпустить."
